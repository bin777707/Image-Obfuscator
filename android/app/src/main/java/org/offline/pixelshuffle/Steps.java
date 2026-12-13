package org.offline.pixelshuffle;

import org.offline.pixelshuffle.Pictures.Frame;
import org.offline.pixelshuffle.Pictures.Operation;
import org.offline.pixelshuffle.PixelEngine.Mode;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** A process-local history of commands, not a pile of full-size snapshots. */
final class Steps {
    static final class Problem extends IOException {
        Problem(String message) {
            super(message);
        }
    }

    interface Progress {
        void status(String s);
    }

    static final Progress QUIET = s -> {};

    static final class Move {
        final Mode mode; // null is a file-format change, never a magic algorithm id
        final boolean back, jpg;
        final int rounds;
        final String key; // null = a missing value. Empty is a real seed and must stay empty.
        final int slot;

        private Move(Mode mode, boolean back, int rounds, String key, boolean jpg, int slot) {
            this.mode = mode;
            this.back = back;
            this.rounds = rounds;
            this.key = mode == Mode.GILBERT ? "" : key == null ? null : PixelEngine.clean(key);
            this.jpg = jpg;
            this.slot = slot;
        }

        static Move from(Operation op) {
            return transform(op.mode, op.back, op.rounds, op.seed);
        }

        static Move transform(Mode m, boolean back, int rounds, String key) {
            if (m == null || rounds < 1 || rounds > 5) throw new IllegalArgumentException();
            return new Move(m, back, rounds, key, false, 0);
        }

        static Move format(boolean jpg) {
            return new Move(null, false, 0, "", jpg, 0);
        }

        Move missing(int id) {
            return new Move(mode, back, rounds, null, false, id);
        }

        Move invert() {
            return new Move(mode, !back, rounds, key, false, slot);
        }

        boolean keyed() {
            return key == null || !key.isEmpty();
        }

        String direction() {
            return back ? "解混淆" : "混淆";
        }

        String name() {
            return mode == null ? "输出格式 · " + type(jpg) : mode.title;
        }

        String detail() {
            if (mode == null) return jpg ? "有损压缩 · JPG 95%" : "无损输出";
            return direction()
                    + "  ·  "
                    + rounds
                    + " 轮"
                    + (key == null ? "  ·  缺少种子 " + slot : key.isEmpty() ? "" : "  ·  已设种子");
        }

        Frame apply(Frame in) throws IOException {
            PixelEngine.active();
            if (mode == null) return in.jpg == jpg ? in : in.format(jpg);
            if (key == null) throw new Problem("请补全步骤图所需的种子。");
            return new Operation(in, mode, key, rounds, back).result();
        }
    }

    static String type(boolean jpg) {
        return jpg ? "JPG" : "PNG";
    }

    static String num(int n) {
        return n < 10 ? "0" + n : String.valueOf(n);
    }

    static final class Plan {
        final boolean startJpg;
        final List<Move> list;

        Plan(boolean start, List<Move> moves) {
            startJpg = start;
            list = Collections.unmodifiableList(new ArrayList<>(moves));
        }

        static Plan one(boolean jpg, Move op) {
            return new Plan(jpg, Collections.singletonList(op));
        }

        static Plan plain() {
            return new Plan(false, Collections.emptyList());
        }

        boolean lossy() {
            if (startJpg) return true;
            for (Move m : list) if (m.mode == null && m.jpg) return true;
            return false;
        }

        int operations() {
            int n = 0;
            for (Move m : list) if (m.mode != null) n++;
            return n;
        }

        boolean hasKeys() {
            for (Move m : list) if (m.keyed()) return true;
            return false;
        }

        boolean sameAs(Plan other) {
            if (startJpg != other.startJpg || list.size() != other.list.size()) return false;
            for (int i = 0; i < list.size(); ++i) {
                Move a = list.get(i), b = other.list.get(i);
                if (a.mode != b.mode
                        || a.back != b.back
                        || a.jpg != b.jpg
                        || a.rounds != b.rounds
                        || a.slot != b.slot
                        || !java.util.Objects.equals(a.key, b.key)) return false;
            }
            return true;
        }

        int missing() {
            int n = 0;
            for (Move m : list) if (m.key == null) n = Math.max(n, m.slot);
            return n;
        }

        Plan fill(Map<Integer, String> values) throws Problem {
            List<Move> copy = new ArrayList<>();
            for (Move m : list) {
                if (m.key != null) copy.add(m);
                else {
                    String k = PixelEngine.clean(values.get(m.slot));
                    if (k.isEmpty()) throw new Problem("请填写种子 " + m.slot + "。");
                    copy.add(Move.transform(m.mode, m.back, m.rounds, k));
                }
            }
            return new Plan(startJpg, copy);
        }

        Map<String, Integer> slots() {
            Map<String, Integer> ids = new LinkedHashMap<>();
            for (Move m : list)
                if (m.key != null && !m.key.isEmpty() && !ids.containsKey(m.key))
                    ids.put(m.key, ids.size() + 1);
            return ids;
        }

        // A JPEG conversion cannot be inverted. Never re-compress between inverse operations.
        Plan inverse() {
            List<Move> reversed = new ArrayList<>();
            for (int i = list.size() - 1; i >= 0; i--) {
                Move m = list.get(i);
                if (m.mode != null) reversed.add(m.invert());
            }
            return new Plan(false, reversed);
        }

        boolean formatAt(int end) {
            boolean jpg = startJpg;
            for (int i = 0; i < end; i++) if (list.get(i).mode == null) jpg = list.get(i).jpg;
            return jpg;
        }

        Plan part(int from, int to) {
            return new Plan(formatAt(from), list.subList(from, to));
        }

        Plan plus(Move step) {
            List<Move> copy = new ArrayList<>(list);
            copy.add(step);
            return new Plan(startJpg, copy);
        }

        List<Move> commandsAfter(boolean jpg) {
            List<Move> copy = new ArrayList<>();
            if (jpg != startJpg) copy.add(Move.format(startJpg));
            copy.addAll(list);
            return copy;
        }

        Frame run(Frame input, Progress progress) throws IOException {
            Frame f = input.jpg == startJpg ? input : input.format(startJpg);
            for (int i = 0; i < list.size(); ++i) {
                Move m = list.get(i);
                progress.status("步骤 " + (i + 1) + " / " + list.size() + "\n" + m.name());
                f = m.apply(f);
            }
            return f;
        }

        Frame replay(Pictures.Source src, Progress progress) throws IOException {
            return run(Frame.original(src, startJpg, true), progress);
        }
    }

    private boolean initialJpg;
    private final ArrayList<Move> log = new ArrayList<>();
    int cursor, revision;

    int size() {
        return log.size();
    }

    Move get(int index) {
        return log.get(index);
    }

    Plan to(int count) {
        return new Plan(initialJpg, log.subList(0, count));
    }

    Plan current() {
        return to(cursor);
    }

    void begin(boolean jpg) {
        log.clear();
        cursor = 0;
        initialJpg = jpg;
        revision++;
    }

    void jump(int n) {
        if (n < 0 || n > size()) throw new IllegalArgumentException();
        cursor = n;
        revision++;
    }

    void append(Move m) {
        append(Collections.singletonList(m));
    }

    void append(List<Move> moves) {
        if (moves.isEmpty()) return;
        if (cursor < size()) log.subList(cursor, size()).clear();
        log.addAll(moves);
        cursor = size();
        revision++;
    }
}
