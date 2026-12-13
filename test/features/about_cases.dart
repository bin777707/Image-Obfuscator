part of '../studio_test.dart';

void registerAboutCases() {
  testWidgets(
    'About page: correct title, credit above license; landscape no old illustration',
    (t) async {
      final m = Host(
        notices: NoticeLibrary(
          indexLoader: () async => NoticeIndex([
            NoticeGroup('flutter', ['Original license']),
          ], 1),
        ),
      );
      await m.launch(t);
      expect(find.image(const AssetImage('assets/cape.webp')), findsOneWidget);
      await tab(t, 1);
      expect(find.image(const AssetImage('assets/cape.webp')), findsOneWidget);
      await tab(t, 3);
      expect(find.text('关于'), findsNWidgets(2));
      expect(find.text('design by RyanbinZ'), findsOneWidget);
      expect(
        t.getBottomLeft(find.text('design by RyanbinZ')).dy,
        lessThan(t.getTopLeft(find.text('开源许可')).dy),
      );
      await m.shot(t, 'about');
      await text(t, '开源许可');
      expect(find.byType(LicensesHome), findsOneWidget);
      expect(key('package-flutter'), findsOneWidget);
      await back(t);
    },
  );

  testWidgets(
    'Real license browser is lazy, searchable, cached and scrolls on small keyboards',
    (t) async {
      final loaded = await t.runAsync(() async {
        final lib = NoticeLibrary();
        final catalog = await lib.index();
        final icu = catalog.groups.firstWhere((g) => g.name == 'icu');
        return (catalog, icu, await lib.lines(icu));
      });
      final (catalog, icu, lines) = loaded!;
      int catalogs = 0, bodies = 0;
      final provider = NoticeLibrary(
        indexLoader: () async {
          catalogs++;
          return catalog;
        },
        lineLoader: (raw) async {
          bodies++;
          expect(raw, same(icu.documents));
          return lines;
        },
      );
      final m = Host(notices: provider);
      await m.launch(t);
      await tab(t, 3);
      await text(t, '开源许可');
      expect(catalogs, 1);
      expect(bodies, 0);
      expect(find.byType(LicensePage), findsNothing);
      expect(key('package-flutter'), findsOneWidget);
      int built(String prefix) => find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key as ValueKey<String>).value.startsWith(prefix),
          )
          .evaluate()
          .length;
      final shown = built('package-');
      expect(shown, inInclusiveRange(1, 23));
      await m.shot(t, 'licenses');
      await t.enterText(key('licenseFilter'), 'not-present-xyz');
      await settled(t);
      expect(find.text('没有匹配的组件'), findsOneWidget);
      await t.enterText(key('licenseFilter'), 'ICU');
      await settled(t);
      await tap(t, key('package-icu'));
      expect(bodies, 1);
      expect(find.byType(LicenseText), findsOneWidget);
      final parts = built('notice-line-');
      debugPrint(
        'Lazy license screen: $shown/${catalog.groups.length} groups and $parts/${lines.length} ICU blocks built initially',
      );
      expect(parts, inInclusiveRange(1, 20));
      expect(key('notice-line-0'), findsOneWidget);
      expect(key('notice-line-${lines.length - 1}'), findsNothing);
      await m.shot(t, 'license-text');
      String? clipboard;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData')
          clipboard = call.arguments['text'];
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tap(t, find.text('复制原文').first);
      expect(clipboard, icu.documents.first);
      await t.pump(const Duration(seconds: 2));
      await settled(t);
      await t.fling(key('licenseText'), const Offset(0, -565), 2300);
      await settled(t);
      expect(key('notice-line-0'), findsNothing);
      expect(built('notice-line-'), lessThan(25));
      await back(t);
      await tap(t, key('package-icu'));
      await back(t);
      expect(bodies, 1);
      expect(catalogs, 1);
      await tap(t, find.byTooltip('清空搜索'));
      await back(t);
      await text(t, '开源许可');
      expect(catalogs, 1);
      t.view.physicalSize = const Size(320, 600);
      t.platformDispatcher.textScaleFactorTestValue = 1.35;
      await settled(t);
      await m.shot(t, 'license-narrow');
      await t.enterText(key('licenseFilter'), 'lib');
      t.view.viewInsets = const FakeViewPadding(bottom: 276);
      await settled(t);
      t.view.physicalSize = const Size(700, 333);
      t.view.viewInsets = const FakeViewPadding(bottom: 223);
      await settled(t);
      expect(key('licenseFilter'), findsOneWidget);
      await t.enterText(key('licenseFilter'), 'flutter');
      await settled(t);
      expect(key('package-flutter'), findsOneWidget);
      t.view.resetViewInsets();
      await settled(t);
      await back(t);
    },
  );

  testWidgets(
    'License index retries load failures; leaving while loading does not rebuild disposed UI',
    (t) async {
      final pending = Completer<NoticeIndex>();
      int builds = 0;
      final m = Host(
        notices: NoticeLibrary(
          indexLoader: () async {
            builds++;
            if (builds == 1) throw const FormatException();
            return pending.future;
          },
        ),
      );
      await m.launch(t);
      await tab(t, 3);
      await text(t, '开源许可');
      expect(find.text('重试'), findsOneWidget);
      await t.tap(find.text('重试'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      expect(builds, 2);
      await back(t);
      pending.complete(
        NoticeIndex([
          NoticeGroup('foo', ['a']),
        ], 1),
      );
      await settled(t);
      await text(t, '开源许可');
      expect(key('package-foo'), findsOneWidget);
      expect(builds, 2);
    },
  );
}
