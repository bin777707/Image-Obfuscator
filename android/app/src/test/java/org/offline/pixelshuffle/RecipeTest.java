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
import java.nio.file.Files;
import java.util.*;
import java.util.zip.*;

/** Step PNG format, metadata validation and upgrading the old JSON format. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 35, qualifiers = "zh-rCN-w390dp-h844dp-port-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@LooperMode(LooperMode.Mode.PAUSED)
public class RecipeTest extends StudioFixture {
    private static byte[] replaceRecord(byte[] png, String value) throws Exception {
        byte[] body = value.getBytes("UTF-8");
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream data = new DataOutputStream(bytes);
        data.write(png, 0, 33);
        data.writeInt(RecipePng.PREFIX - 41 + body.length);
        data.write(png, 37, RecipePng.PREFIX - 37);
        data.write(body);
        CRC32 crc = new CRC32();
        crc.update(png, 37, RecipePng.PREFIX - 37);
        crc.update(body);
        data.writeInt((int) crc.getValue()); // repair the CRC so that the GCM check must run
        int next = chunkEnd(png) + 4;
        data.write(png, next, png.length - next);
        return bytes.toByteArray();
    }

    private static String legacy(String seed) {
        return "{\"kind\":\"org.offline.pixelshuffle.steps\",\"version\":1,\"initialFormat\":\"PNG\",\"steps\":[{\"algorithm\":\"axes\",\"direction\":\"encode\",\"rounds\":1,\"seedRef\":1}],\"seeds\":["
                + seed
                + "]}";
    }

    @Test
    public void authenticatedBodyAndIndependentPoster() throws Exception {
        String key1 = "实测 / Moon_泪 🌙 #A32";
        String key2 = "长桥_v2_2026";
        Plan ops =
                new Plan(
                        false,
                        List.of(
                                Move.transform(Mode.AXES, false, 2, key1),
                                Move.transform(Mode.PASSWORD, true, 1, key2),
                                Move.transform(Mode.CHANNEL, true, 1, key1)));
        byte[] hidden = chart(ops, true);
        byte[] repeat = chart(ops, true);
        byte[] visible =
                output(map("kind", "chart", "plan", encode(ops), "keys", true, "showKeys", true));
        byte[] omitted =
                output(map("kind", "chart", "plan", encode(ops), "keys", false, "showKeys", true));
        // The same steps and the same key must encrypt differently on every export.
        assertNotEquals(record(repeat), record(hidden));
        for (byte[] data : List.of(hidden, repeat, visible, omitted, chart(plan(""), false))) {
            String text = record(data);
            assertTrue(text.startsWith("PS2:"));
            assertTrue(text.matches("PS2:[A-Za-z0-9+/]+={0,2}"));
            assertFalse(text.contains("\"algorithm\""));
            assertFalse(text.contains("\"seeds\""));
            assertFalse(text.contains("\"steps\""));
            assertFalse(new String(data, "UTF-8").contains(key1));
            byte[] packet = java.util.Base64.getDecoder().decode(text.substring(4));
            String view = new String(packet, "UTF-8");
            assertFalse(view.contains(key1));
            assertFalse(view.contains(key2));
            assertFalse(view.contains("\"seedRef\""));
            assertFalse(view.contains("\"rounds\""));
        }
        assertTrue(ops.sameAs(read(visible)));
        assertTrue(ops.sameAs(read(hidden)));
        assertEquals(0, read(hidden).missing());
        assertEquals(2, read(omitted).missing());
        assertTrue(ops.sameAs(read(omitted).fill(Map.of(1, key1, 2, key2))));
        // Compare actual decoded image pixels, not just the flags sent from Flutter. Replacing
        // values and even the number of DISTINCT keys must not change the hidden poster.
        Plan swapped =
                new Plan(
                        false,
                        List.of(
                                Move.transform(Mode.AXES, false, 2, "other"),
                                Move.transform(Mode.PASSWORD, true, 1, "other"),
                                Move.transform(Mode.CHANNEL, true, 1, "other")));
        assertArrayEquals(pixels(hidden), pixels(chart(swapped, true)));
        assertArrayEquals(pixels(hidden), pixels(repeat));
        assertFalse(Arrays.equals(pixels(hidden), pixels(visible)));
        assertFalse(Arrays.equals(pixels(visible), pixels(omitted)));
        store("hidden.png", hidden);
        store("omitted.png", omitted);
        store("visible.png", visible);
        var uri = mock("随意命名.png", hidden);
        var scan = run("scan", "workspace", true, "uris", List.of(uri), "bucket", "batch");
        assertEquals(true, scan.get("onlyChart"));
        assertTrue(ops.sameAs(parse(scan.get("plan"))));
        var equal =
                run(
                        "scan",
                        "bucket",
                        "read",
                        "uris",
                        List.of(uri, mock("不同密文.png", repeat), mock("same.png", photo(2))));
        assertEquals(false, equal.get("conflict"));
        assertEquals(1, ids(equal).size());
        assertTrue(ops.sameAs(parse(equal.get("plan"))));
        // A new application session must recover the recipe without old in-memory state or keys.
        try (Workbench fresh = new Workbench(ctx)) {
            assertTrue(ops.sameAs(parse(fresh.perform("chart", map("uri", uri), QUIET))));
        }
        System.out.println(
                "PS2 random IV; no clear JSON/seeds; hidden pixels identical for different keys;"
                        + " visible / omitted; independent reader OK");
    }

    @Test
    public void validCrcTamperingRejectedInPngAndArchive() throws Exception {
        byte[] chart = chart(plan("荔枝盐汽水"), true);
        String text = record(chart);
        String payload = text.substring(4);
        for (int position :
                new int[] {0, 12, java.util.Base64.getDecoder().decode(payload).length - 1}) {
            byte[] packet = java.util.Base64.getDecoder().decode(payload);
            packet[position] ^= 0x12;
            String changed = "PS2:" + java.util.Base64.getEncoder().encodeToString(packet);
            byte[] forged = replaceRecord(chart, changed);
            assertArrayEquals(pixels(chart), pixels(forged));
            Problem error = assertThrows(Problem.class, () -> read(forged));
            assertTrue(error.getMessage().contains("校验失败"));
            assertThrows(
                    Problem.class,
                    () ->
                            run(
                                    "scan",
                                    "bucket",
                                    "read",
                                    "uris",
                                    List.of(
                                            mock(
                                                    "corrupt.zip",
                                                    zip(
                                                            Map.of(
                                                                    "guide.png",
                                                                    forged,
                                                                    "1.png",
                                                                    photo(1)))))));
            assertThrows(
                    Problem.class,
                    () ->
                            run(
                                    "scan",
                                    "workspace",
                                    true,
                                    "bucket",
                                    "batch",
                                    "uris",
                                    List.of(mock("corrupt.png", forged), mock("2.png", photo(2)))));
        }
        for (String bad :
                List.of(
                        "PS3:" + payload,
                        "PS2:",
                        text.substring(0, text.length() - 2),
                        text + "\n",
                        "PS2:" + legacy("null"),
                        "PS2:" + "A".repeat(StepEnvelope.LIMIT),
                        legacy("null").replace("axes", "unknown"))) {
            assertThrows(Problem.class, () -> read(replaceRecord(chart, bad)));
        }
        // Reject a second copy of the tagged chunk even if both have valid CRCs.
        int end = chunkEnd(chart) + 4;
        ByteArrayOutputStream dupe = new ByteArrayOutputStream();
        dupe.write(chart, 0, end);
        dupe.write(chart, 33, chart.length - 33);
        assertThrows(Problem.class, () -> read(dupe.toByteArray()));
        assertThrows(Problem.class, () -> StepEnvelope.seal("a".repeat(RecipePng.MAX_JSON + 1)));
        String maximum = "b".repeat(RecipePng.MAX_JSON);
        assertEquals(maximum, StepEnvelope.open(new String(StepEnvelope.seal(maximum), "UTF-8")));
        System.out.println(
                "GCM nonce, ciphertext and tag edits with repaired CRCs rejected"
                        + " (direct/ZIP/mixed). Duplicate, size and format guards OK");
    }

    @Test
    public void v1ImportAndExplicitUpgrade() throws Exception {
        byte[] image = chart(plan(""), false);
        byte[] v1 = replaceRecord(image, legacy("\"oldKey\""));
        var p = Plan.one(false, Move.transform(Mode.AXES, false, 1, "oldKey"));
        assertTrue(p.sameAs(parse(run("chart", "uri", mock("steps.png", v1)))));
        byte[] masked = replaceRecord(image, legacy("null"));
        assertEquals(1, read(masked).missing());
        String first = mock("pages.zip", zip(Map.of("steps.png", v1, "0001.png", photo(1))));
        var scan = run("scan", "bucket", "read", "uris", List.of(first));
        assertEquals(1, ids(scan).size());
        assertTrue(p.sameAs(parse(scan.get("plan"))));
        byte[] again = chart(parse(scan.get("plan")), true);
        assertTrue(record(again).startsWith("PS2:"));
        assertFalse(record(again).contains("oldKey"));
        assertTrue(read(again).sameAs(p));
        File fixture = new File(System.getProperty("test.v2", "../test_data/v2.zip"));
        if (fixture.exists()) {
            var old = Files.readAllBytes(fixture.toPath());
            assertTrue(record(contents(old).get("step.png")).trim().startsWith("{"));
            var oldScan = run("scan", "bucket", "read", "uris", List.of(mock("old-v2.zip", old)));
            assertEquals(4, ids(oldScan).size());
            assertTrue(parse(oldScan.get("plan")).sameAs(plan("")));
            var current =
                    run(
                            "prepare",
                            "bucket",
                            "read",
                            "ids",
                            ids(oldScan),
                            "plan",
                            encode(parse(oldScan.get("plan")).inverse()));
            for (int i = 0; i < 4; i++) {
                byte[] page =
                        output(
                                map(
                                        "kind",
                                        "page",
                                        "bucket",
                                        "read",
                                        "version",
                                        current.get("version"),
                                        "index",
                                        i));
                assertTrue(pixels(page).length > 100000);
            }
            System.out.println(
                    "Verified actual 2.0.0 demo: unencrypted v1 metadata, four PNG pages decoded");
        }
    }
}
