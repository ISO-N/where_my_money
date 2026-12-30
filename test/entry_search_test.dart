import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/category_catalog.dart';
import 'package:where_my_money/domain/entry_search.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/features/search/entry_search_view_model.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;
  late String wallet;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-search-');
    store = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/search.db',
    );
    bank = await store.addAccount(receiptAccounts['bank']!);
    wallet = await store.addAccount(receiptAccounts['balance']!);
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test('search requires the same line for book, category, product and multi-keyword conditions', () async {
    await store.save(
      Entry(
        id: 'receipt',
        type: CategoryType.expense,
        time: DateTime.utc(2025, 3, 10, 4),
        offset: 480,
        code: 'CNY',
        total: 10800,
        title: 'MARCH MARKET',
        note: 'weekly groceries',
        movements: [Movement(bank, -10800, 10800)],
        items: purchaseItems,
      ),
    );

    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(text: '  MARCH   Groceries  '),
      ).map((hit) => hit.entry.id),
      ['receipt'],
    );
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(text: '牛奶 乳品'),
      ).single.lines.map((line) => line.item.name),
      ['鲜牛奶'],
    );

    // Book and category refer to different lines in the fixture; they must not
    // be combined to produce a false positive.
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(
          bookId: 'daily',
          categoryId: 'local/product/办公/文具',
        ),
      ),
      isEmpty,
    );
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(
          bookId: 'work',
          categoryId: 'local/product/办公/文具',
          text: '笔记本',
        ),
      ).single.lines.single.item.name,
      'A5 笔记本',
    );
  });

  test('search applies allocated discounts before amount filtering and displays original-currency lines', () async {
    final fixed = DateTime.now();
    await store.save(
      Entry(
        id: 'purchase',
        title: '超市采购',
        type: CategoryType.expense,
        time: fixed,
        code: 'CNY',
        total: 10800,
        movements: [Movement(bank, -10800, 10800)],
        items: purchaseItems,
      ),
    );
    final byDairy = EntrySearch.run(
      store.data,
      const EntrySearchQuery(
        bookId: 'daily',
        categoryId: 'local/product/食品/乳品',
      ),
    ).single;
    expect(byDairy.lines.single.amount, 2250);
    expect(byDairy.matchedAmount, 2250);
    expect(byDairy.entry.total, 10800);
    expect(byDairy.entry.items, hasLength(purchaseItems.length));
    expect(byDairy.allLinesMatch, isFalse);
    expect(byDairy.entry.totals.valid, isTrue);

    // 22.50 is below 23.00; using the pre-discount 25.00 would wrongly match.
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(
          bookId: 'daily',
          categoryId: 'local/product/食品/乳品',
          currency: 'CNY',
          minAmount: '23.00',
          maxAmount: '30.00',
        ),
      ),
      isEmpty,
    );
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(
          bookId: 'daily',
          categoryId: 'local/product/食品/乳品',
          currency: 'CNY',
          minAmount: '22.50',
          maxAmount: '22.50',
        ),
      ).single.entry.id,
      'purchase',
    );
  });

  test(
    'refund and income deduction signs keep expense and inflow semantics clear',
    () async {
      final sourceTime = DateTime.now().subtract(const Duration(days: 2));
      await store.save(
        Entry(
          id: 'purchase',
          title: '超市采购',
          type: CategoryType.expense,
          time: sourceTime,
          code: 'CNY',
          total: 10800,
          movements: [Movement(bank, -10800, 10800)],
          items: purchaseItems,
        ),
      );
      final source = store.data.entryById('purchase')!;
      final milk = source.items.first.id!;
      await store.save(
        Entry(
          id: 'refund',
          type: CategoryType.expense,
          time: sourceTime.add(const Duration(minutes: 1)),
          offset: 480,
          code: 'CNY',
          total: 1125,
          refundOf: source.id,
          title: '牛奶退款',
          movements: [Movement(bank, 1125, 1125)],
          items: [
            Item(
              '鲜牛奶',
              1125,
              1000,
              Ledger.daily,
              Category.dairy,
              id: 'refund-line',
              originalItemId: milk,
              returnedQuantity: 1000,
            ),
          ],
        ),
      );
      final salary = payslip(bank);
      await store.save(
        Entry(
          id: salary.id,
          title: salary.title,
          type: salary.type,
          time: sourceTime.add(const Duration(minutes: 2)),
          code: salary.code,
          total: salary.total,
          movements: salary.movements,
          items: salary.items,
        ),
      );

      final refund = EntrySearch.run(
        store.data,
        const EntrySearchQuery(text: '退款'),
      ).single;
      expect(refund.signedEntryTotal, -1125);
      expect(refund.lines.single.amount, 1125);
      expect(refund.matchedAmount, -1125);
      expect(refund.matchedAbsoluteAmount, 1125);
      expect(refund.signedLineAmount(refund.lines.single), -1125);

      final payroll = EntrySearch.run(
        store.data,
        const EntrySearchQuery(text: '个人所得税'),
      ).single;
      expect(payroll.lines.single.item.name, '个人所得税');
      expect(payroll.lines.single.amount, -40000);
      expect(payroll.matchedAmount, -40000);
      expect(payroll.entry.total, 1250000);

      final report = Report([refund.entry], 'CNY');
      expect((report.income, report.expenses), (0, -1125));
    },
  );

  test('account filtering matches the whole receipt once and multi-account conditions deduplicate', () async {
    await store.save(
      Entry(
        id: 'split-account',
        type: CategoryType.expense,
        time: DateTime.utc(2025, 4, 2, 2),
        offset: 480,
        code: 'CNY',
        total: 10000,
        title: '双账户采购',
        movements: [Movement(bank, -6000, 6000), Movement(wallet, -4000, 4000)],
        items: const [Item('牛奶', 10000, 1000, Ledger.daily, Category.dairy)],
      ),
    );
    for (final id in [bank, wallet]) {
      final hits = EntrySearch.run(store.data, EntrySearchQuery(accountId: id));
      expect(hits.map((hit) => hit.entry.id), ['split-account']);
    }
  });

  test('amount precision and original-timezone date boundaries follow saved values', () async {
    await store.save(
      Entry(
        id: 'usd-jpy',
        type: CategoryType.expense,
        time: DateTime.utc(2025, 2, 28, 18),
        offset: 480,
        code: 'USD',
        total: 1000,
        title: 'USD 交易',
        movements: [Movement(bank, -7200, 1000)],
        items: const [Item('美元商品', 1000, 1000, Ledger.trip, Category.travel)],
        fx: const {'CNY': Quote('USD', 'CNY', '2025-03-01', '7.20')},
      ),
    );
    await store.save(
      Entry(
        id: 'jpy',
        type: CategoryType.expense,
        time: DateTime.utc(2025, 3, 1, 1),
        offset: 540,
        code: 'JPY',
        total: 123,
        title: '日元交易',
        movements: [Movement(bank, -123, 123)],
        items: const [Item('日元商品', 123, 1000, Ledger.daily, Category.home)],
      ),
    );

    // Stored local time is March 1 for USD even though UTC is Feb 28.
    final day = EntrySearch.run(
      store.data,
      EntrySearchQuery(from: DateTime(2025, 3, 1), to: DateTime(2025, 3, 1)),
    );
    expect(day.map((hit) => hit.entry.id).toSet(), {'usd-jpy', 'jpy'});

    // Currency filters prevent cross-currency comparison; JPY precision is 0.
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(currency: 'USD', minAmount: '10.00'),
      ).single.entry.id,
      'usd-jpy',
    );
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(currency: 'JPY', minAmount: '124'),
      ),
      isEmpty,
    );
    expect(
      EntrySearch.run(
        store.data,
        const EntrySearchQuery(currency: 'JPY', maxAmount: '123'),
      ).single.entry.id,
      'jpy',
    );
    expect(
      () => EntrySearch.run(store.data, const EntrySearchQuery(minAmount: '1')),
      throwsFormatException,
    );
  });

  test('ViewModel normalizes stale filters, updates on repository changes and clears state', () async {
    await store.save(purchase(bank, paid: 10800));
    final model = EntrySearchViewModel(store, initialBook: Ledger.daily);
    addTearDown(model.dispose);
    expect(model.query.bookId, Ledger.daily.id);
    expect(model.results, hasLength(1));
    model.setText('不存在');
    expect(model.results, isEmpty);
    model.setText('牛奶');
    expect(model.results.single.lines.single.item.name, '鲜牛奶');
    model.clearFilters();
    expect(model.query.text, '牛奶');
    expect(model.query.bookId, isNull);
    model.clearAll();
    expect(model.query.isEmpty, isTrue);
    model.reset();
    expect(model.query.bookId, Ledger.daily.id);
    model.setAmountTarget(EntryAmountTarget.entryTotal);
    model.setCurrency('CNY');
    model.setMinAmount('108.00');
    expect(model.amountError, isNull);
    await store.delete(store.data.entries.single);
    expect(model.results, isEmpty);
  });

  test(
    'multiple keywords across title and note allow every line to participate',
    () async {
      await store.save(
        Entry(
          id: 'multi-line',
          title: '七月 补货',
          note: 'Milk and bread',
          type: CategoryType.expense,
          time: DateTime.utc(2025, 7, 1, 8),
          code: 'CNY',
          total: 4000,
          movements: [Movement(bank, -4000, 4000)],
          items: const [
            Item('鲜牛奶', 1250, 2000, Ledger.daily, Category.dairy),
            Item('全麦吐司', 1500, 1000, Ledger.daily, Category.bakery),
          ],
        ),
      );

      final hit = EntrySearch.run(
        store.data,
        const EntrySearchQuery(text: '  七月   milk '),
      ).single;
      expect(hit.titleOrNoteMatch, isTrue);
      expect(hit.lines, hasLength(2));
      expect(hit.allLinesMatch, isTrue);

      // A title/note match still respects line filters, so only matching lines participate.
      final filtered = EntrySearch.run(
        store.data,
        const EntrySearchQuery(text: '七月', bookId: 'daily'),
      ).single;
      expect(filtered.lines, hasLength(2));
      expect(filtered.allLinesMatch, isTrue);
      expect(
        EntrySearch.run(
          store.data,
          const EntrySearchQuery(text: '七月', bookId: 'trip'),
        ),
        isEmpty,
      );
      final mixed = EntrySearch.run(
        store.data,
        const EntrySearchQuery(text: '七月 牛奶'),
      ).single;
      expect(mixed.lines.single.item.name, '鲜牛奶');
    },
  );

  test('current category catalogue drives category names and ids', () {
    final entry = Entry(
      id: 'renamed',
      type: CategoryType.expense,
      time: DateTime.utc(2025, 8, 1),
      code: 'CNY',
      total: 1000,
      title: '采购',
      movements: const [Movement('bank', -1000, 1000)],
      items: const [Item('猫粮', 1000, 1000, Ledger.daily, Category.dairy)],
    );
    final current = Category.seeded(
      '宠物',
      '猫粮',
      30,
      id: Category.dairy.id,
      kind: LineKind.product,
    );
    final account = const Account('银行卡', 'ebk:8', 0);
    final data = Journal(
      base: 'CNY',
      accounts: {'bank': account},
      books: const [Ledger.daily],
      entries: [entry],
      valuations: const [],
      quotes: const [],
      categories: CategoryCatalog(categories: [current]),
    );

    final hit = EntrySearch.run(
      data,
      EntrySearchQuery(categoryId: Category.dairy.id, text: '宠物'),
    ).single;
    expect(hit.lines.single.item.category.label, '猫粮');
    expect(hit.lines.single.item.category.parent, '宠物');
  });

  test('sorting is newest first across months and filters combine by entry and line', () async {
    await store.save(
      Entry(
        id: 'january',
        title: '一月 牛奶',
        type: CategoryType.expense,
        time: DateTime.utc(2025, 1, 15, 12),
        code: 'CNY',
        total: 2000,
        movements: [Movement(bank, -2000, 2000)],
        items: const [Item('牛奶', 2000, 1000, Ledger.daily, Category.dairy)],
      ),
    );
    await store.save(
      Entry(
        id: 'march',
        title: '三月 牛奶',
        type: CategoryType.expense,
        time: DateTime.utc(2025, 3, 15, 12),
        code: 'CNY',
        total: 2000,
        movements: [Movement(wallet, -2000, 2000)],
        items: const [Item('牛奶', 2000, 1000, Ledger.daily, Category.dairy)],
      ),
    );

    final all = EntrySearch.run(store.data, const EntrySearchQuery(text: '牛奶'));
    expect(all.map((hit) => hit.entry.id), ['march', 'january']);

    final scoped = EntrySearch.run(
      store.data,
      EntrySearchQuery(
        text: '牛奶',
        from: DateTime(2025, 2, 1),
        to: DateTime(2025, 4, 1),
        bookId: 'daily',
        accountId: wallet,
        categoryId: Category.dairy.id,
        type: CategoryType.expense,
        currency: 'CNY',
        minAmount: '20.00',
        maxAmount: '20.00',
      ),
    );
    expect(scoped.map((hit) => hit.entry.id), ['march']);
  });
}
