package org.offline.pixelshuffle;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

/** Standalone pixel regression tests. No Flutter or Android SDK is needed. */
public final class EngineTest {
    private static final String[] SEEDS = {"", "\ufeff  彩色🔆:测试\u2003Ω\u00a0", "abcDEF23"};

    public static void main(String[] args) throws Exception {
        for (PixelEngine.Mode mode : PixelEngine.MODES) {
            if (!PixelEngine.selfTest(mode)) throw new AssertionError(mode);
        }
        int modes = PixelEngine.MODES.length;
        System.out.println(modes + "/" + modes + " embedded tests passed");
        if (args.length == 0) return;

        int cases = 0;
        for (String line : Files.readAllLines(Path.of(args[0]))) {
            verifyVector(line);
            cases += 2;
        }
        if (cases == 0) throw new AssertionError("No reference vectors");
        System.out.println(
                cases
                        + " exact forward/inverse JS checksums and same number of raw round trips"
                        + " passed");
    }

    // The reference implementation used this nonuniform ARGB pattern, including transparency.
    private static int[] pixels(int length) {
        int[] input = new int[length];
        for (int i = 0; i < length; ++i) {
            input[i] =
                    ((i * 19 + 27) << 24)
                            | (((i * 173 + 7) & 255) << 16)
                            | (i & 0xff00)
                            | ((i * 37 ^ (i >>> 15)) & 255);
        }
        return input;
    }

    // TSV columns: width, height, mode index, seed index, rounds, forward hash, reverse hash.
    private static void verifyVector(String line) {
        String[] fields = line.split("\t");
        if (fields.length != 7) throw new AssertionError("Bad vector: " + line);
        int width = Integer.parseInt(fields[0]);
        int height = Integer.parseInt(fields[1]);
        PixelEngine.Mode mode = PixelEngine.MODES[Integer.parseInt(fields[2])];
        String seed = SEEDS[Integer.parseInt(fields[3])];
        int rounds = Integer.parseInt(fields[4]);
        int[] input = pixels(width * height);
        int original = PixelEngine.checksum(input);
        for (int direction = 0; direction < 2; ++direction) {
            boolean reverse = direction == 1;
            int[] result = PixelEngine.process(input, width, height, mode, seed, rounds, reverse);
            String hash = Integer.toHexString(PixelEngine.checksum(result));
            if (!fields[5 + direction].equals(hash)) {
                throw new AssertionError(line + " direction:" + direction + " was:" + hash);
            }
            int[] restored =
                    PixelEngine.process(result, width, height, mode, seed, rounds, !reverse);
            if (!Arrays.equals(input, restored) || PixelEngine.checksum(input) != original) {
                throw new AssertionError("Round trip or source mutation: " + line);
            }
        }
    }
}
