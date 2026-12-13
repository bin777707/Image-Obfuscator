part of '../main.dart';

// Custom Flutter surfaces and controls, without Android widget styles or an embedded web page.
const ink = Color(0xff191b2d),
    violet = Color(0xff5849e5),
    peach = Color(0xffff825f),
    paper = Color(0xfff6f7fb);

extension Tones on BuildContext {
  bool get night => Theme.of(this).brightness == Brightness.dark;
  Color get fg => night ? const Color(0xfff1f2fb) : ink;
  Color get muted => night ? const Color(0xffa9adbf) : const Color(0xff70768a);
  Color get hint => night ? const Color(0xff888da3) : const Color(0xff9296aa);
  Color get border => night ? const Color(0xff303344) : const Color(0xffe8eaf3);
  Color get soft => night ? const Color(0xff292c3c) : const Color(0xfff2f3f8);
  Color get plate => night ? const Color(0xff1d202d) : Colors.white;
  Color get accent => night ? const Color(0xffb3aaff) : const Color(0xff5143da);
  Color get tint => night ? const Color(0xff333053) : const Color(0xffeeedff);
  Color get green => night ? const Color(0xff5ddabb) : const Color(0xff0a886c);
  Color get mint => night ? const Color(0xff1f3c38) : const Color(0xffe4f7f0);
  Color get lightOrange =>
      night ? const Color(0xff453338) : const Color(0xffffede6);
  Color get orange => night ? const Color(0xffffad8b) : const Color(0xffb8491f);
  Color get red => night ? const Color(0xffffaca5) : const Color(0xffc23d40);
  bool get tight => MediaQuery.sizeOf(this).width < 365;
  double get edge => tight ? 15 : 20;
}

SystemUiOverlayStyle barStyle(bool night) =>
    (night ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: night
          ? Brightness.light
          : Brightness.dark,
    );
BorderRadius rr(double n) => BorderRadius.circular(n);
SizedBox gap(double n) => SizedBox(height: n, width: n);
Text label(
  String value, {
  double size = 14,
  Color? color,
  int weight = 5,
  int? lines = 1,
  double height = 1.36,
  TextAlign? align,
  double? tracking,
}) => Text(
  value,
  textAlign: align,
  maxLines: lines,
  overflow: lines == null ? null : TextOverflow.ellipsis,
  style: TextStyle(
    color: color,
    fontSize: size,
    height: height,
    letterSpacing: tracking,
    fontWeight: FontWeight.values[weight - 1],
    fontFeatures: const [ui.FontFeature.tabularFigures()],
  ),
);
Widget press({
  required Widget child,
  required VoidCallback? onTap,
  String? hint,
  Key? key,
  bool feedback = false,
}) {
  final area = feedback && onTap != null
      ? PressFeedback(key: key, onTap: onTap, child: child)
      : GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: child,
        );
  if (hint == null)
    return Semantics(button: true, enabled: onTap != null, child: area);
  return Semantics(
    button: true,
    label: hint,
    enabled: onTap != null,
    child: Tooltip(message: hint, excludeFromSemantics: true, child: area),
  );
}

Widget line(BuildContext c) => Container(height: 1, color: c.border);
List<BoxShadow> castShadow(BuildContext c, {bool light = false}) => [
  BoxShadow(
    color: c.night
        ? const Color(0x16000000)
        : Color(light ? 0x070e1645 : 0x0a091948),
    blurRadius: 16,
    offset: const Offset(0, 5),
  ),
];

class Panel extends StatelessWidget {
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool shade, stroke;
  const Panel({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.shade = true,
    this.stroke = false,
  });
  @override
  Widget build(BuildContext c) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? c.plate,
      borderRadius: rr(radius),
      border: stroke ? Border.all(color: c.border) : null,
      boxShadow: shade ? castShadow(c) : null,
    ),
    child: child,
  );
}

Widget roundButton(
  BuildContext c,
  IconData icon,
  String hint,
  VoidCallback? action, {
  Color? bg,
  Color? color,
  double size = 40,
  double iconSize = 21,
  bool shade = false,
  double? radius,
  Key? key,
}) => press(
  key: key,
  hint: hint,
  feedback: true,
  onTap: action,
  child: Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: rr(radius ?? size / 2),
      color: bg ?? c.plate,
      boxShadow: shade ? castShadow(c) : null,
    ),
    child: Icon(
      icon,
      size: iconSize,
      color: action == null ? c.hint : color ?? c.fg,
    ),
  ),
);
Widget stamp(
  BuildContext c,
  IconData icon, {
  double size = 42,
  double? iconSize,
  Color? bg,
  Color? color,
}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(color: bg ?? c.tint, borderRadius: rr(size * .32)),
  child: Icon(icon, color: color ?? c.accent, size: iconSize ?? size * .53),
);
Widget tag(
  BuildContext c,
  String text, {
  Color? bg,
  Color? color,
  IconData? icon,
  double size = 12,
}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
  decoration: BoxDecoration(borderRadius: rr(12), color: bg ?? c.tint),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) ...[
        Icon(icon, size: 14, color: color ?? c.accent),
        gap(4),
      ],
      Flexible(
        child: label(text, size: size, color: color ?? c.accent, weight: 6),
      ),
    ],
  ),
);
Widget link(
  BuildContext c,
  String title,
  VoidCallback? onTap, {
  IconData? icon,
  Color? color,
  double size = 13.5,
  Key? key,
}) => press(
  key: key,
  onTap: onTap,
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: color ?? c.accent),
          gap(4),
        ],
        Flexible(
          child: label(title, color: color ?? c.accent, size: size, weight: 6),
        ),
      ],
    ),
  ),
);
Widget heading(BuildContext c, String title, {Widget? right, Widget? badge}) =>
    SizedBox(
      height: 49,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    label(title, size: 18.5, weight: 8, color: c.fg),
                    if (badge != null) ...[gap(8), badge],
                  ],
                ),
              ),
            ),
          ),
          if (right != null) right,
        ],
      ),
    );

class Btn extends StatelessWidget {
  const Btn(
    this.title,
    this.onTap, {
    super.key,
    this.icon,
    this.fill,
    this.color,
    this.height = 50,
    this.radius = 15,
    this.size = 15,
    this.arrow = false,
    this.bold = true,
  });
  final String title;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? fill, color;
  final double height, radius, size;
  final bool arrow, bold;
  @override
  Widget build(BuildContext c) {
    final text = color ?? Colors.white;
    return Opacity(
      opacity: onTap == null ? 0.47 : 1,
      child: press(
        onTap: onTap,
        feedback: true,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: fill ?? violet,
            borderRadius: rr(radius),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: height < 43 ? 18 : 21, color: text),
                gap(6),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: label(
                    title,
                    color: text,
                    size: size,
                    weight: bold ? 7 : 5,
                  ),
                ),
              ),
              if (arrow) ...[
                gap(6),
                Icon(Icons.arrow_forward_rounded, color: text, size: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class Split extends StatelessWidget {
  const Split({
    super.key,
    required this.words,
    required this.selected,
    required this.onPick,
    this.height = 40,
    this.tint = false,
  });
  final List<String> words;
  final int selected;
  final ValueChanged<int> onPick;
  final double height;
  final bool tint;
  @override
  Widget build(BuildContext c) => Container(
    height: height,
    decoration: BoxDecoration(color: c.soft, borderRadius: rr(13)),
    padding: const EdgeInsets.all(4),
    child: Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedAlign(
            duration: c.motion(175),
            curve: Curves.easeOutCubic,
            alignment: Alignment(
              words.length == 1 ? 0 : 2 * selected / (words.length - 1) - 1,
              0,
            ),
            child: FractionallySizedBox(
              widthFactor: 1 / words.length,
              heightFactor: 1,
              child: DecoratedBox(
                key: const ValueKey('slideChoice'),
                decoration: BoxDecoration(
                  borderRadius: rr(10),
                  boxShadow: castShadow(c, light: true),
                  color: tint ? violet : c.plate,
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (int i = 0; i < words.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == selected,
                  child: press(
                    onTap: () => onPick(i),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: label(
                          words[i],
                          size: 13.5,
                          color: i == selected
                              ? (tint ? Colors.white : c.accent)
                              : c.muted,
                          weight: i == selected ? 7 : 5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

Widget thumb(
  Uint8List? data, {
  double w = 42,
  double? h,
  double radius = 12,
  BoxFit fit = BoxFit.cover,
}) => ClipRRect(
  borderRadius: rr(radius),
  child: SizedBox(
    width: w,
    height: h ?? w,
    child: data == null
        ? Image.asset('assets/lake.webp', fit: fit)
        : Image.memory(data, fit: fit, gaplessPlayback: true),
  ),
);
Widget emptyThumb(BuildContext c, int n) => stamp(
  c,
  Icons.image_outlined,
  size: n.toDouble(),
  color: c.hint,
  bg: c.soft,
);
Widget choice(
  BuildContext c, {
  required IconData icon,
  required String title,
  String? body,
  required VoidCallback onTap,
  Widget? trailing,
  Color? bg,
  Color? color,
  double padding = 6,
}) => press(
  onTap: onTap,
  child: Padding(
    padding: EdgeInsets.symmetric(vertical: padding),
    child: Row(
      children: [
        stamp(c, icon, bg: bg, color: color),
        gap(12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label(title, size: 15, weight: 7, color: c.fg),
              if (body != null) ...[
                gap(3),
                label(body, size: 12.5, color: c.muted, lines: 2),
              ],
            ],
          ),
        ),
        gap(7),
        trailing ??
            Icon(Icons.arrow_forward_ios_rounded, size: 15, color: c.hint),
      ],
    ),
  ),
);
Widget noteLine(BuildContext c, String text, {bool warn = false}) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 10, 2, 3),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        warn ? Icons.info_outline_rounded : Icons.lock_outline_rounded,
        size: 15,
        color: warn ? c.orange : c.muted,
      ),
      gap(6),
      Expanded(
        child: label(
          text,
          size: 12.5,
          color: warn ? c.orange : c.muted,
          lines: null,
          height: 1.45,
        ),
      ),
    ],
  ),
);
