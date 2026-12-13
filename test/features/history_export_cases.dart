part of '../studio_test.dart';

void registerHistoryExportCases() {
  testWidgets(
    'ZIP form: Unicode name, validation, hidden, shown, omitted and detached',
    (t) async {
      final m = Host();
      await m.launch(t);
      await text(t, '图库');
      m.store.setDraft(
        const Plan([
          Op(id: 'block'),
          Op(id: 'axes', rounds: 2, seed: 'seed-demo'),
          Op(id: 'channel', seed: 'seed-demo', back: true),
        ]),
      );
      await settled(t);
      await tap(t, key('run'));
      await text(t, '打包导出');
      expect(find.text('嵌入种子'), findsOneWidget);
      expect(find.text('在图面显示种子'), findsOneWidget);
      expect(find.textContaining('seed-demo'), findsNothing);
      for (final raw in ['  ', '../folder', 'A:B', '湖' * 74]) {
        await t.enterText(key('zipName'), raw);
        await text(t, '保存 ZIP');
        expect(m.saves, isEmpty);
        expect(find.text(ZipName.error(raw)!), findsOneWidget);
      }
      await t.enterText(key('zipName'), ' 海岸日记 · 第一卷.ZIP.zip ');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settled(t);
      await m.shot(t, 'named-export');
      await text(t, '保存 ZIP');
      expect(m.saves.single['zipName'], '海岸日记 · 第一卷.zip');
      expect(m.saves.single['keys'], true);
      expect(m.saves.single['showKeys'], false);
      expect(m.saves.single['attach'], true);
      await text(t, '打包导出');
      expect(
        t.widget<TextField>(key('zipName')).controller!.text,
        '海岸日记 · 第一卷',
      );
      await text(t, '在图面显示种子');
      await text(t, '保存 ZIP');
      expect(m.saves.last['keys'], true);
      expect(m.saves.last['showKeys'], true);
      await text(t, '打包导出');
      await text(t, '在图面显示种子');
      await text(t, '嵌入种子');
      expect(find.text('在图面显示种子'), findsNothing);
      await text(t, '保存 ZIP');
      expect(m.saves.last['keys'], false);
      expect(m.saves.last['showKeys'], false);
      expect(m.saves.last['attach'], true);
      await text(t, '打包导出');
      await text(t, '在图面显示种子');
      await text(t, '内置步骤图');
      await text(t, '保存 ZIP');
      expect(m.saves.last['keys'], false);
      expect(m.saves.last['showKeys'], false);
      expect(m.saves.last['attach'], false);
      await tap(t, find.byTooltip('阅读与导出'));
      await text(t, '单独导出步骤图');
      expect(key('zipName'), findsNothing);
      await m.shot(t, 'chart-options');
      await text(t, '保存步骤图');
      expect(m.saves.last['kind'], 'chart');
      expect(m.saves.last['keys'], true);
      expect(m.saves.last['showKeys'], false);
      expect(m.saves.last.containsKey('zipName'), false);
    },
  );

  testWidgets(
    'Batch timeline: replay earlier prefix and redo in original output order',
    (t) async {
      final m = Host();
      await m.launch(t);
      await text(t, '压缩包');
      expect(m.store.tab, 0);
      expect(m.store.draft.wire(), actions.inverse().wire());
      await tap(t, key('run'));
      await back(t);
      await text(t, '选择与排序');
      await tap(t, key('move-2'));
      await text(t, '移到最前');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [2, 1, 3, 4]);
      await tab(t, 2);
      await m.shot(t, 'batch-log');
      await tap(t, key('jumpBatch1'));
      expect(m.ids.last, [1, 2, 3, 4]);
      expect(m.plans.last.wire(), actions.inverse().slice(0, 1).wire());
      await back(t);
      await tap(t, key('jumpBatch3'));
      expect(m.plans.last.wire(), actions.inverse().wire());
      await back(t);
      await tab(t, 0);
      await text(t, '清空');
      await text(t, '确认');
      expect(m.store.order.items, isEmpty);
      expect(m.store.draft.wire(), Plan.start.wire());
      expect(m.store.batchTimeline, isNull);
    },
  );

  testWidgets(
    'Small keyboard: rename ZIP while switches and save remain accessible',
    (t) async {
      final m = Host();
      await m.launch(t, size: const Size(320, 606), textScale: 1.3);
      m.store.setDraft(const Plan([Op(id: 'password', seed: 'snow')]));
      await settled(t);
      await text(t, '载入示例');
      await t.drag(find.byType(ListView).first, const Offset(0, -250));
      await settled(t);
      await tap(t, key('run'));
      await t.pump(const Duration(seconds: 4));
      await settled(t);
      await tap(t, find.byTooltip('打包导出'));
      t.view.viewInsets = const FakeViewPadding(bottom: 287);
      await settled(t);
      await t.enterText(key('zipName'), '测试');
      await text(t, '保存 ZIP');
      expect(m.saves.single['zipName'], '测试.zip');
      expect(m.saves.single['keys'], true);
      t.view.resetViewInsets();
      await settled(t);
      await text(t, '图库');
      expect(m.store.order.selected.length, 5);
      expect(m.store.editorScroll.offset, 0.0);
      await text(t, '选择与排序');
      await text(t, '全不选');
      await tap(t, key('check-2'));
      await tap(t, key('acceptOrder'));
      expect(m.store.order.focus, 2);
      await m.shot(t, 'one-of-many');
    },
  );
}
