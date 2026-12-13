part of '../main.dart';

class Busy {
  const Busy(this.id, this.text, this.canCancel);
  final int id;
  final String text;
  final bool canCancel;
}

class TrialCache {
  TrialCache(this.revision, this.key, this.rounds, this.back);
  final int revision, rounds;
  final String key;
  final bool back;
  final Map<String, Photo> results = {};
  bool matches(int rev, String seed, int n, bool reverse) =>
      revision == rev && key == seed && rounds == n && back == reverse;
}

/// A single in-memory editing session. Large pixels, file access, and replay stay on Android.
class Studio extends ChangeNotifier {
  Studio({NoticeLibrary? notices}) : notices = notices ?? NoticeLibrary();
  final NoticeLibrary notices;
  static const bridge = MethodChannel('org.offline.pixelshuffle/studio2');
  final nav = GlobalKey<NavigatorState>();
  final editorScroll = ScrollController(keepScrollOffset: false);
  final toasts = GlobalKey<ScaffoldMessengerState>();
  final busy = ValueNotifier<Busy?>(null);
  final Map<String, Uint8List> thumbnails = {};
  final Map<String, String> hints = {};
  bool alive = true, continuous = true;
  int tab = 0, _ticket = 0;
  ThemeMode theme = ThemeMode.system;
  Single? current;
  // One queue and ONE draft, shared by all selection sizes. Reading has its own library.
  Plan draft = Plan.start;
  Plan? imported, external, embedded, packed;
  final edited = <int>{};
  bool reverse = true;
  int _playRevision = -1, _playStart = 0, _playEnd = 0;
  Plan? template, batchTimeline;
  bool inverted = false, pendingRead = false;
  bool get fromPackage => template != null && identical(template, packed);
  QueueOrder order = QueueOrder();
  List<int> readingIds = [];
  Volume? lastBatch, reading;
  TrialCache? trial;
  final tileCache = LinkedHashMap<int, Future<Uint8List?>>();
  final tileJobs = <int, int>{};
  BuildContext get ui => nav.currentState!.overlay!.context;
  bool get hasWork =>
      current != null ||
      order.items.isNotEmpty ||
      reading != null ||
      imported != null ||
      external != null ||
      draft.keyed ||
      template != null;

  // Navigation & view lifecycle

  Future<T?> push<T>(Widget page) {
    toasts.currentState
      ?..clearSnackBars()
      ..removeCurrentSnackBar();
    return nav.currentState!.push<T>(
      ui.still
          ? PageRouteBuilder<T>(
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (_, _, _) => page,
            )
          : MaterialPageRoute<T>(builder: (_) => page),
    );
  }

  Future<T?> sheet<T>(WidgetBuilder builder) => showModalBottomSheet<T>(
    context: ui,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: ui.still ? AnimationStyle.noAnimation : null,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x610b0e20),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: builder(ctx),
    ),
  );
  void changed() {
    if (alive) notifyListeners();
  }

  void switchTo(int n) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (tab != n) toasts.currentState?.removeCurrentSnackBar();
    tab = n;
    changed();
  }

  void themeChange(bool dark) {
    theme = dark ? ThemeMode.dark : ThemeMode.light;
    changed();
  }

  @override
  void dispose() {
    alive = false;
    _shares.clear();
    bridge.setMethodCallHandler(null);
    editorScroll.dispose();
    busy.dispose();
    super.dispose();
  }

  void note(String msg) {
    if (!alive) return;
    final m = toasts.currentState;
    if (m == null) return;
    m.clearSnackBars();
    m.showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(
            fontSize: 14,
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xff27273d),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        duration: const Duration(milliseconds: 2550),
      ),
    );
  }

  // Platform jobs, pickers & incoming share intents

  Future<void> boot() async {
    bridge.setMethodCallHandler((call) async {
      final d = call.arguments as Wire;
      if (call.method == 'progress' && busy.value?.id == d['ticket']) {
        final b = busy.value!;
        busy.value = Busy(b.id, d['text'], b.canCancel);
      } else if (call.method == 'share') {
        _shares.addLast(d);
        _scheduleNext();
      }
    });
    try {
      final initial = await bridge.invokeMethod<Wire>('initial');
      if (!alive) return;
      if (initial != null) {
        final following =
            (initial['following'] as List?)?.cast<Wire>() ?? const <Wire>[];
        for (final d in following.reversed) {
          _shares.addFirst(d);
        }
        _shares.addFirst(initial);
      }
      _ready = true;
      if (_canReceive) await _receive();
      if (!alive) return;
      final catalog = await bridge.invokeListMethod<Wire>('catalog');
      for (final m in catalog ?? <Wire>[]) {
        hints[m['id']] = m['hint'];
        thumbnails[m['id']] = m['image'];
      }
      changed();
    } on PlatformException catch (e) {
      note(e.message ?? '初始化失败，请重试。');
    } on MissingPluginException {
      note('请在 Android 设备上运行。');
    }
  }

  Future<dynamic> work(
    String cmd,
    String title, [
    Wire args = const {},
    bool canCancel = true,
  ]) async {
    if (!alive || busy.value != null) return null;
    final n = ++_ticket;
    busy.value = Busy(n, title, canCancel);
    try {
      return await bridge.invokeMethod<dynamic>(cmd, {...args, 'ticket': n});
    } on PlatformException catch (e) {
      note(e.message ?? '操作未完成，请重试。');
      return null;
    } catch (_) {
      note('操作未完成，请重新选择。');
      return null;
    } finally {
      if (alive && busy.value?.id == n) {
        busy.value = null;
        _scheduleNext();
      }
    }
  }

  Future<void> cancel() async {
    final job = busy.value;
    if (job == null || !job.canCancel) return;
    await bridge.invokeMethod('cancel', {'ticket': job.id});
  }

  Future<List<String>> pick(String kind) async {
    if (_choosing || !alive) return [];
    _choosing = true;
    try {
      return await bridge.invokeListMethod<String>(
            kind == 'paste' ? 'paste' : 'pick',
            {'kind': kind},
          ) ??
          [];
    } on PlatformException catch (e) {
      note(e.message ?? '无法访问所选文件。');
      return [];
    } finally {
      _choosing = false;
      _scheduleNext();
    }
  }

  // External activities can send several intents before Flutter is ready or during a scan.
  // Drain on the next event turn after the previous result has committed its row numbers.
  // Do not merge batches: a repeated URI in a separate import is a deliberate new page.
  final _shares = ListQueue<Wire>();
  bool _ready = false, _choosing = false, _scheduled = false;
  bool get _canReceive =>
      alive && _ready && !_choosing && busy.value == null && _shares.isNotEmpty;
  void _scheduleNext() {
    if (_scheduled || !_canReceive) return;
    _scheduled = true;
    Timer.run(() {
      _scheduled = false;
      if (_canReceive) unawaited(_receive());
    });
  }

  Future<void> _receive() async {
    final d = _shares.removeFirst();
    try {
      final all = (d['uris'] as List).cast<String>();
      if (all.isEmpty) return;
      nav.currentState?.popUntil((r) => r.isFirst);
      final archive = d['archive'] == true;
      await scan(all, reader: archive, archive: archive);
    } finally {
      _scheduleNext();
    }
  }

  Future<void> input(
    String kind, {
    String into = 'edit',
    bool replace = false,
    bool organizeAfter = false,
  }) async {
    final list = await pick(kind);
    if (list.isEmpty || !alive) return;
    await scan(
      list,
      reader: into == 'read',
      archive: kind == 'zip',
      forHistory: into == 'history',
      replace: replace,
      organizeAfter: organizeAfter && list.length > 1,
    );
  }

  Future<void> example() => scan(const [], sample: true, replace: true);

  // Focused image & queue lifetime

  void _setFocus(Wire? data) {
    current = data == null ? null : Single(data);
    trial = null;
    _playRevision = -1;
  }

  void _forgetQueue() {
    _setFocus(null);
    order = QueueOrder();
    lastBatch = null;
    batchTimeline = null;
    edited.clear();
    tileCache.clear();
    for (final ticket in tileJobs.values) {
      bridge.invokeMethod<void>('cancel', {'ticket': ticket});
    }
    tileJobs.clear();
    // A manually configured draft survives clearing or replacing media. An automatically
    // recognized recipe belongs to the previous ZIP and must not be applied to another set.
    if (fromPackage) {
      draft = Plan.start;
      template = null;
      inverted = false;
    }
    packed = null;
  }

  Future<void> resetAll() async {
    if (await work('reset', '正在清除会话') == null) return;
    _forgetQueue();
    draft = Plan.start;
    imported = external = embedded = template = null;
    reading = null;
    readingIds = [];
    reverse = true;
    inverted = false;
    pendingRead = false;
    PaintingBinding.instance.imageCache.clear();
    switchTo(0);
    note('已清空本次会话，未删除导出的文件');
  }

  // Shared plan, single-image execution & history

  void setDraft(Plan p) {
    if (p.steps.length > 128) {
      note('一次最多编排 128 步。');
      return;
    }
    draft = p.count == 0 ? Plan.start : p;
    template = null;
    changed();
  }

  Future<void> format(bool jpg) async {
    final p = draft;
    if (jpg == p.output && (current == null || current!.jpg == jpg)) return;
    if (p.asFormat(jpg).steps.length > 128) {
      note('请先删除一步再更改输出格式。');
      return;
    }
    if (current != null && current!.jpg != jpg) {
      if (!await runSingle(
        Plan([Op(format: jpg)], jpg: current!.jpg),
        announce: false,
      ))
        return;
    }
    setDraft(p.asFormat(jpg));
    if (jpg) note('JPG 有损且不支持透明，后续还原推荐 PNG。');
  }

  Future<Plan?> resolve(Plan p) async {
    if (p.missing.isEmpty) return p;
    return await sheet<Plan>((c) => SecretSheet(plan: p));
  }

  Future<bool> runSingle(
    Plan p, {
    bool announce = true,
    bool trialResult = false,
  }) async {
    if (current == null) {
      note('请先选择图片，或载入示例。');
      return false;
    }
    if (p.steps.length > 128) {
      note('单次处理最多 128 步。');
      return false;
    }
    final actual = await resolve(p);
    if (actual == null) return false;
    final value = await work('singleRun', '正在处理图片', {'plan': actual.wire()});
    if (value == null) return false;
    current = Single(value);
    trial = null;
    _playRevision = -1;
    final id = order.focus;
    if (id != null) edited.add(id);
    if (trialResult) template = null;
    if (trialResult || identical(p, draft)) draft = actual;
    changed();
    if (announce) note('已完成 ${p.count} 步处理，可在「步骤」中逐步回看。');
    return true;
  }

  Future<void> jump(int i) async {
    final before = current;
    if (before == null || before.cursor == i) return;
    final d = await work('singleJump', i == 0 ? '正在还原原图' : '正在还原第 $i 步', {
      'cursor': i,
    });
    if (d == null) return;
    current = Single(d);
    trial = null;
    if (_playRevision == before.revision) _playRevision = current!.revision;
    if (draft.output != current!.jpg) draft = draft.asFormat(current!.jpg);
    changed();
  }

  // Step image import & playback

  Future<void> loadChart(String use, {bool applyNow = false}) async {
    final files = await pick('chart');
    if (files.isEmpty) return;
    final data = await work('chart', '正在读取步骤图', {'uri': files.first});
    if (data == null) return;
    final plan = Plan.read(data);
    if (use == 'history') {
      setImported(plan);
    }
    if (use == 'read') {
      external = plan;
      pendingRead = !applyNow;
      changed();
      if (applyNow && readingIds.isNotEmpty) await beginReading();
    }
    if (use == 'edit') await fromChart(plan, invert: true, navigate: false);
  }

  void setImported(Plan? p) {
    imported = p;
    _playRevision = -1;
    reverse = true;
    changed();
  }

  void direction(bool value) {
    if (reverse != value) {
      reverse = value;
      _playRevision = -1;
      changed();
    }
  }

  int get nextStep {
    final image = current;
    if (image == null ||
        _playRevision != image.revision ||
        image.cursor < _playStart ||
        image.cursor > _playEnd)
      return 0;
    return image.cursor - _playStart;
  }

  Future<void> playback(bool all) async {
    final filled = await resolve(imported!);
    if (filled == null) return;
    final ops = reverse ? filled.inverse() : filled;
    final start = nextStep;
    final end = all ? ops.steps.length : start + 1;
    if (start >= end || end > ops.steps.length) return;
    if (!await runSingle(ops.slice(start, end), announce: false)) return;
    imported = filled;
    _playRevision = current!.revision;
    _playEnd = current!.cursor;
    _playStart = _playEnd - end;
    draft = draft.asFormat(current!.jpg);
    changed();
    if (end == ops.steps.length) note('已执行完这套步骤。');
  }

  Future<void> fromChart(
    Plan plan, {
    required bool invert,
    bool navigate = true,
  }) async {
    if (plan.steps.length > 128 || plan.count == 0) {
      note('请选择包含变换且不超过 128 步的记录。');
      return;
    }
    draft = invert ? plan.inverse() : plan;
    template = plan;
    inverted = invert;
    if (navigate) {
      _showMedia();
      switchTo(0);
    } else {
      changed();
    }
    if (plan.lossy) note('原步骤包含 JPG 转换，无法保证完全还原。');
  }

  // Import, thumbnails & selection

  void _showMedia() {
    if (editorScroll.hasClients) editorScroll.jumpTo(0);
  }

  Future<void> scan(
    List<String> ids, {
    bool reader = false,
    bool archive = false,
    bool replace = false,
    bool forHistory = false,
    bool sample = false,
    bool organizeAfter = false,
  }) async {
    final d = await work('scan', archive ? '正在读取压缩包' : '正在添加图片', {
      'uris': ids,
      'bucket': reader ? 'read' : 'batch',
      'archive': archive,
      if (!reader) ...{
        'workspace': true,
        'replace': replace,
        'emptySelection': order.selected.isEmpty,
        'sample': sample,
        'jpg': replace && fromPackage ? false : draft.jpg,
      },
    });
    if (d == null) return;
    toasts.currentState?.removeCurrentSnackBar();
    final chart = d['plan'] == null ? null : Plan.read(d['plan']);
    if (d['onlyChart'] == true) {
      setImported(chart);
      await fromChart(chart!, invert: true);
      note('已识别步骤图，按反向还原顺序载入。');
      return;
    }
    final entries = [for (final item in d['items']) Entry.read(item)];
    if (reader) {
      // The last book's explicit chart must never override a newly opened embedded archive.
      if (!pendingRead) external = null;
      pendingRead = false;
      readingIds = [for (final e in entries) e.id];
      reading = null;
      embedded = chart;
      switchTo(1);
      if (d['conflict'] == true && external == null) {
        note('多个步骤图不一致，请单独指定步骤图后开读。');
        return;
      }
      await beginReading();
      return;
    }
    _showMedia();
    if (replace) _forgetQueue();
    final auto = fromPackage;
    final empty = order.items.isEmpty;
    order.items.addAll(entries);
    lastBatch = null;
    batchTimeline = null;
    _setFocus(d['focus']);
    packed = chart;
    if (auto && chart != null) template = chart;
    if (forHistory && imported != null && current == null) {
      await fromChart(imported!, invert: reverse, navigate: false);
    } else if (d['conflict'] == true) {
      if (auto) {
        draft = Plan.start;
        template = null;
      }
    } else if (chart != null &&
        empty &&
        template == null &&
        identical(draft, Plan.start)) {
      await fromChart(chart, invert: true, navigate: false);
    }
    switchTo(forHistory && current != null ? 2 : 0);
    if (d['conflict'] == true && template == null) {
      note('包内步骤不一致，请单独选择要使用的步骤图。');
    } else if (current?.scaled == true) {
      note('图片已按比例缩小至 ${current!.w} × ${current!.h}');
    } else if (chart != null && !fromPackage && empty && !forHistory) {
      note('保留当前编排。可在「套用步骤」里选用包内步骤图。');
    }
    if (organizeAfter && entries.length > 1) await organize();
  }

  Future<void> clearBin(bool reader) async {
    if (await work('resetBin', '正在释放预览', {
          'bucket': reader ? 'read' : 'batch',
        }) ==
        null)
      return;
    if (reader) {
      reading = null;
      readingIds = [];
      external = null;
      embedded = null;
      pendingRead = false;
    } else {
      _forgetQueue();
    }
    changed();
  }

  Future<Uint8List?> tile(int id) {
    final old = tileCache.remove(id);
    if (old != null) {
      tileCache[id] = old;
      return old;
    }
    if (tileCache.length >= 30) {
      final expired = tileCache.keys.first;
      tileCache.remove(expired);
      final job = tileJobs.remove(expired);
      if (job != null) bridge.invokeMethod<void>('cancel', {'ticket': job});
    }
    final ticket = ++_ticket;
    tileJobs[id] = ticket;
    return tileCache[id] = bridge
        .invokeMethod<Uint8List>('thumb', {'id': id, 'ticket': ticket})
        .catchError((_) => null)
        .whenComplete(() {
          if (tileJobs[id] == ticket) tileJobs.remove(id);
        });
  }

  Future<void> organize() async {
    final revised = await push<QueueOrder>(
      Organizer(store: this, original: order),
    );
    if (revised == null || !alive) return;
    if (revised.focus != order.focus) {
      final data = await work('focus', '正在切换图片', {
        'id': revised.focus,
        'jpg': draft.jpg,
      });
      if (data == null) return;
      _setFocus(data['focus']);
    }
    order = revised;
    _showMedia();
    changed();
  }

  // Batch processing & timeline

  Future<void> runBatch({bool plain = false}) async {
    final ids = order.selected;
    if (ids.isEmpty) {
      note('请先勾选要处理的图片。');
      return;
    }
    final p = plain ? Plan.empty : await resolve(draft);
    if (p == null) return;
    if (!plain) draft = p;
    changed();
    await _processSet(ids, p);
  }

  Future<void> _processSet(List<int> ids, Plan p, {bool replay = false}) async {
    final d = await work('prepare', '正在准备图片', {
      'bucket': 'batch',
      'ids': ids,
      'plan': p.wire(),
    });
    if (d == null) return;
    lastBatch = Volume('batch', d, inputs: List.unmodifiable(ids));
    if (!replay) batchTimeline = p;
    changed();
    await viewBook(lastBatch!);
  }

  Future<void> jumpBatch(int cursor) async {
    final book = lastBatch;
    final log = batchTimeline;
    if (book == null || log == null || cursor < 0 || cursor > log.steps.length)
      return;
    if (cursor == book.plan.steps.length) {
      await viewBook(book);
    } else {
      await _processSet(
        book.inputs,
        cursor == 0 ? Plan.empty : log.slice(0, cursor),
        replay: true,
      );
    }
  }

  // Reading sessions & zoom

  Future<void> beginReading({bool raw = false}) async {
    if (readingIds.isEmpty) {
      note('先选择 ZIP、CBZ 或图片。');
      return;
    }
    if (!raw) pendingRead = false;
    final chart = raw ? null : external ?? embedded;
    Plan path = Plan.empty;
    if (chart != null) {
      final ready = await resolve(chart);
      if (ready == null) return;
      if (external != null)
        external = ready;
      else
        embedded = ready;
      path = ready.inverse();
    }
    final d = await work('prepare', '正在打开阅读', {
      'bucket': 'read',
      'ids': readingIds,
      'plan': path.wire(),
    });
    if (d == null) return;
    reading = Volume('read', d);
    changed();
    await viewBook(reading!);
  }

  Future<void> viewBook(Volume book) async {
    final result = await push<String>(ComicView(store: this, volume: book));
    if (result == 'chart') {
      await loadChart('read', applyNow: true);
    }
    if (result == 'raw') {
      await beginReading(raw: true);
    }
    if (result == 'release') {
      await work('release', '正在释放', book.ref);
      if (book.bucket == 'read') {
        reading = null;
      } else {
        lastBatch = null;
        batchTimeline = null;
      }
      changed();
    } else {
      changed();
    }
  }

  Future<Photo> page(Volume v, int index, {required int ticket}) async {
    final d = await bridge.invokeMethod<Wire>('page', {
      ...v.ref,
      'index': index,
      'large': false,
      'ticket': ticket,
    });
    return Photo(d!);
  }

  Future<void> zoomSingle({Plan? trial}) async {
    if (current == null) return;
    final d = await work('singleView', '正在打开完整尺寸', {
      'large': true,
      if (trial != null) 'plan': trial.wire(),
    });
    if (d == null) return;
    await push(
      ZoomPage(
        photo: Photo(d),
        save: () => saveSingle(candidate: trial),
      ),
    );
  }

  Future<void> zoomPage(Volume v, int index) async {
    final d = await work('page', '正在打开完整尺寸', {
      ...v.ref,
      'index': index,
      'large': true,
    });
    if (d == null) return;
    await push(ZoomPage(photo: Photo(d), save: () => savePage(v, index)));
  }

  // Exports & plan sources

  Future<void> saveSingle({Plan? candidate}) async {
    final f = current;
    if (f == null) return;
    final ok = await work('export', '正在导出图片', {
      'kind': 'single',
      'jpg': candidate?.output ?? f.jpg,
      if (candidate != null) 'plan': candidate.wire(),
    }, false);
    if (ok == true) {
      final p = candidate == null
          ? f.applied
          : f.applied.update([...f.applied.steps, ...candidate.steps]);
      if (p.count > 0 && alive) {
        toasts.currentState?.clearSnackBars();
        toasts.currentState?.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: const Text('图片已导出'),
            action: SnackBarAction(
              label: '导出步骤图',
              onPressed: () => exportPlan(p),
            ),
          ),
        );
      } else {
        note('已导出图片');
      }
    }
  }

  Future<void> savePage(Volume v, int i) async {
    if (await work('export', '正在导出第 ${i + 1} 页', {
          'kind': 'page',
          ...v.ref,
          'index': i,
          'jpg': v.plan.output,
        }, false) ==
        true)
      note('已导出第 ${i + 1} 页。');
  }

  Future<void> zipCurrent() async {
    final f = current;
    if (f == null) return;
    await exportPlan(f.applied, volume: Volume.single(f));
  }

  Future<void> exportPlan(Plan plan, {Volume? volume}) async {
    final zip = volume != null;
    if (!zip && (plan.count == 0 || plan.steps.length > 128)) {
      note('请选择含有变换且不超过 128 步的记录。');
      return;
    }
    final flags = await sheet<Wire>(
      (c) => ExportSheet(plan: plan, volume: volume),
    );
    if (flags == null) return;
    final ok = await work('export', zip ? '正在打包图片' : '正在生成步骤图', {
      'kind': zip ? 'zip' : 'chart',
      if (zip) ...volume.ref,
      if (!zip) 'plan': plan.wire(),
      ...flags,
    }, false);
    if (ok == true) {
      if (zip) volume.zipName = ZipName.stem(flags['zipName']);
      note(zip ? '已按当前顺序导出 ZIP。' : '已导出 step.png，请保留原始 PNG。');
    }
  }

  Future<void> sources() async {
    final option = await sheet<String>((c) => RecipeChoices(store: this));
    switch (option) {
      case 'pick':
        await loadChart('edit');
      case 'log':
        await fromChart(current!.applied, invert: false, navigate: false);
      case 'last':
        await fromChart(lastBatch!.plan, invert: false, navigate: false);
      case 'imported':
        await fromChart(imported!, invert: true, navigate: false);
      case 'embedded':
        await fromChart(packed!, invert: true, navigate: false);
      case 'inverse':
        setDraft(draft.inverse());
      case 'reset':
        setDraft(Plan.start);
    }
  }
}
