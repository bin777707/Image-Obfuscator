part of '../main.dart';

Widget appMark(double size) => ClipRRect(
  borderRadius: rr(size * .24),
  child: Image.asset(
    'assets/mark.png',
    width: size,
    height: size,
    fit: BoxFit.cover,
  ),
);

class Header extends StatelessWidget {
  const Header({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    final i = store.tab;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: EdgeInsets.fromLTRB(c.edge, 10, c.edge, 12),
          child: Row(
            children: [
              if (i == 0) ...[appMark(37), gap(9)],
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: label(
                      ['图片混淆', '阅读', '处理记录', '关于'][i],
                      size: c.tight ? 23 : 25,
                      weight: 8,
                      color: c.fg,
                      tracking: -.7,
                    ),
                  ),
                ),
              ),
              if (i == 0 &&
                  store.current != null &&
                  store.order.items.length == 1) ...[
                link(
                  c,
                  '${store.current!.cursor} 步',
                  () => store.switchTo(2),
                  icon: Icons.history_rounded,
                ),
                gap(7),
              ],
              if (i == 0 && store.order.items.length > 1) ...[
                link(
                  c,
                  '清空',
                  () => confirm(
                    c,
                    '清空图片？',
                    '清空图片队列、单张历史和上次结果，保留手动编排的步骤。不会删除源文件。',
                    () => store.clearBin(false),
                  ),
                  color: c.muted,
                ),
                gap(10),
              ],
              if (i == 1 &&
                  (store.readingIds.isNotEmpty || store.external != null)) ...[
                link(
                  c,
                  '清空',
                  () => confirm(
                    c,
                    '结束阅读？',
                    '释放阅读预览、当前图集与独立导入的步骤图。',
                    () => store.clearBin(true),
                  ),
                  color: c.muted,
                ),
                gap(10),
              ],
              if (i == 0 && store.order.items.isEmpty && !c.tight) ...[
                tag(
                  c,
                  '本机处理',
                  icon: Icons.shield_outlined,
                  bg: c.mint,
                  color: c.green,
                ),
                gap(10),
              ],
              roundButton(
                c,
                c.night ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
                c.night ? '浅色模式' : '深色模式',
                () => store.themeChange(!c.night),
                shade: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> confirm(
  BuildContext c,
  String name,
  String explanation,
  VoidCallback onYes,
) async {
  final yes = await showModalBottomSheet<bool>(
    context: c,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: c.still ? AnimationStyle.noAnimation : null,
    builder: (cc) => SlidePanel(
      name,
      children: [
        label(explanation, lines: null, size: 14, color: cc.muted),
        gap(22),
        Row(
          children: [
            Expanded(
              child: Btn(
                '取消',
                () => Navigator.pop(cc, false),
                fill: cc.soft,
                color: cc.fg,
              ),
            ),
            gap(10),
            Expanded(
              child: Btn(
                '确认',
                () => Navigator.pop(cc, true),
                fill: const Color(0xffd54a4a),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  if (yes == true) onYes();
}

class StudioNav extends StatelessWidget {
  const StudioNav({super.key, required this.store, required this.rail});
  final Studio store;
  final bool rail;
  static const icons = [
    Icons.tune_rounded,
    Icons.menu_book_rounded,
    Icons.history_rounded,
    Icons.info_outline_rounded,
  ];
  static const names = ['处理', '阅读', '步骤', '关于'];
  @override
  Widget build(BuildContext c) {
    final widgets = List<Widget>.generate(names.length, (i) {
      final active = i == store.tab;
      final tone = active ? c.accent : c.muted;
      return Expanded(
        child: press(
          key: ValueKey('tab$i'),
          onTap: () => store.switchTo(i),
          child: Semantics(
            selected: active,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: c.motion(160),
                      curve: Curves.easeOutCubic,
                      width: active ? 49 : 33,
                      height: 29,
                      decoration: BoxDecoration(
                        color: active ? c.tint : Colors.transparent,
                        borderRadius: rr(12),
                      ),
                      child: Icon(icons[i], size: 23, color: tone),
                    ),
                    gap(2),
                    label(
                      names[i],
                      size: 12.2,
                      color: tone,
                      weight: active ? 7 : 5,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.plate,
        border: rail
            ? Border(right: BorderSide(color: c.border))
            : Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: rail,
        child: rail
            ? SizedBox(
                width: 76,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 440),
                    child: Column(children: widgets),
                  ),
                ),
              )
            : SizedBox(height: 65, child: Row(children: widgets)),
      ),
    );
  }
}

class WorkOverlay extends StatelessWidget {
  const WorkOverlay({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) => ValueListenableBuilder<Busy?>(
    valueListenable: store.busy,
    builder: (c, b, child) {
      if (b == null) return const SizedBox.shrink();
      return Stack(
        fit: StackFit.expand,
        children: [
          const ModalBarrier(color: Color(0x630b0e20), dismissible: false),
          Center(
            child: Material(
              type: MaterialType.transparency,
              child: SizedBox(
                width: 250,
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(19, 22, 19, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        strokeWidth: 3,
                        color: c.accent,
                      ),
                      gap(16),
                      label(
                        b.text,
                        lines: 3,
                        align: TextAlign.center,
                        size: 15,
                        color: c.fg,
                        weight: 7,
                      ),
                      if (b.canCancel) ...[gap(8), link(c, '取消', store.cancel)],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
