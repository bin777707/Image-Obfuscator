part of '../../main.dart';

class StepComposer extends StatelessWidget {
  const StepComposer({super.key, required this.store});
  final Studio store;
  Future<void> edit([int? index]) async {
    final draft = store.draft;
    if (index == null && draft.steps.length >= 128) {
      store.note('一次最多编排 128 步。');
      return;
    }
    final old = index == null ? const Op() : draft.steps[index];
    final op = await store.sheet<Op>(
      (c) => OpEditor(
        store: store,
        initial: old,
        number: (index ?? draft.steps.length) + 1,
        adding: index == null,
      ),
    );
    if (op == null) return;
    store.setDraft(index == null ? draft.add(op) : draft.edit(index, op));
  }

  @override
  Widget build(BuildContext c) {
    final p = store.draft;
    final n = p.steps.length;
    void change(Plan value) => store.setDraft(value);
    Widget row(int i) {
      final op = p.steps[i];
      return Container(
        // Keep the single-step segment mounted across a direction/round edit.
        key: n == 1 ? const ValueKey('currentStep') : ObjectKey(op),
        margin: const EdgeInsets.only(bottom: 7),
        child: Material(
          color: Colors.transparent,
          child: Panel(
            shade: false,
            radius: 17,
            padding: EdgeInsets.fromLTRB(
              n > 1 ? 6 : 12,
              n > 1 ? 8 : 11,
              n > 1 ? 5 : 10,
              n > 1 ? 8 : 11,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    if (n > 1)
                      ReorderableDragStartListener(
                        key: ValueKey('dragStep$i'),
                        index: i,
                        child: Container(
                          color: Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 13,
                          ),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            color: c.hint,
                            size: 20,
                          ),
                        ),
                      ),
                    Expanded(
                      child: press(
                        hint: '编辑第 ${i + 1} 步',
                        onTap: () => edit(i),
                        child: Row(
                          children: [
                            if (op.action)
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  thumb(
                                    store.thumbnails[op.id],
                                    w: n > 1 ? 42 : 49,
                                    radius: 11,
                                  ),
                                  if (n > 1)
                                    Positioned(
                                      top: -4,
                                      left: -4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: violet,
                                          border: Border.all(
                                            color: c.plate,
                                            width: 1.3,
                                          ),
                                          borderRadius: rr(9),
                                        ),
                                        child: label(
                                          '${i + 1}',
                                          size: 10,
                                          weight: 7,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            else
                              stamp(c, Icons.photo_size_select_actual_outlined),
                            gap(12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  label(
                                    op.title,
                                    size: n > 1 ? 15 : 16,
                                    weight: 7,
                                    color: c.fg,
                                  ),
                                  gap(4),
                                  label(
                                    n > 1 || !op.action
                                        ? op.detail
                                        : op.id == 'gilbert'
                                        ? (c.tight ? '点此更换算法' : '无需种子 · 点击更换算法')
                                        : op.seed == null
                                        ? '需补填种子 ${op.slot}'
                                        : op.keyed
                                        ? '已设种子 · 点击编辑'
                                        : '点击设置种子与算法',
                                    size: 12.4,
                                    color: op.seed == null ? c.orange : c.muted,
                                    lines: c.tight ? 2 : 1,
                                  ),
                                ],
                              ),
                            ),
                            gap(5),
                            Icon(
                              n > 1
                                  ? Icons.edit_outlined
                                  : Icons.keyboard_arrow_down_rounded,
                              color: c.muted,
                              size: n > 1 ? 17 : 23,
                            ),
                            gap(3),
                          ],
                        ),
                      ),
                    ),
                    if (n > 1)
                      roundButton(
                        c,
                        Icons.close_rounded,
                        '移除第 ${i + 1} 步',
                        () {
                          final q = p.drop(i);
                          change(q.count == 0 ? Plan.start : q);
                        },
                        size: 34,
                        iconSize: 17,
                        color: c.hint,
                        bg: Colors.transparent,
                      ),
                  ],
                ),
                if (n == 1 && op.action) ...[
                  gap(12),
                  Row(
                    children: [
                      Expanded(
                        child: Split(
                          words: const ['混淆', '解混淆'],
                          selected: op.back ? 1 : 0,
                          onPick: (v) =>
                              change(p.edit(i, op.change(back: v == 1))),
                        ),
                      ),
                      gap(12),
                      RoundPicker(
                        value: op.rounds,
                        onChanged: (r) =>
                            change(p.edit(i, op.change(rounds: r))),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          c,
          '处理步骤',
          badge: n > 1 ? tag(c, '$n', size: 11) : null,
          right: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              link(
                c,
                '套用步骤',
                store.sources,
                icon: Icons.layers_outlined,
                color: c.muted,
                size: 13,
              ),
              gap(10),
              roundButton(
                c,
                Icons.add_rounded,
                '添加步骤',
                () => edit(),
                bg: violet,
                color: Colors.white,
                size: 35,
                radius: 12,
                iconSize: 24,
                key: const ValueKey('addStep'),
              ),
            ],
          ),
        ),
        gap(3),
        if (store.template != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                Expanded(
                  child: label(
                    store.inverted ? '已载入 · 反向解开' : '已载入 · 正向复用',
                    size: 13,
                    weight: 6,
                    color: c.accent,
                  ),
                ),
                link(
                  c,
                  '切换方向',
                  () => store.fromChart(
                    store.template!,
                    invert: !store.inverted,
                    navigate: false,
                  ),
                  icon: Icons.swap_horiz_rounded,
                ),
              ],
            ),
          ),
        if (n == 1)
          row(0)
        else
          ReorderableListView.builder(
            primary: false,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: n,
            buildDefaultDragHandles: false,
            proxyDecorator: (child, _, a) => Material(
              color: Colors.transparent,
              elevation: 4,
              borderRadius: rr(18),
              child: child,
            ),
            itemBuilder: (_, i) => row(i),
            onReorder: (from, to) => change(p.reorder(from, to)),
          ),
        if (n > 1)
          Row(
            children: [
              Expanded(child: label('拖动左侧手柄排序', color: c.muted, size: 12)),
              link(
                c,
                '逆序解开',
                () => change(p.inverse()),
                icon: Icons.swap_vert_rounded,
              ),
            ],
          ),
      ],
    );
  }
}
