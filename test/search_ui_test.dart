import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/entries/entry_view.dart';
import 'package:where_my_money/ui/features/search/entry_search_view.dart';
import 'package:where_my_money/ui/features/search/entry_search_view_model.dart';

import 'fixtures/receipts.dart';

class _UnexpectedRates extends ExchangeRateService {
  const _UnexpectedRates();

  @override
  Future<Quote> fetch(String from, String to, {String? day}) =>
      Future.error(StateError('search must stay offline'));
}

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;
  late String wallet;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-search-ui-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/ui.db',
      exchangeRates: const _UnexpectedRates(),
    );
    bank = await store.addAccount(receiptAccounts['bank']!);
    wallet = await store.addAccount(receiptAccounts['balance']!);
    await store.save(
      Entry(
        id: 'purchase',
        title: '超市采购',
        note: '周末补货',
        type: CategoryType.expense,
        time: DateTime.now().subtract(const Duration(minutes: 3)),
        code: 'CNY',
        total: 10800,
        movements: [Movement(bank, -5000, 5000), Movement(wallet, -5800, 5800)],
        items: purchaseItems,
      ),
    );
    await store.save(
      Entry(
        id: 'usd',
        title: '美元午餐',
        note: 'Client lunch',
        type: CategoryType.expense,
        time: DateTime.now().subtract(const Duration(minutes: 2)),
        code: 'USD',
        total: 1200,
        movements: [Movement(bank, -1200, 1200)],
        items: const [Item('三明治', 1200, 1000, Ledger.trip, Category.travel)],
      ),
    );
    final salary = payslip(bank);
    await store.save(
      Entry(
        id: salary.id,
        title: salary.title,
        type: salary.type,
        time: DateTime.now().subtract(const Duration(minutes: 1)),
        code: salary.code,
        total: salary.total,
        movements: salary.movements,
        items: salary.items,
      ),
    );
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> launch(
    WidgetTester tester, {
    Ledger? initialBook,
    bool compact = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact
        ? const Size(320, 568)
        : const Size(430, 950);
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
                    textScaler: TextScaler.linear(1.8),
                    disableAnimations: true,
                  ),
                  child: child!,
                )
              : null,
          home: EntrySearchView(store, initialBook: initialBook),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  Finder pageScrollable() => find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
        matchRoot: true,
      )
      .first;

  Finder sheetOption(String label) => find
      .ancestor(of: find.text(label), matching: find.byType(ListTile))
      .hitTestable();

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        180,
        scrollable: pageScrollable(),
      );
    }
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.runAsync(() => tester.tap(finder));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets(
    'search starts with visible results and a summary of the initial book',
    (tester) async {
      await launch(tester, compact: true, initialBook: Ledger.daily);
      expect(find.byKey(const Key('entry_search_book')), findsNothing);
      expect(find.text('账本：日常生活'), findsOneWidget);
      expect(find.text('超市采购').hitTestable(), findsOneWidget);
      final title = tester.getRect(find.text('超市采购'));
      expect(title.bottom, lessThanOrEqualTo(568));
      await tester.enterText(
        find.byKey(const Key('entry_search_input')),
        '牛 奶',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('找到 1 笔交易').hitTestable(), findsOneWidget);
      expect(find.byKey(const Key('entry_search_book')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'collapsed filter chips remove only their own conditions and retain the query',
    (tester) async {
      await launch(tester, initialBook: Ledger.daily);
      final input = find.byKey(const Key('entry_search_input'));
      await tester.enterText(input, '牛 奶');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      await tap(tester, find.byKey(const Key('entry_search_currency')));
      await tap(tester, sheetOption('人民币'));
      await tester.enterText(
        find.byKey(const Key('entry_search_min_amount')),
        '20',
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      expect(find.text('币种：CNY'), findsOneWidget);
      expect(find.text('匹配明细金额：20～不限'), findsOneWidget);
      await tap(tester, find.byTooltip('移除匹配明细金额：20～不限筛选'));
      expect(
        find.byKey(const ValueKey('entry_search_active_amount')),
        findsNothing,
      );
      expect(find.text('账本：日常生活'), findsOneWidget);
      expect(find.text('币种：CNY'), findsOneWidget);
      expect(tester.widget<TextField>(input).controller!.text, '牛 奶');
      expect(find.text('找到 1 笔交易'), findsOneWidget);
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('entry_search_min_amount')))
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'search input, filters, clear actions and detail navigation preserve the query and scroll',
    (tester) async {
      await launch(tester, initialBook: Ledger.daily);
      expect(find.text('超市采购'), findsOneWidget);
      expect(find.text('美元午餐'), findsNothing);
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));

      final min = find.byKey(const Key('entry_search_min_amount'));
      await tester.enterText(
        find.byKey(const Key('entry_search_input')),
        '  牛 奶  ',
      );
      await tester.pumpAndSettle();
      expect(find.text('超市采购'), findsOneWidget);
      expect(find.text('美元午餐'), findsNothing);
      expect(find.text('找到 1 笔交易'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('purchase')),
        160,
        scrollable: pageScrollable(),
      );
      expect(find.text('匹配 1 / 4 项'), findsOneWidget);

      // Clear only the keyword and expand from the current book to all books.
      await tap(tester, find.byKey(const Key('entry_search_clear_text')));
      await tap(tester, find.byKey(const Key('entry_search_book')));
      expect(find.text('选择账本'), findsOneWidget);
      await tap(tester, sheetOption('全部账本'));
      await tester.pumpAndSettle();
      expect(find.text('全部交易'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('美元午餐'),
        200,
        scrollable: pageScrollable(),
      );
      expect(find.text('美元午餐'), findsOneWidget);

      // Choose USD before entering an amount range.
      await tap(tester, find.byKey(const Key('entry_search_currency')));
      expect(find.text('选择金额币种'), findsOneWidget);
      await tap(tester, sheetOption('美元'));
      await tester.pumpAndSettle();
      await tester.enterText(min, '10');
      await tester.pumpAndSettle();
      expect(find.text('美元午餐'), findsOneWidget);
      expect(find.text('超市采购'), findsNothing);

      // Build a long result list and collapse the filters so the page can scroll,
      // then open a lower result to verify the offset survives the detail route.
      await tap(tester, find.byKey(const Key('entry_search_clear_all')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => store.save(
            Entry(
              id: 'extra-$i',
              title: '历史记录 $i',
              type: CategoryType.expense,
              time: DateTime.now().subtract(Duration(hours: i + 1)),
              code: 'CNY',
              total: 100 * (i + 1),
              movements: [Movement(bank, -100 * (i + 1), 100 * (i + 1))],
              items: [
                Item('商品 $i', 100 * (i + 1), 1000, Ledger.daily, Category.home),
              ],
            ),
          ),
        );
      }
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      final position = tester.state<ScrollableState>(pageScrollable()).position;
      expect(position.maxScrollExtent, greaterThan(100));
      position.jumpTo(position.maxScrollExtent.clamp(0.0, 80.0));
      await tester.pumpAndSettle();
      final before = position.pixels;
      expect(before, greaterThan(0));
      final result = find.byKey(const ValueKey('extra-7'));
      await tester.scrollUntilVisible(
        result,
        200,
        scrollable: pageScrollable(),
      );
      await tester.ensureVisible(result);
      await tester.pump();
      await tap(tester, result);
      final openedOffset = position.pixels;
      expect(find.byType(EntryPage), findsOneWidget);
      expect(find.text('支出详情'), findsOneWidget);
      await tester.runAsync(() => tester.pageBack());
      await tester.pumpAndSettle();
      expect(find.byType(EntrySearchView), findsOneWidget);
      expect(find.byKey(const ValueKey('extra-7')), findsOneWidget);
      expect(position.pixels, openedOffset);

      // Reset restores the initial book and clears all filters.
      await tap(tester, find.byKey(const Key('entry_search_reset')));
      await tester.pumpAndSettle();
      final resetPosition = tester
          .state<ScrollableState>(pageScrollable())
          .position;
      if (resetPosition.pixels > 0) {
        resetPosition.jumpTo(0);
        await tester.pumpAndSettle();
      }
      expect(find.text('超市采购'), findsOneWidget);
      expect(find.text('美元午餐'), findsNothing);

      // Invalid amount follows the selected currency's precision and does not crash.
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('entry_search_currency')));
      await tap(tester, sheetOption('人民币'));
      await tester.pumpAndSettle();
      await tester.enterText(min, '10');
      await tester.pumpAndSettle();
      expect(find.text('超市采购'), findsOneWidget);
      await tester.enterText(min, 'abc');
      await tester.pumpAndSettle();
      expect(find.textContaining('最低金额格式无效'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Clearing filters is enabled for filters and remains disabled once empty.
      await tap(tester, find.byKey(const Key('entry_search_clear_all')));
      await tester.pumpAndSettle();
      await tester.enterText(min, '1');
      await tester.pumpAndSettle();
      expect(find.textContaining('请先选择币种'), findsWidgets);
      expect(find.text('没有匹配的交易'), findsNothing);
      expect(tester.takeException(), isNull);
      await tap(tester, find.byKey(const Key('entry_search_clear_all')));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      expect(find.text('筛选'), findsOneWidget);
      expect(find.byKey(const Key('entry_search_book')), findsNothing);
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      expect(find.byKey(const Key('entry_search_book')), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const Key('entry_search_clear_filters')),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'a narrow screen with enlarged text and keyboard keeps controls reachable',
    (tester) async {
      await launch(tester, compact: true);
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      tester.state<ScrollableState>(pageScrollable()).position.jumpTo(0);
      await tester.pumpAndSettle();
      final input = find.byKey(const Key('entry_search_input'));
      await tester.ensureVisible(input);
      await tester.tap(input);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('entry_search_clear_filters')),
        findsOneWidget,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'repository changes refresh live results and restore clears stale filters',
    (tester) async {
      await launch(tester);
      await tap(tester, find.byKey(const Key('entry_search_toggle_filters')));
      await tap(tester, find.byKey(const Key('entry_search_currency')));
      await tap(tester, sheetOption('美元'));
      expect(find.text('美元午餐'), findsOneWidget);
      expect(find.text('超市采购'), findsNothing);

      await tester.runAsync(() => store.delete(store.data.entryById('usd')!));
      await tester.pumpAndSettle();
      expect(find.text('没有匹配的交易'), findsOneWidget);
      await tap(tester, find.byKey(const Key('entry_search_clear_filters')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('超市采购'),
        200,
        scrollable: pageScrollable(),
      );
      expect(find.text('超市采购'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      final model = EntrySearchViewModel(store, initialBook: Ledger.daily);
      addTearDown(model.dispose);
      model.setBook(null);
      model.setCurrency('USD');
      model.setMinAmount('10');
      await tester.runAsync(() async {
        await store.addBook('失效书');
        await store.addAccount(const Account('临时账户', 'ebk:1', 0));
      });
      final staleBook = store.data.books.last.id;
      final staleAccount = store.data.accounts.keys.last;
      expect(model.query.currency, 'USD');
      expect(model.query.minAmount, '10');
      model.setBook(staleBook);
      model.setAccount(staleAccount);
      expect(model.query.bookId, staleBook);
      expect(model.query.accountId, staleAccount);
      model.setDateRange(DateTime(2020, 1, 1), DateTime(2025, 3, 1));
      expect(model.results, isEmpty);
    },
  );
}
