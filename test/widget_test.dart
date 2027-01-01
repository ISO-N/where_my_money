import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/main.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/accounts/account_editor.dart';
import 'package:where_my_money/ui/features/entries/entry_view.dart';
import 'package:where_my_money/ui/features/entries/item_editor.dart';
import 'package:where_my_money/ui/features/home/home.dart';

import 'fixtures/draft_ui.dart';

void main() {
  sqfliteFfiInit();
  testWidgets(
    'quick entry validates currency precision, resizes and protects split drafts',
    (t) async {
      final dir = await t.runAsync(
        () => Directory.systemTemp.createTemp('wmm-quick-'),
      );
      final store = await t.runAsync(() async {
        final repo = await MoneyRepository.open(
          factory: databaseFactoryFfi,
          path: '${dir!.path}/ui.db',
        );
        await repo.addAccount(const Account('现金', 'ebk:1', 0));
        await repo.addAccount(const Account('日元', 'ebk:1', 0, code: 'JPY'));
        return repo;
      });
      addTearDown(() async {
        await store!.close();
        await dir!.delete(recursive: true);
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: moneyTheme(brightness: Brightness.light),
          home: MoneyHome(store!, autoRefresh: false, autoBackup: false),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        await t.runAsync(() => t.tap(find.text(label)));
        await t.pumpAndSettle();
      }

      bool canSave() =>
          t
              .widget<FilledButton>(find.byKey(const Key('save_entry')))
              .onPressed !=
          null;
      await tap('记一笔');
      expect(find.byType(TextField), findsNothing);
      expect(canSave(), isFalse);
      await tap('常用');
      expect(find.text('近 30 天还没有常用分类'), findsOneWidget);
      await tap('全部');
      final erase = find.byIcon(Icons.backspace_outlined);
      await tap('1');
      await tap('+');
      await tap('÷');
      expect(find.text('1÷'), findsOneWidget);
      expect(canSave(), isFalse);
      await tap('0');
      expect(find.text('除数不能为 0'), findsOneWidget);
      expect(canSave(), isFalse);
      await tap('完整编辑');
      expect(find.byType(TextField), findsNothing);
      await t.tap(erase);
      await t.pumpAndSettle();
      await tap('3');
      expect(find.text('¥ 0.33'), findsOneWidget);
      await tap('×');
      await tap('3');
      expect(find.text('¥ 1.00'), findsOneWidget);
      await tap('=');
      expect(find.text('1÷3×3'), findsNothing);
      expect(canSave(), isTrue);
      await tap('+');
      await tap('2');
      await tap('=');
      expect(find.text('¥ 3.00'), findsOneWidget);
      await tap('4');
      expect(find.text('¥ 4'), findsOneWidget);
      await t.longPress(erase);
      await t.pumpAndSettle();
      await tap('.');
      await tap('.');
      await tap('0');
      await tap('5');
      await tap('6');
      expect(find.text('¥ 0.05'), findsOneWidget);
      expect(canSave(), isTrue);
      await tap('现金');
      await tap('日元');
      expect(find.text('.'), findsNothing);
      expect(find.text('JPY 0.05'), findsOneWidget);
      expect(canSave(), isFalse);
      await t.longPress(erase);
      await t.pumpAndSettle();
      await tap('1');
      await tap('2');
      await t.tap(erase);
      await t.pumpAndSettle();
      expect(find.text('JPY 1'), findsOneWidget);
      expect(canSave(), isTrue);
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      await tap('转账');
      expect(find.byKey(const Key('save_entry')).hitTestable(), findsOneWidget);
      expect(find.byTooltip('下一步'), findsOneWidget);
      await t.tap(find.byTooltip('交换转出和转入账户'));
      await t.pumpAndSettle();
      expect(find.text('¥ 1'), findsOneWidget);
      await t.tap(find.byTooltip('交换转出和转入账户'));
      await t.pumpAndSettle();
      await tap('支出');
      await tap('3');
      expect(find.text('JPY 13'), findsOneWidget);
      t.view.physicalSize = const Size(360, 760);
      await t.pumpAndSettle();
      await tap('日常生活');
      await tap('工作');
      await tap('饮料');
      await tap('完整编辑');
      await tap('添加明细');
      final item = t.widget<ItemEditor>(find.byType(ItemEditor));
      expect(item.initialBook, Ledger.work);
      expect(item.initialCategory!.label, '饮料');
      expect(item.remainder, 13);
      await tap('填入剩余 ¥13');
      await tap('完成');
      await t.runAsync(t.binding.handlePopRoute);
      await t.pumpAndSettle();
      await tap('继续编辑');
      expect(find.text('饮料'), findsOneWidget);
      await t.runAsync(t.binding.handlePopRoute);
      await t.pumpAndSettle();
      await tap('放弃');
      await waitForDraftUi(t, () => find.text('记一笔').evaluate().isNotEmpty);
      expect(store.drafts.value.records, isEmpty);
      expect(find.text('记一笔'), findsOneWidget);
      expect(store.data.entries, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'the template tab preserves a pending draft and exposes both fields on small screens',
    (t) async {
      final dir = await t.runAsync(
        () => Directory.systemTemp.createTemp('wmm-template-'),
      );
      final store = await t.runAsync(() async {
        final repository = await MoneyRepository.open(
          factory: databaseFactoryFfi,
          path: '${dir!.path}/ui.db',
        );
        await repository.addAccount(const Account('现金', 'ebk:1', 10000));
        await repository.saveTemplate(
          EntryTemplate(
            id: 'groceries',
            name: '牛奶和面包',
            type: CategoryType.expense,
            code: 'CNY',
            book: Ledger.daily,
            category: Category.dairy,
            items: const [
              Item('牛奶', 0, 2000, Ledger.daily, Category.dairy),
              Item('面包', 500, 0, Ledger.daily, Category.bakery),
            ],
          ),
        );
        return repository;
      });
      addTearDown(() async {
        await store!.close();
        await dir!.delete(recursive: true);
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      await t.pumpWidget(MyApp(store: store!, autoBackup: false));
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final finder = find.text(label);
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.runAsync(() => t.tap(finder));
        await t.pumpAndSettle();
      }

      await tap('记一笔');
      await tap('9');
      await tap('模板');
      expect(find.text('同时存为模板'), findsOneWidget);
      await tap('牛奶和面包');
      expect(find.text('待填单价'), findsOneWidget);
      expect(find.text('待填数量'), findsOneWidget);
      await t.runAsync(t.binding.handlePopRoute);
      await t.pumpAndSettle();
      expect(find.text('¥ 9'), findsOneWidget);
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      await tap('管理模板');
      await tap('牛奶和面包');
      expect(find.text('编辑模板'), findsOneWidget);
      await waitForDraftUi(t, () => store.drafts.value.records.isNotEmpty);
      expect(store.data.entries, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('failed account creation keeps the form open for a retry', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 760);
    addTearDown(t.view.reset);
    final firstWrite = Completer<void>();
    final writes = <Account>[];
    Account? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.push<Account>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AccountEditor(
                      accounts: const [],
                      initialCode: 'CNY',
                      onSave: (account) async {
                        writes.add(account);
                        if (writes.length == 1) await firstWrite.future;
                      },
                    ),
                  ),
                );
              },
              child: const Text('添加'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('添加'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('account_name')), '现金');
    await t.enterText(find.byKey(const Key('account_opening')), '123.45');
    await t.pump();
    await t.showKeyboard(find.byKey(const Key('account_opening')));
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    final save = find.text('保存账户');
    expect(t.getBottomRight(save).dy, lessThan(480));
    await t.ensureVisible(save);
    await t.pumpAndSettle();
    await t.tap(save);
    await t.pump();
    expect(find.text('保存中…'), findsOneWidget);
    expect(result, isNull);
    firstWrite.completeError(const FormatException('写入失败'));
    await t.pumpAndSettle();
    expect(find.text('写入失败'), findsOneWidget);
    expect(find.text('现金'), findsOneWidget);
    expect(find.text('123.45'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.tap(save);
    await t.pumpAndSettle();
    expect(writes, hasLength(2));
    expect(result, same(writes.last));
    expect(result!.opening, 12345);
    expect(find.byType(AccountEditor), findsNothing);
  });

  testWidgets(
    'switching books keeps one shared receipt and opens the matching details',
    (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final dir = await t.runAsync(
        () => Directory.systemTemp.createTemp('wmm-ui-'),
      );
      final store = await t.runAsync(() async {
        final repository = await MoneyRepository.open(
          factory: databaseFactoryFfi,
          path: '${dir!.path}/ui.db',
        );
        final bank = await repository.addAccount(
          const Account('银行卡', 'ebk:8', 100000),
        );
        await repository.save(
          Entry(
            id: 'shared',
            type: CategoryType.expense,
            time: DateTime.now(),
            title: '超市',
            code: 'CNY',
            total: 10800,
            movements: [Movement(bank, -10800, 10800)],
            items: const [
              Item('牛奶', 4000, 1000, Ledger.daily, Category.dairy),
              Item('洗漱包', 4800, 1000, Ledger.trip, Category.travel),
              Item('文具', 3200, 1000, Ledger.work, Category.stationery),
            ],
          ),
        );
        return repository;
      });
      addTearDown(() async {
        await store!.close();
        await dir!.delete(recursive: true);
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 760);
      addTearDown(t.view.reset);
      await t.pumpWidget(MyApp(store: store!, autoBackup: false));
      await t.pumpAndSettle();
      expect(find.text('¥ 108.00'), findsOneWidget);
      await t.tap(find.byTooltip('切换账本'));
      await t.pumpAndSettle();
      await t.tap(find.text('旅行'));
      await t.pumpAndSettle();
      expect(find.text('¥ 43.20'), findsOneWidget);
      expect(find.text('整单 ¥108.00'), findsOneWidget);
      await t.tap(find.byType(EntryTile));
      await t.pumpAndSettle();
      expect(find.text('洗漱包'), findsOneWidget);
      expect(find.text('牛奶'), findsNothing);
      await t.tap(find.text('旅行'));
      await t.pumpAndSettle();
      expect(find.text('牛奶'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
