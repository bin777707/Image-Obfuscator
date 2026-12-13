part of '../../main.dart';

/// The catalog and each detail route receive ONE completed model. No per-license setState
/// and no eagerly-built tree of all the paragraphs in a large component.
class _NoticeLoad<T> extends StatefulWidget {
  const _NoticeLoad({required this.load, required this.render});
  final Future<T> Function() load;
  final Widget Function(T) render;
  @override
  State<_NoticeLoad<T>> createState() => _NoticeLoadState<T>();
}

class _NoticeLoadState<T> extends State<_NoticeLoad<T>> {
  late Future<T> future = widget.load();
  @override
  Widget build(BuildContext c) => FutureBuilder<T>(
    future: future,
    builder: (c, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                label('许可内容加载失败', color: c.muted),
                link(c, '重试', () {
                  final retry = widget.load();
                  setState(() {
                    future = retry;
                  });
                }, icon: Icons.refresh_rounded),
              ],
            ),
          ),
        );
      }
      if (snapshot.hasData) return widget.render(snapshot.requireData);
      return Center(
        child: MediaQuery.disableAnimationsOf(c)
            ? label('正在读取许可…', color: c.muted)
            : SizedBox.square(
                dimension: 23,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: c.accent,
                  semanticsLabel: '正在读取许可',
                ),
              ),
      );
    },
  );
}

class LicensesHome extends StatefulWidget {
  const LicensesHome({super.key, required this.store});
  final Studio store;
  @override
  State<LicensesHome> createState() => _LicensesHomeState();
}

class _LicensesHomeState extends State<LicensesHome> {
  final filter = TextEditingController();
  final scroll = ScrollController(keepScrollOffset: false);
  @override
  void dispose() {
    filter.dispose();
    scroll.dispose();
    super.dispose();
  }

  void search(String _) {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {});
  }

  Widget field(BuildContext c) => TextField(
    key: const ValueKey('licenseFilter'),
    controller: filter,
    autocorrect: false,
    enableSuggestions: false,
    textInputAction: TextInputAction.search,
    onChanged: search,
    style: TextStyle(color: c.fg, fontSize: 15),
    decoration: InputDecoration(
      filled: true,
      fillColor: c.plate,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
      prefixIcon: Icon(Icons.search_rounded, color: c.muted, size: 22),
      suffixIcon: filter.text.isEmpty
          ? null
          : IconButton(
              tooltip: '清空搜索',
              onPressed: () {
                filter.clear();
                search('');
              },
              icon: Icon(Icons.close_rounded, color: c.muted, size: 20),
            ),
      hintText: '搜索组件名称',
      hintStyle: TextStyle(color: c.hint),
      border: OutlineInputBorder(
        borderRadius: rr(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: rr(16),
        borderSide: BorderSide(color: c.accent),
      ),
    ),
  );

  void inspectGroup(NoticeGroup group) {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.store.push(LicenseText(library: widget.store.notices, group: group));
  }

  Widget rows(BuildContext c, NoticeIndex book, bool tight) {
    final visible = book.matching(filter.text);
    final q = filter.text.trim();
    if (visible.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              stamp(c, Icons.search_off_rounded, size: 48),
              gap(12),
              label('没有匹配的组件', color: c.muted, weight: 6),
              link(c, '查看全部', () {
                filter.clear();
                search('');
              }),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        if (!tight)
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 17, 3, 11),
            child: Row(
              children: [
                label(
                  q.isEmpty ? '全部组件' : '搜索结果',
                  size: 16.5,
                  weight: 7,
                  color: c.fg,
                ),
                gap(8),
                tag(c, '${visible.length}', size: 11.5),
                if (q.isEmpty)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: label(
                          '${book.count} 条声明',
                          size: 12,
                          color: c.muted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: ClipRRect(
            borderRadius: rr(18),
            child: ColoredBox(
              color: c.plate,
              child: Scrollbar(
                controller: scroll,
                child: ListView.builder(
                  key: const ValueKey('licenseGroups'),
                  controller: scroll,
                  primary: false,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.zero,
                  itemCount: visible.length,
                  itemExtent: MediaQuery.textScalerOf(c).scale(14) > 16
                      ? 75
                      : 61,
                  cacheExtent: 150,
                  itemBuilder: (c, i) {
                    final group = visible[i];
                    final highlighted = group.name == 'flutter';
                    return press(
                      key: ValueKey('package-${group.name}'),
                      onTap: () => inspectGroup(group),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : Border(
                                  top: BorderSide(color: c.border, width: .65),
                                ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              if (highlighted)
                                const FlutterLogo(size: 21)
                              else
                                Icon(
                                  Icons.inventory_2_outlined,
                                  size: 19,
                                  color: c.muted,
                                ),
                              gap(11),
                              Expanded(
                                child: label(
                                  group.name,
                                  color: highlighted ? c.accent : c.fg,
                                  size: 14.5,
                                  weight: 6,
                                  lines: 2,
                                ),
                              ),
                              gap(5),
                              label(
                                '${group.documents.length} 条',
                                size: 12.5,
                                color: c.muted,
                              ),
                              gap(7),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: c.hint,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext c) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: barStyle(c.night),
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 690),
            child: LayoutBuilder(
              builder: (c, box) {
                final short = box.maxHeight < 205;
                return Column(
                  children: [
                    if (!short)
                      HeadBar(
                        '开源许可',
                        subtitle:
                            box.maxWidth < 360 ||
                                MediaQuery.textScalerOf(c).scale(14) > 16
                            ? '图片混淆 $appVersion  ·  Flutter'
                            : '图片混淆 $appVersion  ·  Powered by Flutter',
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        short ? 7 : c.edge,
                        short ? 1 : 8,
                        c.edge,
                        short ? 6 : 0,
                      ),
                      child: Row(
                        children: [
                          if (short)
                            roundButton(
                              c,
                              Icons.arrow_back_ios_new_rounded,
                              '返回',
                              () => Navigator.maybePop(c),
                              bg: Colors.transparent,
                              size: 35,
                            ),
                          Expanded(child: field(c)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          c.edge,
                          0,
                          c.edge,
                          short ? 0 : 14,
                        ),
                        child: _NoticeLoad<NoticeIndex>(
                          load: widget.store.notices.index,
                          render: (book) => rows(c, book, short),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class LicenseText extends StatefulWidget {
  const LicenseText({super.key, required this.library, required this.group});
  final NoticeLibrary library;
  final NoticeGroup group;
  @override
  State<LicenseText> createState() => _LicenseTextState();
}

class _LicenseTextState extends State<LicenseText> {
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> copy(int i) async {
    String message = '已复制第 ${i + 1} 条许可原文';
    try {
      await Clipboard.setData(ClipboardData(text: widget.group.documents[i]));
    } on PlatformException {
      message = '暂时无法复制，请重试。';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 1)),
      );
  }

  Widget paragraph(BuildContext c, NoticeLine row, int i) {
    final n = row.document + 1;
    return Padding(
      key: ValueKey('notice-line-$i'),
      padding: EdgeInsets.only(top: row.first ? 0 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (row.first) ...[
            if (i != 0) ...[gap(18), line(c), gap(9)],
            Row(
              children: [
                tag(c, '声明  ${pad(n)}', icon: Icons.article_outlined),
                const Spacer(),
                link(
                  c,
                  '复制原文',
                  () => copy(row.document),
                  icon: Icons.copy_outlined,
                  size: 13,
                ),
              ],
            ),
            gap(7),
          ],
          Padding(
            padding: EdgeInsets.only(left: row.indent.clamp(0, 3) * 12.0),
            child: Text(
              row.text,
              textAlign: row.centered ? TextAlign.center : TextAlign.start,
              style: TextStyle(
                fontSize: 14.4,
                color: c.fg,
                height: 1.58,
                fontWeight: row.centered ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: barStyle(c.night),
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 690),
            child: Column(
              children: [
                HeadBar(
                  widget.group.name,
                  subtitle: '开源许可 · ${widget.group.documents.length} 条声明',
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(c.edge, 6, c.edge, 13),
                    child: ClipRRect(
                      borderRadius: rr(20),
                      child: ColoredBox(
                        color: c.plate,
                        child: _NoticeLoad<List<NoticeLine>>(
                          load: () => widget.library.lines(widget.group),
                          render: (lines) => Scrollbar(
                            controller: scroll,
                            child: ListView.builder(
                              key: const ValueKey('licenseText'),
                              controller: scroll,
                              primary: false,
                              cacheExtent: 180,
                              itemCount: lines.length,
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                12,
                                18,
                                30,
                              ),
                              itemBuilder: (c, i) => paragraph(c, lines[i], i),
                            ),
                          ),
                        ),
                      ),
                    ),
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
