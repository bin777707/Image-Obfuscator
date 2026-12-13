package org.offline.pixelshuffle;

import static org.junit.Assert.*;
import static org.offline.pixelshuffle.Steps.*;
import static org.offline.pixelshuffle.Workbench.*;

import org.junit.*;
import org.junit.runner.RunWith;
import org.offline.pixelshuffle.PixelEngine.Mode;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.*;

import java.util.*;

/** Image collection order, archive limits, lazy reading and round-trip export. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 35, qualifiers = "zh-rCN-w390dp-h844dp-port-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@LooperMode(LooperMode.Mode.PAUSED)
public class AlbumTest extends StudioFixture {
    @Test
    public void reorderedBatchAndReader() throws Exception {
        List<byte[]> src = List.of(photo(0), photo(1), photo(2), photo(3));
        List<String> files = new ArrayList<>();
        for (int j = 0; j < 4; j++) files.add(mock("p" + j + ".png", src.get(j)));
        Map<String, Object> input = run("scan", "bucket", "batch", "uris", files);
        List<Integer> raw = ids(input);
        assertEquals(4, raw.size());
        int[] order = {3, 0, 2};
        List<Integer> selected = List.of(raw.get(3), raw.get(0), raw.get(2));
        Plan path = plan("");
        Map<String, Object> done =
                run("prepare", "bucket", "batch", "plan", encode(path), "ids", selected);
        assertEquals(3, done.get("count"));
        byte[] zipped =
                output(
                        map(
                                "kind",
                                "zip",
                                "bucket",
                                "batch",
                                "version",
                                done.get("version"),
                                "attach",
                                true));
        Map<String, byte[]> parts = contents(zipped);
        assertEquals(
                List.of("step.png", "1.png", "2.png", "3.png"), new ArrayList<>(parts.keySet()));
        for (int i = 0; i < 3; i++) {
            Map<String, Object> actual =
                    run(
                            "page",
                            "bucket",
                            "batch",
                            "version",
                            done.get("version"),
                            "index",
                            i,
                            "large",
                            true);
            assertArrayEquals(
                    pixels((byte[]) actual.get("image")), pixels(parts.get((i + 1) + ".png")));
        }
        Map<String, Object> scan =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "uris",
                        List.of(mock("demo.zip", zipped)),
                        "archive",
                        true);
        assertEquals(3, ids(scan).size());
        Plan archivePlan = parse(scan.get("plan"));
        assertTrue(archivePlan.sameAs(path));
        Map<String, Object> read =
                run(
                        "prepare",
                        "bucket",
                        "read",
                        "plan",
                        encode(archivePlan.inverse()),
                        "ids",
                        ids(scan));
        for (int i : new int[] {2, 0, 1, 0})
            assertArrayEquals(
                    pixels(src.get(order[i])),
                    pixels(
                            (byte[])
                                    run(
                                                    "page",
                                                    "bucket",
                                                    "read",
                                                    "version",
                                                    read.get("version"),
                                                    "index",
                                                    i)
                                            .get("image")));
        Map<String, byte[]> split =
                contents(
                        output(
                                map(
                                        "kind",
                                        "zip",
                                        "bucket",
                                        "batch",
                                        "version",
                                        done.get("version"),
                                        "attach",
                                        false)));
        assertEquals(3, split.size());
        assertFalse(split.containsKey("step.png"));
        Map<String, Object> separate =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "archive",
                        true,
                        "uris",
                        List.of(
                                mock("zip.cbz", zip(split)),
                                mock("photo-chart.png", parts.get("step.png"))));
        assertEquals(3, ids(separate).size());
        assertTrue(parse(separate.get("plan")).sameAs(path));
        Map<String, Object> direct =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "uris",
                        List.of(
                                mock("step.png", parts.get("step.png")),
                                mock("photo1.png", parts.get("1.png")),
                                mock("photo2.png", parts.get("2.png"))));
        assertEquals(2, ids(direct).size());
        assertTrue(parse(direct.get("plan")).sameAs(path));
        System.out.println(
                "Select 4,1,3 of 4, run 3 steps, exact ZIP stream order, lazy reverse reader, split"
                        + " chart + CBZ and individual images OK");
    }

    @Test
    public void safetyAndNumericOrder() throws Exception {
        LinkedHashMap<String, byte[]> in = new LinkedHashMap<>();
        for (int n = 11; n > 0; n--) in.put("pages/" + n + ".png", photo(n));
        in.put("__MACOSX/._trash.png", new byte[0]);
        in.put("notes.txt", new byte[0]);
        in.put("other/step.png", chart(plan(""), false));
        var files = run("scan", "bucket", "batch", "uris", List.of(mock("pics.zip", zip(in))));
        var id = ids(files);
        assertEquals(11, id.size());
        assertEquals(
                "pages/2.png".substring(6),
                ((Map<?, ?>) ((List<?>) files.get("items")).get(1)).get("name"));
        Collections.reverse(id);
        var done = run("prepare", "bucket", "batch", "plan", encode(Plan.plain()), "ids", id);
        var zipout =
                contents(
                        output(
                                map(
                                        "kind",
                                        "zip",
                                        "bucket",
                                        "batch",
                                        "version",
                                        done.get("version"),
                                        "attach",
                                        false)));
        int i = 1;
        for (var e : zipout.entrySet()) {
            assertEquals(i + ".png", e.getKey());
            assertArrayEquals(pixels(photo(12 - i)), pixels(e.getValue()));
            i++;
        }
        assertThrows(
                Problem.class,
                () -> run("scan", "bucket", "read", "uris", List.of("file:///storage/path")));
        assertThrows(
                Problem.class,
                () ->
                        run(
                                "scan",
                                "bucket",
                                "read",
                                "uris",
                                List.of(mock("bad.zip", new byte[70]))));
        assertThrows(
                Problem.class,
                () ->
                        run(
                                "scan",
                                "bucket",
                                "read",
                                "uris",
                                Collections.nCopies(601, mock("too-many.png", photo(2)))));
        assertThrows(
                Problem.class,
                () ->
                        run(
                                "prepare",
                                "bucket",
                                "batch",
                                "ids",
                                List.of(id.get(0), id.get(0)),
                                "plan",
                                encode(Plan.plain())));
        System.out.println(
                "11 reverse-ordered ZIP entries, exact physical order v. page numbers, invalid"
                        + " URIs/archives and limits OK");
    }

    @Test
    public void conflictAndSourceChange() throws Exception {
        var route = plan("seed");
        byte[] a = chart(route, false),
                b = chart(Plan.one(false, Move.transform(Mode.STRONG, false, 1, "")), false);
        var randomName = mock("说明.png", a);
        var media = mock("a.png", photo(1));
        var same =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "uris",
                        List.of(randomName, media, mock("steps.png", a)));
        assertEquals(1, ids(same).size());
        assertEquals(false, same.get("conflict"));
        var conflict =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "uris",
                        List.of(randomName, media, mock("other.png", b)));
        assertEquals(true, conflict.get("conflict"));
        assertNull(conflict.get("plan"));
        var done =
                run(
                        "prepare",
                        "bucket",
                        "read",
                        "plan",
                        encode(Plan.plain()),
                        "ids",
                        ids(conflict));
        var page =
                map("bucket", "read", "version", done.get("version"), "index", 0, "kind", "page");
        assertArrayEquals(pixels(photo(1)), pixels(output(page)));
        var before =
                contents(
                        output(
                                map(
                                        "kind",
                                        "zip",
                                        "bucket",
                                        "read",
                                        "version",
                                        done.get("version"),
                                        "attach",
                                        false)));
        assertArrayEquals(pixels(photo(1)), pixels(before.get("1.png")));
        mock("a.png", photo(2));
        assertThrows(Problem.class, () -> output(page));
        assertThrows(
                Problem.class,
                () ->
                        output(
                                map(
                                        "kind",
                                        "zip",
                                        "bucket",
                                        "read",
                                        "version",
                                        done.get("version"),
                                        "attach",
                                        false)));
        assertEquals(true, api.perform("resetBin", map("bucket", "read"), QUIET));
        assertThrows(Problem.class, () -> output(page));
    }

    @Test
    public void keyedArchiveToLazyReaderAndRepack() throws Exception {
        byte[] original = photo(3);
        var start =
                run(
                        "scan",
                        "workspace",
                        true,
                        "bucket",
                        "batch",
                        "uris",
                        List.of(mock("cover.png", original)));
        assertNotNull(start.get("focus"));
        var ops = plan("盐🌊海边");
        var done = run("singleRun", "plan", encode(ops));
        byte[] one =
                output(
                        map(
                                "kind",
                                "zip",
                                "bucket",
                                "single",
                                "attach",
                                true,
                                "keys",
                                true,
                                "version",
                                done.get("revision")));
        var parts = contents(one);
        assertTrue(ops.sameAs(read(parts.get("step.png"))));
        var archive =
                mock(
                        "重命名.cbz",
                        zip(
                                Map.of(
                                        "说明-海岸.png",
                                        parts.get("step.png"),
                                        "1.png",
                                        parts.get("1.png"))));
        var read = run("scan", "bucket", "read", "archive", true, "uris", List.of(archive));
        assertEquals(1, ids(read).size());
        Plan p = parse(read.get("plan"));
        assertEquals(0, p.missing());
        var book = run("prepare", "bucket", "read", "ids", ids(read), "plan", encode(p.inverse()));
        var request =
                map(
                        "kind",
                        "zip",
                        "bucket",
                        "read",
                        "version",
                        book.get("version"),
                        "attach",
                        true,
                        "keys",
                        true,
                        "showKeys",
                        false);
        var repacked = contents(output(request));
        assertArrayEquals(pixels(original), pixels(repacked.get("1.png")));
        assertTrue(read(repacked.get("step.png")).sameAs(ops.inverse()));
        assertTrue(record(repacked.get("step.png")).startsWith("PS2:"));
        assertArrayEquals(pixels(chart(ops.inverse(), true)), pixels(repacked.get("step.png")));
        request.put("showKeys", true);
        var visible = contents(output(request));
        assertFalse(
                Arrays.equals(pixels(visible.get("step.png")), pixels(repacked.get("step.png"))));
        request.put("attach", false);
        assertEquals(Set.of("1.png"), contents(output(request)).keySet());
        // A reader import must not replace the workspace focus. A one-page ZIP can also be edited.
        assertTrue(ops.sameAs(api.history.current()));
        var single =
                run(
                        "scan",
                        "workspace",
                        true,
                        "replace",
                        true,
                        "archive",
                        true,
                        "uris",
                        List.of(archive));
        assertNotNull(single.get("focus"));
        assertEquals(1, ids(single).size());
        run("singleRun", "plan", encode(parse(single.get("plan")).inverse()));
        assertArrayEquals(pixels(original), pixels(output(map("kind", "single"))));
        System.out.println(
                "Hidden seed: single ZIP → renamed CBZ → lazy reader inverse → ZIP (shown / hidden"
                        + " / detached) + single-page workspace OK");
    }
}
