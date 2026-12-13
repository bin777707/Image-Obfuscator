part of '../../main.dart';

class ZoomPage extends StatefulWidget {
  const ZoomPage({super.key, required this.photo, required this.save});
  final Photo photo;
  final VoidCallback save;
  @override
  State<ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<ZoomPage>
    with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final AnimationController zoom;
  Matrix4Tween? trajectory;
  Offset focus = Offset.zero;
  @override
  void initState() {
    super.initState();
    zoom =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 205),
        )..addListener(() {
          transform.value = trajectory!.transform(
            Curves.easeOutCubic.transform(zoom.value),
          );
        });
  }

  @override
  void dispose() {
    zoom.dispose();
    transform.dispose();
    super.dispose();
  }

  void doubleTap() {
    zoom.stop();
    final target = Matrix4.identity();
    if (transform.value.getMaxScaleOnAxis() <= 1.05) {
      target
        ..translateByDouble(-focus.dx * 1.5, -focus.dy * 1.5, 0, 1)
        ..scaleByDouble(2.5, 2.5, 1, 1);
    }
    if (context.still) {
      transform.value = target;
      return;
    }
    trajectory = Matrix4Tween(begin: transform.value.clone(), end: target);
    zoom.forward(from: 0);
  }

  @override
  Widget build(BuildContext c) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: barStyle(true),
    child: Scaffold(
      backgroundColor: const Color(0xff090b11),
      body: SafeArea(
        child: Column(
          children: [
            HeadBar(
              '查看大图',
              dark: true,
              subtitle: widget.photo.size,
              right: link(
                c,
                '导出',
                widget.save,
                icon: Icons.file_download_outlined,
                color: Colors.white,
              ),
            ),
            Expanded(
              child: GestureDetector(
                onDoubleTapDown: (d) => focus = d.localPosition,
                onDoubleTap: doubleTap,
                child: InteractiveViewer(
                  onInteractionStart: (_) => zoom.stop(),
                  transformationController: transform,
                  minScale: 1,
                  maxScale: 10,
                  child: Image.memory(
                    widget.photo.image,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: label('双击或双指缩放 · 拖动查看细节', size: 13, color: Colors.white60),
            ),
          ],
        ),
      ),
    ),
  );
}
