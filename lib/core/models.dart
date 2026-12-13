import 'dart:convert';
import 'dart:typed_data';

typedef Wire = Map<dynamic, dynamic>;
const titles = <String, String>{
  'gilbert': 'Gilbert 曲线',
  'snake': '蛇形扫描',
  'zorder': 'Z-order 曲线',
  'spiral': '螺旋扫描',
  'diagonal': '对角线折返',
  'block': '分块打乱',
  'axes': '行列置换',
  'shear': '双向错切',
  'channel': 'RGB 通道混淆',
  'password': '密码像素打乱',
  'light': '轻度混淆',
  'strong': '强混合混淆',
};
String pad(int n) => n.toString().padLeft(2, '0');

/// The bridge uses a null seed to mean deliberately omitted. An empty seed is a valid value.
class Op {
  const Op({
    this.id = 'gilbert',
    this.rounds = 1,
    this.back = false,
    this.seed = '',
    this.slot = 0,
    this.format,
  });
  final String id;
  final int rounds, slot;
  final bool back;
  final String? seed;
  final bool? format;
  bool get action => format == null;
  String get title => action ? titles[id]! : '切换到 ${format! ? 'JPG' : 'PNG'}';
  String get direction => back ? '解混淆' : '混淆';
  bool get keyed =>
      action && id != 'gilbert' && (seed == null || seed!.isNotEmpty);
  String get detail => !action
      ? (format! ? '有损压缩 95%' : '无损格式')
      : '$direction · $rounds 轮${seed == null
            ? ' · 种子 $slot 待填'
            : keyed
            ? ' · 已设种子'
            : ''}';
  Op change({int? rounds, bool? back, String? seed}) => Op(
    id: id,
    rounds: rounds ?? this.rounds,
    back: back ?? this.back,
    seed: seed ?? this.seed,
    slot: seed == null ? slot : 0,
    format: format,
  );
  factory Op.read(Wire d) => d.containsKey('format')
      ? Op(format: d['format'] as bool)
      : Op(
          id: d['id'],
          rounds: d['rounds'],
          back: d['back'],
          seed: d['seed'],
          slot: d['slot'] ?? 0,
        );
  Wire wire() => action
      ? {
          'id': id,
          'rounds': rounds,
          'back': back,
          'seed': id == 'gilbert' ? '' : seed,
          'slot': slot,
        }
      : {'format': format};
}

class Plan {
  const Plan(this.steps, {this.jpg = false});
  static const empty = Plan([]), start = Plan([Op()]);
  final List<Op> steps;
  final bool jpg;
  bool get output => steps.fold(jpg, (bool v, s) => s.format ?? v);
  bool get lossy => jpg || steps.any((s) => s.format == true);
  bool get keyed => steps.any((s) => s.keyed);
  int get count => steps.where((s) => s.action).length;
  Set<int> get missing => {
    for (final op in steps)
      if (op.seed == null) op.slot,
  };
  Plan filled(Map<int, String> keys) => Plan([
    for (final op in steps)
      op.seed == null ? op.change(seed: keys[op.slot]!.trim()) : op,
  ], jpg: jpg);
  Plan inverse() => Plan([
    for (final op in steps.reversed)
      if (op.action) op.change(back: !op.back),
  ]);
  Plan slice(int from, [int? end]) => Plan(
    steps.sublist(from, end),
    jpg: steps.take(from).fold(jpg, (prev, s) => s.format ?? prev),
  );
  Plan update(List<Op> next) => Plan(List.unmodifiable(next), jpg: jpg);
  Plan edit(int i, Op op) => update([...steps]..[i] = op);
  Plan add(Op op) => update([...steps, op]);
  Plan drop(int i) => update([...steps]..removeAt(i));
  Plan reorder(int i, int destination) {
    final copy = [...steps];
    final op = copy.removeAt(i);
    copy.insert(i < destination ? destination - 1 : destination, op);
    return update(copy);
  }

  Plan asFormat(bool value) {
    if (value == output) return this;
    if (steps.every((s) => s.action)) return Plan(steps, jpg: value);
    return add(Op(format: value));
  }

  factory Plan.read(Wire d) =>
      Plan([for (final m in d['moves']) Op.read(m)], jpg: d['jpg']);
  Wire wire() => {
    'jpg': jpg,
    'moves': [for (final op in steps) op.wire()],
  };
}

class Photo {
  Photo(Wire d)
    : image = d['image'],
      w = d['w'],
      h = d['h'],
      scaled = d['resized'] == true;
  final Uint8List image;
  final int w, h;
  final bool scaled;
  double get ratio => w / h;
  String get size => '$w × $h${scaled ? ' · 已缩小' : ''}';
}

class Single extends Photo {
  Single(Wire d)
    : log = Plan.read(d['history']),
      cursor = d['cursor'],
      revision = d['revision'],
      jpg = d['jpg'],
      super(d);
  final Plan log;
  final bool jpg;
  final int cursor, revision;
  Plan get applied => log.slice(0, cursor);
}

class Entry {
  Entry({
    required this.id,
    required this.ordinal,
    required this.name,
    this.zip = false,
    this.checked = true,
  });
  factory Entry.read(Wire m) =>
      Entry(id: m['id'], ordinal: m['ordinal'], name: m['name'], zip: m['zip']);
  final int id, ordinal;
  final String name;
  final bool zip;
  bool checked;
  Entry clone() =>
      Entry(id: id, ordinal: ordinal, name: name, zip: zip, checked: checked);
}

/// Immutable import ordinals and stable native ids are independent of the current output position.
class QueueOrder {
  QueueOrder([List<Entry>? items]) : items = items ?? [];
  final List<Entry> items;
  List<int> get selected => [
    for (final e in items)
      if (e.checked) e.id,
  ];
  int? get focus => selected.singleOrNull;
  QueueOrder copy() => QueueOrder(items.map((e) => e.clone()).toList());
  void original() => items.sort((a, b) => a.ordinal.compareTo(b.ordinal));
  // Sorting by name is explicit: keep the provider/import chronology as the default. Match
  // ZIP page ordering (2 < 10) even for very long digit runs. Equal names use import order.
  void byName() {
    final keys = {for (final e in items) e.id: e.name.toLowerCase()};
    items.sort((a, b) {
      final cmp = _natural(keys[a.id]!, keys[b.id]!);
      return cmp != 0 ? cmp : a.ordinal.compareTo(b.ordinal);
    });
  }

  static int _natural(String a, String b) {
    bool digit(int v) => v >= 48 && v <= 57;
    int i = 0, j = 0;
    while (i < a.length && j < b.length) {
      final x = a.codeUnitAt(i), y = b.codeUnitAt(j);
      if (digit(x) && digit(y)) {
        while (i < a.length && a.codeUnitAt(i) == 48) {
          i++;
        }
        while (j < b.length && b.codeUnitAt(j) == 48) {
          j++;
        }
        int ax = i, by = j;
        while (i < a.length && digit(a.codeUnitAt(i))) {
          i++;
        }
        while (j < b.length && digit(b.codeUnitAt(j))) {
          j++;
        }
        final delta = (i - ax) - (j - by);
        if (delta != 0) return delta;
        while (ax < i) {
          final d = a.codeUnitAt(ax++) - b.codeUnitAt(by++);
          if (d != 0) return d;
        }
      } else {
        if (x != y) return x - y;
        i++;
        j++;
      }
    }
    return (a.length - i) - (b.length - j);
  }

  void move(int oldIndex, int newIndex) {
    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);
  }

  void drag(int oldIndex, int insertion) =>
      move(oldIndex, insertion > oldIndex ? insertion - 1 : insertion);
}

/// Some file providers return a directory sort instead of a tap history. Capture taps locally
/// without moving a row under the user's finger. The owner is an uncommitted Organizer route.
class TapOrder {
  final _ids = <int>[];
  // A separate, bounded history is needed for undoing a retraction in the middle.
  final _undo = <(int, int)>[];
  bool get canUndo => _undo.isNotEmpty;
  List<int> get selected => List.unmodifiable(_ids);
  void toggle(int id) {
    final previous = _ids.indexOf(id);
    if (_undo.length == 600) _undo.removeAt(0);
    _undo.add((id, previous));
    if (previous < 0) {
      _ids.add(id);
    } else {
      _ids.removeAt(previous);
    }
  }

  void undo() {
    if (!canUndo) return;
    final (id, previous) = _undo.removeLast();
    if (previous < 0) {
      _ids.removeLast();
    } else {
      _ids.insert(previous, id);
    }
  }

  void clear() {
    _ids.clear();
    _undo.clear();
  }

  void applyTo(QueueOrder order) {
    final byId = {for (final row in order.items) row.id: row};
    final ranked = [
      for (final id in _ids)
        if (byId.containsKey(id)) byId[id]!,
    ];
    // Only reorder the selected slots; unchecked images retain their places in the queue.
    final chosen = _ids.toSet();
    int rank = 0;
    for (int i = 0; i < order.items.length; i++) {
      final row = order.items[i];
      row.checked = chosen.contains(row.id);
      if (row.checked) order.items[i] = ranked[rank++];
    }
  }
}

class Volume {
  Volume(this.bucket, Wire d, {this.inputs = const []})
    : ordinals = List<int>.unmodifiable(d['ordinals'] ?? const <int>[]),
      version = d['version'],
      count = d['count'],
      plan = Plan.read(d['plan']),
      skipped = d['skipped'] ?? 0,
      scaled = d['scaled'] ?? 0 {
    for (final List<dynamic> dim in d['sizes'] ?? [])
      ratios[ratios.length] = (dim.first as int) / (dim.last as int);
  }
  Volume.single(Single image)
    : bucket = 'single',
      count = 1,
      version = image.revision,
      plan = image.applied,
      inputs = const [],
      ordinals = const [],
      skipped = 0,
      scaled = image.scaled ? 1 : 0;
  final String bucket;
  // inputs is the ordered request for repeat processing. ordinals only includes successful
  // output pages in actual display/ZIP order, so a skipped file cannot shift source labels.
  final List<int> inputs, ordinals;
  int? sourceOf(int page) =>
      page >= 0 && page < ordinals.length ? ordinals[page] : null;
  String zipName = ZipName.initial;
  final int version, count, skipped, scaled;
  final Plan plan;
  final Map<int, double> ratios = {};
  int index = 0;
  Wire get ref => {'bucket': bucket, 'version': version};
}

/// The document provider receives one filename, never a directory. The names of pages inside the
/// ZIP are entirely independent of the outer document title.
abstract final class ZipName {
  static const initial = '图片合集';
  static final _invalid = RegExp(
    r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069/\\:*?"<>|]',
  );

  static String stem(String input) {
    var text = input.trim();
    while (text.length >= 4 &&
        text.substring(text.length - 4).toLowerCase() == '.zip') {
      text = text.substring(0, text.length - 4).trimRight();
    }
    return text;
  }

  static String? error(String raw) {
    final text = stem(raw);
    if (text.isEmpty) return '请输入压缩包名称';
    if (text.startsWith('.') || text.endsWith('.')) return '名称不能以点号开头或结尾';
    if (_invalid.hasMatch(text)) return '名称中不能包含斜线、冒号等特殊字符';
    if (utf8.encode(text).length > 220) return '名称太长，请缩短后再试';
    return null;
  }
}
