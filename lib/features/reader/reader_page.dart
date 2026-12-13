part of '../../main.dart';

class ReadHome extends StatelessWidget {
  const ReadHome({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    final v = store.reading;
    final plan = store.external ?? store.embedded;
    final has = store.readingIds.isNotEmpty;
    return mainScroll(c, [
      Panel(
        padding: const EdgeInsets.all(0),
        radius: 24,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              child: AspectRatio(
                aspectRatio: 2.06,
                child: Image.asset('assets/cape.webp', fit: BoxFit.cover),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: label('打开即读', color: c.fg, size: 19, weight: 8),
                      ),
                      tag(
                        c,
                        '只看不存',
                        icon: Icons.lock_outline_rounded,
                        bg: c.mint,
                        color: c.green,
                      ),
                    ],
                  ),
                  gap(6),
                  label(
                    '自动读取并解密包内步骤，按页码还原。',
                    size: 13,
                    color: c.muted,
                    lines: 2,
                  ),
                  gap(16),
                  Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: Btn(
                          '打开 ZIP / CBZ',
                          () => store.input('zip', into: 'read'),
                          icon: Icons.folder_zip_outlined,
                          size: 14.5,
                          height: 48,
                        ),
                      ),
                      gap(9),
                      Expanded(
                        flex: 5,
                        child: Btn(
                          '选择图片',
                          () => store.input('files', into: 'read'),
                          icon: Icons.add_photo_alternate_outlined,
                          fill: c.tint,
                          color: c.accent,
                          size: 14,
                          height: 48,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (v != null) ...[
        gap(13),
        ContinueCard(store: store, volume: v, name: '继续阅读'),
      ],
      if (v == null && has && plan == null) ...[
        gap(12),
        Btn(
          '浏览原图  ·  ${store.readingIds.length} 张',
          () => store.beginReading(raw: true),
          icon: Icons.menu_book_rounded,
        ),
      ],
      gap(11),
      heading(
        c,
        '分开导入',
        right: link(
          c,
          '从图库选图',
          () => store.input('gallery', into: 'read'),
          icon: Icons.photo_library_outlined,
          size: 13,
        ),
      ),
      gap(2),
      Panel(
        padding: const EdgeInsets.fromLTRB(14, 10, 13, 10),
        child: Column(
          children: [
            choice(
              c,
              icon: plan == null
                  ? Icons.add_photo_alternate_outlined
                  : Icons.task_alt_rounded,
              title: plan == null
                  ? '导入步骤图'
                  : store.pendingRead
                  ? '已选步骤图 · 请选择图集'
                  : store.external != null
                  ? '独立步骤图'
                  : '包内步骤图',
              body: plan == null
                  ? '可选 · 先选步骤 PNG，再打开图片或 ZIP'
                  : '${plan.count} 次变换 · ${plan.missing.isEmpty ? '自动逆序还原' : '开读时需补填种子'}',
              onTap: () {
                if (plan == null) {
                  store.loadChart('read');
                } else {
                  inspect(store, plan.inverse());
                }
              },
              trailing: plan != null
                  ? roundButton(
                      c,
                      Icons.file_open_outlined,
                      '更换阅读步骤图',
                      () => store.loadChart('read'),
                      bg: c.soft,
                      size: 35,
                      iconSize: 18,
                    )
                  : null,
            ),
            if (plan != null) ...[
              line(c),
              if (has && (v == null || store.pendingRead || v.plan.count == 0))
                Btn(
                  '用于当前图集并开读',
                  store.beginReading,
                  fill: c.tint,
                  color: c.accent,
                  height: 42,
                ),
              Row(
                children: [
                  link(
                    c,
                    '查看逆序',
                    () => inspect(store, plan.inverse()),
                    icon: Icons.route_outlined,
                  ),
                  const Spacer(),
                  link(
                    c,
                    '移除步骤图',
                    () {
                      store.external = null;
                      store.embedded = null;
                      store.pendingRead = false;
                      store.changed();
                    },
                    icon: Icons.close_rounded,
                    color: c.muted,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      gap(13),
      Panel(
        radius: 18,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(child: label('阅读方式', size: 15, color: c.fg, weight: 7)),
            SizedBox(
              width: c.tight ? 151 : 178,
              child: Split(
                words: const ['连续长卷', '左右单页'],
                selected: store.continuous ? 0 : 1,
                onPick: (i) {
                  store.continuous = i == 0;
                  store.changed();
                },
              ),
            ),
          ],
        ),
      ),
      noteLine(c, '原图也可以直接看。文件只在读取时解码，不会自动解压到相册。'),
      if (store.lastBatch != null) ...[
        gap(14),
        ContinueCard(store: store, volume: store.lastBatch!, name: '批量处理结果'),
      ],
    ]);
  }
}

class ContinueCard extends StatelessWidget {
  const ContinueCard({
    super.key,
    required this.store,
    required this.volume,
    required this.name,
  });
  final Studio store;
  final Volume volume;
  final String name;
  @override
  Widget build(BuildContext c) => Panel(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
    child: choice(
      c,
      icon: Icons.bookmark_rounded,
      bg: c.lightOrange,
      color: c.orange,
      title: name,
      body:
          '第 ${volume.index + 1} / ${volume.count} 页 · ${volume.plan.count == 0
              ? '原图'
              : volume.bucket == 'read'
              ? '已套用逆向步骤'
              : '${volume.plan.count} 次变换'}',
      onTap: () => store.viewBook(volume),
      trailing: Icon(Icons.play_arrow_rounded, color: c.accent, size: 27),
    ),
  );
}
