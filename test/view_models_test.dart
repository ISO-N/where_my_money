import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/amount_calculation.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/statistics.dart';
import 'package:where_my_money/ui/features/accounts/accounts_view_model.dart';
import 'package:where_my_money/ui/features/entries/entry_details_view_model.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/home/home_view_model.dart';
import 'package:where_my_money/ui/features/statistics/statistics_view_model.dart';

class _DelayedQuotes implements ExchangeRateService {
  final response = Completer<Quote>();
  @override
  Future<Quote> fetch(String from, String to, {String? day}) => response.future;
}

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository repository;
  late HomeViewModel home;
  late AccountsViewModel accounts;
  late _DelayedQuotes rates;
  late String bank;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-models-');
    rates = _DelayedQuotes();
    repository = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/money.db',
      exchangeRates: rates,
    );
    bank = await repository.addAccount(const Account('银行卡', 'ebk:8', 100000));
    home = HomeViewModel(repository, autoRefresh: false);
    accounts = AccountsViewModel(repository);
  });
  tearDown(() async {
    accounts.dispose();
    home.dispose();
    await repository.close();
    await dir.delete(recursive: true);
  });

  test('calendar grouping and chart drill-down use the saved local day across month boundaries', () async {
    final stats = StatisticsViewModel(home);
    addTearDown(stats.dispose);
    expect(home.days.single.entries, isEmpty);
    expect(home.days.single.date.day, DateTime.now().day);
    await repository.save(
      Entry(
        id: 'midnight',
        type: CategoryType.expense,
        code: 'CNY',
        time: DateTime.utc(2024, 2, 29, 18),
        offset: 480,
        total: 10800,
        movements: [Movement(bank, -10800, 10800)],
        items: const [
          Item('牛奶', 2000, 1000, Ledger.daily, Category.dairy),
          Item('面包', 2000, 1000, Ledger.daily, Category.bakery),
          Item('旅行包', 8000, 1000, Ledger.trip, Category.travel),
        ],
      ),
    );
    home.setMonth(DateTime(2024, 3, 2));
    expect(home.days.map((d) => d.date.day), [2, 1]);
    expect(home.days.first.entries, isEmpty);
    expect(home.days.last.report.expenses, 10800);
    home.setTab(HomeTab.statistics);
    final food = stats.periods.single.chart.groups['legacy/expense/食品']!;
    expect(food.amount, 3600);
    expect(food.receipts.values.single, 3600);
    stats.selectRange(
      StatRange.custom,
      first: DateTime(2024, 2, 28),
      last: DateTime(2024, 2, 29),
    );
    expect(stats.periods.single.chart.total, 0);
    stats.shift(1);
    expect(stats.periods.single.chart.total, 10800);
    home.selectBook(Ledger.trip.id);
    expect(stats.periods.single.chart.total, 7200);
    stats.selectAnalysis(Analysis.trends);
    expect(stats.periods[1].chart.total, 0);
    expect(stats.periods[2].chart.total, 7200);
    stats.selectInterval(Interval.quarter);
    expect(stats.periods.first.chart.total, 7200);
    expect(home.focusDay, 2);
    home.selectBook(null);
    stats.selectMetric(Metric.primaryExpense);
    stats.selectRange(
      StatRange.custom,
      first: DateTime(2023, 12, 1),
      last: DateTime(2024, 3, 1),
    );
    expect(stats.periods.map((p) => p.label), ['2023年第4季度', '2024年第1季度']);
    final quarter = stats.periods.last;
    expect(quarter.chart.total, 10800);
    expect(stats.legend.map((row) => row.id), [
      'legacy/expense/出行',
      'legacy/expense/食品',
    ]);
    stats.toggleSeries('legacy/expense/出行');
    expect(stats.visibleChart(quarter).total, 3600);
    expect(stats.visibleChart(quarter).groups.keys, ['legacy/expense/食品']);
    stats.toggleSeries('legacy/expense/出行');
    expect(stats.visibleChart(quarter).total, 10800);
    stats.selectInterval(Interval.month);
    stats.selectRange(StatRange.twelveMonths);
    final start = stats.start;
    expect(stats.periods, hasLength(12));
    expect(stats.canAdvance, isFalse);
    stats.shift(-1);
    expect(stats.end, start);
    stats.shift(1);
    expect(stats.start, start);
  });

  test('two one-cent items on separate ledgers reconcile with both funding accounts', () async {
    final wallet = await repository.addAccount(
      const Account('钱包', 'ebk:4', 5000),
    );
    final stats = StatisticsViewModel(home);
    addTearDown(stats.dispose);
    await repository.save(
      Entry(
        id: 'split',
        type: CategoryType.expense,
        code: 'CNY',
        time: DateTime.now(),
        total: 2,
        items: const [
          Item('牛奶', 1, 1000, Ledger.daily, Category.dairy),
          Item('面包', 1, 1000, Ledger.trip, Category.bakery),
        ],
        movements: [Movement(bank, -1, 1), Movement(wallet, -1, 1)],
      ),
    );
    home.setTab(HomeTab.statistics);
    stats.selectMetric(Metric.accountExpense);
    final chart = stats.periods.single.chart;
    expect(chart.total, 2);
    expect(chart.groups.values.map((g) => g.amount), [1, 1]);
    home.selectBook(Ledger.daily.id);
    expect(stats.periods.single.chart.groups.keys.single, bank);
    home.selectBook(Ledger.trip.id);
    expect(stats.periods.single.chart.groups.keys.single, wallet);
    home.setAccountFilter(wallet);
    stats.selectAnalysis(Analysis.trends);
    stats.selectMetric(Metric.cashFlow);
    expect(stats.periods.last.chart.total, -1);
  });

  test('recent categories count distinct receipts by book and rank ties by recency', () async {
    final model = EntryViewModel(repository);
    addTearDown(model.dispose);
    final options = model.options.toList();
    final now = DateTime.now();
    Future<void> record(int days, List<Item> items) async {
      final total = sumOf(items);
      await repository.save(
        Entry(
          id: 'expense-$days',
          type: CategoryType.expense,
          code: 'CNY',
          time: now.subtract(Duration(days: days)),
          items: items,
          total: total,
          movements: [Movement(bank, -total, total)],
        ),
      );
    }

    Item line(int index, [Ledger ledger = Ledger.daily]) =>
        Item('商品', 100, 1000, ledger, options[index]);
    await record(32, [line(3)]);
    await record(4, [line(2), line(2), line(3, Ledger.trip), line(5)]);
    await record(2, [line(5)]);
    await record(1, [line(1)]);
    final draft = EntryViewModel(repository);
    addTearDown(draft.dispose);
    expect(draft.frequent, [options[5], options[1], options[2]]);
    expect(draft.category, options[5]);
    expect(draft.options, options);
    draft.setBook(Ledger.trip);
    expect(draft.frequent, [options[3]]);
    draft.changeType(CategoryType.income);
    expect(draft.frequent, isEmpty);
    draft.changeType(CategoryType.expense);
    draft.setCategory(options[4]);
    draft.setBook(Ledger.daily);
    expect(draft.category, options[4]);
    await record(0, [for (var i = 0; i < 15; i++) line(i)]);
    expect(
      repository.data.frequentCategories(
        Ledger.daily,
        CategoryType.expense,
        options,
      ),
      hasLength(12),
    );
  });

  test(
    'book defaults use the last inserted expense and respect explicit choices',
    () async {
      final wallet = await repository.addAccount(
        const Account('钱包', 'ebk:4', 5000),
      );
      final yen = await repository.addAccount(
        const Account('日元', 'ebk:1', 100, code: 'JPY'),
      );
      EntryViewModel draft({String? account, Entry? entry}) {
        final model = EntryViewModel(
          repository,
          initialAccount: account,
          original: entry,
        );
        addTearDown(model.dispose);
        return model;
      }

      await (draft()..setAmount('10')).save();
      final first = repository.data.entries.single;
      await (draft(account: wallet)
            ..changeTime(DateTime.now().subtract(const Duration(days: 1)))
            ..setAmount('1'))
          .save();
      final last = repository.data.entries.last;
      await (draft(entry: first)..setAmount('12')).save();
      await (draft(account: bank)
            ..changeType(CategoryType.income)
            ..setAmount('100'))
          .save();
      final quick = draft();
      expect(quick.payments.single.account, wallet);
      quick.setBook(Ledger.trip);
      expect(quick.payments.single.account, bank);
      await quick.setDefaultAccount(yen);
      expect(quick.code, 'JPY');
      quick.setBook(Ledger.daily);
      expect(quick.code, 'CNY');
      quick.setBook(Ledger.trip);
      expect(quick.payments.single.account, yen);
      quick.selectPayment(0, wallet, useAccountCurrency: true);
      quick.setAmount('2.50');
      await quick.save();
      final trip = draft()..setBook(Ledger.trip);
      expect(trip.payments.single.account, yen);
      expect(
        (draft(account: bank)..setBook(Ledger.trip)).payments.single.account,
        bank,
      );
      expect(
        (draft(entry: last)..setBook(Ledger.trip)).payments.single.account,
        wallet,
      );
      await trip.setDefaultAccount(null);
      expect(trip.payments.single.account, wallet);
      await repository.delete(last);
      expect(draft().payments.single.account, bank);
    },
  );

  test('calculator uses precedence and rounds only the final result in minor units', () {
    expect(calculateAmount('12+6×3−9÷2', 'CNY'), 2550);
    expect(calculateAmount('1÷3×3', 'CNY'), 100);
    expect(calculateAmount('0.1+0.2', 'CNY'), 30);
    expect(calculateAmount('0.01÷2', 'CNY'), 1);
    expect(calculateAmount('10÷4', 'JPY'), 3);
    expect(calculateAmount('1÷8', 'KWD'), 125);
    expect(calculateAmount('999999999999.99×3÷3', 'CNY'), 99999999999999);
    for (final input in [
      '1÷0',
      '1−2',
      '1−1',
      '1+',
      '1.001+1',
      '999999999999.99+0.01',
    ]) {
      expect(
        () => calculateAmount(input, 'CNY'),
        throwsFormatException,
        reason: input,
      );
    }
  });

  test('editing reconciles line and account amounts independently, then publishes once', () async {
    final wallet = await repository.addAccount(
      const Account('钱包', 'ebk:4', 5000),
    );
    final model = EntryViewModel(repository);
    addTearDown(model.dispose);
    final original = home.data;
    model.setAmount('108');
    model.setItem(const Item('早餐', 7200, 1000, Ledger.daily, Category.bakery));
    model.setItem(const Item('旅行包', 4800, 1000, Ledger.trip, Category.travel));
    expect(model.totals!.needsReview, isTrue);
    expect(model.canSave, isFalse);
    model.confirmDiscount();
    model.selectPayment(1, wallet);
    model.updatePayment(0, settled: '100');
    model.updatePayment(1, settled: '7.99');
    expect(model.remaining, 1);
    await expectLater(model.save(), throwsFormatException);
    model.updatePayment(1, settled: '8');
    var updates = 0;
    home.addListener(() => updates++);
    final saved = model.save();
    await expectLater(model.save(), throwsFormatException);
    await saved;
    expect(updates, 1);
    expect(original.entries, isEmpty);
    expect(home.data.lastPayments, {Ledger.daily: bank, Ledger.trip: bank});
    final quick = EntryViewModel(repository, initialBook: Ledger.trip);
    addTearDown(quick.dispose);
    expect(quick.frequent, [Category.travel]);
    expect(
      quick.options.where((c) => c.presetKey == null),
      unorderedEquals([Category.dairy, Category.bakery, Category.travel, Category.stationery, Category.home]),
    );
    quick.setBook(Ledger.daily);
    expect(quick.options, isNot(contains(Category.travel)));
    expect(quick.frequent, [Category.bakery]);
    expect(() => home.data.entries.clear(), throwsUnsupportedError);
    expect(() => home.entries.single.items.clear(), throwsUnsupportedError);
    expect(accounts.summary.positions[wallet]!.balance, 4200);
    expect(home.report.expenses, 10800);
    home.setTab(HomeTab.statistics);
    home.setAccountFilter(wallet);
    home.selectBook(Ledger.trip.id);
    expect(home.report.expenses, 4320);
    expect(home.entries.length, 1);
    home.moveMonth(-1);
    expect(home.entries, isEmpty);
    home.moveMonth(1);
    final details = EntryDetailsViewModel(
      repository,
      home.entries.single.id,
      Ledger.trip,
    );
    addTearDown(details.dispose);
    expect(details.book, Ledger.trip);
    final edit = EntryViewModel(repository, original: home.entries.single);
    addTearDown(edit.dispose);
    edit.setItem(
      const Item('旅行包', 4800, 1000, Ledger.daily, Category.home),
      index: 1,
    );
    await edit.save();
    expect(home.entries, isEmpty);
    expect(details.book, isNull);
    expect(details.entry!.amountFor(Ledger.daily), 10800);
    expect(accounts.summary.positions[bank]!.value, 90000);
    await repository.delete(details.entry!);
    expect(details.entry, isNull);
  });

  test(
    'a template can defer item prices, quantities and mixed currency payments',
    () async {
      final usd = await repository.addAccount(
        const Account('美元', 'ebk:8', 9000, code: 'USD'),
      );
      final create = EntryViewModel(repository, editingTemplate: true);
      addTearDown(create.dispose);
      create.setItem(const Item('牛奶', 0, 2000, Ledger.daily, Category.dairy));
      create.setItem(const Item('面包', 500, 0, Ledger.daily, Category.bakery));
      create.setAmount('30');
      create.selectPayment(1, usd);
      create.updatePayment(0, settled: '16');
      create.updatePayment(1, settled: 'bad');
      await expectLater(create.saveTemplate('早餐'), throwsFormatException);
      expect(repository.data.templates, isEmpty);
      create.updatePayment(1, settled: '');
      await create.saveTemplate('早餐');
      expect(home.report.expenses, 0);
      final template = repository.data.templates.single;
      expect(template.items.last.quantity, 0);
      expect(template.payments.last.settled, isNull);
      final use = EntryViewModel(repository, template: template);
      addTearDown(use.dispose);
      expect(use.canSave, isFalse);
      use.updatePayment(1, settled: '14', actual: '2');
      use.setItem(
        const Item('牛奶', 1500, 2000, Ledger.daily, Category.dairy),
        index: 0,
      );
      await expectLater(use.save(), throwsFormatException);
      use.setItem(
        const Item('面包', 500, 1000, Ledger.daily, Category.bakery),
        index: 1,
      );
      expect(use.canSave, isFalse);
      use.confirmDiscount();
      await use.save();
      expect(home.report.expenses, 3000);
      expect(repository.data.positions()[usd]!.balance, 8800);
      expect(repository.data.positions()[bank]!.balance, 98400);
      expect(repository.data.templates.single.items.first.needsInput, isTrue);
    },
  );

  test('a transfer template preserves both currencies and rejects stale edits or deletion', () async {
    final usd = await repository.addAccount(
      const Account('美元', 'ebk:8', 0, code: 'USD'),
    );
    final create = EntryViewModel(
      repository,
      editingTemplate: true,
      initialType: CategoryType.transfer,
    );
    addTearDown(create.dispose);
    create.setAmount('700');
    create.updatePayment(1, actual: '100');
    await create.saveTemplate('换汇');
    final saved = repository.data.templates.single;
    final edit = EntryViewModel(
      repository,
      template: saved,
      editingTemplate: true,
    );
    addTearDown(edit.dispose);
    edit.updatePayment(1, actual: '99');
    await edit.saveTemplate('美元储蓄');
    await expectLater(edit.saveTemplate('旧版'), throwsFormatException);
    await expectLater(edit.deleteTemplate(), throwsFormatException);
    final changed = repository.data.templates.single;
    expect(changed.name, '美元储蓄');
    expect(changed.version, 2);
    final use = EntryViewModel(repository, template: changed);
    addTearDown(use.dispose);
    expect(use.canUseKeypad, isFalse);
    expect(use.transfer, isTrue);
    await use.save();
    expect(repository.data.positions()[usd]!.balance, 9900);
    expect(repository.data.positions()[bank]!.balance, 30000);
    expect(home.report.surplus, 0);
  });

  test('a new entry from an old foreign receipt uses a fresh quote and no historic identifiers', () async {
    final usd = await repository.addAccount(
      const Account('美元', 'ebk:8', 50000, code: 'USD'),
    );
    final old = EntryViewModel(repository, initialAccount: usd);
    addTearDown(old.dispose);
    old.changeTime(DateTime(2024, 2, 1));
    old.setAmount('12.34');
    old.setRate(const Quote('USD', 'CNY', '2024-02-01', '6.80'));
    await old.save();
    final source = repository.data.entries.single;
    final copy = EntryViewModel(
      repository,
      templateSource: source,
      editingTemplate: true,
    );
    addTearDown(copy.dispose);
    await copy.saveTemplate('美元账单');
    await repository.delete(source);
    await repository.saveQuotes([
      Quote('USD', 'CNY', dayKey(DateTime.now()), '7.20'),
    ]);
    final use = EntryViewModel(
      repository,
      template: repository.data.templates.single,
    );
    addTearDown(use.dispose);
    expect(use.amount, '12.34');
    expect(use.rate!.rate, '7.20');
    use.appendAmount('5');
    expect(use.amount, '5');
    await use.save();
    final saved = repository.data.entries.single;
    expect(saved.fx['CNY']!.rate, '7.20');
    expect(saved.items.single.id, isNot(source.items.single.id));
    expect(saved.movements.single.id, isNot(source.movements.single.id));
    expect(saved.total, 500);
  });

  test(
    'a delayed refresh cannot block a local write or rewrite its exchange rate',
    () async {
      final usd = await repository.addAccount(
        const Account('美元卡', 'ebk:8', 20000, code: 'USD'),
      );
      final pending = repository.refresh(force: true);
      final model = EntryViewModel(repository, initialAccount: usd);
      addTearDown(model.dispose);
      expect(accounts.summary.missing, {'USD'});
      model.setAmount('100');
      model.setRate(Quote('USD', 'CNY', dayKey(model.local), '7.20'));
      await model.save();
      expect(home.report.expenses, 72000);
      rates.response.complete(
        Quote('USD', 'CNY', dayKey(model.local), '6.80', manual: false),
      );
      expect(await pending, 1);
      expect(home.report.expenses, 72000);
      expect(accounts.summary.assets, 168000);
      accounts.selectCurrency('USD');
      expect(accounts.summary.assets, 10000);
    },
  );

  test(
    'cross currency transfer and payroll filter use signed account movements',
    () async {
      final usd = await repository.addAccount(
        const Account('美元卡', 'ebk:8', 0, code: 'USD'),
      );
      final transfer = EntryViewModel(repository);
      addTearDown(transfer.dispose);
      transfer.changeType(CategoryType.transfer);
      transfer.setAmount('700');
      expect(transfer.canSave, isFalse);
      transfer.updatePayment(1, actual: '100');
      await transfer.save();
      expect(home.report.surplus, 0);
      expect(accounts.summary.positions[usd]!.balance, 10000);
      final model = EntryViewModel(repository);
      addTearDown(model.dispose);
      model.changeType(CategoryType.income);
      model.setItem(
        const Item('工资', 120000, 1000, Ledger.work, Category.salary),
      );
      model.setItem(const Item('税', 3000, 1000, Ledger.work, Category.tax));
      model.setAmount('1170');
      await model.save();
      final income = EntryViewModel(repository, initialBook: Ledger.work);
      addTearDown(income.dispose);
      income.changeType(CategoryType.income);
      expect(income.frequent, [Category.salary]);
      expect(income.options, isNot(contains(Category.tax)));
      home.setTab(HomeTab.statistics);
      home.setGross(true);
      expect((home.report.income, home.report.expenses), (120000, 3000));
      final stats = StatisticsViewModel(home);
      addTearDown(stats.dispose);
      stats.selectMetric(Metric.accountExpense);
      expect(stats.periods.single.chart.total, 3000);
      stats.selectMetric(Metric.accountIncome);
      expect(stats.periods.single.chart.total, 120000);
      stats.selectMetric(Metric.accountInflow);
      final inflows = stats.periods.single.chart;
      expect(inflows.total, 117000);
      expect(inflows.groups[usd]!.amount, 70000);
      stats.selectAnalysis(Analysis.trends);
      stats.selectMetric(Metric.cashFlow);
      expect(stats.periods.last.chart.total, 117000);
      home.setAccountFilter(usd);
      expect(stats.periods.last.chart.total, 70000);
      stats.selectAnalysis(Analysis.assets);
      expect(stats.periods.last.chart.missingCurrencies, {'USD'});
      final pending = stats.periods.last.chart.missingBalances.single;
      expect(pending.accountId, usd);
      expect(pending.amount, 10000);
      expect(dayKey(pending.asOf), dayKey(DateTime.now()));
      await repository.saveQuotes([
        Quote('USD', 'CNY', dayKey(DateTime.now()), '6.80'),
      ]);
      expect(stats.periods.last.chart.total, 68000);
      expect(stats.periods.last.chart.missingCurrencies, isEmpty);
      expect(home.report.surplus, 0);
      home.setTab(HomeTab.entries);
      expect((home.report.income, home.report.expenses), (117000, 0));
      expect(accounts.summary.positions[bank]!.value, 147000);
    },
  );
}
