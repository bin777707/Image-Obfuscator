package org.offline.pixelshuffle;

import static org.offline.pixelshuffle.Steps.*;

import android.content.Context;
import android.graphics.Bitmap;
import android.net.Uri;

import org.offline.pixelshuffle.Pictures.Frame;
import org.offline.pixelshuffle.Pictures.Source;

import java.io.*;
import java.nio.charset.Charset;
import java.util.*;
import java.util.concurrent.CancellationException;
import java.util.zip.*;

/** Content URIs and ZIP streams only. No path from an archive is ever used as a file path. */
final class Album {
    static final int MAX = 600;
    private static final int ENTRY_MAX =
            (int)
                    Math.min(
                            40 * Pictures.M,
                            Math.max(8 * Pictures.M, Runtime.getRuntime().maxMemory() / 8));
    private static final long EXPANDED_MAX = 1024 * Pictures.M;
    private static final String ZIP_ERROR = "无法读取压缩包。请使用未加密的 ZIP 或 CBZ，检查文件是否完整。";

    static final class Item {
        final Uri uri;
        final String name;
        final int entry;
        final boolean legacy;

        Item(Uri u, String n, int i, boolean gbk) {
            uri = u;
            name = n;
            entry = i;
            legacy = gbk;
        }

        boolean archive() {
            return entry >= 0;
        }
    }

    static final class Selection {
        final ArrayList<Item> items = new ArrayList<>();
        Plan chart;
        int archives;
        boolean conflicting;

        void accept(Plan next) {
            if (chart == null) chart = next;
            else if (!chart.sameAs(next)) conflicting = true;
        }

        void merge(Selection incoming) throws IOException {
            if (items.size() + incoming.items.size() > MAX)
                throw new Problem("一次最多处理 " + MAX + " 张图片。");
            if (incoming.chart != null) accept(incoming.chart);
            items.addAll(incoming.items);
            archives += incoming.archives;
            conflicting |= incoming.conflicting;
        }
    }

    static boolean isZip(String name) {
        if (name == null) return false;
        name = name.toLowerCase(Locale.ROOT);
        return name.endsWith(".zip")
                || name.endsWith(".cbz")
                || name.equals("application/zip")
                || name.equals("application/x-zip-compressed")
                || name.equals("application/x-cbz")
                || name.equals("application/vnd.comicbook+zip");
    }

    private static boolean image(String n) {
        n = n.toLowerCase(Locale.ROOT).replace('\\', '/');
        if (n.length() > 1500
                || n.startsWith("/")
                || n.startsWith("../")
                || n.contains("/../")
                || n.contains("__macosx/")
                || n.indexOf(0) >= 0) return false;
        String base = n.substring(n.lastIndexOf('/') + 1);
        if (base.startsWith(".")) return false;
        int p = base.lastIndexOf('.');
        if (p < 1) return false;
        return switch (base.substring(p + 1)) {
            case "png", "jpg", "jpeg", "jpe", "webp", "gif", "bmp", "heif", "heic", "avif" -> true;
            default -> false;
        };
    }

    // Numeric page groups compare by their significant length; no integer parsing/overflow.
    static int natural(String a, String b) {
        int i = 0, j = 0;
        while (i < a.length() && j < b.length()) {
            char ac = Character.toLowerCase(a.charAt(i)), bc = Character.toLowerCase(b.charAt(j));
            if (ac >= '0' && ac <= '9' && bc >= '0' && bc <= '9') {
                int x = i, y = j;
                while (x < a.length() && a.charAt(x) == '0') x++;
                while (y < b.length() && b.charAt(y) == '0') y++;
                i = x;
                j = y;
                while (i < a.length() && a.charAt(i) >= '0' && a.charAt(i) <= '9') i++;
                while (j < b.length() && b.charAt(j) >= '0' && b.charAt(j) <= '9') j++;
                if (i - x != j - y) return (i - x) - (j - y);
                while (x < i) {
                    int d = a.charAt(x++) - b.charAt(y++);
                    if (d != 0) return d;
                }
            } else {
                if (ac != bc) return ac - bc;
                i++;
                j++;
            }
        }
        return (a.length() - i) - (b.length() - j);
    }

    static InputStream input(Context c, Uri u) throws IOException {
        if (u == null || !"content".equals(u.getScheme())) throw new Problem("请选择手机上的文件。");
        InputStream in = c.getContentResolver().openInputStream(u);
        if (in == null) throw new IOException();
        return in;
    }

    private static final class ZipCursor implements Closeable {
        final ZipInputStream zip;
        final Uri uri;
        int at = -1;
        long expanded;
        final byte[] buffer = new byte[32768];

        ZipCursor(Context c, Uri uri, boolean legacy) throws IOException {
            this.uri = uri;
            BufferedInputStream in = new BufferedInputStream(input(c, uri), 65536);
            zip =
                    legacy
                            ? new ZipInputStream(in, Charset.forName("GB18030"))
                            : new ZipInputStream(in);
        }

        ZipEntry next() throws IOException {
            PixelEngine.active();
            ZipEntry e = zip.getNextEntry();
            at++;
            if (at >= 6000 && e != null) throw new Problem("压缩包条目过多，请分包导入。");
            if (e != null && e.getSize() > ENTRY_MAX) throw new Problem("压缩包单个条目过大，请拆分或减小图片。");
            return e;
        }

        byte[] take(boolean keep) throws IOException {
            return take(keep, false);
        }

        byte[] take(boolean keep, boolean detect) throws IOException {
            ByteArrayOutputStream bytes = keep ? new ByteArrayOutputStream(32768) : null;
            byte[] head = detect && !keep ? new byte[RecipePng.PREFIX] : null;
            int total = 0, n;
            while ((n = zip.read(buffer)) != -1) {
                PixelEngine.active();
                expanded += n;
                if (total + n > ENTRY_MAX || expanded > EXPANDED_MAX)
                    throw new Problem("超过解压安全限制：请减少单张大小，或拆成更小的 ZIP。");
                if (head != null) {
                    int used = Math.min(n, head.length - total);
                    System.arraycopy(buffer, 0, head, total, used);
                    if (total + used == head.length) {
                        if (RecipePng.marked(head)) {
                            bytes = new ByteArrayOutputStream(32768);
                            bytes.write(head, 0, total);
                        }
                        head = null;
                    }
                }
                if (bytes != null) bytes.write(buffer, 0, n);
                total += n;
            }
            zip.closeEntry();
            return bytes != null ? bytes.toByteArray() : null;
        }

        public void close() throws IOException {
            zip.close();
        }
    }

    private static Selection scanZip(Context c, Uri uri, boolean legacy, Progress progress)
            throws IOException {
        Selection found = new Selection();
        found.archives = 1;
        try (ZipCursor r = new ZipCursor(c, uri, legacy)) {
            ZipEntry e;
            while ((e = r.next()) != null) {
                String name = e.getName();
                boolean valid = !e.isDirectory() && image(name);
                String leaf = name.substring(name.lastIndexOf('/') + 1).toLowerCase(Locale.ROOT);
                boolean maybeRecipe =
                        valid
                                && leaf.endsWith(".png")
                                && (leaf.equals("step.png")
                                        || leaf.startsWith("steps")
                                        || leaf.contains("步骤图")
                                        || leaf.startsWith("recipe"));
                byte[] bytes = r.take(maybeRecipe, valid && leaf.endsWith(".png"));
                if (!valid) continue;
                if (bytes != null) {
                    Plan saved = null;
                    try {
                        saved = RecipePng.read(new ByteArrayInputStream(bytes));
                    } catch (IOException invalid) {
                        if (RecipePng.marked(bytes)) throw new Problem("包内步骤数据损坏，请检查原始步骤图。");
                    }
                    if (saved != null) {
                        found.accept(saved);
                        continue;
                    }
                }
                found.items.add(new Item(uri, name, r.at, legacy));
                if (found.items.size() > MAX) throw new Problem("压缩包超过 " + MAX + " 张图片，请分包处理。");
                if (found.items.size() % 10 == 0)
                    progress.status("正在读取压缩包…\n已找到 " + found.items.size() + " 张图片");
            }
        }
        if (found.items.isEmpty()) throw new Problem("压缩包里没有可用图片。支持 ZIP / CBZ 内的图片和子目录。");
        Collections.sort(found.items, (x, y) -> natural(x.name, y.name));
        return found;
    }

    static Selection scan(Context c, List<Uri> uris, boolean forceArchive, Progress progress)
            throws IOException {
        if (uris.size() > MAX) throw new Problem("每批最多 " + MAX + " 张，请减少选择数量。");
        Selection selected = new Selection();
        for (Uri u : uris) {
            PixelEngine.active();
            String type = null;
            try {
                type = c.getContentResolver().getType(u);
            } catch (RuntimeException ignored) {
            }
            String leaf = u.getLastPathSegment();
            boolean archive = isZip(type) || isZip(leaf);
            // The broad SAF archive picker also accepts a separate PNG chart alongside a ZIP.
            // Providers often use opaque ids with application/octet-stream; sniff the signature
            // there instead of relying on a filename or treating every selected URI as a ZIP.
            if (forceArchive
                    && !archive
                    && !(type != null && type.startsWith("image/"))
                    && !(leaf != null && image(leaf))) {
                try (InputStream in = input(c, u)) {
                    archive = in.read() == 0x50 && in.read() == 0x4b;
                }
                if (!archive && uris.size() == 1) throw new Problem(ZIP_ERROR);
            }
            if (archive) {
                try {
                    Selection part;
                    try {
                        part = scanZip(c, u, false, progress);
                    } catch (IllegalArgumentException e) {
                        part = scanZip(c, u, true, progress);
                    }
                    selected.merge(part);
                } catch (Problem | CancellationException e) {
                    throw e;
                } catch (IOException | RuntimeException e) {
                    throw new Problem(ZIP_ERROR);
                }
            } else selected.items.add(new Item(u, "", -1, false));
            if (selected.items.size() > MAX) throw new Problem("一次最多 " + MAX + " 张图片。");
        }
        if (selected.items.isEmpty()) throw new Problem("没有可读的图片。");
        return selected;
    }

    /**
     * Positioned forward-only archive stream. Batch work follows physical entries; ordered export
     * and reader reopen on backward seeks.
     */
    static final class Access implements Closeable {
        final Context context;
        private ZipCursor cursor;

        Access(Context c) {
            context = c.getApplicationContext();
        }

        Source get(Item p) throws IOException {
            // If an interrupt arrives partway through a ZIP entry, its cursor cannot be reused.
            try {
                return read(p);
            } catch (IOException | RuntimeException failure) {
                try {
                    close();
                } catch (IOException ignored) {
                }
                throw failure;
            }
        }

        private Source read(Item p) throws IOException {
            PixelEngine.active();
            if (!p.archive()) return Pictures.load(context, p.uri);
            if (cursor == null || !cursor.uri.equals(p.uri) || cursor.at >= p.entry) {
                close();
                cursor = new ZipCursor(context, p.uri, p.legacy);
            }
            while (cursor.at < p.entry) {
                ZipEntry e = cursor.next();
                if (e == null) throw new Problem("压缩包已改变，请重新选择。");
                if (cursor.at == p.entry) {
                    if (!p.name.equals(e.getName())) throw new Problem("压缩包已改变，请重新选择。");
                    final byte[] bytes = cursor.take(true);
                    return Pictures.load(() -> new ByteArrayInputStream(bytes), false);
                }
                cursor.take(false);
            }
            throw new IOException();
        }

        @Override
        public void close() throws IOException {
            ZipCursor u = cursor;
            cursor = null;
            if (u != null) u.close();
        }
    }

    static final class Page {
        final Item item;
        final int w, h, signature;
        final Bitmap thumbnail;
        final boolean resized, reduced;

        Page(Item it, Frame f, int pixelBudget) {
            item = it;
            w = f.source.w;
            h = f.source.h;
            resized = f.source.resized;
            signature = PixelEngine.checksum(f.source.pixels);
            Bitmap b = f.preview;
            int w0 = b.getWidth(), h0 = b.getHeight();
            float factor = (float) Math.min(1d, Math.sqrt((double) pixelBudget / (w0 * h0)));
            reduced = factor < 1f;
            thumbnail =
                    reduced
                            ? Bitmap.createScaledBitmap(
                                    b,
                                    Math.max(1, Math.round(w0 * factor)),
                                    Math.max(1, Math.round(h0 * factor)),
                                    true)
                            : b;
        }
    }

    final ArrayList<Page> pages = new ArrayList<>();
    final Plan plan;
    final int total;
    int skipped, scaled;

    private Album(int count, Plan p) {
        total = count;
        plan = p;
    }

    boolean jpg() {
        return plan.formatAt(plan.list.size());
    }

    static int[] physical(List<Item> items) {
        int[] sequence = new int[items.size()];
        int st = 0;
        while (st < items.size()) {
            int end = st + 1;
            Item current = items.get(st);
            if (current.archive())
                while (end < items.size() && current.uri.equals(items.get(end).uri)) end++;
            List<Integer> indexes = new ArrayList<>();
            for (int k = st; k < end; k++) indexes.add(k);
            Collections.sort(
                    indexes, (l, r) -> Integer.compare(items.get(l).entry, items.get(r).entry));
            for (int i = 0; i < indexes.size(); i++) sequence[st + i] = indexes.get(i);
            st = end;
        }
        return sequence;
    }

    static Album prepare(Context c, List<Item> selected, Plan plan, Progress progress)
            throws IOException {
        int size = selected.size();
        if (size > MAX) throw new Problem("图片数量超过单批上限。");
        if (size == 0) throw new Problem("请先添加图片。");
        if (plan.missing() > 0) throw new Problem("请先补齐步骤图中的种子。");
        Album book = new Album(size, plan);
        Page[] ordered = new Page[size];
        int budget =
                (int)
                        Math.max(
                                3200,
                                Math.min(
                                        1200000,
                                        Math.min(
                                                        32 * Pictures.M,
                                                        Runtime.getRuntime().maxMemory() / 10)
                                                / 4
                                                / size));
        int index = 0;
        try (Access source = new Access(c)) {
            for (int k : physical(selected)) {
                PixelEngine.active();
                progress.status(
                        (plan.operations() > 0 ? "正在处理" : "准备阅读")
                                + "  "
                                + (++index)
                                + " / "
                                + size);
                Item item = selected.get(k);
                try {
                    Frame f = plan.replay(source.get(item), QUIET);
                    ordered[k] = new Page(item, f, budget);
                    if (f.source.resized) book.scaled++;
                } catch (Problem | CancellationException fatal) {
                    throw fatal;
                } catch (IOException | RuntimeException broken) {
                    book.skipped++;
                }
            }
        }
        for (Page p : ordered) if (p != null) book.pages.add(p);
        if (book.pages.isEmpty()) throw new Problem("没有成功解码的图片，请检查所选文件。");
        return book;
    }

    synchronized Frame full(Access access, int index) throws IOException {
        PixelEngine.active();
        Page page = pages.get(index);
        Source s = access.get(page.item);
        if (s.w != page.w || s.h != page.h || PixelEngine.checksum(s.pixels) != page.signature)
            throw new Problem("源文件已改变，请重新导入，避免导出错误结果。");
        return plan.replay(s, QUIET);
    }

    Frame full(Context c, int index) throws IOException {
        try (Access reader = new Access(c)) {
            return full(reader, index);
        }
    }

    interface Render {
        Frame get(int pos) throws IOException;
    }

    void writeZip(
            Context c, OutputStream out, boolean chart, RecipePng.Seeds seeds, Progress progress)
            throws IOException {
        try (Access reader = new Access(c)) {
            writePages(out, plan, pages.size(), i -> full(reader, i), chart, seeds, progress);
        }
    }

    static void writePages(
            OutputStream out,
            Plan plan,
            int count,
            Render image,
            boolean chart,
            RecipePng.Seeds seeds,
            Progress progress)
            throws IOException {
        // Physical order must agree with the user order even for readers that never sort names.
        try (ZipOutputStream zip = new ZipOutputStream(new BufferedOutputStream(out, 65536))) {
            zip.setLevel(Deflater.BEST_SPEED);
            if (chart && plan.operations() > 0) {
                zip.putNextEntry(new ZipEntry("step.png"));
                RecipePng.write(plan, seeds, zip);
                zip.closeEntry();
            }
            for (int k = 0; k < count; k++) {
                progress.status("正在打包完整尺寸图片  " + (k + 1) + " / " + count);
                Frame f = image.get(k);
                zip.putNextEntry(new ZipEntry((k + 1) + (f.jpg ? ".jpg" : ".png")));
                f.write(zip);
                zip.closeEntry();
            }
            zip.finish();
        }
    }
}
