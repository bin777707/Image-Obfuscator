package org.offline.pixelshuffle;

import static org.junit.Assert.*;
import static org.offline.pixelshuffle.Steps.*;
import static org.offline.pixelshuffle.Workbench.*;

import android.content.*;
import android.net.Uri;

import org.junit.*;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.*;

import java.io.*;
import java.util.*;

/** Document naming, Android sharing and stable input numbers across failed imports. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 35, qualifiers = "zh-rCN-w390dp-h844dp-port-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@LooperMode(LooperMode.Mode.PAUSED)
public class FileContractTest extends StudioFixture {
    @Test
    public void pickerAndOutputFormats() {
        Intent photos = MainActivity.photoIntent();
        assertEquals("image/*", photos.getType());
        assertTrue(
                photos.getBooleanExtra(
                        android.provider.MediaStore.EXTRA_PICK_IMAGES_IN_ORDER, false));
        assertTrue(photos.getIntExtra(android.provider.MediaStore.EXTRA_PICK_IMAGES_MAX, 0) > 1);
        Intent external = MainActivity.externalIntent();
        assertEquals(Intent.ACTION_CHOOSER, external.getAction());
        Intent request = external.getParcelableExtra(Intent.EXTRA_INTENT);
        assertNotNull(request);
        assertEquals(Intent.ACTION_GET_CONTENT, request.getAction());
        assertEquals("image/*", request.getType());
        assertTrue(request.getBooleanExtra(Intent.EXTRA_ALLOW_MULTIPLE, false));
        Intent chart = MainActivity.documentIntent("chart"),
                pack = MainActivity.documentIntent("zip");
        assertEquals(Intent.ACTION_OPEN_DOCUMENT, chart.getAction());
        assertEquals("image/png", chart.getType());
        assertFalse(chart.getBooleanExtra(Intent.EXTRA_ALLOW_MULTIPLE, false));
        assertTrue(pack.getBooleanExtra(Intent.EXTRA_ALLOW_MULTIPLE, false));
        assertEquals(
                "step.png",
                MainActivity.exportIntent(map("kind", "chart")).getStringExtra(Intent.EXTRA_TITLE));
        assertEquals("application/zip", MainActivity.exportIntent(map("kind", "zip")).getType());
        assertEquals(
                "12.jpg",
                MainActivity.exportIntent(map("kind", "page", "index", 11, "jpg", true))
                        .getStringExtra(Intent.EXTRA_TITLE));
        assertEquals("image/png", MainActivity.exportIntent(map("kind", "single")).getType());
    }

    @Test
    public void documentTitleAndZipSafety() {
        for (String invalid :
                List.of(
                        "",
                        "   ",
                        "../x",
                        "folder/target",
                        ".zip",
                        ".hidden",
                        "..",
                        "A\\B",
                        "C:D",
                        "a*",
                        "foo.",
                        "A\nB",
                        "bad\u202Etxt",
                        "船".repeat(74))) {
            assertEquals("图片合集.zip", MainActivity.zipTitle(invalid));
        }
        for (String bucket : List.of("read", "batch", "single")) {
            Intent zip =
                    MainActivity.exportIntent(
                            map(
                                    "kind",
                                    "zip",
                                    "bucket",
                                    bucket,
                                    "zipName",
                                    " 海风 🌊 · 02.ZIP.zip  "));
            assertEquals(Intent.ACTION_CREATE_DOCUMENT, zip.getAction());
            assertEquals("application/zip", zip.getType());
            assertEquals("海风 🌊 · 02.zip", zip.getStringExtra(Intent.EXTRA_TITLE));
        }
        assertEquals(
                "图片合集.zip",
                MainActivity.exportIntent(map("kind", "zip")).getStringExtra(Intent.EXTRA_TITLE));
        assertEquals(
                "step.png",
                MainActivity.exportIntent(map("kind", "chart", "zipName", "other"))
                        .getStringExtra(Intent.EXTRA_TITLE));
        assertEquals("青山.zip", MainActivity.zipTitle("青山"));
    }

    @Test
    public void clipsAndShareExtrasPreserveContractOrderWithoutCovers() {
        Uri a = Uri.parse("content://photos/10.png"),
                b = Uri.parse("content://photos/2.png"),
                c = Uri.parse("content://photos/1.png"),
                preview = Uri.parse("content://preview/thumb");
        ClipData clip = ClipData.newRawUri("permission", c);
        clip.addItem(new ClipData.Item(a));
        clip.addItem(new ClipData.Item(c));
        clip.addItem(new ClipData.Item(Uri.parse("file:///tmp/ignore")));
        clip.addItem(new ClipData.Item(b));
        var streams = new ArrayList<>(Arrays.asList(b, a, c, b));
        Intent share =
                new Intent(Intent.ACTION_SEND_MULTIPLE)
                        .setData(preview)
                        .putParcelableArrayListExtra(Intent.EXTRA_STREAM, streams);
        share.setClipData(clip);
        assertEquals(List.of(b.toString(), a.toString(), c.toString()), MainActivity.uris(share));
        Intent files =
                new Intent()
                        .setData(preview)
                        .putParcelableArrayListExtra(Intent.EXTRA_STREAM, streams);
        files.setClipData(clip);
        assertEquals(List.of(c.toString(), a.toString(), b.toString()), MainActivity.uris(files));
        files.setClipData(ClipData.newRawUri("cover", a));
        assertEquals(List.of(b.toString(), a.toString(), c.toString()), MainActivity.uris(files));
        Intent alternative =
                new Intent(Intent.ACTION_SEND_MULTIPLE)
                        .putExtra(Intent.EXTRA_STREAM, new Uri[] {a, c, a, b});
        assertEquals(
                List.of(a.toString(), c.toString(), b.toString()), MainActivity.uris(alternative));
        alternative.setAction(Intent.ACTION_VIEW).setData(b);
        assertEquals(List.of(b.toString()), MainActivity.uris(alternative));
        assertTrue(
                MainActivity.uris(new Intent().setData(Uri.parse("file:///tmp/test"))).isEmpty());
        assertTrue(MainActivity.uris(null).isEmpty());
        System.out.println(
                "Picker ClipData, SEND_MULTIPLE streams, duplicates, covers and VIEW verified");
    }

    @Test
    public void fileOrdinalsSurviveAppendAndMatchEveryExportedPage() throws Exception {
        var first = mock("10.png", photo(0));
        var second = mock("1.png", photo(1));
        var step = mock("a-steps.png", chart(plan("sun"), true));
        var broken = mock("broken.png", new byte[32]);
        var photos =
                run(
                        "scan",
                        "bucket",
                        "batch",
                        "workspace",
                        true,
                        "uris",
                        List.of(first, step, broken, second));
        var a = ids(photos);
        assertEquals(3, a.size());
        assertEquals(List.of(1, 2, 3), column(photos, "ordinal"));
        assertEquals(List.of("10.png", "broken.png", "1.png"), column(photos, "name"));
        // Reader numbering is independent; a bad replacement cannot destroy previous ordinals.
        var other = run("scan", "bucket", "read", "uris", List.of(second, first));
        assertEquals(List.of(1, 2), column(other, "ordinal"));
        assertThrows(
                IOException.class,
                () ->
                        run(
                                "scan",
                                "bucket",
                                "batch",
                                "workspace",
                                true,
                                "replace",
                                true,
                                "uris",
                                List.of(broken)));
        var guideOnly = run("scan", "bucket", "batch", "workspace", true, "uris", List.of(step));
        assertEquals(true, guideOnly.get("onlyChart"));
        var entries = new LinkedHashMap<String, byte[]>();
        entries.put("10.png", photo(3));
        entries.put("step.png", chart(plan("sun"), true));
        entries.put("2.png", photo(2));
        // Keep the order of the sources, but page numbers inside this ZIP are natural, not
        // physical.
        var more =
                run(
                        "scan",
                        "bucket",
                        "batch",
                        "workspace",
                        true,
                        "uris",
                        List.of(first, mock("pages.cbz", zip(entries)), second));
        var b = ids(more);
        assertEquals(List.of(4, 5, 6, 7), column(more, "ordinal"));
        assertEquals(List.of("10.png", "2.png", "10.png", "1.png"), column(more, "name"));
        assertNotEquals(a.get(0), b.get(0)); // same URI in two deliberate imports
        var order = List.of(b.get(2), a.get(1), b.get(0), a.get(2), b.get(1), a.get(0));
        var book = run("prepare", "bucket", "batch", "ids", order, "plan", encode(Plan.plain()));
        assertEquals(1, book.get("skipped"));
        assertEquals(List.of(6, 4, 3, 5, 1), book.get("ordinals"));
        var exported =
                contents(
                        output(
                                map(
                                        "kind",
                                        "zip",
                                        "bucket",
                                        "batch",
                                        "version",
                                        book.get("version"))));
        assertEquals(
                List.of("1.png", "2.png", "3.png", "4.png", "5.png"),
                new ArrayList<>(exported.keySet()));
        int page = 0;
        for (int source : new int[] {3, 0, 1, 2, 0})
            assertArrayEquals(pixels(photo(source)), pixels(exported.get(++page + ".png")));
        var reset =
                run(
                        "scan",
                        "bucket",
                        "batch",
                        "workspace",
                        true,
                        "replace",
                        true,
                        "uris",
                        List.of(second, first));
        assertEquals(List.of(1, 2), column(reset, "ordinal"));
        assertEquals(List.of("1.png", "10.png"), column(reset, "name"));
        assertThrows(Problem.class, () -> run("focus", "id", a.get(0)));
        System.out.println(
                "Order #6/4/3/5/1 and five exact pages after appending ZIP, duplicate file names,"
                        + " skipped image and failed replacement OK");
    }

    private static List<Object> column(Map<String, Object> scan, String key) {
        var result = new ArrayList<Object>();
        for (Object row : (List<?>) scan.get("items")) result.add(((Map<?, ?>) row).get(key));
        return result;
    }
}
