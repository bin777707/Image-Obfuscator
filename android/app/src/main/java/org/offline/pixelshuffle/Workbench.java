package org.offline.pixelshuffle;

import static org.offline.pixelshuffle.Steps.*;

import android.content.Context;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.net.Uri;
import android.provider.OpenableColumns;

import org.offline.pixelshuffle.Pictures.Frame;
import org.offline.pixelshuffle.PixelEngine.Mode;

import java.io.*;
import java.util.*;

/**
 * Serial native pixel worker for the Flutter UI. The channel only transfers commands, previews and
 * opaque per-session ids. Neither raw image arrays nor archive contents cross the channel.
 */
final class Workbench implements Closeable {
    final Context context;
    final Steps history = new Steps();
    private Frame frame;
    // One queue for the editor. Keep full-size pixels for the one focused row only.
    private Row focused;
    private int nextId = 1, revision;
    private final Library queue = new Library(), reading = new Library();
    private final Album.Access tiles;

    Workbench(Context ctx) {
        context = ctx.getApplicationContext();
        tiles = new Album.Access(context);
    }

    static Map<String, Object> map(Object... kv) {
        Map<String, Object> out = new LinkedHashMap<>();
        for (int i = 0; i < kv.length; i += 2) out.put((String) kv[i], kv[i + 1]);
        return out;
    }

    private static int number(Object v) {
        return ((Number) v).intValue();
    }

    private static boolean yes(Object v) {
        return Boolean.TRUE.equals(v);
    }

    private static Uri content(Object raw) throws Problem {
        if (!(raw instanceof String)) throw new Problem("请选择本地文件。");
        Uri u = Uri.parse((String) raw);
        if (!"content".equals(u.getScheme())) throw new Problem("请选择本地图片或文档。");
        return u;
    }

    static Map<String, Object> encode(Plan p) {
        if (p == null) return null;
        List<Object> data = new ArrayList<>();
        for (Move m : p.list) {
            if (m.mode == null) data.add(map("format", m.jpg));
            else
                data.add(
                        map(
                                "id", m.mode.id, "rounds", m.rounds, "back", m.back, "seed", m.key,
                                "slot", m.slot));
        }
        return map("jpg", p.startJpg, "moves", data);
    }

    static Plan parse(Object arg) throws Problem {
        if (!(arg instanceof Map<?, ?> obj) || !(obj.get("moves") instanceof List<?> steps))
            throw new Problem("没有可执行的步骤。");
        List<Move> moves = new ArrayList<>();
        if (steps.size() > RecipePng.MAX_STEPS) throw new Problem("一次最多执行 128 步。");
        for (Object row : steps) {
            Map<?, ?> s = (Map<?, ?>) row;
            if (s.containsKey("format")) {
                moves.add(Move.format(yes(s.get("format"))));
                continue;
            }
            Mode mode = null;
            for (Mode v : PixelEngine.MODES) if (v.id.equals(s.get("id"))) mode = v;
            if (mode == null) throw new Problem("未知算法。");
            if (!(s.get("seed") instanceof String)) throw new Problem("请先补齐原种子。");
            moves.add(
                    Move.transform(
                            mode,
                            yes(s.get("back")),
                            number(s.get("rounds")),
                            (String) s.get("seed")));
        }
        return new Plan(yes(obj.get("jpg")), moves);
    }

    private static byte[] png(Bitmap b) throws IOException {
        ByteArrayOutputStream data = new ByteArrayOutputStream();
        if (!b.compress(Bitmap.CompressFormat.PNG, 100, data)) throw new IOException();
        return data.toByteArray();
    }

    private static byte[] bytes(Frame f, boolean large) throws IOException {
        if (large) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            f.write(out);
            return out.toByteArray();
        }
        return png(f.preview);
    }

    private static Map<String, Object> pageInfo(byte[] pixels, int w, int h, boolean resized) {
        return map("image", pixels, "w", w, "h", h, "resized", resized);
    }

    private static Map<String, Object> frameInfo(Frame f, boolean large) throws IOException {
        return pageInfo(bytes(f, large), f.source.w, f.source.h, f.source.resized);
    }

    private Frame current() throws Problem {
        if (frame == null) throw new Problem("请先选择一张图片。");
        return frame;
    }

    // Make the preview before committing. Cancellation or a failed encode leaves the old cursor
    // intact.
    private Object change(String method, Map<?, ?> args, Progress progress) throws IOException {
        Frame f;
        List<Move> moves = null;
        int jump = -1;
        if (method.equals("singleOpen")) {
            Uri u = args.get("uri") == null ? null : content(args.get("uri"));
            f = Frame.original(Pictures.load(context, u), yes(args.get("jpg")), false);
        } else if (method.equals("singleJump")) {
            jump = number(args.get("cursor"));
            if (jump < 0 || jump > history.size()) throw new Problem("该步骤已失效。");
            f = history.to(jump).replay(current().source, progress);
        } else {
            Plan p = parse(args.get("plan"));
            Frame before = current();
            moves = p.commandsAfter(before.jpg);
            f = p.run(before, progress);
        }
        Map<String, Object> out = frameInfo(f, false);
        PixelEngine.active();
        if (moves != null) history.append(moves);
        else if (jump >= 0) history.jump(jump);
        else {
            focused = null;
            history.begin(f.jpg);
        }
        frame = f;
        return includeHistory(out);
    }

    private Map<String, Object> includeHistory(Map<String, Object> out) {
        out.put("jpg", frame.jpg);
        out.put("cursor", history.cursor);
        out.put("revision", history.revision);
        out.put("history", encode(history.to(history.size())));
        return out;
    }

    private List<Object> catalog() throws IOException {
        Pictures.Source lake = Pictures.load(context, null);
        Bitmap b = Pictures.preview(lake.pixels, lake.w, lake.h, 256, 35000);
        int w = b.getWidth(), h = b.getHeight();
        int[] source = new int[w * h];
        b.getPixels(source, 0, w, 0, 0, w, h);
        b.recycle();
        List<Object> result = new ArrayList<>();
        for (Mode m : PixelEngine.MODES) {
            int[] pixels = PixelEngine.process(source, w, h, m, "", 1, false);
            Bitmap photo = Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888);
            try {
                result.add(map("id", m.id, "title", m.title, "hint", m.hint, "image", png(photo)));
            } finally {
                photo.recycle();
            }
        }
        return result;
    }

    private static final class Row {
        final Album.Item item;
        final int id, ordinal;
        final String label;
        // Preserve per-image undo/redo across changes of selection without caching bitmaps.
        Plan edits;
        int cursor, w, h, fingerprint;

        Row(Album.Item p, int id, int ordinal, String label) {
            item = p;
            this.id = id;
            this.ordinal = ordinal;
            this.label = label;
        }

        Map<String, Object> json() {
            return map("id", id, "ordinal", ordinal, "name", label, "zip", item.archive());
        }
    }

    private void leaveFocus(boolean remember) {
        if (remember && focused != null && frame != null && history.size() > 0) {
            focused.edits = history.to(history.size());
            focused.cursor = history.cursor;
            focused.w = frame.source.w;
            focused.h = frame.source.h;
            focused.fingerprint = PixelEngine.checksum(frame.source.pixels);
        }
        focused = null;
        frame = null;
        history.begin(false);
    }

    // Prepare before committing. If a URI is stale or a replay is cancelled, both the old
    // selection and the last good image stay intact. A multi-selection uses original sources.
    private Map<String, Object> focus(Row row, boolean jpg, Progress progress) throws IOException {
        if (row == null) {
            leaveFocus(true);
            return null;
        }
        if (row == focused && frame != null) return includeHistory(frameInfo(frame, false));
        Pictures.Source src;
        try (Album.Access access = new Album.Access(context)) {
            src = access.get(row.item);
        }
        Plan log = row.edits;
        if (log != null
                && (row.w != src.w
                        || row.h != src.h
                        || row.fingerprint != PixelEngine.checksum(src.pixels)))
            throw new Problem("原图已改变，无法恢复之前的记录，请重新导入。");
        Frame next =
                log == null
                        ? Frame.original(src, jpg, false)
                        : log.part(0, row.cursor).replay(src, progress);
        Map<String, Object> out = frameInfo(next, false);
        PixelEngine.active();
        leaveFocus(true);
        focused = row;
        frame = next;
        history.begin(log == null ? jpg : log.startJpg);
        if (log != null) {
            history.append(log.list);
            history.jump(row.cursor);
            row.edits = null;
        }
        return includeHistory(out);
    }

    private Object select(Map<?, ?> args, Progress progress) throws IOException {
        Object id = args.get("id");
        Row row = id == null ? null : queue.rows.get(number(id));
        if (id != null && row == null) throw new Problem("图片队列已变化，请重新选择。");
        return map("focus", focus(row, yes(args.get("jpg")), progress));
    }

    private final class Library {
        final LinkedHashMap<Integer, Row> rows = new LinkedHashMap<>();
        Plan embedded;
        boolean conflict;
        Book book;

        void release() {
            if (book != null) book.close();
            book = null;
        }

        void reset() {
            rows.clear();
            embedded = null;
            conflict = false;
            release();
        }

        void updateChart(Album.Selection selected) {
            if (selected.chart != null) {
                if (embedded == null) embedded = selected.chart;
                else if (!embedded.sameAs(selected.chart)) conflict = true;
            }
            conflict |= selected.conflicting;
        }
    }

    private Library library(Map<?, ?> a) {
        return "read".equals(a.get("bucket")) ? reading : queue;
    }

    private String name(Album.Item item, int ordinal) {
        if (item.uri == null) return "湖畔 · 示例图片";
        String n = item.name;
        if (!item.archive()) {
            try (Cursor c =
                    context.getContentResolver()
                            .query(
                                    item.uri,
                                    new String[] {OpenableColumns.DISPLAY_NAME},
                                    null,
                                    null,
                                    null)) {
                if (c != null && c.moveToFirst()) {
                    int col = c.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                    if (col >= 0) n = c.getString(col);
                }
            } catch (RuntimeException ignored) {
            }
            if (n == null || n.trim().isEmpty()) n = item.uri.getLastPathSegment();
        }
        if (n == null || n.trim().isEmpty()) return "图片 " + ordinal;
        n = n.replace('\\', '/');
        n = n.substring(n.lastIndexOf('/') + 1).replace('\n', ' ').replace('\r', ' ');
        if (n.isEmpty() || n.matches("[0-9]+")) return "图片 " + ordinal;
        return n.length() > 160 ? n.substring(0, 155) + "…" : n;
    }

    // Recognize a chart picked alongside ordinary PNGs. Screenshots, file names and EXIF alone
    // are never enough to trigger a transform: require a valid iTXt payload and PNG CRCs.
    private Plan embedded(Uri uri) throws IOException {
        try (BufferedInputStream in = new BufferedInputStream(Album.input(context, uri))) {
            in.mark(256);
            byte[] head = new byte[RecipePng.PREFIX];
            int read = 0;
            while (read < head.length) {
                int n = in.read(head, read, head.length - read);
                if (n <= 0) return null;
                read += n;
            }
            if (!RecipePng.marked(head)) return null;
            in.reset();
            return RecipePng.read(in);
        }
    }

    private Object scan(Map<?, ?> a, Progress progress) throws IOException {
        Library target = library(a);
        boolean replace = target == reading || yes(a.get("replace"));
        List<Uri> input = new ArrayList<>();
        for (Object raw : (List<?>) a.get("uris")) input.add(content(raw));
        boolean workspace = target == queue && yes(a.get("workspace"));
        boolean sample = workspace && yes(a.get("sample")) && input.isEmpty();
        Album.Selection incoming;
        if (sample) {
            incoming = new Album.Selection();
            // Null is a local sentinel for the built-in drawable, never a caller-supplied URI.
            incoming.items.add(new Album.Item(null, "湖畔 · 示例图片", -1, false));
        } else incoming = Album.scan(context, input, yes(a.get("archive")), progress);
        if (!sample && (input.size() > 1 || target == reading || workspace)) {
            Iterator<Album.Item> it = incoming.items.iterator();
            while (it.hasNext()) {
                Album.Item item = it.next();
                if (item.archive()) continue;
                PixelEngine.active();
                try {
                    Plan p = embedded(item.uri);
                    if (p != null) {
                        incoming.accept(p);
                        it.remove();
                    }
                } catch (Problem e) {
                    throw e;
                } catch (IOException | SecurityException ignored) {
                }
            }
        }
        if (incoming.items.isEmpty()) {
            if (workspace && incoming.chart != null && !incoming.conflicting)
                return map("onlyChart", true, "plan", encode(incoming.chart));
            throw new Problem("这是步骤图。请先在步骤图入口导入，再选择要看的图片。");
        }
        if ((replace ? 0 : target.rows.size()) + incoming.items.size() > Album.MAX)
            throw new Problem("每批最多 600 张，请减少选择数量。");
        // Assign sequence numbers after filtering guides and expanding each ZIP. Only committed
        // rows count; a failed/cancelled scan cannot spend numbers, and the two libraries never
        // renumber one another. The Flutter selection can move independently of this sequence.
        int ordinal = replace ? 0 : target.rows.size();
        int next = nextId;
        List<Row> additions = new ArrayList<>();
        List<Object> json = new ArrayList<>();
        for (Album.Item item : incoming.items) {
            PixelEngine.active();
            ++ordinal;
            Row row =
                    new Row(
                            item,
                            next++,
                            ordinal,
                            target == reading ? "第 " + ordinal + " 页" : name(item, ordinal));
            additions.add(row);
            json.add(row.json());
        }
        PixelEngine.active();
        Map<String, Object> single = null;
        if (workspace) {
            // All additions start checked. Existing unchecked rows remain in the same queue.
            boolean alone =
                    (replace || target.rows.isEmpty() || yes(a.get("emptySelection")))
                            && additions.size() == 1;
            single = focus(alone ? additions.get(0) : null, yes(a.get("jpg")), progress);
        }
        if (replace) {
            target.reset();
            if (target == queue) closeTiles();
        } else target.release();
        nextId = next;
        target.updateChart(incoming);
        for (Row row : additions) target.rows.put(row.id, row);
        return map(
                "items",
                json,
                "focus",
                single,
                "conflict",
                target.conflict,
                "plan",
                target.conflict ? null : encode(target.embedded),
                "archives",
                incoming.archives);
    }

    private List<Album.Item> chosen(Library target, Object ids) throws Problem {
        List<Album.Item> items = new ArrayList<>();
        Set<Integer> seen = new HashSet<>();
        for (Object x : (List<?>) ids) {
            int id = number(x);
            Row row = target.rows.get(id);
            if (row == null || !seen.add(id)) throw new Problem("图片队列已变化，请重新选择。");
            items.add(row.item);
        }
        if (items.isEmpty()) throw new Problem("请至少选择一张图片。");
        return items;
    }

    private byte[] tile(int id) throws IOException {
        Row r = queue.rows.get(id);
        if (r == null) throw new Problem("图片已移除。");
        Pictures.Source src = tiles.get(r.item);
        Bitmap b = Pictures.preview(src.pixels, src.w, src.h, 164, 21000);
        try {
            return png(b);
        } finally {
            b.recycle();
        }
    }

    /** The reading tab is lazy: transform the first visible page, not a complete album. */
    private final class Book {
        final int version = ++revision;
        final Plan plan;
        final List<Album.Item> ordered;
        final Album processed;
        final Album.Access cursor = new Album.Access(context);
        final HashMap<Integer, Integer> signatures = new HashMap<>();

        Book(Plan p, List<Album.Item> raw, Album made) {
            plan = p;
            ordered = raw;
            processed = made;
        }

        void close() {
            try {
                cursor.close();
            } catch (IOException ignored) {
            }
        }

        int count() {
            return processed == null ? ordered.size() : processed.pages.size();
        }

        Frame full(int id) throws IOException {
            if (id < 0 || id >= count()) throw new Problem("页码已失效。");
            if (processed != null) return processed.full(cursor, id);
            Pictures.Source src = cursor.get(ordered.get(id));
            int fingerprint = 31 * (31 * src.w + src.h) + PixelEngine.checksum(src.pixels);
            Integer old = signatures.put(id, fingerprint);
            if (old != null && old != fingerprint) {
                signatures.put(id, old);
                throw new Problem("源文件已改变，请重新打开。");
            }
            return plan.replay(src, QUIET);
        }

        Map<String, Object> page(int id, boolean large) throws IOException {
            if (processed != null && !large) {
                Album.Page p = processed.pages.get(id);
                if (!p.reduced) return pageInfo(png(p.thumbnail), p.w, p.h, p.resized);
            }
            return frameInfo(full(id), large);
        }

        Object info(Collection<Row> imported) {
            // Map the successful pages back to the actual import records. Do not infer page
            // origins by zipping the requested IDs with results: individual images can fail.
            Map<Album.Item, Integer> source = new IdentityHashMap<>();
            for (Row row : imported) source.put(row.item, row.ordinal);
            List<Integer> ordinals = new ArrayList<>();
            List<Object> sizes = new ArrayList<>();
            if (processed != null) {
                for (Album.Page p : processed.pages) {
                    sizes.add(Arrays.asList(p.w, p.h));
                    ordinals.add(source.get(p.item));
                }
            } else {
                for (Album.Item item : ordered) ordinals.add(source.get(item));
            }
            return map(
                    "version",
                    version,
                    "count",
                    count(),
                    "sizes",
                    sizes,
                    "ordinals",
                    ordinals,
                    "plan",
                    encode(plan),
                    "skipped",
                    processed == null ? 0 : processed.skipped,
                    "scaled",
                    processed == null ? 0 : processed.scaled);
        }
    }

    private Object prepare(Map<?, ?> a, Progress progress) throws IOException {
        Library target = library(a);
        Plan p = parse(a.get("plan"));
        List<Album.Item> raw = chosen(target, a.get("ids"));
        Album ready = target == reading ? null : Album.prepare(context, raw, p, progress);
        PixelEngine.active();
        Book next = new Book(p, raw, ready);
        target.release();
        target.book = next;
        return next.info(target.rows.values());
    }

    private Book book(Map<?, ?> a) throws Problem {
        Book b = library(a).book;
        if (b == null || b.version != number(a.get("version"))) throw new Problem("本次阅读已结束。");
        return b;
    }

    private Frame singleResult(Map<?, ?> a) throws IOException {
        Frame f = current();
        if (a.get("plan") != null) f = parse(a.get("plan")).run(f, QUIET);
        return f;
    }

    void write(Map<?, ?> a, OutputStream out, Progress progress) throws IOException {
        RecipePng.Seeds seeds = RecipePng.Seeds.of(yes(a.get("keys")), yes(a.get("showKeys")));
        String kind = (String) a.get("kind");
        switch (kind) {
            case "single" -> singleResult(a).write(out);
            case "page" -> book(a).full(number(a.get("index"))).write(out);
            case "chart" -> RecipePng.write(parse(a.get("plan")), seeds, out);
            case "zip" -> {
                if ("single".equals(a.get("bucket"))) {
                    // Reuse the exact committed image, not a second application of the draft.
                    Frame original = current();
                    if (history.revision != number(a.get("version")))
                        throw new Problem("当前图片已经改变，请重新导出。");
                    Album.writePages(
                            out,
                            history.current(),
                            1,
                            i -> original,
                            yes(a.get("attach")),
                            seeds,
                            progress);
                    return;
                }
                Book b = book(a);
                Album made = b.processed;
                if (made == null)
                    Album.writePages(
                            out, b.plan, b.count(), b::full, yes(a.get("attach")), seeds, progress);
                else made.writeZip(context, out, yes(a.get("attach")), seeds, progress);
            }
            default -> throw new Problem("不支持的输出类型。");
        }
    }

    Object perform(String method, Map<?, ?> a, Progress progress) throws IOException {
        switch (method) {
            case "catalog":
                return catalog();
            case "selfTest":
                int sum = 0;
                for (Mode m : PixelEngine.MODES) if (PixelEngine.selfTest(m)) sum++;
                return sum;
            case "singleOpen":
            case "singleJump":
            case "singleRun":
                return change(method, a, progress);
            case "singleView":
                return frameInfo(singleResult(a), yes(a.get("large")));
            case "singleRemove":
                leaveFocus(false);
                return true;
            case "focus":
                return select(a, progress);
            case "chart":
                try (InputStream in = Album.input(context, content(a.get("uri")))) {
                    return encode(RecipePng.read(in));
                }
            case "scan":
                return scan(a, progress);
            case "thumb":
                return tile(number(a.get("id")));
            case "prepare":
                return prepare(a, progress);
            case "page":
                return book(a).page(number(a.get("index")), yes(a.get("large")));
            case "release":
                library(a).release();
                return true;
            case "resetBin":
                library(a).reset();
                if (library(a) == queue) {
                    leaveFocus(false);
                    closeTiles();
                }
                return true;
            case "reset":
                close();
                return true;
            default:
                throw new Problem("不支持此操作。");
        }
    }

    @Override
    public void close() {
        leaveFocus(false);
        queue.reset();
        reading.reset();
        closeTiles();
    }

    private void closeTiles() {
        try {
            tiles.close();
        } catch (IOException ignored) {
        }
    }
}
