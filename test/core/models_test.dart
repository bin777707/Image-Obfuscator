import 'package:flutter_test/flutter_test.dart';
import 'package:image_shuffle/core/models.dart';

void main() {
  test('Inverse keeps grouped rounds and seed slots but never replays JPG', () {
    const p = Plan([
      Op(id: 'block', rounds: 2),
      Op(format: true),
      Op(id: 'axes', rounds: 5, seed: null, slot: 1),
      Op(id: 'spiral', seed: null, slot: 1, back: true),
      Op(format: false),
    ]);
    expect(p.output, false);
    expect(p.lossy, true);
    expect(p.count, 3);
    final q = Plan.read(p.wire()).inverse();
    expect(q.steps.map((m) => m.id), ['spiral', 'axes', 'block']);
    expect(q.steps.map((m) => m.back), [false, true, true]);
    expect(q.steps.map((m) => m.rounds), [1, 5, 2]);
    expect(q.missing, {1});
    expect(q.filled({1: ' 海 '}).steps.map((m) => m.seed), ['海', '海', '']);
    expect(q.lossy, false);
    expect(p.slice(2, 4).jpg, true);
    expect(p.slice(0, 1).jpg, false);
    final edited = q.reorder(0, 3).drop(1).add(const Op(id: 'zorder'));
    expect(edited.steps.map((m) => m.id), ['axes', 'spiral', 'zorder']);
    expect(q.count, 3);
  });
  test('Queue copy, input ordinals and output numbering stay independent', () {
    final original = QueueOrder([
      for (int i = 1; i <= 11; i++)
        Entry(id: 120 + i, ordinal: i, name: '$i.png'),
    ]);
    final copy = original.copy();
    copy.items[1].checked = false;
    copy.drag(10, 0);
    copy.drag(1, 4);
    expect(copy.selected.take(3), [131, 123, 121]);
    expect(copy.items.first.ordinal, 11);
    copy.original();
    expect(copy.selected.take(2), [121, 123]);
    expect(original.selected.length, 11);
    expect(copy.items.map((e) => e.ordinal), List.generate(11, (i) => i + 1));
  });
  test('All supported modes use stable channel IDs', () {
    expect(titles.length, 12);
    for (final id in titles.keys) {
      final op = Op(id: id, seed: 'A', rounds: 3);
      final restored = Op.read(op.wire());
      expect(restored.title, titles[id]);
      expect(restored.seed, id == 'gilbert' ? '' : 'A');
    }
  });

  test(
    'ZIP names: trim, normalize suffixes, preserve Unicode, reject paths and long UTF-8',
    () {
      expect(ZipName.stem('   漫画 · 02.ZIP.zip  '), '漫画 · 02');
      expect(ZipName.stem('Vol.02 终章'), 'Vol.02 终章');
      expect(ZipName.error(' 海岸 🌊.ZIP '), isNull);
      for (final value in [
        '',
        ' .zip',
        '.',
        '..',
        '.private',
        'a.',
        'a/b',
        r'a\b',
        'a?*',
        'a\n123',
        'x:y',
        '海' * 74,
        'a\u202Etxt',
      ]) {
        expect(ZipName.error(value), isNotNull, reason: value);
      }
      expect(ZipName.error('海' * 73), isNull);
    },
  );
  test(
    'Only one checked row gets focus regardless of rank or unchecked rows',
    () {
      final q = QueueOrder([
        Entry(id: 4, ordinal: 1, name: 'a'),
        Entry(id: 8, ordinal: 2, name: 'b'),
      ]);
      expect(q.focus, isNull);
      q.items.first.checked = false;
      expect(q.focus, 8);
      q.move(1, 0);
      expect(q.focus, 8);
      q.items.first.checked = false;
      expect(q.focus, isNull);
    },
  );
  test('Tap ranks, uncheck + reselect, undo and immutable original order', () {
    final order = QueueOrder([
      for (int i = 1; i <= 5; i++)
        Entry(id: i * 2, ordinal: i, name: 'page.png'),
    ]);
    order.items[1].checked = false;
    final draft = order.copy();
    final ranks = TapOrder()
      ..toggle(6)
      ..toggle(10)
      ..toggle(8)
      ..toggle(10)
      ..toggle(10)
      ..toggle(2)
      ..undo();
    expect(ranks.selected, [6, 8, 10]);
    ranks.toggle(8);
    ranks.toggle(8);
    expect(ranks.selected, [6, 10, 8]);
    ranks.applyTo(draft);
    expect(draft.selected, [6, 10, 8]);
    expect(draft.items.map((e) => e.ordinal), [1, 2, 3, 5, 4]);
    expect(order.selected, [2, 6, 8, 10]);
    draft.original();
    expect(draft.selected, [6, 8, 10]);
    ranks.toggle(10);
    expect(ranks.selected, [6, 8]);
    ranks.undo();
    expect(ranks.selected, [6, 10, 8]);
    ranks.clear();
    expect(ranks.canUndo, false);
    ranks.applyTo(draft);
    expect(draft.selected, isEmpty);
    expect(order.items.map((e) => e.ordinal), [1, 2, 3, 4, 5]);
  });
  test('Natural name action supports long numeric runs and stable ties', () {
    final names = [
      's10b.png',
      'S2B.png',
      'S002b.png',
      'S0a.png',
      's1b.png',
      'S${'3' * 96}.png',
      'S02b.png',
      's2b.png',
    ];
    final order = QueueOrder([
      for (final (i, name) in names.indexed)
        Entry(id: i + 41, ordinal: i + 1, name: name),
    ]);
    order.move(7, 0);
    order.items.last.checked = false;
    order.byName();
    expect(order.items.map((e) => e.ordinal), [4, 5, 2, 3, 7, 8, 1, 6]);
    expect(order.selected, [44, 45, 42, 43, 48, 41, 46]);
    order.original();
    expect(order.items.map((e) => e.name), names);
    final book = Volume(
      'batch',
      {
        'version': 1,
        'count': 2,
        'plan': Plan.empty.wire(),
        'ordinals': [4, 6],
        'skipped': 1,
      },
      inputs: [44, 47, 46],
    );
    expect(book.sourceOf(1), 6);
    expect(book.sourceOf(2), isNull);
    expect(book.sourceOf(-1), isNull);
  });
  test(
    'All 600 selected rows retain unique ranks after reordering and restoring',
    () {
      final q = QueueOrder([
        for (int i = 0; i < 600; i++)
          Entry(id: i + 10, ordinal: i + 1, name: '$i.png'),
      ]);
      final record = TapOrder();
      for (int i = 0; i < 600; i++) {
        record.toggle(10 + (i * 97) % 600);
      }
      record.applyTo(q);
      expect(q.selected, record.selected);
      expect(q.selected.toSet().length, 600);
      q.original();
      expect(q.items.map((e) => e.ordinal), List.generate(600, (i) => i + 1));
    },
  );
}
