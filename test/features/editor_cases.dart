part of '../studio_test.dart';

void registerEditorCases() {
  testWidgets(
    'External picker imports images and opens ordered selection',
    (t) async {
      final m = Host()..files = ['first', 'second', 'third'];
      await m.launch(t);
      await tap(t, key('externalPicker'));
      expect(
        m.calls.any(
          (call) =>
              call.method == 'pick' &&
              (call.arguments as Wire)['kind'] == 'external',
        ),
        isTrue,
      );
      expect(find.byType(Organizer), findsOneWidget);
      await text(t, '点选排序');
      await tap(t, key('move-2'));
      await tap(t, key('move-1'));
      await tap(t, key('move-3'));
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [2, 1, 3]);
    },
  );

  testWidgets(
    'Single: plus button, 3 steps in order, rollback, redo, inverse and chart export',
    (t) async {
      final m = Host();
      await m.launch(t);
      expect(m.store.thumbnails.length, 12);
      await m.shot(t, 'home');
      await text(t, '载入示例');
      await tap(t, find.byTooltip('编辑第 1 步'));
      await tap(t, key('algo_block'));
      await text(t, '保存步骤');
      await add(t, 'axes', rounds: 2, shot: true, host: m);
      await add(t, 'channel', inverse: true);
      expect(m.store.draft.wire(), actions.wire());
      await m.shot(t, 'single');
      await tap(t, key('run'));
      expect(m.plans.single.wire(), actions.wire());
      expect(m.store.current!.cursor, 3);
      await t.pump(const Duration(seconds: 4));
      await settled(t);
      await tab(t, 2);
      await m.shot(t, 'history');
      await tap(t, key('jump1'));
      expect(m.store.current!.cursor, 1);
      await tap(t, key('jump3'));
      await text(t, '导出步骤图');
      await text(t, '保存步骤图');
      expect(m.saves.single['kind'], 'chart');
      await text(t, '逆序操作');
      await text(t, '执行下一步');
      expect(m.store.nextStep, 1);
      await text(t, '自动执行');
      expect(m.store.nextStep, 3);
      expect(m.store.current!.cursor, 6);
      expect(m.plans[1].steps.first.id, 'channel');
      expect(m.plans[2].steps.map((o) => o.id), ['axes', 'block']);
    },
  );

  testWidgets('Uncommitted trial, compare, export and apply', (t) async {
    final m = Host();
    await m.launch(t);
    await text(t, '载入示例');
    await text(t, '泛用试错');
    await text(t, '全部解混淆');
    expect(m.store.trial!.results.length, 12);
    expect(m.store.current!.cursor, 0);
    await tap(t, find.byTooltip('下一张'));
    await text(t, '对照输入');
    await text(t, '返回结果');
    await m.shot(t, 'trial');
    await text(t, '导出选中图片');
    expect(m.store.current!.cursor, 0);
    expect(m.saves.length, 1);
    await text(t, '用作当前图');
    expect(m.store.current!.cursor, 1);
    expect(m.plans.single.steps.first.id, 'snake');
    expect(m.store.trial, isNull);
  });

  testWidgets(
    'Compact keyboard, mandatory seed, format record, trial unchanged on close',
    (t) async {
      final m = Host();
      await m.launch(t, size: const Size(365, 680));
      await text(t, '载入示例');
      await tap(t, find.byTooltip('编辑第 1 步'));
      await tap(t, key('algo_password'));
      await text(t, '保存步骤');
      expect(find.text('请填写原种子。'), findsOneWidget);
      t.view.physicalSize = const Size(740, 352);
      t.view.viewInsets = const FakeViewPadding(bottom: 215);
      await settled(t);
      await t.enterText(find.byType(TextField), '云朵');
      await text(t, '保存步骤');
      t.view.resetViewInsets();
      t.view.physicalSize = const Size(365, 680);
      await settled(t);
      expect(m.store.draft.steps.first.seed, '云朵');
      await t.drag(find.byType(ListView).first, const Offset(0, -230));
      await settled(t);
      await text(t, 'JPG');
      expect(m.store.current!.jpg, isTrue);
      expect(m.store.current!.log.steps.last.format, true);
      await t.pump(const Duration(seconds: 4));
      await settled(t);
      await text(t, '泛用试错');
      await text(t, '全部混淆');
      await back(t);
      expect(m.store.current!.cursor, 1);
      expect(m.saves, isEmpty);
    },
  );

  testWidgets(
    'Unified workspace: 1 → 2 → 1, same plan, edit history, ZIP and safe switch',
    (t) async {
      final m = Host()..files = ['first'];
      await m.launch(t);
      expect(StudioNav.names, ['处理', '阅读', '步骤', '关于']);
      expect(key('tab4'), findsNothing);
      expect(find.byType(EditHome), findsOneWidget);
      expect(find.byType(StepComposer), findsOneWidget);
      await text(t, '图库');
      expect(m.store.order.focus, 1);
      await add(t, 'axes', rounds: 2);
      final configured = m.store.draft;
      await tap(t, key('run'));
      await t.pump(const Duration(seconds: 4));
      await settled(t);
      expect(m.store.current!.cursor, 2);
      await tap(t, find.byTooltip('打包导出'));
      await t.enterText(key('zipName'), '首张.zip');
      await text(t, '保存 ZIP');
      expect(m.saves.single['bucket'], 'single');
      expect(m.saves.single['zipName'], '首张.zip');
      expect(m.saves.single['version'], m.store.current!.revision);
      expect(m.saves.single['attach'], true);
      m.files = ['second'];
      await text(t, '文件');
      expect(m.store.tab, 0);
      expect(m.store.current, isNull);
      expect(m.store.order.selected, [1, 2]);
      expect(m.store.draft, same(configured));
      await tap(t, key('run'));
      expect(m.ids.single, [1, 2]);
      expect(m.plans.last.wire(), configured.wire());
      await back(t);
      await text(t, '选择与排序');
      await tap(t, key('check-2'));
      await tap(t, key('acceptOrder'));
      expect(m.store.order.focus, 1);
      expect(m.store.current!.cursor, 2);
      expect(m.store.draft, same(configured));
      await tab(t, 2);
      await tap(t, key('jump1'));
      expect(m.store.current!.cursor, 1);
      await tab(t, 0);
      await text(t, '选择与排序');
      await text(t, '反选');
      m.failFocus = true;
      await tap(t, key('acceptOrder'));
      expect(m.store.order.focus, 1);
      expect(m.store.current!.cursor, 1);
      m.failFocus = false;
      await text(t, '选择与排序');
      await text(t, '反选');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.focus, 2);
      expect(m.store.current!.cursor, 0);
      await text(t, '选择与排序');
      await text(t, '反选');
      await tap(t, key('acceptOrder'));
      expect(m.store.current!.cursor, 1);
      expect(m.store.current!.log.steps.length, 2);
      expect(m.store.order.items.length, 2);
    },
  );

  testWidgets(
    'Editor recognizes a lone chart and keeps explicit steps over a ZIP',
    (t) async {
      const seedPlan = Plan([Op(id: 'shear', rounds: 5, seed: '秘密')]);
      final m = Host()
        ..onlyChart = true
        ..chart = seedPlan;
      await m.launch(t);
      await text(t, '文件');
      expect(m.store.order.items, isEmpty);
      expect(m.store.draft.wire(), seedPlan.inverse().wire());
      m.onlyChart = false;
      await text(t, '压缩包');
      expect(m.store.draft.wire(), seedPlan.inverse().wire());
      expect(m.store.packed!.wire(), actions.wire());
      await text(t, '切换方向');
      expect(m.store.draft.wire(), seedPlan.wire());
      await text(t, '套用步骤');
      await text(t, '使用压缩包内的步骤图');
      expect(m.store.draft.wire(), actions.inverse().wire());
      expect(m.store.tab, 0);
    },
  );
}
