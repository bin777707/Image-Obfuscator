part of '../../main.dart';

class EditHome extends StatelessWidget {
  const EditHome({super.key, required this.store});
  final Studio store;
  Future<void> runAndReveal(BuildContext c, Plan p) async {
    if (!await store.runSingle(p) || !c.mounted) return;
    final scroll = store.editorScroll;
    if (scroll.hasClients && c.still) {
      scroll.jumpTo(0);
      return;
    }
    if (scroll.hasClients)
      scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 285),
        curve: Curves.easeOut,
      );
  }

  @override
  Widget build(BuildContext c) {
    final p = store.draft;
    final count = store.order.selected.length;
    final active = count > 0;
    final several = count > 1;
    final many = p.steps.length > 1;
    final needsSelection = !active && store.order.items.isNotEmpty;
    // Keep the primary action within reach even with a very long sequence. Short landscape
    // windows and the empty state use an ordinary scrolling footer instead.
    final pinned =
        active &&
        MediaQuery.sizeOf(c).height - MediaQuery.viewInsetsOf(c).bottom >= 530;
    final buttons = <Widget>[
      Btn(
        needsSelection
            ? '勾选要处理的图片'
            : !active
            ? '选择图片'
            : several
            ? '处理并查看  ·  $count 张'
            : many
            ? '依次处理  ·  ${p.steps.length} 步'
            : '开始${p.steps.first.direction}',
        () {
          if (needsSelection) {
            store.organize();
          } else if (!active) {
            store.input('gallery');
          } else if (several) {
            store.runBatch();
          } else {
            runAndReveal(c, p);
          }
        },
        key: const ValueKey('run'),
        icon: needsSelection
            ? Icons.check_box_outlined
            : active
            ? Icons.play_arrow_rounded
            : Icons.add_photo_alternate_outlined,
        height: pinned ? 50 : 55,
        radius: 18,
        size: 16,
      ),
      gap(pinned ? 3 : 6),
      Row(
        children: [
          Expanded(
            child: Center(
              child: several
                  ? link(
                      c,
                      '直接查看',
                      () => store.runBatch(plain: true),
                      icon: Icons.menu_book_outlined,
                    )
                  : link(
                      c,
                      '泛用试错',
                      () => startTrial(store),
                      icon: Icons.auto_awesome_outlined,
                    ),
            ),
          ),
          Container(width: 1, height: 15, color: c.border),
          Expanded(
            child: Center(
              child: link(
                c,
                '导入步骤图',
                () => store.loadChart('edit'),
                icon: Icons.add_photo_alternate_outlined,
              ),
            ),
          ),
        ],
      ),
    ];
    final body = mainScroll(c, [
      MediaTray(store: store),
      if (store.lastBatch != null) ...[
        gap(12),
        ContinueCard(store: store, volume: store.lastBatch!, name: '上次图集结果'),
      ],
      gap(9),
      StepComposer(store: store),
      gap(many ? 7 : 13),
      Panel(
        radius: 17,
        padding: const EdgeInsets.fromLTRB(16, 11, 11, 11),
        child: Row(
          children: [
            Icon(Icons.file_download_outlined, color: c.muted, size: 20),
            gap(8),
            Expanded(child: label('输出格式', color: c.fg, size: 14.5, weight: 7)),
            SizedBox(
              width: c.tight ? 135 : 154,
              child: Split(
                words: const ['PNG', 'JPG'],
                selected: p.output ? 1 : 0,
                onPick: (v) => store.format(v == 1),
                height: 37,
              ),
            ),
          ],
        ),
      ),
      if (p.lossy)
        noteLine(c, '含 JPG 有损转换，可能丢失透明度及细节。建议需要还原的图片全程使用 PNG。', warn: true),
      if (!pinned) ...[gap(17), ...buttons],
      if (several)
        noteLine(c, '多选时从各自原图执行同一套步骤，不会叠加单张编辑。处理结果不会自动保存。')
      else if (!active && !many)
        Center(child: label('点 ＋ 添加步骤，拖动手柄调整顺序', size: 12, color: c.hint)),
    ], controller: store.editorScroll);
    return Column(
      children: [
        Expanded(child: body),
        if (pinned)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Padding(
                padding: EdgeInsets.fromLTRB(c.edge, 7, c.edge, 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: buttons,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
