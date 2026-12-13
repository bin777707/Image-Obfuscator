part of '../../main.dart';

class Playback extends StatelessWidget {
  const Playback({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    final p = store.imported!;
    final seq = store.reverse ? p.inverse() : p;
    final i = store.nextStep;
    final done = i >= seq.steps.length;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              stamp(c, Icons.route_outlined),
              gap(11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(
                      '步骤图 · ${p.count} 次变换',
                      size: 16,
                      weight: 8,
                      color: c.fg,
                    ),
                    gap(3),
                    label(
                      p.missing.isNotEmpty
                          ? '执行前需要补填种子'
                          : p.keyed
                          ? '含有种子'
                          : '无需种子',
                      color: c.muted,
                      size: 12.5,
                    ),
                  ],
                ),
              ),
              roundButton(
                c,
                Icons.file_open_outlined,
                '更换步骤图',
                () => store.loadChart('history'),
                size: 35,
                bg: c.soft,
                iconSize: 18,
              ),
              gap(6),
              roundButton(
                c,
                Icons.close_rounded,
                '移除步骤图',
                () => store.setImported(null),
                size: 35,
                bg: c.soft,
                iconSize: 18,
              ),
            ],
          ),
          gap(14),
          Split(
            words: const ['反向解开', '正向复用'],
            selected: store.reverse ? 0 : 1,
            onPick: (v) => store.direction(v == 0),
          ),
          gap(6),
          Row(
            children: [
              Expanded(
                child: label(
                  done
                      ? '已完成全部 ${seq.count} 次变换'
                      : '${i + 1} / ${seq.steps.length}  ${seq.steps[i].title}',
                  size: 13,
                  color: c.fg,
                  weight: 6,
                ),
              ),
              link(
                c,
                '查看顺序',
                () => inspect(store, seq),
                icon: Icons.format_list_numbered_rounded,
                size: 12.5,
              ),
            ],
          ),
          if (p.lossy) noteLine(c, '有损转换造成的细节损失无法恢复。', warn: true),
          gap(6),
          if (store.order.selected.length > 1)
            Btn(
              '应用到已选 ${store.order.selected.length} 张',
              () async {
                await store.fromChart(
                  p,
                  invert: store.reverse,
                  navigate: false,
                );
                await store.runBatch();
              },
              icon: Icons.play_arrow_rounded,
            )
          else if (store.current == null)
            Btn(
              '选择待处理图',
              () => store.input('files', into: 'history'),
              icon: Icons.add_photo_alternate_outlined,
            )
          else if (done)
            Row(
              children: [
                Expanded(
                  child: Btn(
                    '重新开始',
                    () {
                      store._playRevision = -1;
                      store.changed();
                    },
                    fill: c.soft,
                    color: c.fg,
                    height: 44,
                    size: 14,
                  ),
                ),
                gap(9),
                Expanded(
                  child: Btn('查看结果', () => store.switchTo(0), height: 44),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: Btn(
                    '执行下一步',
                    () => store.playback(false),
                    icon: Icons.skip_next_rounded,
                    fill: c.tint,
                    color: c.accent,
                    height: 45,
                    size: 14,
                  ),
                ),
                gap(9),
                Expanded(
                  child: Btn(
                    '自动执行',
                    () => store.playback(true),
                    icon: Icons.play_arrow_rounded,
                    height: 45,
                    size: 14,
                  ),
                ),
              ],
            ),
          gap(6),
          Center(
            child: link(
              c,
              '载入处理页',
              () => store.fromChart(p, invert: store.reverse),
              icon: Icons.tune_rounded,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> inspect(Studio store, Plan p) => store.sheet<void>(
  (c) => SlidePanel(
    '执行顺序',
    subtitle: '${p.count} 次变换 · 输出 ${p.output ? 'JPG' : 'PNG'}',
    children: [
      for (final (i, s) in p.steps.indexed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              tag(c, pad(i + 1)),
              gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(s.title, size: 15, weight: 7, color: c.fg),
                    label(s.detail, size: 13, color: c.muted),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  ),
);

class SecretSheet extends StatefulWidget {
  const SecretSheet({super.key, required this.plan});
  final Plan plan;
  @override
  State<SecretSheet> createState() => _SecretSheetState();
}

class _SecretSheetState extends State<SecretSheet> {
  late final fields = {
    for (final i in widget.plan.missing) i: TextEditingController(),
  };
  int? error;
  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  void submit() {
    for (final e in fields.entries) {
      if (e.value.text.trim().isEmpty) {
        setState(() => error = e.key);
        return;
      }
    }
    Navigator.pop(
      context,
      widget.plan.filled({for (final e in fields.entries) e.key: e.value.text}),
    );
  }

  @override
  Widget build(BuildContext c) => SlidePanel(
    '补填种子',
    subtitle: '步骤图没有嵌入以下种子。每个编号只需输入一次。',
    footer: Btn('确认并继续', submit, icon: Icons.arrow_forward_rounded),
    children: [
      for (final e in fields.entries) ...[
        gap(12),
        SeedBox(
          controller: e.value,
          hint:
              '种子 ${e.key} · ${widget.plan.steps.firstWhere((op) => op.slot == e.key).title}',
          error: error == e.key ? '请填写种子 ${e.key}' : null,
        ),
      ],
      noteLine(c, '种子只在内存中使用，无法自动验证是否正确。'),
    ],
  );
}
