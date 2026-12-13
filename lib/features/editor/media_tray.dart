part of '../../main.dart';

class Postcards extends StatelessWidget {
  const Postcards({super.key});
  @override
  Widget build(BuildContext c) {
    Widget card(String path, double angle, double w, double h) =>
        Transform.rotate(
          angle: angle,
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: rr(13),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x28564588),
                  blurRadius: 12,
                  offset: Offset(1, 5),
                ),
              ],
            ),
            padding: const EdgeInsets.all(5),
            child: ClipRRect(
              borderRadius: rr(9),
              child: Image.asset(
                path,
                fit: BoxFit.cover,
                alignment: path.endsWith('cape.webp')
                    ? const Alignment(.31, 0)
                    : Alignment.center,
              ),
            ),
          ),
        );
    return IgnorePointer(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 168,
          height: 137,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: 1,
                top: 7,
                child: card('assets/lake.webp', .17, 111, 91),
              ),
              Positioned(
                left: 5,
                top: 26,
                child: card('assets/cape.webp', -.16, 139, 98),
              ),
              const Positioned(
                left: 9,
                top: 3,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xff877aff),
                  size: 22,
                ),
              ),
              const Positioned(
                right: 2,
                bottom: 4,
                child: Icon(
                  Icons.star_rounded,
                  color: Color(0xffffa465),
                  size: 25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// All picker routes add rows here. A single checked row gets an editable preview; multiple
/// checked rows get an ordered filmstrip. The composer below never changes its identity.
class MediaTray extends StatelessWidget {
  const MediaTray({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    final empty = store.order.items.isEmpty;
    final single = store.current != null;
    final group = store.order.items.length > 1;
    final tight = c.tight;
    return Container(
      decoration: BoxDecoration(
        borderRadius: rr(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: c.night
              ? const [Color(0xff252445), Color(0xff353456)]
              : const [Color(0xffedecff), Color(0xffdfe2ff)],
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        tight ? 11 : 14,
        empty ? 12 : 13,
        tight ? 11 : 14,
        14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (empty)
            Row(
              children: [
                gap(4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      press(
                        onTap: () => store.input('files'),
                        child: label(
                          '添加图片',
                          color: c.night
                              ? Colors.white
                              : const Color(0xff242441),
                          size: 22,
                          weight: 8,
                        ),
                      ),
                      gap(5),
                      label(
                        tight ? '可多选、排序' : '支持多选、排序和打包',
                        color: c.night ? c.muted : const Color(0xff646489),
                        lines: 2,
                        size: 13,
                      ),
                      gap(5),
                      link(
                        c,
                        '载入示例',
                        store.example,
                        icon: Icons.landscape_outlined,
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: tight ? 111 : 143,
                  height: tight ? 100 : 115,
                  child: const Postcards(),
                ),
              ],
            ),
          if (group || (!empty && !single)) ...[
            QueueStrip(store: store, showTiles: !single),
            if (single) gap(9),
          ],
          if (single) ActivePhoto(store: store),
          gap(empty ? 13 : 11),
          Row(
            children: [
              for (final b in [
                (
                  'gallery',
                  '图库',
                  empty
                      ? Icons.photo_library_outlined
                      : Icons.add_photo_alternate_outlined,
                ),
                ('files', '文件', Icons.folder_open_rounded),
                ('zip', '压缩包', Icons.folder_zip_outlined),
              ]) ...[
                if (b.$1 != 'gallery') gap(tight ? 6 : 8),
                Expanded(
                  flex: b.$1 == 'zip' ? 12 : 10,
                  child: Btn(
                    b.$2,
                    () => store.input(b.$1),
                    key: ValueKey('add-${b.$1}'),
                    icon: tight && b.$1 != 'gallery' ? null : b.$3,
                    size: 14,
                    radius: 13,
                    height: 42,
                    fill: b.$1 == 'gallery'
                        ? (c.night
                              ? const Color(0xff5750ca)
                              : const Color(0xff272842))
                        : c.plate,
                    color: b.$1 == 'gallery' ? Colors.white : c.fg,
                  ),
                ),
              ],
              gap(tight ? 6 : 8),
              roundButton(
                c,
                Icons.content_paste_rounded,
                '粘贴',
                () => store.input('paste'),
                size: 42,
                radius: 13,
                iconSize: 19,
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              link(
                c,
                '按顺序导入',
                () => store.input('gallery', organizeAfter: true),
                icon: Icons.touch_app_outlined,
                key: const ValueKey('orderedImport'),
              ),
              link(
                c,
                '第三方程序打开',
                () => store.input('external', organizeAfter: true),
                icon: Icons.open_in_new_rounded,
                key: const ValueKey('externalPicker'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ActivePhoto extends StatelessWidget {
  const ActivePhoto({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    final photo = store.current!;
    final alone = store.order.items.length == 1;
    const glass = Color(0xc9242439);
    return Panel(
      radius: 23,
      padding: const EdgeInsets.all(7),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: rr(17),
            child: Stack(
              children: [
                press(
                  hint: '放大预览',
                  onTap: store.zoomSingle,
                  child: Container(
                    color: c.soft,
                    width: double.infinity,
                    height: MediaQuery.sizeOf(c).height < 710
                        ? 138
                        : store.draft.steps.length > 1
                        ? 157
                        : 173,
                    child: Image.memory(
                      photo.image,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
                if (alone) ...[
                  Positioned(
                    left: 9,
                    top: 9,
                    child: press(
                      onTap: () => store.input('gallery', replace: true),
                      child: tag(
                        c,
                        '更换',
                        icon: Icons.swap_horiz_rounded,
                        bg: glass,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 9,
                    top: 9,
                    child: roundButton(
                      c,
                      Icons.close_rounded,
                      '移除图片',
                      () {
                        if (photo.log.steps.isEmpty) {
                          store.clearBin(false);
                        } else {
                          confirm(
                            c,
                            '移除图片？',
                            '当前图片与历史记录会被释放，源文件不受影响。',
                            () => store.clearBin(false),
                          );
                        }
                      },
                      bg: glass,
                      color: Colors.white,
                      size: 33,
                      iconSize: 18,
                    ),
                  ),
                ] else if (store.order.items
                        .where((e) => e.checked)
                        .singleOrNull
                    case final row?)
                  Positioned(
                    left: 9,
                    top: 9,
                    child: IgnorePointer(
                      child: tag(
                        c,
                        '导入 #${row.ordinal}',
                        bg: glass,
                        color: Colors.white,
                      ),
                    ),
                  ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: roundButton(
                    c,
                    Icons.open_in_full_rounded,
                    '完整尺寸',
                    store.zoomSingle,
                    bg: glass,
                    color: Colors.white,
                    size: 32,
                    iconSize: 17,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 9, 2, 3),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label(
                        photo.cursor == 0 ? '原始图片' : '已处理 ${photo.cursor} 步',
                        color: c.fg,
                        weight: 7,
                      ),
                      gap(2),
                      label(
                        '${photo.size} · ${photo.jpg ? 'JPG' : 'PNG'}',
                        size: 12.2,
                        lines: 2,
                        color: c.muted,
                      ),
                    ],
                  ),
                ),
                if (photo.cursor > 0) ...[
                  roundButton(
                    c,
                    Icons.undo_rounded,
                    '还原',
                    () => store.jump(0),
                    size: 37,
                    bg: c.soft,
                    iconSize: 18,
                  ),
                  gap(7),
                ],
                if (c.tight)
                  roundButton(
                    c,
                    Icons.folder_zip_outlined,
                    '打包导出',
                    store.zipCurrent,
                    size: 37,
                    bg: c.soft,
                    iconSize: 19,
                    radius: 13,
                  )
                else
                  Tooltip(
                    message: '打包导出',
                    child: SizedBox(
                      width: 68,
                      child: Btn(
                        'ZIP',
                        store.zipCurrent,
                        icon: Icons.folder_zip_outlined,
                        height: 39,
                        size: 13,
                        fill: c.soft,
                        color: c.fg,
                        radius: 13,
                      ),
                    ),
                  ),
                gap(7),
                SizedBox(
                  width: c.tight ? 55 : 78,
                  child: Btn(
                    '导出',
                    () => store.saveSingle(),
                    icon: c.tight ? null : Icons.file_download_outlined,
                    height: 39,
                    size: 14,
                    fill: c.tint,
                    color: c.accent,
                    radius: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
