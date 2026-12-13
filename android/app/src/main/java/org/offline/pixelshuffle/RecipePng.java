package org.offline.pixelshuffle;

import static org.offline.pixelshuffle.Steps.*;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;

import org.json.*;
import org.offline.pixelshuffle.PixelEngine.Mode;

import java.io.*;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.zip.CRC32;

/** A PNG guide plus a sealed PS2 iTXt record. Legacy v1 JSON is read-only. No source pixels. */
final class RecipePng {
    static final int MAX_STEPS = 128, MAX_JSON = 256 * 1024;
    private static final byte[] PNG = {(byte) 137, 80, 78, 71, 13, 10, 26, 10};
    private static final byte[] TAG =
            "PixelShuffleSteps\0\0\0\0\0".getBytes(StandardCharsets.US_ASCII);
    private static final String KIND = "org.offline.pixelshuffle.steps";
    private static final int IHDR = 0x49484452,
            IDAT = 0x49444154,
            ITXT = 0x69545874,
            IEND = 0x49454e44;
    private static final String INVALID = "步骤图无效或已损坏。请使用导出的原始 PNG，不要截图或转存。";

    // Mutually exclusive states prevent accidentally printing omitted/hidden values.
    enum Seeds {
        OMIT,
        HIDDEN,
        VISIBLE;

        static Seeds of(boolean embed, boolean display) {
            return !embed ? OMIT : display ? VISIBLE : HIDDEN;
        }
    }

    private static String encode(Plan plan, boolean keys) throws IOException {
        if (plan.operations() == 0 || plan.missing() > 0) throw new Problem("没有可导出的完整处理步骤。");
        if (plan.list.size() > MAX_STEPS) throw new Problem("一张步骤图最多可写入 128 步。请先返回较早的步骤。");
        try {
            JSONObject root = new JSONObject();
            root.put("kind", KIND).put("version", 1).put("initialFormat", type(plan.startJpg));
            JSONArray ops = new JSONArray(), seeds = new JSONArray();
            Map<String, Integer> ids = plan.slots();
            for (String seed : ids.keySet()) {
                if (keys && seed.length() > 2048) throw new Problem("种子过长，请改为不包含种子导出。");
                seeds.put(keys ? seed : JSONObject.NULL);
            }
            for (Move m : plan.list) {
                JSONObject s = new JSONObject();
                if (m.mode == null) s.put("format", type(m.jpg));
                else
                    s.put("algorithm", m.mode.id)
                            .put("direction", m.back ? "decode" : "encode")
                            .put("rounds", m.rounds)
                            .put("seedRef", m.keyed() ? ids.get(m.key) : 0);
                ops.put(s);
            }
            String json = root.put("steps", ops).put("seeds", seeds).toString();
            if (json == null || json.getBytes(StandardCharsets.UTF_8).length > MAX_JSON)
                throw new Problem("步骤描述过长，请改为不包含种子导出。");
            return json;
        } catch (JSONException e) {
            throw new Problem("无法生成步骤图。");
        }
    }

    private static String str(Object o) throws Problem {
        if (!(o instanceof String)) throw new Problem(INVALID);
        return (String) o;
    }

    private static int integer(Object o, int a, int b) throws Problem {
        if (!(o instanceof Integer) || (Integer) o < a || (Integer) o > b)
            throw new Problem(INVALID);
        return (Integer) o;
    }

    private static boolean jpg(Object o) throws Problem {
        if (!"JPG".equals(o) && !"PNG".equals(o)) throw new Problem(INVALID);
        return "JPG".equals(o);
    }

    static Plan decode(String raw) throws Problem {
        if (raw.length() > MAX_JSON) throw new Problem(INVALID);
        // Refuse deeply nested input before entering a recursive JSON parser.
        boolean quoted = false, escape = false;
        int depth = 0;
        for (int i = 0; i < raw.length(); i++) {
            char c = raw.charAt(i);
            if (escape) {
                escape = false;
                continue;
            }
            if (quoted && c == '\\') {
                escape = true;
                continue;
            }
            if (c == '"') quoted = !quoted;
            else if (!quoted) {
                if (c == '\'' || c == '/' || c == '#') throw new Problem(INVALID);
                if (c == '{' || c == '[') depth++;
                if (c == '}' || c == ']') depth--;
                if (depth > 4 || depth < 0) throw new Problem(INVALID);
            }
        }
        if (depth != 0 || quoted) throw new Problem(INVALID);
        try {
            JSONTokener t = new JSONTokener(raw);
            JSONObject obj = new JSONObject(t);
            if (t.nextClean() != 0 || obj.length() != 5 || !KIND.equals(obj.get("kind")))
                throw new Problem(INVALID);
            integer(obj.get("version"), 1, 1);
            boolean first = jpg(obj.get("initialFormat"));
            JSONArray seeds = obj.getJSONArray("seeds"), steps = obj.getJSONArray("steps");
            if (seeds.length() > MAX_STEPS || steps.length() < 1 || steps.length() > MAX_STEPS)
                throw new Problem(INVALID);
            String[] keys = new String[seeds.length() + 1];
            keys[0] = "";
            boolean[] used = new boolean[keys.length];
            for (int i = 1; i < keys.length; i++)
                if (!seeds.isNull(i - 1)) {
                    String k = str(seeds.get(i - 1));
                    if (k.length() > 2048 || k.isEmpty() || !k.equals(PixelEngine.clean(k)))
                        throw new Problem(INVALID);
                    keys[i] = k;
                }
            List<Move> ops = new ArrayList<>();
            for (int i = 0; i < steps.length(); i++) {
                JSONObject op = steps.getJSONObject(i);
                if (op.has("format")) {
                    if (op.length() != 1) throw new Problem(INVALID);
                    ops.add(Move.format(jpg(op.get("format"))));
                    continue;
                }
                if (op.length() != 4) throw new Problem(INVALID);
                String id = str(op.get("algorithm")), dir = str(op.get("direction"));
                Mode mode = null;
                for (Mode m : PixelEngine.MODES) if (id.equals(m.id)) mode = m;
                int rounds = integer(op.get("rounds"), 1, 5),
                        ref = integer(op.get("seedRef"), 0, seeds.length());
                if (mode == null
                        || (mode == Mode.GILBERT && ref != 0)
                        || !(dir.equals("encode") || dir.equals("decode")))
                    throw new Problem(INVALID);
                used[ref] = true;
                Move m = Move.transform(mode, dir.equals("decode"), rounds, keys[ref]);
                ops.add(keys[ref] == null ? m.missing(ref) : m);
            }
            for (int i = 1; i < keys.length; i++) if (!used[i]) throw new Problem(INVALID);
            Plan result = new Plan(first, ops);
            if (result.operations() == 0) throw new Problem(INVALID);
            return result;
        } catch (JSONException | RuntimeException e) {
            throw new Problem(INVALID);
        }
    }

    static void write(Plan plan, Seeds seeds, OutputStream stream) throws IOException {
        // The poster must never be the source of truth for execution. Seal the ENTIRE plan,
        // including all seed slots (or their null placeholders), even for seedless operations.
        byte[] data = StepEnvelope.seal(encode(plan, seeds != Seeds.OMIT));
        Bitmap poster = render(plan, seeds);
        ByteArrayOutputStream encoded = new ByteArrayOutputStream();
        try {
            if (!poster.compress(Bitmap.CompressFormat.PNG, 100, encoded)) throw new IOException();
        } finally {
            poster.recycle();
        }
        byte[] png = encoded.toByteArray();
        if (png.length < 45 || ByteBuffer.wrap(png, 12, 4).getInt() != IHDR)
            throw new IOException();
        DataOutputStream d = new DataOutputStream(stream);
        d.write(png, 0, 33);
        d.writeInt(TAG.length + data.length);
        d.writeInt(ITXT);
        d.write(TAG);
        d.write(data);
        CRC32 crc = new CRC32();
        crc.update(new byte[] {105, 84, 88, 116});
        crc.update(TAG);
        crc.update(data);
        d.writeInt((int) crc.getValue());
        d.write(png, 33, png.length - 33);
        d.flush();
    }

    // Our writer always places the iTXt chunk immediately after the PNG header.
    // This lets a ZIP scan recognize a renamed chart without buffering regular photos.
    static final int PREFIX = 41 + TAG.length;

    static boolean marked(byte[] first) {
        if (first.length < PREFIX || ByteBuffer.wrap(first, 37, 4).getInt() != ITXT) return false;
        for (int i = 0; i < PNG.length; i++) if (first[i] != PNG[i]) return false;
        for (int i = 0; i < TAG.length; i++) if (first[41 + i] != TAG[i]) return false;
        return true;
    }

    static Plan read(InputStream stream) throws IOException {
        if (stream == null) throw new Problem(INVALID);
        try {
            DataInputStream in = new DataInputStream(new BufferedInputStream(stream));
            byte[] signature = new byte[8];
            in.readFully(signature);
            if (!Arrays.equals(signature, PNG)) throw new Problem(INVALID);
            byte[] chunk = new byte[8192];
            int total = 8;
            boolean bitmap = false;
            Plan plan = null;
            for (int n = 0; n < 4096; n++) {
                PixelEngine.active();
                int len = in.readInt(), tag = in.readInt();
                if (len < 0
                        || len > 24 * 1024 * 1024 - total - 12
                        || (n == 0 && (len != 13 || tag != IHDR))
                        || (n > 0 && tag == IHDR)) throw new Problem(INVALID);
                total += len + 12;
                CRC32 c = new CRC32();
                c.update(tag >>> 24);
                c.update(tag >>> 16);
                c.update(tag >>> 8);
                c.update(tag);
                // Bound allocations independently of PNG dimensions. Oversized records with our
                // keyword are invalid, not a way to smuggle in a second recipe.
                int readLimit =
                        tag != ITXT ? 0 : len > StepEnvelope.LIMIT + TAG.length ? TAG.length : len;
                byte[] content = readLimit == 0 ? null : new byte[readLimit];
                for (int r = 0; r < len; ) {
                    int amount = Math.min(chunk.length, len - r);
                    in.readFully(chunk, 0, amount);
                    c.update(chunk, 0, amount);
                    if (r < readLimit)
                        System.arraycopy(chunk, 0, content, r, Math.min(amount, readLimit - r));
                    r += amount;
                }
                if (in.readInt() != (int) c.getValue()) throw new Problem(INVALID);
                if (content != null
                        && len >= TAG.length
                        && Arrays.equals(TAG, Arrays.copyOf(content, TAG.length))) {
                    if (plan != null || readLimit != len || len == TAG.length)
                        throw new Problem(INVALID);
                    String record =
                            StandardCharsets.UTF_8
                                    .newDecoder()
                                    .decode(ByteBuffer.wrap(content, TAG.length, len - TAG.length))
                                    .toString();
                    plan = decode(StepEnvelope.open(record));
                }
                if (tag == IDAT && len > 0) bitmap = true;
                if (tag == IEND) {
                    if (!bitmap || len != 0) throw new Problem(INVALID);
                    if (plan == null) throw new Problem("没找到步骤数据。请导入原始步骤图 PNG，而不是处理结果或截图。");
                    return plan;
                }
            }
            throw new Problem(INVALID);
        } catch (EOFException | java.nio.charset.CharacterCodingException e) {
            throw new Problem(INVALID);
        }
    }

    private static final int INK = 0xff1a1c30,
            ACCENT = 0xff5143d8,
            SECOND = 0xff555c79,
            MINT = 0xffbff5e4,
            VIOLET = 0xffebe8ff,
            PURPLE = 0xff5548ce;

    private static class Brush {
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        final Canvas c;

        Brush(Canvas canvas) {
            c = canvas;
        }

        void box(int l, int t, int r, int b, int radius, int color) {
            p.setColor(color);
            c.drawRoundRect(l, t, r, b, radius, radius, p);
        }

        void text(String s, float x, float y, int sp, int color, boolean bold) {
            p.setTextSize(sp);
            p.setColor(color);
            p.setTypeface(bold ? Typeface.DEFAULT_BOLD : Typeface.DEFAULT);
            c.drawText(s, x, y, p);
        }

        void centered(String s, float x, float y, int sp, int color) {
            p.setTextAlign(Paint.Align.CENTER);
            text(s, x, y, sp, color, true);
            p.setTextAlign(Paint.Align.LEFT);
        }

        void shortText(String s, float x, float y, int sp, int width, int color) {
            p.setTextSize(sp);
            p.setTypeface(Typeface.DEFAULT);
            int lim = p.breakText(s, true, width - 30, null);
            text(lim < s.length() ? s.substring(0, lim) + "…" : s, x, y, sp, color, false);
        }
    }

    private static String seedText(Move m, Map<String, Integer> slots, Seeds policy) {
        if (!m.keyed()) return "无种子";
        if (policy == Seeds.HIDDEN) return "已内嵌";
        return "种子 " + slots.get(m.key);
    }

    static Bitmap render(Plan plan, Seeds policy) {
        Map<String, Integer> slots = plan.slots();
        int slotRows = policy == Seeds.HIDDEN ? 0 : slots.size();
        int h = 594 + plan.list.size() * 79 + plan.operations() * 124 + slotRows * 60;
        float scale = Math.min(1f, Math.min(11700f / h, (float) Math.sqrt(7500000f / h / 1080)));
        Bitmap b =
                Bitmap.createBitmap(
                        Math.round(1080 * scale), Math.round(h * scale), Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        c.drawColor(0xfff3f4fc);
        c.scale(scale, scale);
        Brush g = new Brush(c);
        g.box(36, 36, 1044, 236, 50, 0xff27254d);
        g.text("图片处理步骤", 83, 130, 58, Color.WHITE, true);
        g.text("导入原始 PNG，或按下方顺序逐步还原", 85, 190, 31, 0xffd2cfff, false);
        g.box(790, 87, 992, 174, 44, MINT);
        g.centered(num(plan.operations()) + " 次变换", 891, 143, 32, 0xff145449);
        g.text("原处理顺序", 56, 315, 39, INK, true);
        g.text("起始格式  " + type(plan.startJpg), 766, 312, 28, SECOND, false);
        int y = 345;
        int index = 1;
        for (Move m : plan.list) {
            g.box(40, y, 1040, y + 73, 19, Color.WHITE);
            g.centered(num(index++), 90, y + 49, 32, ACCENT);
            g.text(m.name(), 155, y + 49, 32, INK, true);
            if (m.mode != null) {
                g.text(m.direction() + "   ·   " + m.rounds + " 轮", 576, y + 49, 30, SECOND, false);
                g.text(seedText(m, slots, policy), 865, y + 49, 28, SECOND, false);
            }
            y += 79;
        }
        g.text("按此顺序还原", 56, y + 70, 39, INK, true);
        g.text("建议全程 PNG", 791, y + 68, 28, ACCENT, true);
        y += 98;
        int order = 1;
        for (int i = plan.list.size() - 1; i >= 0; i--) {
            Move m = plan.list.get(i);
            if (m.mode == null) continue;
            g.box(40, y, 1040, y + 115, 31, Color.WHITE);
            g.box(61, y + 18, 139, y + 96, 39, MINT);
            g.centered(num(order), 100, y + 70, order > 99 ? 31 : 35, ACCENT);
            order++;
            g.text(m.name(), 164, y + 49, 35, INK, true);
            g.text(
                    "对应原第 "
                            + (i + 1)
                            + " 步   ·   "
                            + m.rounds
                            + " 轮   ·   "
                            + seedText(m, slots, policy),
                    164,
                    y + 90,
                    27,
                    SECOND,
                    false);
            g.box(796, y + 22, 1010, y + 92, 35, m.back ? VIOLET : MINT);
            g.centered(m.invert().direction(), 903, y + 70, 33, m.back ? PURPLE : 0xff145449);
            y += 124;
        }
        if (policy != Seeds.HIDDEN) {
            for (Map.Entry<String, Integer> e : slots.entrySet()) {
                g.text("种子 " + e.getValue(), 62, y + 42, 29, ACCENT, true);
                String value =
                        policy == Seeds.VISIBLE
                                ? e.getKey().replace('\n', ' ').replace('\r', ' ')
                                : "未嵌入，导入时请按编号填写。";
                g.shortText(value, 224, y + 42, 29, 801, SECOND);
                y += 60;
            }
        }
        String status =
                slots.isEmpty()
                        ? "无需种子，导入原始 PNG 即可读取。"
                        : switch (policy) {
                            case HIDDEN -> "已内嵌种子，图面隐藏，导入时无需填写。";
                            case VISIBLE -> "图面含可见种子，长种子以嵌入数据为准。";
                            case OMIT -> "未嵌入种子，导入时需另外提供。";
                        };
        g.text("步骤数据已加密   ·   " + status, 59, y + 55, 28, ACCENT, true);
        g.text(
                plan.lossy() ? "含 JPG 有损步骤，逆向处理无法恢复已丢失的细节。" : "保留原始 PNG 和图片尺寸，不要裁剪、压缩或截图转发。",
                59,
                y + 102,
                27,
                SECOND,
                false);
        return b;
    }
}
