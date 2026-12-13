package org.offline.pixelshuffle;

import android.content.ContentResolver;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Matrix;
import android.media.ExifInterface;
import android.net.Uri;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/** All data is in memory. The only persistent output goes to a user-chosen document URI. */
final class Pictures {
    static final long M = 1024L * 1024;
    static final int LIMIT =
            (int)
                    Math.max(
                            500000L,
                            Math.min(8000000L, (Runtime.getRuntime().maxMemory() - 48 * M) / 25));

    static final class Source {
        final int w, h;
        final boolean resized, sample;
        final int[] pixels;

        Source(Bitmap bitmap, boolean resized, boolean sample) {
            w = bitmap.getWidth();
            h = bitmap.getHeight();
            this.resized = resized;
            this.sample = sample;
            pixels = readPixels(bitmap);
        }
    }

    interface Input {
        InputStream open() throws IOException;
    }

    private static int[] readPixels(Bitmap b) {
        int w = b.getWidth(), h = b.getHeight();
        int[] a = new int[w * h];
        b.getPixels(a, 0, w, 0, 0, w, h);
        return a;
    }

    private static Bitmap full(int[] pixels, int w, int h) {
        PixelEngine.active();
        return Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888);
    }

    static Source load(Context ctx, Uri uri) throws IOException {
        if (uri != null && !ContentResolver.SCHEME_CONTENT.equals(uri.getScheme()))
            throw new IOException();
        Input in =
                uri == null
                        ? () -> ctx.getResources().openRawResource(R.drawable.scene)
                        : () -> ctx.getContentResolver().openInputStream(uri);
        return load(in, uri == null);
    }

    // Batch ZIP entries arrive as bounded, in-memory streams. Use exactly the same
    // orientation, pixel limits and scaling as the ordinary system picker.
    static Source load(Input in, boolean sample) throws IOException {
        BitmapFactory.Options options = new BitmapFactory.Options();
        options.inJustDecodeBounds = true;
        try (InputStream stream = in.open()) {
            BitmapFactory.decodeStream(stream, null, options);
        }
        int ow = options.outWidth, oh = options.outHeight;
        if (ow <= 0 || oh <= 0) throw new IOException();
        int orientation = 1;
        if (!sample) {
            try (InputStream stream = in.open()) {
                if (stream != null)
                    orientation =
                            new ExifInterface(stream)
                                    .getAttributeInt(ExifInterface.TAG_ORIENTATION, 1);
            } catch (IOException | RuntimeException ignored) {
                /* Most images have no EXIF. */
            }
        }
        double factor =
                Math.min(
                        1, Math.min(4000d / Math.max(ow, oh), Math.sqrt((double) LIMIT / ow / oh)));
        int w = Math.max(1, (int) Math.round(ow * factor)),
                h = Math.max(1, (int) Math.round(oh * factor));
        options.inJustDecodeBounds = false;
        options.inPreferredConfig = Bitmap.Config.ARGB_8888;
        options.inScaled = false;
        options.inSampleSize = 1;
        while ((double) ow * oh / options.inSampleSize / options.inSampleSize > LIMIT * 1.6
                || (double) Math.max(ow, oh) / options.inSampleSize > 7600)
            options.inSampleSize *= 2;
        PixelEngine.active();
        Bitmap b;
        try (InputStream stream = in.open()) {
            b = BitmapFactory.decodeStream(stream, null, options);
        }
        if (b == null) throw new IOException();
        try {
            PixelEngine.active();
            if (b.getWidth() != w || b.getHeight() != h) {
                Bitmap fit = Bitmap.createScaledBitmap(b, w, h, true);
                if (fit != b) b.recycle();
                b = fit;
            }
            Matrix m = new Matrix();
            switch (orientation) {
                case 2:
                    m.setScale(-1, 1);
                    break;
                case 3:
                    m.setRotate(180);
                    break;
                case 4:
                    m.setScale(1, -1);
                    break;
                case 5:
                    m.setRotate(90);
                    m.postScale(-1, 1);
                    break;
                case 6:
                    m.setRotate(90);
                    break;
                case 7:
                    m.setRotate(270);
                    m.postScale(-1, 1);
                    break;
                case 8:
                    m.setRotate(270);
                    break;
                default:
                    break;
            }
            if (!m.isIdentity()) {
                Bitmap upright = Bitmap.createBitmap(b, 0, 0, w, h, m, false);
                if (upright != b) b.recycle();
                b = upright;
            }
            PixelEngine.active();
            return new Source(b, factor < 1, sample);
        } finally {
            b.recycle();
        }
    }

    /**
     * Area filtering after permutation, not before. Avoid allocating a second full bitmap per
     * trial.
     */
    static Bitmap preview(int[] a, int w, int h, int side, int limit) {
        PixelEngine.active();
        double k =
                Math.min(
                        1,
                        Math.min(
                                (double) side / Math.max(w, h), Math.sqrt((double) limit / w / h)));
        if (k >= 1) return full(a, w, h);
        int width = Math.max(1, (int) Math.round(w * k)),
                height = Math.max(1, (int) Math.round(h * k));
        int[] pixels = new int[width * height];
        for (int y = 0; y < height; y++) {
            if ((y & 31) == 0) PixelEngine.active();
            int top = y * h / height, bottom = (y + 1) * h / height;
            for (int x = 0; x < width; x++) {
                int left = x * w / width, right = (x + 1) * w / width;
                int count = (right - left) * (bottom - top),
                        red = 0,
                        green = 0,
                        blue = 0,
                        alpha = 0;
                for (int yy = top; yy < bottom; yy++) {
                    int i = yy * w + left;
                    for (int xx = left; xx < right; xx++) {
                        int argb = a[i++];
                        int al = argb >>> 24;
                        alpha += al;
                        red += ((argb >>> 16) & 255) * al;
                        green += ((argb >>> 8) & 255) * al;
                        blue += (argb & 255) * al;
                    }
                }
                if (alpha > 0)
                    pixels[y * width + x] =
                            ((alpha / count) << 24)
                                    | ((red / alpha) << 16)
                                    | ((green / alpha) << 8)
                                    | (blue / alpha);
            }
        }
        return full(pixels, width, height);
    }

    static Bitmap decodeJpeg(byte[] data, int sample) throws IOException {
        BitmapFactory.Options opt = new BitmapFactory.Options();
        opt.inSampleSize = sample;
        Bitmap b = BitmapFactory.decodeByteArray(data, 0, data.length, opt);
        if (b == null) throw new IOException();
        return b;
    }

    static void writePixels(OutputStream stream, int[] data, int w, int h, boolean jpg)
            throws IOException {
        PixelEngine.active();
        Bitmap b = full(data, w, h);
        try {
            if (!b.compress(
                    jpg ? Bitmap.CompressFormat.JPEG : Bitmap.CompressFormat.PNG, 95, stream))
                throw new IOException();
        } finally {
            b.recycle();
        }
    }

    static final class Frame {
        final Source source;
        final int[] pixels;
        final PixelEngine.Mode mode;
        final int count;
        final boolean back, jpg, restored;
        final Bitmap preview;
        final byte[] jpeg;

        Frame(
                Source s,
                int[] data,
                PixelEngine.Mode mode,
                int count,
                boolean back,
                boolean jpg,
                boolean restored)
                throws IOException {
            this.source = s;
            this.pixels = data;
            this.mode = mode;
            this.count = count;
            this.back = back;
            this.jpg = jpg;
            this.restored = restored;
            if (jpg) {
                ByteArrayOutputStream stream = new ByteArrayOutputStream();
                writePixels(stream, data, s.w, s.h, true);
                jpeg = stream.toByteArray();
                int scale = 1;
                while (data.length / scale / scale > 1650000 || Math.max(s.w, s.h) / scale > 2100)
                    scale *= 2;
                preview = decodeJpeg(jpeg, scale);
            } else {
                jpeg = null;
                preview = Pictures.preview(data, s.w, s.h, 1500, 1350000);
            }
        }

        static Frame original(Source source, boolean jpg, boolean restored) throws IOException {
            return new Frame(source, source.pixels, null, 0, false, jpg, restored);
        }

        Frame format(boolean jpg) throws IOException {
            return new Frame(source, pixels, mode, count, back, jpg, restored);
        }

        int[] input() throws IOException {
            if (!jpg || (mode == null && !source.resized)) return pixels;
            Bitmap b = decodeJpeg(jpeg, 1);
            try {
                return readPixels(b);
            } finally {
                b.recycle();
            }
        }

        Bitmap large() throws IOException {
            if (preview.getWidth() == source.w && preview.getHeight() == source.h) return preview;
            return jpg ? decodeJpeg(jpeg, 1) : full(pixels, source.w, source.h);
        }

        String info() {
            return source.w
                    + " × "
                    + source.h
                    + " · "
                    + (jpg ? "JPG" : "PNG")
                    + (source.resized ? " · 已缩小" : "");
        }

        String label() {
            if (mode == null) return restored ? "已还原" : source.sample ? "湖畔 · 示例图片" : "已载入图片";
            return (back ? "已解混淆" : "已混淆") + " · " + mode.title + " " + count + " 轮";
        }

        void write(OutputStream out) throws IOException {
            if (jpg) out.write(jpeg);
            else writePixels(out, pixels, source.w, source.h, false);
        }
    }

    static final class Operation {
        final Frame input;
        final PixelEngine.Mode mode;
        final String seed;
        final int rounds;
        final boolean back;

        Operation(Frame base, PixelEngine.Mode mode, String seed, int rounds, boolean back) {
            input = base;
            this.mode = mode;
            this.seed = seed;
            this.rounds = rounds;
            this.back = back;
        }

        int[] compute(int[] pixels) {
            return PixelEngine.process(
                    pixels, input.source.w, input.source.h, mode, seed, rounds, back);
        }

        Frame result() throws IOException {
            int[] raw = compute(input.input());
            return new Frame(input.source, raw, mode, rounds, back, input.jpg, false);
        }

        Bitmap large() throws IOException {
            if (input.jpg) return result().large();
            return full(compute(input.input()), input.source.w, input.source.h);
        }

        void write(OutputStream out) throws IOException {
            int[] raw = compute(input.input());
            writePixels(out, raw, input.source.w, input.source.h, input.jpg);
        }
    }
}
