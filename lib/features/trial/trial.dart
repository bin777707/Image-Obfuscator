part of '../../main.dart';

Future<void> startTrial(Studio store) async {
  if (store.current == null) {
    store.note('请先载入示例或选择图片。');
    return;
  }
  final setup = await store.sheet<Op>((_) => TrialSetup(store: store));
  if (setup == null || store.current == null) return;
  final rev = store.current!.revision;
  if (store.trial?.matches(rev, setup.seed!, setup.rounds, setup.back) != true)
    store.trial = TrialCache(rev, setup.seed!, setup.rounds, setup.back);
  await store.push(TrialView(store: store, cache: store.trial!));
}

class TrialSetup extends StatefulWidget {
  const TrialSetup({super.key, required this.store});
  final Studio store;
  @override
  State<TrialSetup> createState() => _TrialSetupState();
}

class _TrialSetupState extends State<TrialSetup> {
  late final first = widget.store.draft.steps.firstWhere(
    (s) => s.action,
    orElse: () => const Op(),
  );
  late final seed = TextEditingController(
    text: widget.store.trial?.key ?? first.seed,
  );
  late int rounds = widget.store.trial?.rounds ?? first.rounds;
  @override
  void dispose() {
    seed.dispose();
    super.dispose();
  }

  void launch(bool back) => Navigator.pop(
    context,
    Op(id: 'axes', seed: seed.text.trim(), back: back, rounds: rounds),
  );
  @override
  Widget build(BuildContext c) => SlidePanel(
    '泛用试错',
    subtitle: '用同一张输入图片分别试算 12 种算法，不改变当前图。',
    children: [
      gap(8),
      SeedBox(controller: seed, hint: '种子（可选）'),
      gap(14),
      Row(
        children: [
          Expanded(child: label('每种算法轮数', color: c.fg, weight: 6)),
          RoundPicker(
            value: rounds,
            onChanged: (n) => setState(() => rounds = n),
          ),
        ],
      ),
      gap(7),
      noteLine(c, '不会猜测种子或轮数。留空时密码像素打乱只按空种子试算。'),
    ],
    footer: Row(
      children: [
        Expanded(
          child: Btn(
            '全部混淆',
            () => launch(false),
            fill: c.tint,
            color: c.accent,
          ),
        ),
        gap(9),
        Expanded(child: Btn('全部解混淆', () => launch(true))),
      ],
    ),
  );
}

class TrialView extends StatefulWidget {
  const TrialView({super.key, required this.store, required this.cache});
  final Studio store;
  final TrialCache cache;
  @override
  State<TrialView> createState() => _TrialViewState();
}

class _TrialViewState extends State<TrialView> {
  Studio get app => widget.store;
  TrialCache get cache => widget.cache;
  int index = 0;
  bool compare = false, working = false;
  final bad = <String>{};
  final pager = PageController();
  final rail = ScrollController();
  String name(int i) => titles.keys.elementAt(i);
  Plan plan(int i) => Plan([
    Op(
      id: name(i),
      back: cache.back,
      seed: name(i) == 'gilbert' ? '' : cache.key,
      rounds: cache.rounds,
    ),
  ], jpg: app.current!.jpg);
  int? task;
  @override
  void initState() {
    super.initState();
    generate();
  }

  Future<void> generate() async {
    if (working) return;
    working = true;
    while (mounted) {
      final next =
          [
                index,
                for (int i = 0; i < 12; i++)
                  if (i != index) i,
              ]
              .where(
                (i) =>
                    !bad.contains(name(i)) &&
                    !cache.results.containsKey(name(i)),
              )
              .firstOrNull;
      if (next == null) break;
      final id = name(next);
      task = ++app._ticket;
      try {
        final d = await Studio.bridge.invokeMethod<Wire>('singleView', {
          'plan': plan(next).wire(),
          'ticket': task,
        });
        if (!mounted) return;
        cache.results[id] = Photo(d!);
      } catch (_) {
        bad.add(id);
      } finally {
        task = null;
      }
      if (mounted) setState(() {});
    }
    working = false;
  }

  @override
  void dispose() {
    if (task != null) Studio.bridge.invokeMethod('cancel', {'ticket': task});
    pager.dispose();
    rail.dispose();
    super.dispose();
  }

  void select(int i) {
    if (i < 0 || i > 11) return;
    pager.jumpToPage(i);
  }

  void update(int i) {
    setState(() {
      index = i;
      compare = false;
    });
    if (rail.hasClients)
      rail.animateTo(
        (i * 75.0 - rail.position.viewportDimension / 2 + 37).clamp(
          0.0,
          rail.position.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
  }

  Future<void> use() async {
    final p = plan(index);
    if (await app.runSingle(p, announce: false, trialResult: true) && mounted)
      Navigator.pop(context);
  }

  Widget picture(int i) {
    final p = cache.results[name(i)];
    if (bad.contains(name(i)))
      return Center(
        child: link(
          context,
          '重试',
          () {
            setState(() => bad.remove(name(i)));
            generate();
          },
          color: Colors.white,
          icon: Icons.refresh_rounded,
        ),
      );
    if (p == null)
      return const Center(
        child: CircularProgressIndicator(color: Color(0xffbcb5ff)),
      );
    return press(
      onTap: () => app.zoomSingle(trial: compare ? null : plan(i)),
      child: Image.memory(
        compare ? app.current!.image : p.image,
        fit: BoxFit.contain,
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final id = name(index);
    final ready = cache.results.containsKey(id);
    final buttons = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 5, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Btn(
                '导出选中图片',
                ready ? () => app.saveSingle(candidate: plan(index)) : null,
                fill: Colors.white10,
                size: 14,
                height: 46,
              ),
            ),
            gap(10),
            Expanded(
              child: Btn('用作当前图', ready ? use : null, size: 14, height: 46),
            ),
          ],
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyle(true),
      child: Scaffold(
        backgroundColor: const Color(0xff10121c),
        bottomNavigationBar: buttons,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              HeadBar(
                '泛用试错',
                dark: true,
                subtitle:
                    '${cache.results.length} / 12 已完成 · ${cache.rounds} 轮',
                right: link(
                  c,
                  compare ? '返回结果' : '对照输入',
                  () => setState(() => compare = !compare),
                  icon: Icons.compare_outlined,
                  color: Colors.white,
                ),
              ),
              LinearProgressIndicator(
                minHeight: 2,
                value: cache.results.length / 12,
                color: const Color(0xffa69cff),
                backgroundColor: Colors.white12,
              ),
              Expanded(
                child: PageView.builder(
                  itemCount: 12,
                  controller: pager,
                  onPageChanged: update,
                  itemBuilder: (c, i) => picture(i),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
                child: Row(
                  children: [
                    roundButton(
                      c,
                      Icons.chevron_left_rounded,
                      '上一张',
                      () => select((index + 11) % 12),
                      color: Colors.white,
                      bg: Colors.white10,
                      size: 35,
                    ),
                    Expanded(
                      child: label(
                        compare
                            ? '当前输入'
                            : '${pad(index + 1)}   ${titles[id]} · ${cache.back ? '解混淆' : '混淆'}',
                        color: Colors.white,
                        weight: 7,
                        size: 15,
                        align: TextAlign.center,
                      ),
                    ),
                    roundButton(
                      c,
                      Icons.chevron_right_rounded,
                      '下一张',
                      () => select((index + 1) % 12),
                      color: Colors.white,
                      bg: Colors.white10,
                      size: 35,
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 70,
                child: ListView.builder(
                  controller: rail,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  itemCount: 12,
                  itemBuilder: (c, i) => press(
                    hint: titles[name(i)],
                    onTap: () => select(i),
                    child: Container(
                      width: 68,
                      margin: const EdgeInsets.only(right: 7),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: rr(13),
                        border: Border.all(
                          color: i == index
                              ? const Color(0xffbcb5ff)
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: cache.results[name(i)] == null
                          ? Center(
                              child: label(pad(i + 1), color: Colors.white54),
                            )
                          : thumb(
                              cache.results[name(i)]!.image,
                              w: 57,
                              radius: 8,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
