part of '../../main.dart';

class QueueStrip extends StatelessWidget {
  const QueueStrip({super.key, required this.store, required this.showTiles});
  final Studio store;
  final bool showTiles;
  @override
  Widget build(BuildContext c) {
    final items = store.order.items;
    final n = store.order.selected.length;
    final listed = items.where((e) => e.checked).take(3).toList();
    return press(
      hint: '选择图片及修改顺序',
      onTap: store.organize,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: label(
                        '已选 $n / ${items.length} 张',
                        color: c.fg,
                        weight: 8,
                        size: showTiles ? 19 : 16,
                      ),
                    ),
                    if (showTiles) ...[
                      gap(4),
                      label(
                        n == 0 ? '点此勾选图片' : '按页码输出，可点选排序',
                        color: c.muted,
                        size: 12.5,
                      ),
                    ],
                  ],
                ),
              ),
              tag(
                c,
                '选择与排序',
                icon: Icons.swap_vert_rounded,
                bg: c.plate,
                color: c.accent,
                size: 13,
              ),
            ],
          ),
          if (showTiles && listed.isNotEmpty) ...[
            gap(12),
            Row(
              children: [
                for (final (i, e) in listed.indexed) ...[
                  Expanded(
                    child: Stack(
                      children: [
                        QueueThumb(
                          store: store,
                          id: e.id,
                          width: double.infinity,
                          height: 71,
                        ),
                        Positioned(
                          left: 5,
                          bottom: 5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 2,
                              horizontal: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xb3101224),
                              borderRadius: rr(6),
                            ),
                            child: label(
                              '${i + 1}',
                              size: 11,
                              weight: 7,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  gap(7),
                ],
                Container(
                  width: 44,
                  height: 71,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.plate.withValues(alpha: .82),
                    borderRadius: rr(12),
                  ),
                  child: n > 3
                      ? label('+${n - 3}', size: 13, color: c.accent, weight: 7)
                      : Icon(Icons.reorder_rounded, color: c.accent, size: 21),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class QueueThumb extends StatelessWidget {
  const QueueThumb({
    super.key,
    required this.store,
    required this.id,
    this.width = 52,
    this.height = 52,
  });
  final Studio store;
  final int id;
  final double width, height;
  @override
  Widget build(BuildContext c) => ClipRRect(
    borderRadius: rr(11),
    child: SizedBox(
      width: width,
      height: height,
      child: FutureBuilder<Uint8List?>(
        future: store.tile(id),
        builder: (c, s) {
          if (s.connectionState == ConnectionState.done && s.data != null)
            return Image.memory(s.data!, fit: BoxFit.cover);
          return ColoredBox(
            color: c.soft,
            child: Icon(
              s.connectionState != ConnectionState.done
                  ? Icons.image_outlined
                  : Icons.broken_image_outlined,
              color: c.hint,
              size: 20,
            ),
          );
        },
      ),
    ),
  );
}
