package org.offline.pixelshuffle;

import java.util.Arrays;
import java.util.concurrent.CancellationException;

/** Stateless entry point. Pixel buffers use Android's unpremultiplied 0xAARRGGBB format. */
final class PixelEngine {
    enum Mode {
        GILBERT("gilbert", "Gilbert 曲线", 0xf712c00f, "沿连续曲线平移像素，不需要种子。"),
        SNAKE("snake", "蛇形扫描", 0x6319d226, "逐行往返扫描，再沿整条路径平移像素。"),
        ZORDER("zorder", "Z-order 曲线", 0xf34127aa, "按 Z 字形递归遍历区域，再平移像素。"),
        SPIRAL("spiral", "螺旋扫描", 0x24be24eb, "从左上角顺时针向内扫描，形成环带。"),
        DIAGONAL("diagonal", "对角线折返", 0x22391c3d, "沿对角线交替扫描，形成斜向条纹。"),
        BLOCK("block", "分块打乱", 0x5045d24d, "重排完整的 32 × 32 像素块，保留不足一块的边缘。"),
        AXES("axes", "行列置换", 0xfd42354b, "分别打乱整行和整列的次序。"),
        SHEAR("shear", "双向错切", 0x6208ff79, "先水平再垂直移动像素，越界的部分从另一边绕回。"),
        CHANNEL("channel", "RGB 通道混淆", 0x5154a517, "轮换颜色通道，并把每一行水平错开。"),
        PASSWORD("password", "密码像素打乱", 0x7639a03b, "逐像素置换，解混淆时必须使用相同的种子。"),
        LIGHT("light", "轻度混淆", 0xf172091a, "重排 48 × 48 像素块，再交换颜色通道。"),
        STRONG("strong", "强混合混淆", 0x80d0eaf5, "依次使用曲线、分块、通道和 Z-order。建议选 PNG。");
        final String id, title, hint;
        final int base;

        Mode(String id, String title, int base, String hint) {
            this.id = id;
            this.title = title;
            this.base = base;
            this.hint = hint;
        }
    }

    static final Mode[] MODES = Mode.values();
    private static final int[] HASHES = {
        0x013e8378,
        0x4418bc18,
        0x3fbb3000,
        0xb8ff8d50,
        0x6598fc40,
        0x25040508,
        0x3f22cf40,
        0x04cca7a0,
        0xb1ea67b8,
        0x13629ab0,
        0x7c051c40,
        0x7f9a0570
    };
    private final int w, h, n;
    private final boolean back;
    private final int[] source;
    private int[] from, dest, order, zpath, map;
    private int pos;

    private PixelEngine(int[] input, int width, int height, boolean reverse) {
        if (width < 1 || height < 1 || (long) width * height != input.length)
            throw new IllegalArgumentException();
        w = width;
        h = height;
        n = input.length;
        back = reverse;
        source = from = input;
    }

    static void active() {
        if (Thread.currentThread().isInterrupted()) throw new CancellationException();
    }

    static String clean(String text) {
        if (text == null) return "";
        int a = 0, b = text.length();
        while (a < b && blank(text.charAt(a))) ++a;
        while (b > a && blank(text.charAt(b - 1))) --b;
        return text.substring(a, b);
    }

    // ECMAScript String.trim, including NBSP, narrow no-break space and BOM.
    private static boolean blank(char c) {
        return (c >= 9 && c <= 13)
                || c == 32
                || c == 160
                || c == 0x1680
                || c == 0xfeff
                || c >= 0x2000 && c <= 0x200a
                || c == 0x2028
                || c == 0x2029
                || c == 0x202f
                || c == 0x205f
                || c == 0x3000;
    }

    private static long u(int x) {
        return x & 0xffffffffL;
    }

    private static int hash(String s) {
        int v = 0x811c9dc5;
        for (int i = 0; i < s.length(); ++i) v = (v ^ s.charAt(i)) * 0x01000193;
        return v;
    }

    static int[] process(
            int[] input, int w, int h, Mode mode, String text, int rounds, boolean back) {
        active();
        if (mode == null || rounds < 1 || rounds > 5) throw new IllegalArgumentException();
        String seed = mode == Mode.GILBERT ? "" : clean(text);
        long base = u(seed.isEmpty() ? mode.base : hash(mode.id + ":" + seed));
        PixelEngine e = new PixelEngine(input, w, h, back);
        for (int step = 0; step < rounds; step++) {
            int round = back ? rounds - 1 - step : step;
            int key = hash(base + ":" + round + ":" + seed);
            if (mode == Mode.LIGHT) {
                if (!back) e.tiles(key, 48);
                e.channels(key);
                if (back) e.tiles(key, 48);
            } else if (mode == Mode.STRONG) {
                int block = hash(u(key) + ":block"),
                        rgb = hash(u(key) + ":rgb"),
                        z = hash(u(key) + ":z");
                if (!back) {
                    e.shift(Mode.GILBERT, key, round);
                    e.tiles(block, 24);
                    e.channels(rgb);
                    e.shift(Mode.ZORDER, z, round);
                } else {
                    e.shift(Mode.ZORDER, z, round);
                    e.channels(rgb);
                    e.tiles(block, 24);
                    e.shift(Mode.GILBERT, key, round);
                }
            } else if (mode == Mode.PASSWORD) e.spread(key);
            else if (mode == Mode.AXES) e.axes(key);
            else if (mode == Mode.SHEAR) e.shear(key);
            else if (mode == Mode.BLOCK) e.tiles(key, 32);
            else if (mode == Mode.CHANNEL) e.channels(key);
            else e.shift(mode, key, round);
        }
        active();
        return e.from;
    }

    private void prepare() {
        active();
        if (dest == null) dest = new int[n];
    }

    private void swap() {
        int[] old = from;
        from = dest;
        dest = (old == source ? null : old); // Never overwrite input pixels.
    }

    private static strictfp int[] shuffle(int size, int seed, int[] scratch) {
        int[] a = scratch != null && size == scratch.length ? scratch : new int[size];
        for (int i = 0; i < size; i++) a[i] = i;
        // Keep the same binary64 accumulator as JS even beyond 2^53 on very large pixel sets.
        double state = u(seed);
        for (int end = size; end > 1; --end) {
            if ((end & 65535) == 0) active();
            state += 0x6d2b79f5;
            int t = (int) (long) state;
            int r = (t | 1) * (t ^ (t >>> 15));
            r ^= r + (r | 61) * (r ^ (r >>> 7));
            int j = (int) (u(r ^ (r >>> 14)) / 4294967296d * end);
            int v = a[j];
            a[j] = a[end - 1];
            a[end - 1] = v;
        }
        return a;
    }

    private void gilbert(int start, int a, int b, int x, int y) {
        if ((pos & 32767) == 0) active();
        if (a == 1 || b == 1) {
            int step = b == 1 ? x : y;
            for (int i = a * b; i > 0; --i, start += step) order[pos++] = start;
            return;
        }
        int half = (a + (x < 0 ? 1 : 0)) >> 1, side = (b + (y < 0 ? 1 : 0)) >> 1;
        if (a * 2 > b * 3) {
            if (a > 2) half += half & 1;
            gilbert(start, half, b, x, y);
            gilbert(start + x * half, a - half, b, x, y);
        } else {
            if (b > 2) side += side & 1;
            gilbert(start, side, half, y, x);
            gilbert(start + side * y, a, b - side, x, y);
            gilbert(start + (a - 1) * x + (side - 1) * y, side, a - half, -y, -x);
        }
    }

    private void morton(int x, int y, int d) {
        if (x >= w || y >= h) return;
        if (d == 1) {
            zpath[pos++] = y * w + x;
            return;
        }
        if (d == 128) active();
        int half = d >> 1;
        morton(x, y, half);
        morton(x + half, y, half);
        morton(x, y + half, half);
        morton(x + half, y + half, half);
    }

    private int[] path(Mode kind) {
        if (kind == Mode.ZORDER && zpath != null) return zpath;
        if (kind != Mode.ZORDER && order != null) return order;
        pos = 0;
        if (kind == Mode.ZORDER) {
            zpath = new int[n];
            int d = 1;
            while (d < w || d < h) d <<= 1;
            morton(0, 0, d);
        } else {
            order = new int[n];
            if (kind == Mode.GILBERT) {
                if (w >= h) gilbert(0, w, h, 1, w);
                else gilbert(0, h, w, w, 1);
            } else if (kind == Mode.SPIRAL) {
                int l = 0, t = 0, r = w - 1, b = h - 1;
                while (l <= r && t <= b) {
                    active();
                    for (int x = l; x <= r; x++) order[pos++] = t * w + x;
                    ++t;
                    for (int y = t; y <= b; y++) order[pos++] = y * w + r;
                    --r;
                    if (t <= b) {
                        for (int x = r; x >= l; --x) order[pos++] = b * w + x;
                        --b;
                    }
                    if (l <= r) {
                        for (int y = b; y >= t; --y) order[pos++] = y * w + l;
                        ++l;
                    }
                }
            } else if (kind == Mode.DIAGONAL) {
                for (int d = 0; d < w + h - 1; d++) {
                    int lo = Math.max(0, d - h + 1), hi = Math.min(d, w - 1);
                    for (int j = 0; j <= hi - lo; j++) {
                        int x = (d & 1) == 1 ? hi - j : lo + j;
                        order[pos++] = (d - x) * w + x;
                    }
                }
            } else {
                for (int y = 0; y < h; y++) {
                    int step = (y & 1) == 1 ? -1 : 1, t = y * w + (step < 0 ? w - 1 : 0);
                    for (int x = 0; x < w; x++, t += step) order[pos++] = t;
                }
            }
        }
        if (pos != n) throw new IllegalStateException();
        return kind == Mode.ZORDER ? zpath : order;
    }

    private void shift(Mode kind, int key, int round) {
        prepare();
        int[] path = path(kind);
        double f =
                kind == Mode.GILBERT
                        ? (Math.sqrt(5) - 1) * .5
                        : (1 + u(hash(u(key) + ":" + kind.id + ":" + round + ":" + n)) % 9973)
                                / 9974d;
        int amount = Math.max(1, (int) Math.round(n * f) % n);
        int j = (back ? n - amount : amount) % n;
        for (int i = 0; i < n; i++) {
            if ((i & 65535) == 0) active();
            dest[path[j]] = from[path[i]];
            if (++j == n) j = 0;
        }
        swap();
    }

    private void spread(int key) {
        prepare();
        map = shuffle(n, key, map);
        for (int i = 0; i < n; i++) {
            if ((i & 65535) == 0) active();
            if (back) dest[i] = from[map[i]];
            else dest[map[i]] = from[i];
        }
        swap();
    }

    private void tiles(int key, int side) {
        prepare();
        int cols = w / side, rows = h / side;
        int[] index = shuffle(cols * rows, key, null);
        if (w % side != 0 || h % side != 0) System.arraycopy(from, 0, dest, 0, n);
        for (int i = 0; i < index.length; i++) {
            if ((i & 127) == 0) active();
            int j = index[i],
                    a = side * ((i / cols) * w + i % cols),
                    b = side * ((j / cols) * w + j % cols);
            if (back) {
                int tmp = a;
                a = b;
                b = tmp;
            }
            for (int y = 0; y < side; y++, a += w, b += w) System.arraycopy(from, a, dest, b, side);
        }
        swap();
    }

    private void axes(int key) {
        prepare();
        int[] rows = shuffle(h, hash(u(key) + ":rows"), null),
                cols = shuffle(w, hash(u(key) + ":cols"), null);
        for (int y = 0; y < h; y++) {
            if ((y & 31) == 0) active();
            int a = y * w, b = rows[y] * w;
            for (int x = 0; x < w; x++) {
                if (back) dest[a + x] = from[b + cols[x]];
                else dest[b + cols[x]] = from[a + x];
            }
        }
        swap();
    }

    private int delta(int key, String suffix, int divisor) {
        return 1 + (int) (u(hash(u(key) + suffix)) % Math.max(1, divisor));
    }

    private void shear(int key) {
        prepare();
        int a = delta(key, ":dx", Math.min(8, w - 1)), b = delta(key, ":dy", Math.min(8, h - 1));
        int dx = delta(key, ":u", w - 1), dy = delta(key, ":v", h - 1);
        for (int y = 0; y < h; y++) {
            if ((y & 31) == 0) active();
            int col = (a * y + dx) % w;
            for (int x = 0; x < w; x++) {
                int r = (y + b * col + dy) % h, p = y * w + x, q = r * w + col;
                if (back) dest[p] = from[q];
                else dest[q] = from[p];
                if (++col == w) col = 0;
            }
        }
        swap();
    }

    private void channels(int key) {
        prepare();
        int offset = Math.max(1, (int) (u(key) % Math.max(2, w - 1)));
        for (int y = 0; y < h; y++) {
            if ((y & 31) == 0) active();
            int row = y * w, col = (y + offset) % w;
            for (int x = 0; x < w; x++) {
                int p = from[row + (back ? col : x)];
                int c =
                        back
                                ? ((p & 255) << 16) | ((p >>> 8) & 65535)
                                : ((p & 65535) << 8) | ((p >>> 16) & 255);
                dest[row + (back ? x : col)] = (p & 0xff000000) | c;
                if (++col == w) col = 0;
            }
        }
        swap();
    }

    static int checksum(int[] pixels) {
        int n = 0x811c9dc5;
        for (int p : pixels) {
            n = (n ^ ((p >>> 16) & 255)) * 0x01000193;
            n = (n ^ ((p >>> 8) & 255)) * 0x01000193;
            n = (n ^ (p & 255)) * 0x01000193;
            n = (n ^ (p >>> 24)) * 0x01000193;
        }
        return n;
    }

    static boolean selfTest(Mode mode) {
        int w = 173, h = 119;
        int[] input = new int[w * h];
        for (int i = 0; i < input.length; i++)
            input[i] = 0xff000000 | ((i & 255) << 16) | (i & 0xff00) | ((i * 113) & 255);
        int[] enc = process(input, w, h, mode, "像素示例", 3, false);
        int[] out = process(enc, w, h, mode, "像素示例", 3, true);
        return checksum(enc) == HASHES[mode.ordinal()] && Arrays.equals(input, out);
    }
}
