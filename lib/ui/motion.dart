part of '../main.dart';

// Short, event-driven motion. There is no looping decoration or second editor subtree
// during a transition. Respect the platform's reduced-motion preference.
extension StudioMotion on BuildContext {
  bool get still => MediaQuery.disableAnimationsOf(this);
  Duration motion(int ms) => still ? Duration.zero : Duration(milliseconds: ms);
}

class PageArrival extends StatelessWidget {
  const PageArrival({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext c) => ClipRect(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: c.still ? 0.0 : 9.0, end: 0.0),
      duration: c.motion(190),
      curve: Curves.easeOutCubic,
      child: RepaintBoundary(child: child),
      builder: (c, dy, content) => Transform.translate(
        offset: Offset(0, c.still ? 0 : dy),
        child: content,
      ),
    ),
  );
}

/// Keep the gesture's hit area fixed. A quick touch can finish its small press and spring
/// back without delaying the action; scroll/drag cancellation releases it immediately.
class PressFeedback extends StatefulWidget {
  const PressFeedback({super.key, required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;
  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback>
    with SingleTickerProviderStateMixin {
  bool held = false;
  late final AnimationController effect;
  @override
  void initState() {
    super.initState();
    effect =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 68),
          reverseDuration: const Duration(milliseconds: 125),
        )..addStatusListener((status) {
          if (!held && status == AnimationStatus.completed) effect.reverse();
        });
  }

  late final scale = effect
      .drive(CurveTween(curve: Curves.easeOutQuad))
      .drive(Tween<double>(begin: 1, end: .968));
  @override
  void dispose() {
    effect.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final enabled = !c.still;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: enabled
          ? (_) {
              held = true;
              effect.forward();
            }
          : null,
      onTapUp: enabled
          ? (_) {
              held = false;
              if (effect.isCompleted) effect.reverse();
            }
          : null,
      onTapCancel: enabled
          ? () {
              held = false;
              effect.reverse();
            }
          : null,
      child: enabled
          ? ScaleTransition(scale: scale, child: widget.child)
          : widget.child,
    );
  }
}

/// Mask the existing image without laying it out again, or rebuilding the FAQ and license card.
class ComparisonClip extends CustomClipper<Rect> {
  ComparisonClip(this.position) : super(reclip: position);
  final ValueNotifier<double> position;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * position.value, size.height);
  @override
  bool shouldReclip(ComparisonClip oldClipper) =>
      oldClipper.position != position;
}
