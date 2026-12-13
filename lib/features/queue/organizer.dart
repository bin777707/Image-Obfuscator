part of '../../main.dart';

class Organizer extends StatefulWidget {
  const Organizer({super.key, required this.store, required this.original});
  final Studio store;
  final QueueOrder original;
  @override
  State<Organizer> createState() => _OrganizerState();
}

class _OrganizerState extends State<Organizer> {
  late final order = widget.original.copy();
  TapOrder? taps;
  void toggle(Entry e) => setState(() {
    // Also remember the common "select none → tap a few in order" gesture.
    if (taps == null && !e.checked && !order.items.any((row) => row.checked))
      taps = TapOrder();
    if (taps != null) {
      taps!.toggle(e.id);
    } else {
      e.checked = !e.checked;
    }
  });
  void finishTaps() {
    taps?.applyTo(order);
    taps = null;
  }

  void accept() {
    finishTaps();
    Navigator.pop(context, order);
  }

  void sortBy(VoidCallback sort) {
    setState(() {
      finishTaps();
      sort();
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Widget actions(BuildContext c, List<int> selected) {
    final all = selected.length == order.items.length;
    final recording = taps;
    final left = recording == null
        ? <Widget>[
            link(
              c,
              all ? '全不选' : '全选',
              () => setState(() {
                for (final e in order.items) {
                  e.checked = !all;
                }
              }),
              icon: all
                  ? Icons.check_box_outlined
                  : Icons.check_box_outline_blank_rounded,
            ),
            gap(10),
            link(
              c,
              '反选',
              () => setState(() {
                for (final e in order.items) {
                  e.checked = !e.checked;
                }
              }),
            ),
          ]
        : <Widget>[
            link(
              c,
              '撤销',
              recording.canUndo ? () => setState(recording.undo) : null,
              icon: Icons.undo_rounded,
              color: recording.canUndo ? c.accent : c.hint,
            ),
            gap(10),
            link(c, '重新点选', () => setState(recording.clear)),
          ];
    final right = recording == null
        ? <Widget>[
            link(c, '按文件名', () => sortBy(order.byName), size: 13),
            gap(9),
            link(
              c,
              '点选排序',
              () => setState(() => taps = TapOrder()),
              icon: Icons.touch_app_outlined,
              size: 13,
            ),
          ]
        : <Widget>[
            link(
              c,
              '取消点选',
              () => setState(() => taps = null),
              icon: Icons.close_rounded,
              color: c.muted,
            ),
          ];
    Widget pack(List<Widget> group) =>
        Row(mainAxisSize: MainAxisSize.min, children: group);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: c.edge),
      child: SizedBox(
        height: 43,
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(fit: BoxFit.scaleDown, child: pack(left)),
              ),
            ),
            gap(5),
            Expanded(
              flex: 5,
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(fit: BoxFit.scaleDown, child: pack(right)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> moveTo(int i) async {
    final target = await widget.store.sheet<int>(
      (c) => MovePicker(index: i, count: order.items.length),
    );
    if (target == null || !mounted) return;
    setState(() => order.move(i, target));
    if (!scroll.hasClients) return;
    final offset = (target * 84.0 - 45).clamp(
      0.0,
      scroll.position.maxScrollExtent,
    );
    if (context.still) {
      scroll.jumpTo(offset);
      return;
    }
    scroll.animateTo(
      offset,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext c) {
    final items = order.items;
    final short =
        MediaQuery.sizeOf(c).height - MediaQuery.paddingOf(c).vertical < 415;
    final selected = taps?.selected ?? order.selected;
    final output = {for (final (n, id) in selected.indexed) id: n + 1};
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyle(c.night),
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 690),
              child: Column(
                children: [
                  HeadBar(
                    '选择与排序',
                    subtitle: '已选 ${selected.length} / ${items.length} 张',
                    right: link(
                      c,
                      '还原导入顺序',
                      () => sortBy(order.original),
                      icon: c.tight ? null : Icons.restart_alt_rounded,
                      size: 13,
                    ),
                  ),
                  if (!short)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: c.edge,
                        vertical: 7,
                      ),
                      child: Panel(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 10,
                        ),
                        radius: 15,
                        color: c.tint,
                        shade: false,
                        child: label(
                          taps == null
                              ? '「导入 #」记录原顺序。右侧数字是输出页码，拖动手柄或点页码可调整位置。'
                              : '按想要的顺序依次点图，再点可取消。右侧数字是输出页码，没点的图片不导出。',
                          size: 13,
                          color: c.accent,
                          lines: null,
                        ),
                      ),
                    ),
                  actions(c, selected),
                  Expanded(
                    child: ReorderableListView.builder(
                      scrollController: scroll,
                      buildDefaultDragHandles: false,
                      padding: EdgeInsets.symmetric(
                        horizontal: c.edge,
                        vertical: 6,
                      ),
                      itemCount: items.length,
                      itemExtent: 84,
                      proxyDecorator: (w, _, a) => Material(
                        elevation: 5,
                        color: Colors.transparent,
                        borderRadius: rr(17),
                        child: w,
                      ),
                      onReorder: (from, to) =>
                          setState(() => order.drag(from, to)),
                      itemBuilder: (c, i) {
                        final e = items[i];
                        final n = output[e.id];
                        final marked = n != null;
                        return Padding(
                          key: ValueKey('source-${e.id}'),
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Panel(
                            radius: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Row(
                              children: [
                                press(
                                  key: ValueKey('check-${e.id}'),
                                  hint: '选择导入第 ${e.ordinal} 张',
                                  onTap: () => toggle(e),
                                  child: SizedBox(
                                    width: 36,
                                    height: 64,
                                    child: AnimatedSwitcher(
                                      duration: c.motion(130),
                                      transitionBuilder: (child, a) =>
                                          ScaleTransition(
                                            scale: a,
                                            child: child,
                                          ),
                                      child: Icon(
                                        marked
                                            ? Icons.check_circle_rounded
                                            : Icons
                                                  .radio_button_unchecked_rounded,
                                        key: ValueKey(marked),
                                        color: marked ? c.accent : c.hint,
                                        size: 23,
                                      ),
                                    ),
                                  ),
                                ),
                                press(
                                  onTap: () => toggle(e),
                                  child: QueueThumb(
                                    store: widget.store,
                                    id: e.id,
                                    width: c.tight ? 44 : 51,
                                    height: 52,
                                  ),
                                ),
                                gap(10),
                                Expanded(
                                  child: press(
                                    onTap: () => toggle(e),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        label(
                                          e.name,
                                          weight: 7,
                                          color: marked ? c.fg : c.muted,
                                          size: 14,
                                        ),
                                        gap(6),
                                        label(
                                          '导入 #${e.ordinal}${widget.store.edited.contains(e.id)
                                              ? ' · 有记录'
                                              : e.zip
                                              ? ' · 包内图片'
                                              : ''}',
                                          size: 12,
                                          color: c.muted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                press(
                                  key: ValueKey('move-${e.id}'),
                                  hint: taps == null
                                      ? '移动到指定位置'
                                      : marked
                                      ? '取消第 $n 页'
                                      : '按顺序选择',
                                  onTap: () =>
                                      taps == null ? moveTo(i) : toggle(e),
                                  child: Container(
                                    alignment: Alignment.center,
                                    width: 44,
                                    height: 39,
                                    decoration: BoxDecoration(
                                      color: n == null ? c.soft : c.tint,
                                      borderRadius: rr(10),
                                    ),
                                    child: label(
                                      n == null ? '—' : pad(n),
                                      weight: 8,
                                      color: n == null ? c.hint : c.accent,
                                    ),
                                  ),
                                ),
                                if (taps == null)
                                  ReorderableDragStartListener(
                                    key: ValueKey('drag-${e.id}'),
                                    index: i,
                                    child: Container(
                                      color: Colors.transparent,
                                      width: 38,
                                      height: 70,
                                      child: Icon(
                                        Icons.drag_indicator_rounded,
                                        color: c.hint,
                                      ),
                                    ),
                                  )
                                else
                                  gap(12),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      c.edge,
                      short ? 4 : 9,
                      c.edge,
                      short ? 5 : 13,
                    ),
                    child: Btn(
                      '确认顺序  ·  ${selected.length} 张',
                      accept,
                      height: short ? 42 : 50,
                      key: const ValueKey('acceptOrder'),
                      icon: Icons.check_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MovePicker extends StatefulWidget {
  const MovePicker({super.key, required this.index, required this.count});
  final int index, count;
  @override
  State<MovePicker> createState() => _MovePickerState();
}

class _MovePickerState extends State<MovePicker> {
  late final number = TextEditingController(text: '${widget.index + 1}');
  String? error;
  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }

  void move() {
    final n = int.tryParse(number.text);
    if (n == null || n < 1 || n > widget.count) {
      setState(() => error = '请输入 1 到 ${widget.count} 之间的整数');
      return;
    }
    Navigator.pop(context, n - 1);
  }

  @override
  Widget build(BuildContext c) => SlidePanel(
    '移动图片',
    subtitle: '按队列位置移动，未勾选的图片不计入输出页码。',
    children: [
      TextField(
        autofocus: true,
        keyboardType: TextInputType.number,
        onSubmitted: (_) => move(),
        controller: number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: '目标位置（1 – ${widget.count}）',
          errorText: error,
          filled: true,
          fillColor: c.soft,
          border: OutlineInputBorder(
            borderRadius: rr(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      gap(5),
      Row(
        children: [
          link(
            c,
            '移到最前',
            () => Navigator.pop(c, 0),
            icon: Icons.vertical_align_top_rounded,
          ),
          gap(16),
          link(
            c,
            '移到最后',
            () => Navigator.pop(c, widget.count - 1),
            icon: Icons.vertical_align_bottom_rounded,
          ),
        ],
      ),
    ],
    footer: Btn('移动', move),
  );
}
