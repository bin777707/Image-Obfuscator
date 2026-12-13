part of '../studio_test.dart';

void registerMotionLayoutCases() {
  testWidgets(
    'Dark mode, narrow screen, enlarged text, portrait and landscape',
    (t) async {
      final m = Host();
      await m.launch(t, size: const Size(320, 620), textScale: 1.30);
      await tap(t, find.byTooltip('深色模式'));
      await m.shot(t, 'narrow');
      for (final i in [1, 2, 3, 0]) {
        await tab(t, i);
      }
      t.platformDispatcher.textScaleFactorTestValue = 1.0;
      t.view.physicalSize = const Size(392, 828);
      await settled(t);
      await m.shot(t, 'dark');
      await tab(t, 1);
      await m.shot(t, 'night-read');
      await tab(t, 3);
      await m.shot(t, 'about-dark');
      await text(t, '运行自检');
      expect(find.text('12 / 12 通过'), findsOneWidget);
      t.view.physicalSize = const Size(820, 365);
      await settled(t);
      for (final i in [1, 2, 3, 0]) {
        await tab(t, i);
      }
      await m.shot(t, 'landscape');
    },
  );

  testWidgets(
    'Motion: sliding segment, button press, tab, FAQ, comparison and double-tap zoom',
    (t) async {
      final m = Host();
      await m.launch(t);
      final pill = key('slideChoice').first;
      final start = t.getCenter(pill).dx;
      await t.tap(find.text('解混淆'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 55));
      final mid = t.getCenter(pill).dx;
      await settled(t);
      final end = t.getCenter(pill).dx;
      expect(mid, greaterThan(start));
      expect(mid, lessThan(end));
      final area = key('add-gallery');
      final down = await t.startGesture(t.getCenter(area));
      await t.pump(const Duration(milliseconds: 215));
      await t.pump(const Duration(milliseconds: 96));
      final scale = t
          .widget<ScaleTransition>(
            find.descendant(of: area, matching: find.byType(ScaleTransition)),
          )
          .scale;
      expect(scale.value, lessThan(.99));
      await down.cancel();
      await settled(t);
      expect(scale.value, 1);
      expect(m.store.order.items, isEmpty);
      await t.tap(key('tab3'));
      await t.pump();
      final y = t.getTopLeft(find.byType(AboutHome)).dy;
      await settled(t);
      expect(t.getTopLeft(find.byType(AboutHome)).dy, lessThan(y));
      final clip = find.byWidgetPredicate(
        (w) => w is ClipRect && w.clipper is ComparisonClip,
      );
      final reveal = t.widget<ClipRect>(clip).clipper as ComparisonClip;
      final before = reveal.position.value;
      // Drag from the divider, not the image clipped behind it.
      await t.dragFrom(t.getCenter(clip), const Offset(76, 0));
      await settled(t);
      expect(reveal.position.value, greaterThan(before));
      expect(t.widget<ClipRect>(clip).clipper, same(reveal));
      await t.tap(find.text('如何编排多个操作？'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 45));
      final h = t.getSize(find.byType(AnimatedSize).first).height;
      await settled(t);
      expect(h, greaterThan(0));
      expect(h, lessThan(t.getSize(find.byType(AnimatedSize).first).height));
      await m.shot(t, 'about-faq');
      await tab(t, 0);
      await text(t, '载入示例');
      await tap(t, find.byTooltip('放大预览'));
      final target = find.byType(InteractiveViewer);
      double zoom() => t
          .widget<InteractiveViewer>(target)
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      Future<void> twice() async {
        await t.tap(target);
        await t.pump(const Duration(milliseconds: 70));
        await t.tap(target);
        await t.pump();
      }

      await twice();
      await t.pump(const Duration(milliseconds: 60));
      expect(zoom(), inExclusiveRange(1, 2.5));
      await settled(t);
      expect(zoom(), closeTo(2.5, .01));
      await twice();
      await settled(t);
      expect(zoom(), closeTo(1, .01));
      await back(t);
    },
  );

  testWidgets(
    'Reduced motion: no intermediate transforms or animated control movement',
    (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final m = Host();
      await m.launch(t);
      expect(
        t.widget<AnimatedAlign>(find.byType(AnimatedAlign).first).duration,
        Duration.zero,
      );
      expect(
        find.descendant(
          of: key('add-gallery'),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
      await tab(t, 3);
      expect(
        t.widget<AnimatedSize>(find.byType(AnimatedSize).first).duration,
        Duration.zero,
      );
      await tab(t, 0);
      await text(t, '载入示例');
      await tap(t, find.byTooltip('放大预览'));
      final target = find.byType(InteractiveViewer);
      await t.tap(target);
      await t.pump(const Duration(milliseconds: 70));
      await t.tap(target);
      await t.pump();
      expect(
        t
            .widget<InteractiveViewer>(target)
            .transformationController!
            .value
            .getMaxScaleOnAxis(),
        closeTo(2.5, .01),
      );
      await back(t);
    },
  );
}
