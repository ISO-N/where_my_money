import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/home/home.dart';

import '../test/fixtures/receipts.dart' show purchase;

class _OfflineRates implements ExchangeRateService {
  @override
  Future<Quote> fetch(String from, String to, {String? day}) async =>
      throw const SocketException('offline');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late MoneyRepository store;
  late String bank;
  bool imageReady = false;

  Future<MoneyRepository> open() => MoneyRepository.open(
    path: '${directory.path}/books.db',
    exchangeRates: _OfflineRates(),
  );

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm-book-acceptance-');
    store = await open();
    bank = await store.addAccount(const Account('生活卡', 'ebk:8', 100000));
    imageReady = false;
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light),
        home: MoneyHome(store, autoRefresh: false, autoBackup: false),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reopen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await store.close();
    store = await open();
    await launch(tester);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    if (!imageReady) {
      await binding.convertFlutterSurfaceToImage();
      imageReady = true;
    }
    await tester.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  Future<void> bookAction(WidgetTester tester, String id, String label) async {
    await tester.tapOn(find.byKey(ValueKey('book_menu_$id')));
    await tester.tapOn(find.text(label));
  }

  void scenario(String name, WidgetTesterCallback action) {
    testWidgets(name, (tester) async {
      try {
        await action(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }

  scenario(
    'rename, move up and pin a default account for the first visible book',
    (tester) async {
      final cash = await store.addAccount(const Account('零钱', 'ebk:1', 20000));
      await launch(tester);
      await tester.manage();
      await tester.tapOn(find.byTooltip('重命名旅行'));
      await tester.enterText(find.byKey(const Key('book_name')), '日常生活');
      await tester.pumpAndSettle();
      expect(find.text('已存在同名账本'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('book_name')), '周末出游');
      await tester.label('保存');
      await tester.until(() => store.data.books[1].label == '周末出游');
      await bookAction(tester, Ledger.trip.id, '上移');
      await tester.until(() => store.data.books.first == Ledger.trip);
      await tester.tapOn(find.byKey(const Key('book_default_trip')));
      await tester.label('零钱');
      await tester.until(() => store.data.fixedAccounts[Ledger.trip] == cash);
      await shot(tester, 'books-01-order-and-default');
      await reopen(tester);
      await tester.label('记一笔');
      expect(find.text('周末出游'), findsOneWidget);
      expect(find.text('零钱'), findsOneWidget);
      await tester.label('2');
      await tester.label('6');
      await shot(tester, 'books-02-new-entry');
      await tester.tapOn(find.byKey(const Key('save_entry')));
      await tester.until(() => store.data.entries.length == 1);
      await reopen(tester);
      expect(store.data.entries.single.items.single.ledger.id, Ledger.trip.id);
      expect(
        Report(store.data.entries, 'CNY', ledger: Ledger.trip).expenses,
        2600,
      );
      expect(store.data.positions()[bank]!.balance, 100000);
      expect(store.data.positions()[cash]!.balance, 17400);
    },
  );

  scenario(
    'hide a filtered book, find historical lines, restore book and verify balance',
    (tester) async {
      await store.save(purchase(bank, paid: 10800));
      await launch(tester);
      await tester.tapOn(find.byTooltip('切换账本'));
      await tester.label('旅行');
      expect(find.text('¥ 43.20'), findsOneWidget);
      await tester.tapOn(find.byTooltip('切换账本'));
      await tester.label('账本管理');
      await tester.tapOn(find.byTooltip('重命名旅行'));
      await tester.enterText(find.byKey(const Key('book_name')), '海岛假期');
      await tester.label('保存');
      await tester.until(() => store.data.books[1].label == '海岛假期');
      await bookAction(tester, Ledger.trip.id, '删除账本');
      expect(find.textContaining('交易 1 项'), findsOneWidget);
      await shot(tester, 'books-03-used-book');
      await tester.label('隐藏账本');
      await tester.until(() => store.data.books[1].hidden);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('全部账本'), findsOneWidget);
      expect(find.text('¥ 108.00'), findsOneWidget);
      await shot(tester, 'books-04-all-books');
      await tester.tapOn(find.byTooltip('搜索交易'));
      await tester.tapOn(find.byKey(const Key('entry_search_toggle_filters')));
      await tester.enterText(
        find.byKey(const Key('entry_search_input')),
        '海岛假期',
      );
      await tester.pumpAndSettle();
      expect(find.text('超市采购'), findsOneWidget);
      expect(find.text('匹配 1 / 4 项'), findsOneWidget);
      await shot(tester, 'books-05-hidden-history');
      expect(store.data.entries.single.amountFor(Ledger.trip), 4320);
      expect(store.data.entries.single.version, 1);
      expect(store.data.positions()[bank]!.balance, 89200);
      await reopen(tester);
      final archive = await store.openBackup((await store.createBackup()).path);
      try {
        await tester.manage();
        await bookAction(tester, Ledger.trip.id, '恢复');
        await tester.until(() => !store.data.books[1].hidden);
        final plan = await store.previewRestore(archive);
        try {
          expect(plan.error, isNull);
          await store.restoreBackup(plan);
        } finally {
          await plan.dispose();
        }
      } finally {
        await archive.dispose();
      }
      await reopen(tester);
      expect(store.data.visibleBooks, [Ledger.daily, Ledger.work]);
      expect(store.data.entries.single.items[2].ledger.label, '海岛假期');
      expect(store.data.positions()[bank]!.balance, 89200);
    },
  );

  scenario(
    'create, protect a draft, reassign before posting and delete an unused book',
    (tester) async {
      await launch(tester);
      await tester.tapOn(find.byTooltip('切换账本'));
      await tester.label('新建账本');
      await tester.enterText(find.byKey(const Key('book_name')), '装修');
      await tester.label('创建');
      await tester.until(() => store.data.books.length == 4);
      final book = store.data.books.last;
      expect(find.text('装修'), findsOneWidget);
      final model = EntryViewModel(store, initialBook: book)
        ..setAmount('36.50');
      await model.flushDraft();
      model.dispose();
      await tester.manage();
      await bookAction(tester, book.id, '删除账本');
      expect(find.textContaining('草稿 1 项'), findsOneWidget);
      await shot(tester, 'books-06-draft-protection');
      await tester.label('隐藏账本');
      await tester.until(() => store.data.books.last.hidden);
      await reopen(tester);
      expect(store.data.positions()[bank]!.balance, 100000);
      await tester.label('1 份记账草稿');
      await tester.tapOn(
        find.byKey(ValueKey(store.drafts.value.records.single.id)),
      );
      expect(find.textContaining('已隐藏，请重新选择账本'), findsOneWidget);
      await shot(tester, 'books-07-reselect');
      await tester.label('装修');
      expect(find.widgetWithText(ListTile, '装修'), findsNothing);
      await tester.label('日常生活');
      await tester.tapOn(find.byKey(const Key('save_entry')));
      await tester.until(() => store.data.entries.length == 1);
      await tester.manage();
      await bookAction(tester, book.id, '删除账本');
      expect(find.text('删除账本？'), findsOneWidget);
      await tester.label('删除');
      await tester.until(() => store.data.books.length == 3);
      await reopen(tester);
      expect(store.data.booksById.containsKey(book.id), isFalse);
      expect(store.drafts.value.records, isEmpty);
      expect(store.data.entries.single.amountFor(Ledger.daily), 3650);
      expect(store.data.positions()[bank]!.balance, 96350);
      await shot(tester, 'books-08-after-reopen');
    },
  );
}

extension on WidgetTester {
  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await pump(const Duration(milliseconds: 80));
    }
    expect(ready(), isTrue);
    await pumpAndSettle();
  }

  Future<void> label(String value) => tapOn(find.text(value));

  Future<void> manage() async {
    await tapOn(find.byTooltip('更多'));
    await label('账本管理');
  }

  Future<void> tapOn(Finder finder) async {
    await until(() => finder.evaluate().isNotEmpty);
    await ensureVisible(finder);
    await pumpAndSettle();
    await tap(finder);
    await pumpAndSettle();
  }
}
