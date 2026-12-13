part of '../../main.dart';

class RoundPicker extends StatelessWidget {
  const RoundPicker({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext c) => Container(
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(color: c.soft, borderRadius: rr(13)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        roundButton(
          c,
          Icons.remove_rounded,
          '减少一轮',
          value <= 1 ? null : () => onChanged(value - 1),
          size: 31,
          radius: 10,
          iconSize: 18,
          bg: value <= 1 ? Colors.transparent : c.plate,
        ),
        SizedBox(
          width: c.tight ? 42 : 50,
          child: label(
            '$value 轮',
            align: TextAlign.center,
            color: c.fg,
            size: 13.5,
            weight: 7,
          ),
        ),
        roundButton(
          c,
          Icons.add_rounded,
          '增加一轮',
          value >= 5 ? null : () => onChanged(value + 1),
          bg: c.plate,
          size: 31,
          radius: 10,
          iconSize: 18,
          color: c.accent,
        ),
      ],
    ),
  );
}

class SeedBox extends StatefulWidget {
  const SeedBox({
    super.key,
    required this.controller,
    required this.hint,
    this.error,
  });
  final TextEditingController controller;
  final String hint;
  final String? error;
  @override
  State<SeedBox> createState() => _SeedBoxState();
}

class _SeedBoxState extends State<SeedBox> {
  bool obscure = true;
  @override
  Widget build(BuildContext c) => TextField(
    controller: widget.controller,
    obscureText: obscure,
    enableSuggestions: false,
    autocorrect: false,
    enableIMEPersonalizedLearning: false,
    textInputAction: TextInputAction.done,
    style: TextStyle(fontSize: 15, color: c.fg),
    decoration: InputDecoration(
      hintText: widget.hint,
      errorText: widget.error,
      hintStyle: TextStyle(color: c.muted, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(vertical: 15),
      filled: true,
      fillColor: c.soft,
      border: OutlineInputBorder(
        borderRadius: rr(15),
        borderSide: BorderSide.none,
      ),
      prefixIcon: Icon(Icons.key_rounded, color: c.muted, size: 20),
      suffixIcon: IconButton(
        tooltip: obscure ? '显示种子' : '隐藏种子',
        onPressed: () => setState(() => obscure = !obscure),
        icon: Icon(
          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 19,
          color: c.muted,
        ),
      ),
    ),
  );
}

class OpEditor extends StatefulWidget {
  const OpEditor({
    super.key,
    required this.store,
    required this.initial,
    required this.number,
    required this.adding,
  });
  final Studio store;
  final Op initial;
  final int number;
  final bool adding;
  @override
  State<OpEditor> createState() => _OpEditorState();
}

class _OpEditorState extends State<OpEditor> {
  late String mode = widget.initial.id;
  late int rounds = widget.initial.rounds;
  late bool back = widget.initial.back;
  late bool? fmt = widget.initial.format;
  late final TextEditingController seed = TextEditingController(
    text: widget.initial.seed,
  );
  String? error;
  @override
  void dispose() {
    seed.dispose();
    super.dispose();
  }

  void submit() {
    final value = mode == 'gilbert' ? '' : seed.text.trim();
    if (fmt == null &&
        value.isEmpty &&
        (mode == 'password' ||
            (widget.initial.seed == null && mode == widget.initial.id))) {
      setState(() => error = '请填写原种子。');
      return;
    }
    Navigator.pop(
      context,
      fmt != null
          ? Op(format: fmt)
          : Op(id: mode, rounds: rounds, seed: value, back: back),
    );
  }

  @override
  Widget build(BuildContext c) => SlidePanel(
    '${widget.adding ? '添加' : '编辑'}第 ${widget.number} 步',
    footer: Btn(
      widget.adding ? '添加到末尾' : '保存步骤',
      submit,
      icon: widget.adding ? Icons.add_rounded : Icons.check_rounded,
    ),
    children: [
      if (fmt != null)
        Split(
          words: const ['PNG', 'JPG'],
          selected: fmt! ? 1 : 0,
          onPick: (v) => setState(() => fmt = v == 1),
        )
      else ...[
        AlgoGrid(
          store: widget.store,
          selected: mode,
          onPick: (value) => setState(() {
            mode = value;
            error = null;
          }),
        ),
        gap(9),
        label(
          widget.store.hints[mode] ?? '选择算法，再设置方向、轮数与种子。',
          lines: 2,
          size: 13,
          color: c.muted,
        ),
        gap(14),
        Row(
          children: [
            Expanded(
              child: Split(
                words: const ['混淆', '解混淆'],
                selected: back ? 1 : 0,
                onPick: (i) => setState(() => back = i == 1),
              ),
            ),
            gap(10),
            RoundPicker(
              value: rounds,
              onChanged: (n) => setState(() => rounds = n),
            ),
          ],
        ),
        gap(13),
        if (mode != 'gilbert')
          SeedBox(
            controller: seed,
            hint: mode == 'password' ? '种子（必填）' : '种子（可选）',
            error: error,
          )
        else
          noteLine(c, 'Gilbert 曲线使用固定顺序，不需要种子。'),
      ],
    ],
  );
}

class AlgoGrid extends StatelessWidget {
  const AlgoGrid({
    super.key,
    required this.store,
    required this.selected,
    required this.onPick,
  });
  final Studio store;
  final String selected;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext c) => LayoutBuilder(
    builder: (c, constraints) {
      final columns = constraints.maxWidth > 485 ? 3 : 2;
      final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in titles.entries)
            press(
              key: ValueKey('algo_${entry.key}'),
              onTap: () => onPick(entry.key),
              child: Container(
                width: width,
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: entry.key == selected ? c.tint : c.soft,
                  borderRadius: rr(13),
                  border: Border.all(
                    width: 1.5,
                    color: entry.key == selected
                        ? c.accent
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  children: [
                    thumb(
                      store.thumbnails[entry.key],
                      w: c.tight ? 29 : 34,
                      radius: 9,
                    ),
                    gap(7),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: label(
                          entry.value,
                          size: 13.5,
                          weight: 6,
                          color: entry.key == selected ? c.accent : c.fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class RecipeChoices extends StatelessWidget {
  const RecipeChoices({super.key, required this.store});
  final Studio store;
  @override
  Widget build(BuildContext c) {
    Widget item(String id, IconData icon, String title, String description) =>
        choice(
          c,
          icon: icon,
          title: title,
          body: description,
          onTap: () => Navigator.pop(c, id),
          padding: 10,
        );
    return SlidePanel(
      '编排步骤',
      children: [
        item('pick', Icons.file_open_outlined, '导入步骤图', '自动解密原始 PNG，默认按反向还原'),
        if ((store.lastBatch?.plan.count ?? 0) > 0)
          item('last', Icons.copy_all_outlined, '复用上次图集步骤', '按正向载入上次图集执行的步骤'),
        if (store.packed != null)
          item('embedded', Icons.folder_zip_outlined, '使用压缩包内的步骤图', '自动选择反向解开'),
        if (store.imported != null)
          item('imported', Icons.layers_outlined, '使用步骤页的图', '使用已导入的步骤图反向解开'),
        if ((store.current?.applied.count ?? 0) > 0)
          item('log', Icons.history_rounded, '复用已执行的记录', '按正向执行已记录的操作'),
        item(
          'inverse',
          Icons.swap_vert_rounded,
          '逆序并切换方向',
          '倒序执行每个变换的逆操作，输出 PNG',
        ),
        item('reset', Icons.restart_alt_rounded, '重置设置', '仅重置当前编排，不影响已处理的图片'),
      ],
    );
  }
}
