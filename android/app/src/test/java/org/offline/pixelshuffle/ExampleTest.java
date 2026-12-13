package org.offline.pixelshuffle;

import static org.junit.Assert.*;
import static org.offline.pixelshuffle.Steps.*;
import static org.offline.pixelshuffle.Workbench.*;

import org.junit.*;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.*;

import java.io.*;
import java.nio.file.Files;
import java.util.*;

/** Real reference archives, including the two-page example shipped in this repository. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 35, qualifiers = "zh-rCN-w390dp-h844dp-port-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@LooperMode(LooperMode.Mode.PAUSED)
public class ExampleTest extends StudioFixture {
    @Test
    public void olderZipAndExample() throws Exception {
        File old = new File(System.getProperty("test.demo", "../test_data/legacy.zip"));
        if (!old.exists()) {
            LinkedHashMap<String, byte[]> input = new LinkedHashMap<>();
            input.put("steps.png", chart(plan(""), false));
            for (int i = 0; i < 4; i++) input.put("000" + (i + 1) + ".png", photo(i));
            old = File.createTempFile("legacy-", ".zip");
            Files.write(old.toPath(), zip(input));
            old.deleteOnExit();
        }
        var s =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "uris",
                        List.of(mock("legacy.zip", Files.readAllBytes(old.toPath()))));
        assertEquals(4, ids(s).size());
        var b =
                run(
                        "prepare",
                        "bucket",
                        "read",
                        "plan",
                        encode(parse(s.get("plan")).inverse()),
                        "ids",
                        ids(s));
        List<String> originals = new ArrayList<>();
        List<byte[]> raw = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            byte[] data =
                    (byte[])
                            run(
                                            "page",
                                            "bucket",
                                            "read",
                                            "version",
                                            b.get("version"),
                                            "index",
                                            i,
                                            "large",
                                            true)
                                    .get("image");
            store("lake" + i + ".png", data);
            raw.add(data);
            originals.add(mock("lake-" + (i + 1) + ".png", data));
        }
        var batch = run("scan", "bucket", "batch", "uris", originals);
        var order = ids(batch);
        Collections.swap(order, 1, 2);
        Plan demo = plan("云岬 · 暮光");
        var made = run("prepare", "bucket", "batch", "plan", encode(demo), "ids", order);
        byte[] out =
                output(
                        map(
                                "kind",
                                "zip",
                                "bucket",
                                "batch",
                                "version",
                                made.get("version"),
                                "attach",
                                true,
                                "keys",
                                true,
                                "showKeys",
                                false));
        var entries = contents(out);
        assertEquals(
                List.of("step.png", "1.png", "2.png", "3.png", "4.png"),
                new ArrayList<>(entries.keySet()));
        assertTrue(record(entries.get("step.png")).startsWith("PS2:"));
        assertTrue(demo.sameAs(read(entries.get("step.png"))));
        assertFalse(new String(entries.get("step.png"), "UTF-8").contains("云岬 · 暮光"));
        var decoded = run("scan", "bucket", "read", "uris", List.of(mock("new.cbz", out)));
        var check =
                run(
                        "prepare",
                        "bucket",
                        "read",
                        "ids",
                        ids(decoded),
                        "plan",
                        encode(parse(decoded.get("plan")).inverse()));
        int i = 0;
        for (int original : new int[] {0, 2, 1, 3}) {
            byte[] restored =
                    output(
                            map(
                                    "kind",
                                    "page",
                                    "bucket",
                                    "read",
                                    "version",
                                    check.get("version"),
                                    "index",
                                    i++));
            assertArrayEquals(pixels(raw.get(original)), pixels(restored));
        }
        store("example.zip", out);
        store("step.png", entries.get("step.png"));
        store("mixed.png", entries.get("1.png"));
        System.out.println(
                "Legacy steps.png + 0001.png -> PS2 ZIP (seed embedded/hidden) -> 4/4 exact PNG"
                        + " pages, reordered, small read-only demo OK");
    }

    /**
     * Written once by the release builder, not generated in this test run. Detect accidental key
     * rotation or incompatible changes that a writer-to-current-reader round trip would miss.
     */
    @Test
    public void readPublishedEncryptedGuideAndOptionalBook() throws Exception {
        byte[] chart = Files.readAllBytes(new File("../../docs/example-steps.png").toPath());
        var instructions = parse(run("chart", "uri", mock("published.png", chart)));
        assertEquals(0, instructions.missing());
        assertTrue(plan("云岬 · 暮光").sameAs(instructions));
        assertTrue(record(chart).startsWith("PS2:"));
        File release = new File(System.getProperty("test.published", "../test_data/v21.zip"));
        if (!release.isFile()) return;
        assertRestoredPages(
                "海岬.cbz",
                Files.readAllBytes(release.toPath()),
                chart,
                instructions,
                List.of(
                        "80b6b84dde6242663588f40718c72bfdf339b2307cdd5029ccec336ad2757ba9",
                        "44dfafbda99ed4c49d3eea2418f5dac08bd3818995c9ca991ed1a95311effeda",
                        "ad8f25d0002461a50907822d2badcf17ab497a6a11cd5278f704ba5e2d17bd78",
                        "470433e20058e552303d21cf2a47c3ebcdc4ef84bfea2b093499406373e1d253"));
    }

    @Test
    public void quickstartRestoresCapeAndLakeWithoutASeedPrompt() throws Exception {
        File example = new File("../../examples/quickstart.zip");
        byte[] chart = Files.readAllBytes(new File("../../docs/example-steps.png").toPath());
        var instructions = read(chart);
        assertEquals(0, instructions.missing());
        assertRestoredPages(
                example.getName(),
                Files.readAllBytes(example.toPath()),
                chart,
                instructions,
                List.of(
                        "02e6ea1ed0d7734befe7e11d47ed7ef2fb34a41df46229b20d86c9e04d4225c5",
                        "375e5010667e5d1be2baa49fb6fbeaf368d20a0144d342b860a8c667dcab8963"));
    }

    // Hash decoded A,R,G,B bytes in page order. This deliberately ignores encoder choices,
    // file timestamps and the random nonce used to seal a newly exported guide.
    private void assertRestoredPages(
            String fileName, byte[] archive, byte[] chart, Plan instructions, List<String> hashes)
            throws Exception {
        var items = contents(archive);
        assertArrayEquals(chart, items.get("step.png"));
        var expected = new ArrayList<String>();
        expected.add("step.png");
        for (int i = 1; i <= hashes.size(); ++i) expected.add(i + ".png");
        assertEquals(expected, new ArrayList<>(items.keySet()));
        var scan = run("scan", "bucket", "read", "uris", List.of(mock(fileName, archive)));
        assertTrue(instructions.sameAs(parse(scan.get("plan"))));
        var book =
                run(
                        "prepare",
                        "bucket",
                        "read",
                        "ids",
                        ids(scan),
                        "plan",
                        encode(instructions.inverse()));
        assertEquals(hashes.size(), book.get("count"));
        for (int i = 0; i < hashes.size(); ++i) {
            byte[] page =
                    output(
                            map(
                                    "kind",
                                    "page",
                                    "bucket",
                                    "read",
                                    "version",
                                    book.get("version"),
                                    "index",
                                    i));
            int[] actual = pixels(page);
            var raw = java.nio.ByteBuffer.allocate(actual.length * 4);
            raw.asIntBuffer().put(actual);
            byte[] digest = java.security.MessageDigest.getInstance("SHA-256").digest(raw.array());
            assertEquals(hashes.get(i), java.util.HexFormat.of().formatHex(digest));
        }
        System.out.println(fileName + ": " + hashes.size() + " decoded ARGB digests matched");
    }
}
