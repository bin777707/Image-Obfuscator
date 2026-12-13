part of '../../main.dart';

class AboutHome extends StatefulWidget {
  const AboutHome({super.key, required this.store});
  final Studio store;
  @override
  State<AboutHome> createState() => _AboutHomeState();
}

class _AboutHomeState extends State<AboutHome> {
  String mode = 'block';
  final split = ValueNotifier<double>(.49);
  @override
  void dispose() {
    split.dispose();
    super.dispose();
  }

  int? test;
  static const faq = <String, String>{
    '如何编排多个操作？':
        '在「处理」页点＋逐步添加。每一步分别选择算法、方向、轮数和种子，按从上到下的顺序执行。拖动左侧手柄排序，点行编辑，点×删除。点击逆序解开会倒序排列并切换方向，不会把三轮拆成三次一轮。',
    '步骤图如何反向还原？':
        '步骤图是一张标准 PNG，图上显示原操作和还原顺序，附加数据内有可导入的步骤。将处理结果与步骤图分开保存。在步骤页导入原始 PNG，可逐步或自动执行。截图与重新压缩可能会丢失附加数据。新版将步骤和已嵌入的种子一起加密，导入时自动读取，也兼容旧图。',
    '隐藏种子后还能一键还原吗？':
        '可以。导出时默认加密嵌入种子，图面不显示种子值。关闭「嵌入种子」后，阅读时才需要另填。加密使用应用内置的共用密钥，与种子无关。普通软件不能直接读取步骤明文，但拿到文件和本应用的人也能还原，请勿使用账号密码。',
    '怎样保证批量导出顺序？':
        '「导入 #」固定记录系统返回的顺序，追加时接着编号。部分文件管理器会改排顺序，应用拿不到当时的点击记录。请打开「选择与排序 → 点选排序」，按想要的顺序点图，也可以按文件名排序、拖动或点页码移动。紫色数字是预计输出页码，跳过损坏的图片后会连续编号。结果上方可查看实际对应的导入号。',
    '怎样只看不存？':
        '独立阅读页支持未加密 ZIP、CBZ 及多张图片。直接打开包含 step.png 的压缩包即可阅读，也兼容原版 steps.png。可先单独导入步骤图，或阅读时在右上角菜单里补选。未提供步骤图时按原图浏览。单击切换工具栏，双击进入缩放。预览不自动保存。',
    '还原后为什么还是乱的？':
        '确认原图尺寸和像素未改变，以及算法、种子、轮数、方向与顺序完全匹配。JPG 压缩、缩放、截图或颜色转换都可能丢失细节。混淆不是密码学加密，不能提供保密或防篡改保证。',
    '文件大小和格式有限制吗？':
        '支持系统可解码的 PNG、JPG、WebP 等静态图，动图只取静态帧。单边上限 4000 像素、总量上限约 800 万像素，小内存设备会降低上限。每批最多 600 张，单个 ZIP 最多 6000 条目，展开总量不超过 1 GiB，单条目上限 8–40 MiB。支持普通 ZIP / CBZ，不读取加密包、RAR 或 7z。',
    '图片和种子会上传吗？':
        '发布版没有联网权限。应用只在会话内处理图片和步骤，只有主动导出时才写文件。普通结果不包含步骤、原始文件名或拍摄信息。画面里可见的内容仍然存在。仅点粘贴时读取剪贴板。系统文件提供者可能自行同步。请保留源文件直到阅读或导出完成。',
  };
  int? open;
  Future<void> choose() async {
    final value = await widget.store.sheet<String>(
      (c) => SlidePanel(
        '切换演示算法',
        children: [
          AlgoGrid(
            store: widget.store,
            selected: mode,
            onPick: (s) => Navigator.pop(c, s),
          ),
        ],
      ),
    );
    if (value != null && mounted) setState(() => mode = value);
  }

  Future<void> check() async {
    final n = await widget.store.work('selfTest', '正在执行 12 种算法自检');
    if (mounted && n != null) setState(() => test = n);
  }

  @override
  Widget build(BuildContext c) {
    final store = widget.store;
    return mainScroll(c, [
      Panel(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(16, 17, 16, 9),
        child: Column(
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: rr(16),
                    color: Colors.white,
                    border: Border.all(color: c.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: appMark(52),
                  ),
                ),
                gap(14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: label(
                                '图片混淆',
                                size: 20,
                                weight: 8,
                                color: c.fg,
                              ),
                            ),
                          ),
                          gap(10),
                          tag(c, appVersion, size: 11.5),
                        ],
                      ),
                      gap(5),
                      label(
                        'design by RyanbinZ',
                        size: 14,
                        weight: 6,
                        color: c.muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            gap(15),
            line(c),
            press(
              onTap: () => store.push(LicensesHome(store: store)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.article_outlined, color: c.accent, size: 20),
                    gap(10),
                    Expanded(
                      child: label('开源许可', size: 14.5, weight: 6, color: c.fg),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: c.hint,
                      size: 15,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      gap(14),
      Panel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: rr(15),
              child: AspectRatio(
                aspectRatio: 2,
                child: LayoutBuilder(
                  builder: (c, box) {
                    final w = box.maxWidth;
                    return GestureDetector(
                      onHorizontalDragUpdate: (d) => split.value =
                          (d.localPosition.dx / w).clamp(.04, .96),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RepaintBoundary(
                            child: thumb(
                              store.thumbnails[mode],
                              w: w,
                              h: w / 2,
                              radius: 0,
                            ),
                          ),
                          ClipRect(
                            clipper: ComparisonClip(split),
                            child: Image.asset(
                              'assets/lake.webp',
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: 32,
                            child: ValueListenableBuilder<double>(
                              valueListenable: split,
                              builder: (c, x, child) => Transform.translate(
                                offset: Offset(w * x - 16, 0),
                                child: child,
                              ),
                              child: const Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    width: 2,
                                    height: double.infinity,
                                    child: ColoredBox(color: Colors.white),
                                  ),
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: Colors.white,
                                    child: Icon(
                                      Icons.swap_horiz_rounded,
                                      color: ink,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            gap(6),
            Row(
              children: [
                Expanded(child: label('拖动对比效果', size: 13, color: c.muted)),
                link(c, titles[mode]!, choose, icon: Icons.swap_horiz_rounded),
              ],
            ),
            label(
              store.hints[mode] ?? '仅使用内置示例展示算法效果。',
              size: 13,
              color: c.muted,
              lines: null,
            ),
          ],
        ),
      ),
      gap(11),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        child: choice(
          c,
          icon: Icons.verified_outlined,
          title: '算法自检',
          body: test == null ? '用固定测试图逐像素验证' : '$test / 12 通过',
          onTap: check,
          trailing: tag(c, '运行自检'),
        ),
      ),
      gap(8),
      heading(c, '常见问题'),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            for (final (i, e) in faq.entries.indexed) ...[
              if (i > 0) line(c),
              press(
                onTap: () => setState(() => open = open == i ? null : i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  child: Row(
                    children: [
                      Expanded(
                        child: label(
                          e.key,
                          size: 14.5,
                          weight: 6,
                          color: c.fg,
                          lines: 2,
                        ),
                      ),
                      AnimatedRotation(
                        duration: c.motion(160),
                        curve: Curves.easeOutCubic,
                        turns: i == open ? 0.125 : 0,
                        child: Icon(
                          Icons.add_rounded,
                          color: i == open ? c.accent : c.muted,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: c.motion(180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topLeft,
                child: i != open
                    ? const SizedBox(width: double.infinity, height: 0)
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 17),
                        child: label(
                          e.value,
                          lines: null,
                          height: 1.62,
                          color: c.muted,
                          size: 13.8,
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
      gap(14),
      Btn(
        '清除全部会话',
        () => confirm(
          c,
          '清除全部会话？',
          '未导出的图片、操作记录、导入队列和阅读结果将被释放。已导出的文件不受影响。',
          store.resetAll,
        ),
        icon: Icons.delete_outline_rounded,
        height: 46,
        color: c.red,
        fill: c.plate,
      ),
      gap(18),
      Center(child: label('所有图片仅在本机处理', color: c.hint, size: 12)),
    ]);
  }
}
