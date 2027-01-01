import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/categories/category_management_view.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-category-ui-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/ui.db',
    );
    await store.addAccount(const Account('现金', 'ebk:1', 10000));
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> launch(WidgetTester tester, {bool compact = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact
        ? const Size(320, 568)
        : const Size(430, 960);
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => tester.pumpWidget(
        MaterialApp(
          theme: moneyTheme(
            brightness: Brightness.light,
            reducedMotion: compact,
          ),
          builder: compact
              ? (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(1.6),
                    disableAnimations: true,
                  ),
                  child: child!,
                )
              : null,
          home: CategoryManagementPage(store),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        160,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(finder));
    await tester.pumpAndSettle();
  }

  Future<void> commit(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    var changed = false;
    void listener() {
      changed = true;
    }

    store.addListener(listener);
    try {
      await tester.runAsync(() => tester.tap(finder));
      await tester.pumpAndSettle();
      for (var attempt = 0; !changed && attempt < 100; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pumpAndSettle();
      }
      expect(changed, isTrue, reason: '提交应发布新的仓库快照');
    } finally {
      store.removeListener(listener);
    }
    await tester.pumpAndSettle();
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 50; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();
      if (finder.evaluate().isNotEmpty) return;
    }
    expect(finder, findsOneWidget);
  }

  testWidgets(
    'create a group and child, then rename the child through the management UI',
    (tester) async {
      await launch(tester);
      await tap(tester, find.text('新建一级'));
      await tester.enterText(find.byKey(const Key('category_label')), '测试分组');
      await tester.pump();
      await commit(tester, find.byKey(const Key('category_editor_submit')));
      expect(
        store.data.categories
            .groupsFor(CategoryType.expense)
            .any((g) => g.label == '测试分组'),
        isTrue,
      );
      await tester.scrollUntilVisible(
        find.text('测试分组'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('测试分组'), findsOneWidget);

      final group = store.data.categories
          .groupsFor(CategoryType.expense)
          .firstWhere((g) => g.label == '测试分组');
      final card = find.ancestor(
        of: find.text('测试分组'),
        matching: find.byType(ListTile),
      );
      await tap(
        tester,
        find.descendant(
          of: card,
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tap(tester, find.text('新增二级分类').last);
      await tester.enterText(find.byKey(const Key('category_label')), '测试明细');
      await tester.pump();
      await commit(tester, find.byKey(const Key('category_editor_submit')));

      final child = store.data.categories.categoriesInGroup(group.id).single;
      expect(child.label, '测试明细');
      expect(find.text('测试明细'), findsOneWidget);
      final row = find.ancestor(
        of: find.text('测试明细'),
        matching: find.byType(ListTile),
      );
      await tap(
        tester,
        find.descendant(
          of: row,
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tap(tester, find.text('编辑并选择上级').last);
      await tester.enterText(find.byKey(const Key('category_label')), '重命名明细');
      await tester.pump();
      await tap(tester, find.byKey(const Key('category_editor_submit')));
      await waitFor(tester, find.text('所属一级分类'));
      final parentChoice = find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.widgetWithText(ListTile, '测试分组'),
      );
      await tester.scrollUntilVisible(
        parentChoice,
        160,
        scrollable: find.byType(Scrollable).last,
      );
      await commit(tester, parentChoice);
      expect(store.data.categories.category(child.id)!.label, '重命名明细');
      expect(store.data.categories.category(child.id)!.groupId, group.id);
      expect(find.text('重命名明细'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'small screen, enlarged text and reduced motion keep management operations usable',
    (tester) async {
      await launch(tester, compact: true);
      await tap(tester, find.text('新建一级'));
      await tester.enterText(find.byKey(const Key('category_label')), '小屏分组');
      await tap(tester, find.byKey(const Key('category_icon_1')));
      await commit(tester, find.byKey(const Key('category_editor_submit')));
      expect(
        store.data.categories
            .groupsFor(CategoryType.expense)
            .any((g) => g.label == '小屏分组'),
        isTrue,
      );
      await tester.scrollUntilVisible(
        find.text('小屏分组'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('小屏分组'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final tile = tester.widget<ListTile>(
        find.ancestor(of: find.text('小屏分组'), matching: find.byType(ListTile)),
      );
      expect(tile.minTileHeight, 48);
    },
  );

  testWidgets(
    'deleting a referenced category is blocked and an unreferenced one asks for confirmation',
    (tester) async {
      final group = store.data.categories.groupsFor(CategoryType.expense).first;
      final unused = await tester.runAsync(
        () => store.saveCategory(
          type: CategoryType.expense,
          groupId: group.id,
          label: '可删除项',
          iconId: 1,
          color: 0,
        ),
      );
      expect(unused, isNotNull);
      await tester.runAsync(
        () => store.save(
          Entry(
            id: 'referenced-category',
            type: CategoryType.expense,
            time: DateTime.utc(2025, 1, 1),
            code: 'CNY',
            total: 100,
            items: const [Item('牛奶', 100, 1000, Ledger.daily, Category.dairy)],
            movements: [Movement(store.data.accounts.keys.single, -100, 100)],
          ),
        ),
      );
      await launch(tester);

      await tester.scrollUntilVisible(
        find.text('可删除项'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      final row = find.ancestor(
        of: find.text('可删除项'),
        matching: find.byType(ListTile),
      );
      final menu = find.descendant(
        of: row,
        matching: find.byType(PopupMenuButton<String>),
      );
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tap(tester, menu);
      await tester.pumpAndSettle();
      expect(find.text('删除分类'), findsWidgets);
      await tap(tester, find.text('删除分类').last);
      await waitFor(tester, find.text('删除分类「可删除项」？'));
      expect(find.text('删除分类「可删除项」？'), findsOneWidget);
      await tap(tester, find.text('取消').last);
      await tester.pumpAndSettle();
      expect(store.data.categories.category(unused!.id), isNotNull);
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tap(tester, menu);
      await tester.pumpAndSettle();
      await tap(tester, find.text('删除分类').last);
      await waitFor(tester, find.text('删除分类「可删除项」？'));
      await commit(tester, find.text('删除').last);
      expect(store.data.categories.category(unused.id), isNull);

      final referenced = find.byKey(ValueKey(Category.dairy.id));
      await tester.scrollUntilVisible(
        referenced,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(
        tester,
        find.descendant(
          of: referenced,
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tap(tester, find.text('删除分类').last);
      await waitFor(tester, find.textContaining('该分类已被 1 笔交易'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(store.data.categories.category(Category.dairy.id), isNotNull);
    },
  );
}
