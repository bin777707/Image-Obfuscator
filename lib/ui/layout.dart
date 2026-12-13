part of '../main.dart';

Widget mainScroll(
  BuildContext c,
  List<Widget> children, {
  double max = 680,
  ScrollController? controller,
}) => Align(
  alignment: Alignment.topCenter,
  child: ConstrainedBox(
    constraints: BoxConstraints(maxWidth: max),
    child: ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(c.edge, 5, c.edge, 30),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: children,
    ),
  ),
);

class SlidePanel extends StatelessWidget {
  const SlidePanel(
    this.title, {
    super.key,
    required this.children,
    this.footer,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final Widget? footer;
  @override
  Widget build(BuildContext c) {
    final short =
        MediaQuery.sizeOf(c).height - MediaQuery.viewInsetsOf(c).bottom < 275;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(c).height * .92,
        maxWidth: 640,
      ),
      decoration: BoxDecoration(
        color: c.plate,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!short) ...[
              gap(10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(borderRadius: rr(6), color: c.border),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(c.edge, 13, c.edge, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label(title, size: 21, weight: 8, color: c.fg),
                          if (subtitle != null) ...[
                            gap(4),
                            label(
                              subtitle!,
                              size: 13,
                              color: c.muted,
                              lines: 2,
                            ),
                          ],
                        ],
                      ),
                    ),
                    roundButton(
                      c,
                      Icons.close_rounded,
                      '关闭面板',
                      () => Navigator.pop(c),
                      bg: c.soft,
                      size: 35,
                      iconSize: 20,
                    ),
                  ],
                ),
              ),
            ],
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  c.edge,
                  3,
                  c.edge,
                  footer == null ? 24 : 11,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...children,
                    if (short && footer != null) ...[gap(6), footer!],
                  ],
                ),
              ),
            ),
            if (footer != null && !short)
              Padding(
                padding: EdgeInsets.fromLTRB(c.edge, 6, c.edge, 16),
                child: footer!,
              ),
          ],
        ),
      ),
    );
  }
}

class HeadBar extends StatelessWidget {
  const HeadBar(
    this.title, {
    super.key,
    this.subtitle,
    this.right,
    this.dark = false,
    this.onBack,
  });
  final String title;
  final String? subtitle;
  final Widget? right;
  final bool dark;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext c) => SizedBox(
    height: 62,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          roundButton(
            c,
            Icons.arrow_back_ios_new_rounded,
            '返回',
            onBack ?? () => Navigator.maybePop(c),
            bg: Colors.transparent,
            color: dark ? Colors.white : c.fg,
            size: 36,
            iconSize: 19,
          ),
          gap(6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(
                  title,
                  size: 18,
                  weight: 7,
                  color: dark ? Colors.white : c.fg,
                ),
                if (subtitle != null)
                  label(
                    subtitle!,
                    size: 12.5,
                    color: dark ? Colors.white70 : c.muted,
                  ),
              ],
            ),
          ),
          if (right != null) right!,
        ],
      ),
    ),
  );
}
