part of '../../main.dart';

/// Uses a bounded cache of visible pages. A reading-only session does not render the entire book
/// before showing page 1. Android owns the ZIP cursor and reopens it for backward jumps.
class ComicView extends StatefulWidget {
  const ComicView({super.key, required this.store, required this.volume});
  final Studio store;
  final Volume volume;
  @override
  State<ComicView> createState() => _ComicViewState();
}

class _ComicViewState extends State<ComicView> {
  Studio get app => widget.store;
  Volume get book => widget.volume;
  late bool strip = app.continuous;
  late int index = book.index;
  late final PageController pager = PageController(
    initialPage: index,
    keepPage: false,
  );
  final ScrollController roll = ScrollController(keepScrollOffset: false);
  final cache = LinkedHashMap<int, Future<Photo>>();
  final inFlight = <int, int>{};
  double width = 0;
  bool quiet = false, fixing = false, sliding = false;
  final ValueNotifier<int> visible = ValueNotifier(0);
  @override
  void initState() {
    super.initState();
    visible.value = index;
    roll.addListener(position);
  }

  @override
  void dispose() {
    for (final id in inFlight.values) {
      Studio.bridge.invokeMethod<void>('cancel', {'ticket': id});
    }
    inFlight.clear();
    cache.clear();
    visible.dispose();
    pager.dispose();
    roll.dispose();
    super.dispose();
  }

  void show(int n) {
    if (n < 0 || n >= book.count) return;
    index = n;
    book.index = n;
    visible.value = n;
  }

  double extent(int i) => math.max(2, width / (book.ratios[i] ?? .86));
  double offset(int n) {
    double y = 0;
    for (int i = 0; i < n; i++) {
      y += extent(i);
    }
    return y;
  }

  void position() {
    if (!strip || !roll.hasClients || fixing || sliding || width <= 0) return;
    final pos = roll.position;
    if (pos.pixels <= 1) {
      show(0);
      return;
    }
    if (pos.pixels >= pos.maxScrollExtent - 1 && pos.maxScrollExtent > 0) {
      show(book.count - 1);
      return;
    }
    final anchor = math.max(0.0, pos.pixels) + pos.viewportDimension * .18;
    double y = 0;
    for (int i = 0; i < book.count; i++) {
      y += extent(i);
      if (y > anchor) {
        show(i);
        break;
      }
    }
  }

  void go(int n) {
    if (n < 0 || n >= book.count || !mounted) return;
    show(n);
    fixing = true;
    if (strip && roll.hasClients) {
      roll.jumpTo(offset(n).clamp(0.0, roll.position.maxScrollExtent));
    }
    if (!strip && pager.hasClients) {
      pager.jumpToPage(n);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      fixing = false;
    });
  }

  void afterLayout() {
    if (!mounted) return;
    final at = index;
    fixing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) go(at);
    });
  }

  void toggle() {
    setState(() {
      strip = !strip;
      app.continuous = strip;
    });
    afterLayout();
  }

  void immersive() {
    setState(() => quiet = !quiet);
  }

  Future<Photo> load(int i) {
    final old = cache.remove(i);
    if (old != null) {
      cache[i] = old;
      return old;
    }
    // Keep all visible pages but cancel requests abandoned by a fast scroll or slider jump.
    if (cache.length >= 7) {
      final range = math.max(
        6,
        (MediaQuery.sizeOf(context).height * 1.4 / width).ceil() * 2,
      );
      final stale = cache.keys.where((n) => (n - i).abs() > range).toList();
      for (final n in stale) {
        if (cache.length < 7) break;
        cache.remove(n);
        final id = inFlight.remove(n);
        if (id != null)
          Studio.bridge.invokeMethod<void>('cancel', {'ticket': id});
      }
    }
    final ticket = ++app._ticket;
    inFlight[i] = ticket;
    return cache[i] = app
        .page(book, i, ticket: ticket)
        .whenComplete(() {
          if (inFlight[i] == ticket) inFlight.remove(i);
        })
        .then((photo) {
          if (mounted && book.ratios[i] != photo.ratio) {
            final height = extent(i);
            book.ratios[i] = photo.ratio;
            final shift = extent(i) - height;
            if (strip) {
              setState(() {});
              if (i < index && shift.abs() > .01 && roll.hasClients) {
                final y = roll.offset + shift;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && roll.hasClients)
                    roll.jumpTo(y.clamp(0.0, roll.position.maxScrollExtent));
                });
              }
            }
          }
          return photo;
        });
  }

  Future<void> options() async {
    final i = index;
    final choiceId = await app.sheet<String>((c) {
      Widget item(String id, IconData icon, String title, String body) =>
          choice(
            c,
            icon: icon,
            title: title,
            body: body,
            onTap: () => Navigator.pop(c, id),
            padding: 9,
          );
      return SlidePanel(
        '阅读与导出',
        subtitle:
            '共 ${book.count} 张 · ${book.plan.output ? 'JPG' : 'PNG'}${book.skipped > 0 ? ' · 跳过 ${book.skipped} 张' : ''}${book.scaled > 0 ? ' · 缩小 ${book.scaled} 张' : ''}',
        children: [
          item('page', Icons.image_outlined, '导出本页', '按完整处理尺寸保存第 ${i + 1} 页'),
          item('zip', Icons.folder_zip_outlined, '打包导出', '按当前顺序编号，保存为 ZIP'),
          if (book.plan.count > 0)
            item('steps', Icons.route_outlined, '单独导出步骤图', '保存此次处理的 step.png'),
          if (book.bucket == 'read')
            item(
              'chart',
              Icons.file_open_outlined,
              '单独导入步骤图',
              '重新从源图逆向解开，立即阅读',
            ),
          if (book.bucket == 'read' && book.plan.count > 0)
            item('raw', Icons.photo_outlined, '查看原图', '不应用变换，重新打开原始文件'),
          item(
            'release',
            Icons.delete_outline_rounded,
            '释放阅读结果',
            '不删除原文件或已导出的文件',
          ),
          noteLine(c, '预览只保留在本次会话。请在导出或阅读完成前保留源文件。'),
        ],
      );
    });
    if (!mounted) return;
    switch (choiceId) {
      case 'page':
        await app.savePage(book, i);
      case 'zip':
        await app.exportPlan(book.plan, volume: book);
      case 'steps':
        await app.exportPlan(book.plan);
      case 'chart':
      case 'raw':
      case 'release':
        Navigator.pop(context, choiceId);
    }
  }

  Widget picture(BuildContext c, int i) {
    return GestureDetector(
      key: ValueKey('page$i'),
      behavior: HitTestBehavior.opaque,
      onTap: immersive,
      onDoubleTap: () => app.zoomPage(book, i),
      child: FutureBuilder<Photo>(
        future: load(i),
        builder: (c, s) {
          if (s.hasError)
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 36,
                  ),
                  gap(8),
                  label('第 ${i + 1} 页暂时无法读取', color: Colors.white70),
                  link(
                    c,
                    '重试',
                    () => setState(() => cache.remove(i)),
                    color: Colors.white,
                  ),
                ],
              ),
            );
          if (!s.hasData)
            return const Center(
              child: SizedBox(
                width: 25,
                height: 25,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Color(0xffbab4ff),
                ),
              ),
            );
          final p = s.data!;
          return Semantics(
            label: '第 ${i + 1} 页，双击放大',
            child: Image.memory(
              p.image,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
            ),
          );
        },
      ),
    );
  }

  Widget pages() => LayoutBuilder(
    builder: (c, box) {
      if (width != box.maxWidth) {
        width = box.maxWidth;
        if (index != 0) afterLayout();
      }
      if (!strip)
        return PageView.builder(
          controller: pager,
          itemCount: book.count,
          onPageChanged: show,
          itemBuilder: picture,
        );
      return ListView.builder(
        controller: roll,
        key: const ValueKey('longread'),
        padding: EdgeInsets.zero,
        cacheExtent: 260,
        itemCount: book.count,
        itemExtentBuilder: (i, d) => extent(i),
        itemBuilder: picture,
      );
    },
  );
  Widget top(BuildContext c) => Padding(
    padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
    child: Row(
      children: [
        roundButton(
          c,
          Icons.arrow_back_ios_new_rounded,
          '返回',
          () => Navigator.pop(c),
          color: Colors.white,
          bg: Colors.transparent,
          iconSize: 19,
        ),
        gap(4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label(
                book.bucket == 'read' ? '阅读' : '批量结果',
                size: 18,
                color: Colors.white,
                weight: 7,
              ),
              gap(1),
              ValueListenableBuilder<int>(
                valueListenable: visible,
                builder: (c, page, _) {
                  final origin = book.bucket == 'batch'
                      ? book.sourceOf(page)
                      : null;
                  final action = book.plan.count == 0
                      ? '原图'
                      : book.bucket == 'read'
                      ? '自动还原 · ${book.plan.count} 步'
                      : '${book.plan.count} 次变换';
                  return label(
                    origin != null
                        ? '导入 #$origin · $action'
                        : book.plan.count == 0
                        ? '原图 · 只看不存'
                        : book.bucket == 'batch'
                        ? '${book.count} 张 · $action'
                        : action,
                    size: 12,
                    color: Colors.white60,
                  );
                },
              ),
            ],
          ),
        ),
        if (book.bucket == 'batch')
          SizedBox(
            width: 100,
            child: Btn(
              '打包导出',
              () => app.exportPlan(book.plan, volume: book),
              fill: const Color(0xffe7e4ff),
              color: ink,
              height: 36,
              radius: 12,
              icon: Icons.folder_zip_outlined,
              size: 13,
            ),
          )
        else
          roundButton(
            c,
            Icons.file_download_outlined,
            '导出本页',
            () => app.savePage(book, index),
            bg: Colors.transparent,
            color: Colors.white,
          ),
        gap(5),
        roundButton(
          c,
          Icons.more_horiz_rounded,
          '阅读与导出',
          options,
          bg: const Color(0x23ffffff),
          color: Colors.white,
          size: 37,
          iconSize: 22,
        ),
      ],
    ),
  );
  Widget lower(BuildContext c) => ValueListenableBuilder<int>(
    valueListenable: visible,
    builder: (c, value, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(13, 5, 16, 0),
          child: Row(
            children: [
              roundButton(
                c,
                Icons.chevron_left_rounded,
                '上一页',
                () => go(index - 1),
                bg: Colors.transparent,
                color: index == 0 ? Colors.white30 : Colors.white,
                size: 35,
                iconSize: 25,
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(c).copyWith(
                    trackHeight: 3.5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6.5,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 13,
                    ),
                    activeTrackColor: const Color(0xffafa7ff),
                    thumbColor: Colors.white,
                    inactiveTrackColor: Colors.white24,
                  ),
                  child: Slider(
                    value: value.toDouble(),
                    min: 0,
                    max: math.max(1, book.count - 1).toDouble(),
                    onChangeStart: (_) => sliding = true,
                    onChanged: book.count == 1
                        ? null
                        : (n) => visible.value = n.round(),
                    onChangeEnd: (n) {
                      sliding = false;
                      go(n.round());
                    },
                  ),
                ),
              ),
              roundButton(
                c,
                Icons.chevron_right_rounded,
                '下一页',
                () => go(index + 1),
                bg: Colors.transparent,
                color: index >= book.count - 1 ? Colors.white30 : Colors.white,
                size: 35,
                iconSize: 25,
              ),
              gap(5),
              label(
                '${value + 1} / ${book.count}',
                size: 13,
                color: Colors.white70,
                weight: 6,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              link(
                c,
                strip ? '切换单页' : '切换长卷',
                toggle,
                icon: strip
                    ? Icons.view_carousel_outlined
                    : Icons.view_agenda_outlined,
                color: Colors.white,
                size: 13,
              ),
              link(
                c,
                '放大',
                () => app.zoomPage(book, index),
                icon: Icons.zoom_in_rounded,
                color: Colors.white,
                size: 13,
              ),
              link(
                c,
                '全屏',
                immersive,
                icon: Icons.fullscreen_rounded,
                color: Colors.white,
                size: 13,
              ),
            ],
          ),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext c) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: barStyle(true),
    child: ValueListenableBuilder<Busy?>(
      valueListenable: app.busy,
      builder: (c, busy, _) => PopScope(
        canPop: busy == null && !quiet,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          if (busy != null) {
            app.cancel();
          } else {
            immersive();
          }
        },
        child: Scaffold(
          backgroundColor: const Color(0xff10121a),
          bottomNavigationBar: quiet
              ? null
              : SafeArea(top: false, child: lower(c)),
          body: SafeArea(
            bottom: quiet,
            child: Column(
              children: [
                if (!quiet) top(c),
                Expanded(
                  child: ColoredBox(
                    color: const Color(0xff08090e),
                    child: pages(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
