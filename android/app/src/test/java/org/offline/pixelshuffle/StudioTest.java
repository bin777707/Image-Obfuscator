package org.offline.pixelshuffle;

import static org.junit.Assert.*;
import static org.offline.pixelshuffle.Steps.*;
import static org.offline.pixelshuffle.Workbench.*;

import org.junit.*;
import org.junit.runner.RunWith;
import org.offline.pixelshuffle.PixelEngine.Mode;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.*;

import java.io.*;
import java.util.*;

/** Single-image edits, previews, rollback and transitions to and from batch selection. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 35, qualifiers = "zh-rCN-w390dp-h844dp-port-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@LooperMode(LooperMode.Mode.PAUSED)
public class StudioTest extends StudioFixture {
    @Test
    public void multiStepUndoAndRedaction() throws Exception {
        String key = "清晨🌊_Test";
        byte[] original = photo(1);
        int[] rgba = pixels(original);
        Plan ops = plan(key);
        run("singleOpen", "uri", mock("local.png", original));
        Map<String, Object> edited = run("singleRun", "plan", encode(ops));
        int w = 178, h = 285;
        int[] first = PixelEngine.process(rgba, w, h, Mode.BLOCK, "", 1, false);
        int[] second = PixelEngine.process(first, w, h, Mode.AXES, key, 2, false);
        int[] third = PixelEngine.process(second, w, h, Mode.CHANNEL, key, 1, true);
        assertEquals(3, edited.get("cursor"));
        assertArrayEquals(third, pixels((byte[]) edited.get("image")));
        assertTrue(parse(edited.get("history")).sameAs(ops));
        assertArrayEquals(first, pixels((byte[]) run("singleJump", "cursor", 1).get("image")));
        assertArrayEquals(third, pixels((byte[]) run("singleJump", "cursor", 3).get("image")));
        byte[] encodedPhoto = output(map("kind", "single")),
                secret = chart(ops, true),
                redacted = chart(ops, false);
        assertFalse(RecipePng.marked(encodedPhoto));
        assertFalse(new String(redacted, "UTF-8").contains(key));
        Plan masked = RecipePng.read(new ByteArrayInputStream(redacted));
        assertEquals(1, masked.missing());
        assertTrue(ops.sameAs(masked.fill(Map.of(1, key))));
        Plan imported = parse(run("chart", "uri", mock("step.png", secret)));
        assertTrue(imported.sameAs(ops));
        run("singleOpen", "uri", mock("new.png", encodedPhoto));
        run("singleRun", "plan", encode(imported.inverse()));
        assertArrayEquals(rgba, pixels(output(map("kind", "single"))));
        run("singleJump", "cursor", 1);
        run("singleRun", "plan", encode(Plan.one(false, Move.transform(Mode.SNAKE, false, 1, ""))));
        assertEquals(2, api.history.size());
        secret[90] ^= 1;
        assertThrows(Problem.class, () -> RecipePng.read(new ByteArrayInputStream(secret)));
        System.out.println(
                "3 mixed operations incl. Unicode, exact forward + inverse, redaction, rollback"
                        + " branch and CRC OK");
    }

    @Test
    public void trialsAndImmediateRead() throws Exception {
        run("singleOpen");
        int w = 1440, h = 720;
        byte[] orig = output(map("kind", "single"));
        int[] pixels = pixels(orig);
        var entries = (List<?>) api.perform("catalog", map(), QUIET);
        assertEquals(12, entries.size());
        for (Object object : entries) {
            var m = (Map<?, ?>) object;
            store(m.get("id") + ".png", (byte[]) m.get("image"));
        }
        for (Mode m : PixelEngine.MODES) {
            var p = Plan.one(false, Move.transform(m, true, 1, "墨"));
            int[] computed = PixelEngine.process(pixels, w, h, m, "墨", 1, true);
            assertArrayEquals(computed, pixels(output(map("kind", "single", "plan", encode(p)))));
            assertEquals(0, api.history.size());
        }
        assertArrayEquals(orig, output(map("kind", "single")));
        assertEquals(12, api.perform("selfTest", map(), QUIET));
        Map<String, Object> input =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "uris",
                        List.of(mock("test.png", photo(0)), mock("bad.png", new byte[25])));
        var b = run("prepare", "bucket", "read", "plan", encode(Plan.plain()), "ids", ids(input));
        assertEquals(2, b.get("count"));
        assertEquals(0, ((List<?>) b.get("sizes")).size());
        assertArrayEquals(
                pixels(photo(0)),
                pixels(
                        (byte[])
                                run(
                                                "page",
                                                "bucket",
                                                "read",
                                                "version",
                                                b.get("version"),
                                                "index",
                                                0)
                                        .get("image")));
        assertThrows(
                IOException.class,
                () -> run("page", "bucket", "read", "version", b.get("version"), "index", 1));
        System.out.println(
                "12 uncommitted full-size trial images, self-test, lazy reader before bad page OK");
    }

    @Test
    public void cancelAndJpeg() throws Exception {
        byte[] original = photo(3);
        String uri = mock("may.png", original);
        var start = run("singleOpen", "uri", uri);
        assertThrows(
                java.util.concurrent.CancellationException.class,
                () ->
                        api.perform(
                                "singleRun",
                                map("plan", encode(plan(""))),
                                s -> {
                                    throw new java.util.concurrent.CancellationException();
                                }));
        assertEquals(0, api.history.cursor);
        assertArrayEquals(pixels(original), pixels(output(map("kind", "single"))));
        assertThrows(
                Problem.class,
                () ->
                        run(
                                "singleRun",
                                "plan",
                                map(
                                        "jpg",
                                        false,
                                        "moves",
                                        List.of(map("id", "axes", "rounds", 2, "seed", null)))));
        assertEquals(start.get("revision"), api.history.revision);
        Plan jpg =
                new Plan(
                        false,
                        Arrays.asList(Move.transform(Mode.BLOCK, false, 1, ""), Move.format(true)));
        var input =
                run("scan", "bucket", "batch", "uris", List.of(uri, mock("second.png", photo(2))));
        var done = run("prepare", "bucket", "batch", "plan", encode(jpg), "ids", ids(input));
        var out =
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
                                        true)));
        assertEquals(List.of("step.png", "1.jpg", "2.jpg"), new ArrayList<>(out.keySet()));
        assertTrue(RecipePng.read(new ByteArrayInputStream(out.get("step.png"))).lossy());
        assertEquals((byte) 0xff, out.get("1.jpg")[0]);
        assertEquals((byte) 0xd8, out.get("1.jpg")[1]);
    }

    @Test
    public void workspaceRetainsHistoryAndOrderedOriginals() throws Exception {
        byte[] first = photo(1), second = photo(2);
        var a = mock("a.png", first);
        var b = mock("b.png", second);
        var one = run("scan", "workspace", true, "bucket", "batch", "uris", List.of(a));
        int id1 = ids(one).get(0);
        assertNotNull(one.get("focus"));
        assertEquals(1, ((Map<?, ?>) ((List<?>) one.get("items")).get(0)).get("ordinal"));
        var ops = plan("层云☁️");
        run("singleRun", "plan", encode(ops));
        byte[] complete = output(map("kind", "single"));
        var undo = run("singleJump", "cursor", 2);
        byte[] partial = output(map("kind", "single"));
        var singleZip =
                map(
                        "kind",
                        "zip",
                        "bucket",
                        "single",
                        "version",
                        undo.get("revision"),
                        "attach",
                        true,
                        "keys",
                        true);
        var single = contents(output(singleZip));
        assertEquals(List.of("step.png", "1.png"), new ArrayList<>(single.keySet()));
        assertArrayEquals(pixels(partial), pixels(single.get("1.png")));
        assertTrue(ops.part(0, 2).sameAs(read(single.get("step.png"))));
        var two = run("scan", "workspace", true, "bucket", "batch", "uris", List.of(b));
        assertNull(two.get("focus"));
        int id2 = ids(two).get(0);
        assertEquals(2, ((Map<?, ?>) ((List<?>) two.get("items")).get(0)).get("ordinal"));
        assertThrows(Problem.class, () -> output(map("kind", "single")));
        var both = run("prepare", "bucket", "batch", "ids", List.of(id2, id1), "plan", encode(ops));
        var packed =
                output(
                        map(
                                "kind",
                                "zip",
                                "bucket",
                                "batch",
                                "version",
                                both.get("version"),
                                "attach",
                                true,
                                "keys",
                                true,
                                "showKeys",
                                false));
        var zip = contents(packed);
        assertEquals(List.of("step.png", "1.png", "2.png"), new ArrayList<>(zip.keySet()));
        assertArrayEquals(pixels(complete), pixels(zip.get("2.png")));
        assertTrue(ops.sameAs(read(zip.get("step.png"))));
        var restored = (Map<?, ?>) run("focus", "id", id1).get("focus");
        assertEquals(2, restored.get("cursor"));
        assertTrue(ops.sameAs(parse(restored.get("history"))));
        assertArrayEquals(pixels(partial), pixels(output(map("kind", "single"))));
        assertThrows(Problem.class, () -> output(singleZip)); // stale revision
        run("singleJump", "cursor", 3);
        assertArrayEquals(pixels(complete), pixels(output(map("kind", "single"))));
        run("focus", "id", id2);
        assertEquals(0, api.history.size());
        assertArrayEquals(pixels(second), pixels(output(map("kind", "single"))));
        assertThrows(Problem.class, () -> run("focus", "id", id2 + 99));
        mock("a.png", photo(3));
        assertThrows(Problem.class, () -> run("focus", "id", id1));
        assertThrows(
                IOException.class,
                () ->
                        run(
                                "scan",
                                "workspace",
                                true,
                                "replace",
                                true,
                                "uris",
                                List.of(mock("wrong.png", new byte[6]))));
        assertArrayEquals(pixels(second), pixels(output(map("kind", "single"))));
        mock("a.png", first);
        run("focus", "id", id1);
        assertEquals(3, api.history.cursor);
        var sample =
                run(
                        "scan",
                        "workspace",
                        true,
                        "replace",
                        true,
                        "sample",
                        true,
                        "uris",
                        Collections.emptyList());
        assertEquals(0, api.history.cursor);
        assertNotNull(sample.get("focus"));
        int sid = ids(sample).get(0);
        assertTrue(((byte[]) api.perform("thumb", map("id", sid), QUIET)).length > 100);
        assertThrows(Problem.class, () -> run("focus", "id", id1));
        var added = run("scan", "workspace", true, "uris", List.of(b));
        var sampled =
                run(
                        "prepare",
                        "bucket",
                        "batch",
                        "ids",
                        List.of(sid, ids(added).get(0)),
                        "plan",
                        encode(Plan.plain()));
        assertEquals(2, sampled.get("count"));
        System.out.println(
                "Shared queue 1→2→1: original inputs, ordinal, single ZIP, undo and redo preserved,"
                        + " stale URI and rollback OK");
    }
}
