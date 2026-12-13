package org.offline.pixelshuffle;

import static org.junit.Assert.*;
import static org.offline.pixelshuffle.Steps.*;
import static org.offline.pixelshuffle.Workbench.*;
import static org.robolectric.Shadows.shadowOf;

import android.content.*;
import android.graphics.*;
import android.net.Uri;

import org.junit.*;
import org.offline.pixelshuffle.PixelEngine.Mode;
import org.robolectric.RuntimeEnvironment;

import java.io.*;
import java.nio.file.Files;
import java.util.*;
import java.util.zip.*;

/** Shared in-memory content provider and real Workbench channel calls for API 35 tests. */
public abstract class StudioFixture {
    Context ctx;
    Workbench api;

    @Before
    public void before() {
        ctx = RuntimeEnvironment.getApplication();
        api = new Workbench(ctx);
    }

    @After
    public void after() {
        api.close();
    }

    @SuppressWarnings("unchecked")
    Map<String, Object> run(String m, Object... args) throws Exception {
        return (Map<String, Object>) api.perform(m, map(args), QUIET);
    }

    byte[] output(Map<String, Object> m) throws Exception {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        api.write(m, b, QUIET);
        return b.toByteArray();
    }

    String mock(String name, byte[] bytes) {
        Uri u = Uri.parse("content://local.photos/" + name);
        shadowOf(ctx.getContentResolver())
                .registerInputStreamSupplier(u, () -> new ByteArrayInputStream(bytes));
        return u.toString();
    }

    int[] pixels(byte[] data) {
        Bitmap b = BitmapFactory.decodeByteArray(data, 0, data.length);
        assertNotNull(b);
        int w = b.getWidth(), h = b.getHeight();
        int[] rgba = new int[w * h];
        b.getPixels(rgba, 0, w, 0, 0, w, h);
        b.recycle();
        return rgba;
    }

    byte[] png(int[] raw, int w, int h) throws Exception {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        Pictures.writePixels(out, raw, w, h, false);
        return out.toByteArray();
    }

    byte[] photo(int n) throws Exception {
        int w = 175 + n * 3, h = 289 - n * 4;
        int[] p = new int[w * h];
        for (int i = 0; i < p.length; i++)
            p[i] = 0xff000000 | ((i * 971 + n * 3547 + i / 37) & 0xffffff);
        return png(p, w, h);
    }

    byte[] chart(Plan plan, boolean secret) throws Exception {
        return output(map("kind", "chart", "plan", encode(plan), "keys", secret));
    }

    static Map<String, byte[]> contents(byte[] file) throws Exception {
        Map<String, byte[]> m = new LinkedHashMap<>();
        try (ZipInputStream zip = new ZipInputStream(new ByteArrayInputStream(file))) {
            for (ZipEntry e; (e = zip.getNextEntry()) != null; )
                m.put(e.getName(), zip.readAllBytes());
        }
        return m;
    }

    static byte[] zip(Map<String, byte[]> map) throws Exception {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try (ZipOutputStream z = new ZipOutputStream(out)) {
            for (var e : map.entrySet()) {
                z.putNextEntry(new ZipEntry(e.getKey()));
                z.write(e.getValue());
                z.closeEntry();
            }
        }
        return out.toByteArray();
    }

    List<Integer> ids(Map<String, Object> m) {
        List<Integer> out = new ArrayList<>();
        for (Object row : (List<?>) m.get("items")) out.add((Integer) ((Map<?, ?>) row).get("id"));
        return out;
    }

    Plan plan(String key) {
        return new Plan(
                false,
                Arrays.asList(
                        Move.transform(Mode.BLOCK, false, 1, ""),
                        Move.transform(Mode.AXES, false, 2, key),
                        Move.transform(Mode.CHANNEL, true, 1, key)));
    }

    void store(String name, byte[] bytes) throws Exception {
        File folder = new File("build/samples");
        folder.mkdirs();
        Files.write(new File(folder, name).toPath(), bytes);
    }

    // Locate the iTXt body like a generic PNG metadata reader would do. These helpers never
    // turn a rendered bitmap into a plan: only the production decoder can do that.
    static int chunkEnd(byte[] png) {
        return 41 + java.nio.ByteBuffer.wrap(png, 33, 4).getInt();
    }

    static String record(byte[] png) throws Exception {
        assertTrue(RecipePng.marked(png));
        return new String(png, RecipePng.PREFIX, chunkEnd(png) - RecipePng.PREFIX, "UTF-8");
    }

    static Plan read(byte[] bytes) throws Exception {
        return RecipePng.read(new ByteArrayInputStream(bytes));
    }
}
