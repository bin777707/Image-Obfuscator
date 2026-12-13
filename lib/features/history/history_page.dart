part of '../../main.dart';

class HistoryHome extends StatelessWidget {
  const HistoryHome({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    final image = store.current;
    final recipe = store.imported;
    final history = image?.applied;
    final book = store.lastBatch;
    final log = store.batchTimeline;
    return mainScroll(c, [
      if (recipe == null)
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          child: choice(
            c,
            icon: Icons.add_photo_alternate_outlined,
            title: '导入步骤图',
            body: '单独选择步骤 PNG，逐步还原或复用',
            onTap: () => store.loadChart('history'),
          ),
        )
      else
        Playback(store: store),
      gap(16),
      if (image == null && recipe == null && book == null)
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 23, vertical: 28),
          child: Column(
            children: [
              stamp(c, Icons.history_rounded, size: 66, iconSize: 33),
              gap(16),
              label('还没有处理记录', size: 18, weight: 8, color: c.fg),
              gap(8),
              label(
                '每个成功执行的步骤都会记在这里。\n点任意一步即可回到当时的图片。',
                size: 14,
                lines: null,
                align: TextAlign.center,
                color: c.muted,
              ),
              gap(21),
              Btn(
                '去处理图片',
                () => store.switchTo(0),
                fill: c.tint,
                color: c.accent,
              ),
            ],
          ),
        ),
      if (image == null && book != null && log != null) ...[
        ContinueCard(store: store, volume: book, name: '查看图集结果'),
        if (book.plan.count > 0) ...[
          gap(10),
          Row(
            children: [
              Expanded(
                child: Btn(
                  '导出步骤图',
                  () => store.exportPlan(book.plan),
                  icon: Icons.file_download_outlined,
                  height: 44,
                  size: 14,
                ),
              ),
              gap(9),
              Expanded(
                child: Btn(
                  '复用步骤',
                  () => store.fromChart(book.plan, invert: false),
                  icon: Icons.layers_outlined,
                  height: 44,
                  color: c.accent,
                  fill: c.tint,
                  size: 14,
                ),
              ),
            ],
          ),
        ],
        gap(8),
        heading(c, '图集历史', badge: tag(c, '${book.count} 张')),
        Panel(
          padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
          child: Column(
            children: [
              for (int i = 0; i <= log.steps.length; i++) ...[
                if (i > 0) gap(3),
                record(c, log, book.plan.steps.length, i, group: true),
              ],
            ],
          ),
        ),
        noteLine(c, '点选步骤可按上次的图片顺序重新预览，未导出的文件不会写入相册。'),
      ],
      if (image != null) ...[
        Panel(
          padding: const EdgeInsets.all(13),
          child: Column(
            children: [
              press(
                onTap: store.zoomSingle,
                child: Row(
                  children: [
                    thumb(image.image, w: 75, h: 60),
                    gap(13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label(
                            image.cursor > 0 ? '已执行 ${image.cursor} 步' : '原始图片',
                            size: 16,
                            weight: 7,
                            color: c.fg,
                          ),
                          gap(4),
                          label(
                            '${image.size} · ${image.jpg ? 'JPG' : 'PNG'}',
                            color: c.muted,
                            size: 12.5,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.open_in_full_rounded, size: 20, color: c.muted),
                    gap(4),
                  ],
                ),
              ),
              if (history!.count > 0) ...[
                gap(14),
                Row(
                  children: [
                    Expanded(
                      child: Btn(
                        '导出步骤图',
                        () => store.exportPlan(history),
                        height: 44,
                        icon: Icons.file_download_outlined,
                        size: 14,
                      ),
                    ),
                    gap(9),
                    Expanded(
                      child: Btn(
                        '复用步骤',
                        () => store.fromChart(history, invert: false),
                        height: 44,
                        size: 14,
                        icon: Icons.layers_outlined,
                        color: c.accent,
                        fill: c.tint,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        gap(8),
        heading(
          c,
          '当前图片历史',
          right: history.count > 0
              ? link(
                  c,
                  '逆序操作',
                  () => store.setImported(history),
                  icon: Icons.swap_vert_rounded,
                )
              : null,
        ),
        Panel(
          padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
          child: Column(
            children: [
              for (int i = 0; i <= image.log.steps.length; i++) ...[
                if (i > 0) gap(3),
                record(c, image.log, image.cursor, i),
              ],
            ],
          ),
        ),
        noteLine(c, '点选任一步可回退或重做。从旧步骤继续编辑将替换后面的记录。记录仅在本次会话保留。'),
        Center(
          child: link(
            c,
            '回到处理页',
            () => store.switchTo(0),
            icon: Icons.arrow_back_rounded,
          ),
        ),
      ],
    ]);
  }

  Widget record(
    BuildContext c,
    Plan log,
    int cursor,
    int i, {
    bool group = false,
  }) {
    final op = i == 0 ? null : log.steps[i - 1];
    final active = i == cursor;
    return press(
      key: ValueKey(group ? 'jumpBatch$i' : 'jump$i'),
      hint: active ? '当前第 $i 步' : '回到第 $i 步',
      onTap: () => group ? store.jumpBatch(i) : store.jump(i),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: active ? c.tint : Colors.transparent,
          borderRadius: rr(14),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? violet : c.soft,
                borderRadius: rr(11),
              ),
              child: label(
                pad(i),
                size: 13,
                weight: 7,
                color: active ? Colors.white : c.muted,
              ),
            ),
            gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(
                    op?.title ?? '原始图片',
                    weight: 7,
                    color: active ? c.accent : c.fg,
                  ),
                  gap(3),
                  label(op?.detail ?? '载入时的画面', color: c.muted, size: 12.5),
                ],
              ),
            ),
            if (active)
              tag(c, '当前', bg: c.plate)
            else
              Icon(
                i < cursor ? Icons.undo_rounded : Icons.redo_rounded,
                size: 19,
                color: c.hint,
              ),
          ],
        ),
      ),
    );
  }
}
