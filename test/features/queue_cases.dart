part of '../studio_test.dart';

void registerQueueCases() {
  testWidgets(
    'Batch: multiselect, original numbers, move, plus, ordered prepare and archive choices',
    (t) async {
      final m = Host();
      await m.launch(t);
      await tab(t, 0);
      await text(t, '图库');
      await text(t, '选择与排序');
      await tap(t, key('check-2'));
      await tap(t, key('move-4'));
      await text(t, '移到最前');
      await m.shot(t, 'order');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [4, 1, 3]);
      expect(m.store.order.items.first.ordinal, 4);
      await add(t, 'axes', rounds: 2);
      await add(t, 'channel', inverse: true);
      await m.shot(t, 'batch');
      await tap(t, key('run'));
      expect(m.ids.single, [4, 1, 3]);
      expect(m.plans.single.steps.map((e) => e.id), [
        'gilbert',
        'axes',
        'channel',
      ]);
      expect(find.text('批量结果'), findsOneWidget);
      expect(m.saves, isEmpty);
      await text(t, '打包导出');
      await m.shot(t, 'export');
      expect(find.textContaining('step.png   1.png'), findsOneWidget);
      await text(t, '保存 ZIP');
      expect(m.saves.single['attach'], true);
      expect(m.saves.single['keys'], false);
      await text(t, '打包导出');
      await text(t, '内置步骤图');
      await text(t, '保存 ZIP');
      expect(m.saves.last['attach'], false);
      await tap(t, find.byTooltip('阅读与导出'));
      await text(t, '单独导出步骤图');
      await text(t, '保存步骤图');
      expect(m.saves.last['kind'], 'chart');
      await back(t);
      await text(t, '选择与排序');
      await text(t, '还原导入顺序');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [1, 3, 4]);
    },
  );

  testWidgets(
    'Picker: drag-and-drop in both the operation list and the batch queue',
    (t) async {
      final m = Host();
      await m.launch(t);
      await tab(t, 0);
      await text(t, '图库');
      await text(t, '选择与排序');
      Future<void> drag(String name, double dy) async {
        final start = t.getCenter(key(name));
        final g = await t.startGesture(start);
        await t.pump(const Duration(milliseconds: 100));
        for (int step = 1; step <= 12; step++) {
          await g.moveTo(start.translate(0, dy * step / 12));
          await t.pump(const Duration(milliseconds: 32));
        }
        await t.pump(const Duration(milliseconds: 330));
        await g.up();
        await settled(t);
      }

      await drag('drag-1', 106);
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [2, 1, 3, 4]);
      await add(t, 'axes');
      await add(t, 'snake');
      await drag('dragStep0', 91);
      expect(m.store.draft.steps.map((s) => s.id), [
        'axes',
        'gilbert',
        'snake',
      ]);
      await text(t, '逆序解开');
      expect(m.store.draft.steps.map((s) => s.id), [
        'snake',
        'gilbert',
        'axes',
      ]);
      expect(m.store.draft.steps.every((m) => m.back), isTrue);
      await tap(t, find.byTooltip('移除第 2 步'));
      expect(m.store.draft.steps.length, 2);
    },
  );

  testWidgets(
    'Queue clearing preserves an explicit plan, and handles all unchecked',
    (t) async {
      final m = Host();
      await m.launch(t);
      await tab(t, 0);
      await text(t, '套用步骤');
      await tap(
        t,
        find.descendant(
          of: find.byType(RecipeChoices),
          matching: find.text('导入步骤图'),
        ),
      );
      await text(t, '图库');
      await text(t, '选择与排序');
      await text(t, '全不选');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, isEmpty);
      await tap(t, key('run'));
      expect(find.byType(Organizer), findsOneWidget);
      await text(t, '全选');
      await tap(t, key('acceptOrder'));
      await text(t, '清空');
      await text(t, '确认');
      expect(m.store.order.items, isEmpty);
      expect(m.store.draft.wire(), actions.inverse().wire());
      await tab(t, 1);
      await text(t, '打开 ZIP / CBZ');
      await back(t);
      await tab(t, 3);
      await t.drag(find.byType(ListView).first, const Offset(0, -755));
      await settled(t);
      await text(t, '清除全部会话');
      await text(t, '确认');
      expect(m.store.reading, isNull);
      expect(m.store.tab, 0);
      expect(m.store.hasWork, isFalse);
      expect(m.store.draft.wire(), Plan.start.wire());
    },
  );

  testWidgets(
    'Import: ranked taps remain stable past rechecks, append, sorting and output preview',
    (t) async {
      final m = Host();
      await m.launch(t);
      await text(t, '文件');
      await text(t, '选择与排序');
      await text(t, '点选排序');
      for (final i in [4, 1, 2]) {
        await tap(t, key('check-$i'));
      }
      await text(t, '撤销');
      await tap(t, key('check-3'));
      await tap(t, key('check-1'));
      await tap(t, key('check-1'));
      expect(
        find.descendant(of: key('move-4'), matching: find.text('01')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: key('move-3'), matching: find.text('02')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: key('move-1'), matching: find.text('03')),
        findsOneWidget,
      );
      expect(m.store.order.selected, [1, 2, 3, 4]);
      await m.shot(t, 'tap-order');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [4, 3, 1]);
      await tap(t, key('run'));
      expect(m.ids.last, [4, 3, 1]);
      expect(find.textContaining('导入 #4'), findsOneWidget);
      await m.shot(t, 'origin');
      await text(t, '切换单页');
      await tap(t, find.byTooltip('下一页'));
      expect(find.textContaining('导入 #3'), findsOneWidget);
      await back(t);
      m.files = ['fifth', 'sixth'];
      await text(t, '文件');
      expect(m.store.order.selected, [4, 3, 1, 5, 6]);
      await text(t, '选择与排序');
      await text(t, '点选排序');
      await tap(t, key('check-1'));
      await text(t, '取消点选');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [4, 3, 1, 5, 6]);
      await text(t, '选择与排序');
      await text(t, '还原导入顺序');
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [1, 3, 4, 5, 6]);
      expect(m.store.order.items.map((e) => e.ordinal), [1, 2, 3, 4, 5, 6]);
      await text(t, '选择与排序');
      await text(t, '全选');
      await text(t, '全不选');
      for (final i in [3, 2, 1]) {
        await tap(t, key('check-$i'));
      }
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [3, 2, 1]);
      await text(t, '选择与排序');
      await text(t, '按文件名');
      await back(t);
      expect(m.store.order.selected, [3, 2, 1]);
      await text(t, '选择与排序');
      await text(t, '按文件名');
      await tap(t, key('acceptOrder'));
      final byName = m.store.order.copy()..byName();
      expect(m.store.order.selected, byName.selected);
      expect(m.store.order.items.map((e) => e.id).toSet().length, 6);
    },
  );

  testWidgets(
    'Cold and in-flight Android shares queue without losing a selection',
    (t) async {
      Wire batch(List<String> files) => {'archive': false, 'uris': files};
      final m = Host()
        ..initial = {
          ...batch(['m', 'a']),
          'following': [
            batch(['j']),
            batch(['q', 'f']),
          ],
        };
      await m.launch(t);
      await t.pump(const Duration(milliseconds: 45));
      await settled(t);
      final arrived = m.calls
          .where((c) => c.method == 'scan')
          .map((call) => (call.arguments as Wire)['uris']);
      expect(arrived, [
        ['m', 'a'],
        ['j'],
        ['q', 'f'],
      ]);
      final gate = Completer<void>();
      m.scanPaused = gate;
      m.files = ['wait'];
      unawaited(m.store.input('files'));
      await t.pump();
      expect(m.store.busy.value, isNotNull);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final names in [
        ['z', 'k'],
        ['x'],
        ['x'],
      ]) {
        await messenger.handlePlatformMessage(
          Studio.bridge.name,
          Studio.bridge.codec.encodeMethodCall(
            MethodCall('share', batch(names)),
          ),
          null,
        );
      }
      expect(arrived.length, 4);
      gate.complete();
      await t.pump(const Duration(milliseconds: 40));
      await settled(t);
      expect(arrived, [
        ['m', 'a'],
        ['j'],
        ['q', 'f'],
        ['wait'],
        ['z', 'k'],
        ['x'],
        ['x'],
      ]);
      expect(
        m.store.order.items.map((e) => e.ordinal),
        List.generate(10, (n) => n + 1),
      );
    },
  );

  testWidgets(
    'Landscape queue: undo an uncheck and show the active single import id',
    (t) async {
      final m = Host()..files = ['a', 'b', 'c', 'd'];
      await m.launch(t, size: const Size(655, 286), textScale: 1.32);
      await text(t, '文件');
      await text(t, '选择与排序');
      await text(t, '点选排序');
      await tap(t, key('check-2'));
      await tap(t, key('check-2'));
      await text(t, '撤销');
      expect(
        find.descendant(of: key('move-2'), matching: find.text('01')),
        findsOneWidget,
      );
      await tap(t, key('acceptOrder'));
      expect(m.store.order.selected, [2]);
      t.view.physicalSize = const Size(320, 605);
      await settled(t);
      expect(find.text('导入 #2'), findsOneWidget);
      await text(t, '选择与排序');
      await text(t, '全选');
      await text(t, '按文件名');
      await tap(t, key('acceptOrder'));
      // 山河、日落、湖畔、灯塔 (stable code-point ordering), not the previous queue order.
      expect(m.store.order.selected, [1, 2, 4, 3]);
      await tap(t, key('run'));
      expect(m.ids.last, [1, 2, 4, 3]);
      await back(t);
    },
  );
}
