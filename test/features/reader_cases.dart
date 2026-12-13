part of '../studio_test.dart';

void registerReaderCases() {
  testWidgets(
    'Reading: independent tab opens embedded ZIP immediately, swipes, zooms, resumes',
    (t) async {
      final m = Host();
      await m.launch(t);
      await tab(t, 1);
      await m.shot(t, 'reading');
      await text(t, '打开 ZIP / CBZ');
      expect(m.store.tab, 1);
      expect(m.store.order.items, isEmpty);
      expect(m.plans.single.wire(), actions.inverse().wire());
      expect(m.saves, isEmpty);
      expect(find.byType(ComicView), findsOneWidget);
      await m.shot(t, 'comic');
      await text(t, '切换单页');
      await tap(t, find.byTooltip('下一页'));
      expect(m.store.reading!.index, 1);
      await t.drag(key('page1'), const Offset(-335, 0));
      await settled(t);
      expect(m.store.reading!.index, 2);
      await text(t, '放大');
      expect(find.byType(ZoomPage), findsOneWidget);
      await back(t);
      await text(t, '全屏');
      await back(t);
      expect(find.byType(ComicView), findsOneWidget);
      await back(t);
      await text(t, '继续阅读');
      expect(m.store.reading!.index, 2);
      await back(t);
      expect(m.saves, isEmpty);
      expect(m.store.lastBatch, isNull);
    },
  );

  testWidgets(
    'External recipe + images, prompt redacted slots once, re-embed without display',
    (t) async {
      final m = Host()..chart = masked;
      await m.launch(t);
      await tab(t, 1);
      await text(t, '导入步骤图');
      expect(m.ids, isEmpty);
      await text(t, '选择图片');
      expect(find.byType(SeedBox), findsOneWidget);
      await text(t, '确认并继续');
      expect(find.text('请填写种子 1'), findsOneWidget);
      await t.enterText(find.byType(TextField), '  七月  ');
      await text(t, '确认并继续');
      expect(m.plans.single.steps.map((o) => o.seed), ['七月', '七月']);
      expect(m.plans.single.steps.map((o) => o.id), ['zorder', 'shear']);
      expect(m.saves, isEmpty);
      await tap(t, find.byTooltip('阅读与导出'));
      await text(t, '单独导出步骤图');
      await text(t, '保存步骤图');
      expect(m.saves.single['keys'], true);
      expect(m.saves.single['showKeys'], false);
      await back(t);
      await tab(t, 0);
      await text(t, '图库');
      expect(m.store.order.selected.length, 4);
      expect(m.store.external!.missing, isEmpty);
    },
  );

  testWidgets(
    'Cold archive share goes straight to reader; no bulk selection required',
    (t) async {
      final m = Host()
        ..initial = {
          'archive': true,
          'uris': ['book.zip'],
        }
        ..count = 120;
      await m.launch(t);
      expect(find.byType(ComicView), findsOneWidget);
      expect(m.store.reading!.count, 120);
      expect(m.calls.where((c) => c.method == 'page').length, lessThan(8));
      await back(t);
      expect(m.store.tab, 1);
      expect(m.store.thumbnails.length, 12);
    },
  );

  testWidgets(
    'Importing a new one-click ZIP replaces previous manual reading parameters',
    (t) async {
      final m = Host()..chart = const Plan([Op(id: 'shear', rounds: 4)]);
      await m.launch(t);
      await tab(t, 1);
      await text(t, '导入步骤图');
      await text(t, '选择图片');
      expect(m.plans.last.steps.single.id, 'shear');
      await back(t);
      await text(t, '打开 ZIP / CBZ');
      expect(m.plans.last.wire(), actions.inverse().wire());
      await back(t);
      await tap(t, find.byTooltip('更换阅读步骤图'));
      await text(t, '用于当前图集并开读');
      expect(m.plans.last.steps.single.id, 'shear');
      await tap(t, find.byTooltip('阅读与导出'));
      await text(t, '查看原图');
      expect(m.plans.last.count, 0);
      await tap(t, find.byTooltip('阅读与导出'));
      await text(t, '单独导入步骤图');
      expect(m.plans.last.steps.single.id, 'shear');
      expect(m.saves, isEmpty);
    },
  );

  testWidgets(
    'Embedded seeds: no prompt. Reader re-export: name, attach, visibility',
    (t) async {
      const p = Plan([
        Op(id: 'password', seed: '风帆'),
        Op(id: 'zorder', back: true, rounds: 3, seed: '港湾'),
      ]);
      final m = Host()..archive = p;
      await m.launch(t);
      await tab(t, 1);
      await text(t, '打开 ZIP / CBZ');
      expect(find.byType(SecretSheet), findsNothing);
      expect(find.byType(ComicView), findsOneWidget);
      expect(m.plans.single.wire(), p.inverse().wire());
      await tap(t, find.byTooltip('阅读与导出'));
      await text(t, '打包导出');
      expect(find.text('嵌入种子'), findsNothing);
      await t.enterText(key('zipName'), '重新打包');
      await text(t, '内置步骤图');
      expect(find.text('嵌入种子'), findsOneWidget);
      await text(t, '保存 ZIP');
      expect(m.saves.single['zipName'], '重新打包.zip');
      expect(m.saves.single['bucket'], 'read');
      expect(m.saves.single['keys'], true);
      expect(m.saves.single['showKeys'], false);
    },
  );
}
