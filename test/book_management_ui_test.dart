import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/core/widgets.dart';
import 'package:where_my_money/ui/features/books/book_management_view.dart';
import 'package:where_my_money/ui/features/entries/entry_editor.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/home/home.dart';

import 'fixtures/draft_ui.dart';
import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-books-ui-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/books.db',
    );
    bank = await store.addAccount(receiptAccounts['bank']!);
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> launch(
    WidgetTester tester, {
    Widget? page,
    bool compact = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact
        ? const Size(320, 568)
        : const Size(430, 920);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light, reducedMotion: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(compact ? 1.6 : 1),
          ),
          child: child!,
        ),
        home: page ?? MoneyHome(store, autoRefresh: false, autoBackup: false),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(
    WidgetTester tester,
    Finder finder, {
    bool write = false,
  }) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    if (write) {
      await commitDraftTap(tester, store, finder);
    } else {
      await tester.runAsync(() => tester.tap(finder));
    }
    await tester.pumpAndSettle();
  }

  Future<void> menu(
    WidgetTester tester,
    String id,
    String label, {
    bool write = false,
  }) async {
    await tap(tester, find.byKey(ValueKey('book_menu_$id')));
    await tap(tester, find.text(label), write: write);
  }

  testWidgets(
    'switcher creates and selects a book, more renames it and hides it with history',
    (tester) async {
      await launch(tester);
      await tap(tester, find.byTooltip('切换账本'));
      await tap(tester, find.text('新建账本'));
      final name = find.byKey(const Key('book_name'));
      await tester.enterText(name, ' 旅行 ');
      await tester.pumpAndSettle();
      expect(find.text('已存在同名账本'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '创建'))
            .onPressed,
        isNull,
      );
      await tester.enterText(name, ' 周末 ');
      await tap(tester, find.text('创建'), write: true);
      expect(find.text('周末'), findsOneWidget);
      final book = store.data.books.last;
      await tap(tester, find.byTooltip('更多'));
      await tap(tester, find.text('账本管理'));
      await tap(tester, find.byTooltip('重命名周末'));
      await tester.enterText(name, '短途游');
      await tap(tester, find.text('保存'), write: true);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('短途游'), findsOneWidget);
      await tap(tester, find.text('记一笔'));
      await tap(tester, find.text('8'));
      await tap(tester, find.byKey(const Key('save_entry')), write: true);
      expect(store.data.entries.single.items.single.ledger.id, book.id);
      await tap(tester, find.byTooltip('切换账本'));
      await tap(tester, find.text('账本管理'));
      await tap(tester, find.byKey(ValueKey('book_menu_${book.id}')));
      await tap(tester, find.text('删除账本'));
      expect(find.text('账本仍被引用'), findsOneWidget);
      expect(find.textContaining('交易 1 项'), findsOneWidget);
      await tap(tester, find.text('隐藏账本'), write: true);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('全部账本'), findsOneWidget);
      expect(find.text('¥ 8.00'), findsOneWidget);
      await tap(tester, find.byTooltip('切换账本'));
      expect(find.widgetWithText(ListTile, '短途游'), findsNothing);
      await tap(tester, find.text('账本管理'));
      await menu(tester, book.id, '恢复', write: true);
      expect(store.data.visibleBooks.last.id, book.id);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'compact large text supports reordering, defaults and protected last visible book',
    (tester) async {
      final cash = await tester.runAsync(
        () => store.addAccount(receiptAccounts['cash']!),
      );
      await launch(tester, page: BookManagementPage(store), compact: true);
      await menu(tester, Ledger.daily.id, '下移', write: true);
      expect(store.data.books.first, Ledger.trip);
      await tap(tester, find.byKey(const Key('book_default_trip')));
      await tap(tester, find.text('现金'), write: true);
      expect(store.data.fixedAccounts[Ledger.trip], cash);
      await menu(tester, Ledger.trip.id, '隐藏', write: true);
      await menu(tester, Ledger.daily.id, '删除账本');
      await tap(tester, find.text('取消'));
      expect(store.data.books, hasLength(3));
      await menu(tester, Ledger.daily.id, '删除账本');
      await tap(tester, find.text('删除'), write: true);
      expect(store.data.visibleBooks, [Ledger.work]);
      expect(find.text('至少保留一个可用账本'), findsOneWidget);
      final menuButton = tester.widget<ActionMenuButton>(
        find.byKey(ValueKey('book_menu_${Ledger.work.id}')),
      );
      expect(
        menuButton.actions.firstWhere((a) => a.label == '隐藏').onPressed,
        isNull,
      );
      expect(
        menuButton.actions.firstWhere((a) => a.label == '删除账本').onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hidden draft keeps raw input, requires a new book and posts once on a compact screen',
    (tester) async {
      await tester.runAsync(() async {
        await store.renameBook(Ledger.daily, '名称很长的家庭共同生活账本与日常消费');
        final vm = EntryViewModel(store)..setAmount('12.30');
        await vm.flushDraft();
        vm.dispose();
        await store.setBookHidden(store.data.books.first, true);
      });
      final model = EntryViewModel.resume(
        store,
        store.drafts.value.records.single,
      );
      await launch(
        tester,
        page: EntryEditor(store, resumed: model),
        compact: true,
      );
      expect(find.textContaining('已隐藏，请重新选择账本'), findsOneWidget);
      expect(model.canSave, isFalse);
      await tap(tester, find.text(model.book.label));
      expect(find.widgetWithText(ListTile, model.book.label), findsNothing);
      await tap(tester, find.text('旅行'));
      expect(model.amount, '12.30');
      expect(model.canSave, isTrue);
      await tap(tester, find.byKey(const Key('save_entry')), write: true);
      expect(store.data.entries.single.items.single.ledger, Ledger.trip);
      expect(store.data.positions()[bank]!.balance, 98770);
      expect(store.drafts.value.records, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'book, account and category warnings fit together on a narrow screen',
    (tester) async {
      await tester.runAsync(() async {
        await store.renameBook(Ledger.daily, '名称很长的家庭共同生活账本与日常消费');
        final vm = EntryViewModel(store)..setAmount('8');
        await vm.flushDraft();
        final category = vm.category;
        vm.dispose();
        await store.setBookHidden(store.data.books.first, true);
        await store.setAccountHidden(bank, true);
        await store.setCategoryHidden(category, true);
      });
      final model = EntryViewModel.resume(
        store,
        store.drafts.value.records.single,
      );
      await launch(
        tester,
        page: EntryEditor(store, resumed: model),
        compact: true,
      );
      expect(find.textContaining('已隐藏，请重新选择账本'), findsOneWidget);
      expect(find.textContaining('已停用，请重新选择账户'), findsOneWidget);
      expect(find.textContaining('有分类已隐藏'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text(model.book.label));
      await tap(tester, find.text('旅行'));
      expect(model.bookError, isNull);
      expect(model.canSave, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('failed persistence keeps the name for retry', (tester) async {
    final db = await tester.runAsync(
      () => databaseFactoryFfi.openDatabase(
        '${dir.path}/books.db',
        options: OpenDatabaseOptions(singleInstance: false),
      ),
    );
    addTearDown(db!.close);
    await tester.runAsync(
      () => db.execute(
        "CREATE TRIGGER reject_name BEFORE UPDATE ON ledgers BEGIN SELECT RAISE(ABORT, 'fixture'); END",
      ),
    );
    await launch(tester, page: BookManagementPage(store));
    await tap(tester, find.byTooltip('重命名旅行'));
    await tester.enterText(find.byKey(const Key('book_name')), '出行');
    await tap(tester, find.text('保存'));
    await waitForDraftUi(
      tester,
      () => find.text('保存失败，请重试').evaluate().isNotEmpty,
    );
    expect(store.data.books[1].label, '旅行');
    expect(find.text('出行'), findsOneWidget);
    await tester.runAsync(() => db.execute('DROP TRIGGER reject_name'));
    await tap(tester, find.text('保存'), write: true);
    expect(store.data.books[1].label, '出行');
    expect(find.byType(AlertDialog), findsNothing);
  });
}
