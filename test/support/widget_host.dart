part of '../studio_test.dart';

// This fixture only simulates the platform channel. Native tests in android/app/src/test cover real pixels and ZIP streams.
final samples = <String, Uint8List>{};
const actions = Plan([
  Op(id: 'block'),
  Op(id: 'axes', rounds: 2),
  Op(id: 'channel', back: true),
]);
const masked = Plan([
  Op(id: 'shear', seed: null, slot: 1),
  Op(id: 'zorder', rounds: 3, seed: null, slot: 1),
]);
final folder = Platform.environment['TEST_SHOTS'];
Future<void> assets() async {
  final fonts = Platform.environment['TEST_FONTS'];
  if (fonts != null) {
    final loader = FontLoader('Roboto');
    for (final f in ['Regular', 'Bold']) {
      loader.addFont(
        File('$fonts/$f.otf').readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
  }
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  for (final id in [
    ...titles.keys,
    'mixed',
    'lake0',
    'lake1',
    'lake2',
    'lake3',
  ]) {
    final f = File('android/app/build/samples/$id.png');
    samples[id] = f.existsSync()
        ? f.readAsBytesSync()
        : File('assets/lake.webp').readAsBytesSync();
  }
}

class Host {
  Host({NoticeLibrary? notices}) : store = Studio(notices: notices);
  final Studio store;
  Completer<void>? scanPaused;
  final sequence = <int, int>{};
  final calls = <MethodCall>[];
  Plan? archive = actions;
  Plan chart = actions;
  Plan log = Plan.empty;
  int cursor = 0, rev = 0, ordinal = 0, serial = 0;
  int count = 4;
  bool onlyChart = false, conflict = false, failFocus = false;
  int? selected;
  final edits = <int, (Plan, int)>{};
  Wire snapshot() => {
    ...photo(cursor == 0 ? 'lake0' : 'mixed'),
    'jpg': log.slice(0, cursor).output,
    'history': log.wire(),
    'cursor': cursor,
    'revision': ++rev,
  };
  Wire? focus(int? id, bool jpg) {
    if (failFocus) throw PlatformException(code: 'input', message: '无法读取选中的图片');
    if (selected != null) edits[selected!] = (log, cursor);
    selected = id;
    if (id == null) return null;
    final record = edits[id];
    log = record?.$1 ?? Plan([], jpg: jpg);
    cursor = record?.$2 ?? 0;
    return snapshot();
  }

  Wire? initial;
  final root = GlobalKey();
  final saves = <Wire>[];
  final plans = <Plan>[];
  final ids = <List<int>>[];
  List<String> files = ['one', 'two', 'three', 'four'];
  Map<String, dynamic> photo(String id) {
    final pair = switch (id) {
      'lake1' => (715, 500),
      'lake2' => (772, 397),
      'lake3' => (530, 720),
      _ => (800, 400),
    };
    return {'w': pair.$1, 'h': pair.$2, 'resized': false, 'image': samples[id]};
  }

  Future<dynamic> call(MethodCall c) async {
    calls.add(c);
    final a = c.arguments as Wire? ?? <dynamic, dynamic>{};
    final read = a['bucket'] == 'read';
    switch (c.method) {
      case 'initial':
        return initial;
      case 'catalog':
        return [
          for (final m in titles.keys)
            {
              'id': m,
              'image': samples[m],
              'hint': m == 'axes'
                  ? '分别打乱整行和整列的次序。'
                  : m == 'block'
                  ? '重排完整的 32 × 32 像素块，保留不足一块的边缘。'
                  : '用同一输入预览当前算法。',
            },
        ];
      case 'selfTest':
        return 12;
      case 'singleOpen':
      case 'singleJump':
      case 'singleRun':
        if (c.method == 'singleOpen') {
          cursor = 0;
          log = Plan([], jpg: a['jpg'] == true);
        }
        if (c.method == 'singleJump') cursor = a['cursor'];
        if (c.method == 'singleRun') {
          final p = Plan.read(a['plan']);
          plans.add(p);
          log = log.update([
            ...log.steps.take(cursor),
            if (log.slice(0, cursor).output != p.jpg) Op(format: p.jpg),
            ...p.steps,
          ]);
          cursor = log.steps.length;
        }
        return snapshot();
      case 'focus':
        return {'focus': focus(a['id'], a['jpg'])};
      case 'singleView':
        return photo(
          a['plan'] == null ? 'lake0' : Plan.read(a['plan']).steps.first.id,
        );
      case 'chart':
        return chart.wire();
      case 'pick':
      case 'paste':
        return a['kind'] == 'chart'
            ? ['step.png']
            : a['kind'] == 'zip'
            ? ['book.zip']
            : files;
      case 'scan':
        if (scanPaused != null) {
          final current = scanPaused!;
          scanPaused = null;
          await current.future;
        }
        if (!read && onlyChart)
          return {'onlyChart': true, 'plan': chart.wire()};
        if (!read && a['replace'] == true) {
          ordinal = 0;
          edits.clear();
          selected = null;
        }
        final amount = a['archive'] == true
            ? count
            : a['sample'] == true
            ? 1
            : (a['uris'] as List).length;
        final single =
            !read &&
            (a['replace'] == true ||
                a['emptySelection'] == true ||
                ordinal == 0) &&
            amount == 1;
        final rows = [
          for (int i = 0; i < amount; i++)
            {
              'ordinal': read ? i + 1 : ++ordinal,
              'id': ++serial,
              'name': ['山河.png', '日落.png', '灯塔.png', '湖畔.png'][i % 4],
              'zip': a['archive'] == true,
            },
        ];
        for (final row in rows) {
          sequence[row['id']! as int] = row['ordinal']! as int;
        }
        return {
          'items': rows,
          if (!read) 'focus': focus(single ? serial : null, a['jpg']),
          'plan': !conflict && a['archive'] == true ? archive?.wire() : null,
          'conflict': conflict,
        };
      case 'thumb':
        return samples['lake${(a['id'] - 1) % 4}'];
      case 'prepare':
        final order = (a['ids'] as List).cast<int>();
        ids.add(order);
        plans.add(Plan.read(a['plan']));
        return {
          'count': order.length,
          'ordinals': [for (final id in order) sequence[id]!],
          'version': ++rev,
          'plan': a['plan'],
          'sizes': read
              ? []
              : [
                  for (final _ in order) [800, 400],
                ],
        };
      case 'page':
        return photo(read ? 'lake${[0, 2, 1, 3][a['index'] % 4]}' : 'mixed');
      case 'export':
        saves.add(a);
        return true;
      case 'reset':
      case 'resetBin':
        if (!read) {
          selected = null;
          ordinal = 0;
          edits.clear();
        }
        return true;
      case 'release':
      case 'singleRemove':
      case 'cancel':
        return true;
    }
    throw PlatformException(code: 'unknown', message: c.method);
  }

  Future<void> launch(
    WidgetTester t, {
    Size size = const Size(393, 912),
    double textScale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    t.platformDispatcher.textScaleFactorTestValue = textScale;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(Studio.bridge, call);
    addTearDown(() {
      messenger.setMockMethodCallHandler(Studio.bridge, null);
      t.view.reset();
      t.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await t.pumpWidget(
      RepaintBoundary(
        key: root,
        child: ShuffleStudio(store: store),
      ),
    );
    await settled(t);
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (folder == null) return;
    await t.runAsync(() async {
      final context = store.ui;
      await Future.wait([
        for (final s in [
          'assets/mark.png',
          'assets/cape.webp',
          'assets/lake.webp',
        ])
          precacheImage(AssetImage(s), context),
        for (final bytes in samples.values)
          precacheImage(MemoryImage(bytes), context),
      ]);
      await Future.delayed(const Duration(milliseconds: 60));
    });
    await settled(t);
    await t.runAsync(() async {
      final layer =
          root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await layer.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$folder/$name.png').writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  }
}

Finder key(String name) => find.byKey(ValueKey(name));
Future<void> settled(WidgetTester t) async {
  await t.pump();
  await t.pumpAndSettle(
    const Duration(milliseconds: 60),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 6),
  );
  expect(t.takeException(), isNull);
}

Future<void> tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await settled(t);
  await t.tap(finder);
  await settled(t);
}

Future<void> text(WidgetTester t, String label) => tap(t, find.text(label));
Future<void> tab(WidgetTester t, int index) => tap(t, key('tab$index'));
Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await settled(t);
}

Future<void> add(
  WidgetTester t,
  String id, {
  bool inverse = false,
  int rounds = 1,
  bool shot = false,
  Host? host,
}) async {
  await tap(t, key('addStep'));
  await tap(t, key('algo_$id'));
  if (inverse)
    await tap(
      t,
      find.descendant(of: find.byType(OpEditor), matching: find.text('解混淆')),
    );
  for (int i = 1; i < rounds; i++)
    await tap(
      t,
      find.descendant(
        of: find.byType(OpEditor),
        matching: find.byTooltip('增加一轮'),
      ),
    );
  if (shot) await host!.shot(t, 'editor');
  await text(t, '添加到末尾');
}
