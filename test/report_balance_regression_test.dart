import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/balance.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/statistics.dart';

import 'fixtures/receipts.dart';

void expectBalanceParity(
  AccountSummary summary,
  ChartData assets,
  ChartData liabilities,
  ChartData netWorth,
) {
  expect(assets.total, summary.assets);
  expect(liabilities.total, summary.liabilities);
  expect(netWorth.total, summary.assets - summary.liabilities);
  for (final MapEntry(key: group, value: ids) in summary.groups.entries) {
    final chartNet = ids.fold<int>(
      0,
      (sum, id) => sum + (netWorth.groups[id]?.amount ?? 0),
    );
    expect(chartNet, summary.groupNet[group], reason: '$group net parity');
  }
}

void main() {
  group('report-owned chart scope', () {
    test(
      'account and ledger scopes retain only their entries and transfers',
      () {
        final transferCategory = Category.values.firstWhere(
          (category) => category.kind == LineKind.transfer,
        );
        final daily = Entry(
          id: 'daily',
          type: CategoryType.expense,
          time: DateTime(2025, 1, 2),
          code: 'CNY',
          total: 3000,
          movements: const [Movement('bank', -3000, 3000)],
          items: const [Item('午餐', 3000, 1000, Ledger.daily, Category.dairy)],
        );
        final trip = Entry(
          id: 'trip',
          type: CategoryType.expense,
          time: DateTime(2025, 1, 3),
          code: 'CNY',
          total: 2000,
          movements: const [Movement('wallet', -2000, 2000)],
          items: const [Item('车票', 2000, 1000, Ledger.trip, Category.travel)],
        );
        final bankToWallet = Entry(
          id: 'bank-wallet',
          type: CategoryType.transfer,
          time: DateTime(2025, 1, 4),
          code: 'CNY',
          total: 10000,
          movements: const [
            Movement('bank', -10000, 10000),
            Movement('wallet', 10000, 10000),
          ],
          items: [Item('转账', 10000, 1000, Ledger.work, transferCategory)],
        );
        final walletToCash = Entry(
          id: 'wallet-cash',
          type: CategoryType.transfer,
          time: DateTime(2025, 1, 5),
          code: 'CNY',
          total: 5000,
          movements: const [
            Movement('wallet', -5000, 5000),
            Movement('cash', 5000, 5000),
          ],
          items: [Item('取现', 5000, 1000, Ledger.daily, transferCategory)],
        );
        final data = Journal(
          base: 'CNY',
          accounts: const {
            'bank': Account('工资卡', 'ebk:8', 100000),
            'wallet': Account('零钱', 'ebk:4', 50000),
            'cash': Account('现金', 'ebk:1', 20000),
          },
          books: Ledger.values,
          entries: [daily, trip, bankToWallet, walletToCash],
          valuations: const [],
          quotes: const [],
        );

        final bankReport = Report(data.entries, 'CNY', accountId: 'bank');
        expect(bankReport.entries, [daily, bankToWallet]);
        expect(bankReport.linesByEntry.keys, [daily]);
        expect(bankReport.missing, isEmpty);
        expect((bankReport.income, bankReport.expenses), (0, 3000));

        final bankExpense = ChartData.transactions(
          data,
          Metric.accountExpense,
          bankReport,
        );
        expect(bankExpense.total, 3000);
        expect(bankExpense.groups.keys, ['bank']);
        expect(bankExpense.groups['bank']!.amount, 3000);

        final bankOutflow = ChartData.transactions(
          data,
          Metric.accountOutflow,
          bankReport,
        );
        expect(bankOutflow.total, 13000);
        expect(bankOutflow.groups.keys, ['bank']);
        expect(bankOutflow.groups['bank']!.amount, 13000);

        final workReport = Report(data.entries, 'CNY', ledger: Ledger.work);
        expect(workReport.entries, [bankToWallet]);
        expect(workReport.linesByEntry, isEmpty);
        final scopedTransfer = ChartData.transactions(
          data,
          Metric.accountOutflow,
          workReport,
        );
        expect(scopedTransfer.groups.keys, ['bank']);
        expect(scopedTransfer.groups['bank']!.amount, 10000);
        expect(scopedTransfer.groups.containsKey('wallet'), isFalse);
      },
    );
  });

  test(
    'split payments allocate two one-cent lines once per account and ledger',
    () {
      final entry = Entry(
        id: 'split',
        type: CategoryType.expense,
        time: DateTime(2025, 1, 6),
        code: 'CNY',
        total: 2,
        movements: const [Movement('bank1', -1, 1), Movement('bank2', -1, 1)],
        items: const [
          Item('日常一分', 1, 1000, Ledger.daily, Category.dairy),
          Item('旅行一分', 1, 1000, Ledger.trip, Category.travel),
        ],
      );
      final data = Journal(
        base: 'CNY',
        accounts: const {
          'bank1': Account('账户一', 'ebk:8', 1000),
          'bank2': Account('账户二', 'ebk:8', 1000),
        },
        books: Ledger.values,
        entries: [entry],
        valuations: const [],
        quotes: const [],
      );

      final daily = Report(data.entries, 'CNY', ledger: Ledger.daily);
      final trip = Report(data.entries, 'CNY', ledger: Ledger.trip);
      expect((daily.purchases, daily.expenses), (1, 1));
      expect((trip.purchases, trip.expenses), (1, 1));

      final dailyChart = ChartData.transactions(
        data,
        Metric.accountExpense,
        daily,
      );
      final tripChart = ChartData.transactions(
        data,
        Metric.accountExpense,
        trip,
      );
      expect(dailyChart.total, 1);
      expect(
        {for (final group in dailyChart.groups.values) group.id: group.amount},
        {'bank1': 1},
      );
      expect(tripChart.total, 1);
      expect(
        {for (final group in tripChart.groups.values) group.id: group.amount},
        {'bank2': 1},
      );

      final allChart = ChartData.transactions(
        data,
        Metric.accountExpense,
        Report(data.entries, 'CNY'),
      );
      expect(allChart.total, 2);
      expect(
        {for (final group in allChart.groups.values) group.id: group.amount},
        {'bank1': 1, 'bank2': 1},
      );
    },
  );

  test('gross income includes deductions as expense and refunds reverse expense signs', () {
    final original = purchase('bank', paid: 10800);
    final payroll = payslip('bank');
    final refund = Entry(
      id: 'refund',
      type: CategoryType.expense,
      time: DateTime(2025, 1, 7),
      code: 'CNY',
      total: 1125,
      refundOf: original.id,
      movements: const [Movement('bank', 1125, 1125)],
      items: const [
        Item(
          '鲜牛奶',
          1125,
          1000,
          Ledger.daily,
          Category.dairy,
          id: 'refund-milk',
          originalItemId: 'milk',
          returnedQuantity: 1000,
        ),
      ],
    );
    final data = Journal(
      base: 'CNY',
      accounts: {'bank': receiptAccounts['bank']!},
      books: Ledger.values,
      entries: [original, payroll, refund],
      valuations: const [],
      quotes: const [],
    );

    final net = Report(data.entries, 'CNY');
    final gross = Report(data.entries, 'CNY', gross: true);
    expect((net.income, net.expenses, net.surplus), (1250000, 9675, 1240325));
    expect(
      (gross.income, gross.expenses, gross.surplus),
      (1350000, 109675, 1240325),
    );

    final netExpense = ChartData.transactions(data, Metric.expense, net);
    expect(netExpense.total, 9675);
    expect(netExpense.groups['total']!.receipts, {
      original: 10800,
      refund: -1125,
    });
    expect(ChartData.transactions(data, Metric.income, net).total, 1250000);
    expect(ChartData.transactions(data, Metric.income, gross).total, 1350000);
    expect(ChartData.transactions(data, Metric.expense, gross).total, 109675);

    final payrollGross = Report([payroll], 'CNY', gross: true);
    final deductions = ChartData.transactions(
      data,
      Metric.secondaryExpense,
      payrollGross,
    );
    expect(deductions.total, 100000);
    expect(deductions.groups[Category.tax.id]!.amount, 40000);
    expect(deductions.groups[Category.insurance.id]!.amount, 60000);

    final refundOnly = Report([refund], 'CNY');
    expect(
      (refundOnly.income, refundOnly.expenses, refundOnly.surplus),
      (0, -1125, 1125),
    );
    expect(
      ChartData.transactions(data, Metric.expense, refundOnly).total,
      -1125,
    );
    expect(ChartData.transactions(data, Metric.income, refundOnly).total, 0);
    expect(ChartData.transactions(data, Metric.outflow, refundOnly).total, 0);
    expect(ChartData.transactions(data, Metric.inflow, refundOnly).total, 1125);
    expect(
      ChartData.transactions(data, Metric.cashFlow, refundOnly).total,
      1125,
    );
  });

  test(
    'AccountSummary and balance charts agree for current and as-of valuations',
    () {
      final transferCategory = Category.values.firstWhere(
        (category) => category.kind == LineKind.transfer,
      );
      const accounts = {
        'savings': Account('工资卡', 'ebk:8', 100000, group: '银行'),
        'fund': Account('投资账户', 'ebk:7', 10000, group: '投资'),
        'credit': Account('信用卡', 'ebk:3', 10000, group: '银行'),
        'loan': Account('借款', 'ebk:5', -30000, group: '银行'),
        'usd': Account('美元资产', 'ebk:8', 10000, group: '外币', code: 'USD'),
        'eur': Account('欧元资产', 'ebk:8', 10000, group: '外币', code: 'EUR'),
        'zero-jpy': Account('零日元', 'ebk:8', 0, group: '外币', code: 'JPY'),
        'gbp': Account('英镑资产', 'ebk:8', 5000, group: '外币', code: 'GBP'),
      };
      final buyFirst = Entry(
        id: 'buy-first',
        type: CategoryType.transfer,
        time: DateTime(2025, 1, 5),
        code: 'CNY',
        total: 50000,
        movements: const [
          Movement('savings', -50000, 50000),
          Movement('fund', 50000, 50000),
        ],
        items: [Item('第一次转入', 50000, 1000, Ledger.daily, transferCategory)],
      );
      final buySecond = Entry(
        id: 'buy-second',
        type: CategoryType.transfer,
        time: DateTime(2025, 1, 12),
        code: 'CNY',
        total: 20000,
        movements: const [
          Movement('savings', -20000, 20000),
          Movement('fund', 20000, 20000),
        ],
        items: [Item('第二次转入', 20000, 1000, Ledger.daily, transferCategory)],
      );
      const quotes = [
        Quote('USD', 'CNY', '2025-01-01', '7.20'),
        Quote('USD', 'CNY', '2025-02-01', '6.80'),
        Quote('EUR', 'CNY', '2025-02-01', '8.00'),
      ];
      final valuations = [
        Valuation('fund-jan-10', 'fund', DateTime(2025, 1, 10), 65000),
        Valuation('fund-jan-20', 'fund', DateTime(2025, 1, 20), 90000),
      ];
      final data = Journal(
        base: 'CNY',
        accounts: accounts,
        books: Ledger.values,
        entries: [buyFirst, buySecond],
        valuations: valuations,
        quotes: quotes,
      );

      final current = DateTime.now();
      final currentSummary = AccountSummary(data, null);
      final currentAssets = ChartData.balances(data, Metric.assets, current);
      final currentLiabilities = ChartData.balances(
        data,
        Metric.liabilities,
        current,
      );
      final currentNetWorth = ChartData.balances(
        data,
        Metric.netWorth,
        current,
      );
      expect(
        (currentSummary.assets, currentSummary.liabilities),
        (268000, 20000),
      );
      expect(currentSummary.missing, {'GBP'});
      expect(currentSummary.incomplete, {'外币'});
      expect(
        currentAssets.groups.keys,
        unorderedEquals(['savings', 'fund', 'usd', 'eur']),
      );
      expect(
        currentLiabilities.groups.keys,
        unorderedEquals(['credit', 'loan']),
      );
      expect(currentLiabilities.groups['credit']!.amount, -10000);
      expect(currentLiabilities.groups['loan']!.amount, 30000);
      expect(currentNetWorth.groups['credit']!.amount, 10000);
      expect(currentNetWorth.groups['loan']!.amount, -30000);
      final currentMissing = currentAssets.missingBalances.single;
      expect(
        (currentMissing.accountId, currentMissing.code, currentMissing.amount),
        ('gbp', 'GBP', 5000),
      );
      expect(currentAssets.missingCurrencies, {'GBP'});
      expectBalanceParity(
        currentSummary,
        currentAssets,
        currentLiabilities,
        currentNetWorth,
      );

      final asOf = DateTime(2025, 1, 15);
      final historicalData = Journal(
        base: 'CNY',
        accounts: accounts,
        books: Ledger.values,
        entries: data.entries
            .where((entry) => !entry.time.isAfter(asOf))
            .toList(),
        valuations: data.valuations
            .where((valuation) => !valuation.time.isAfter(asOf))
            .toList(),
        quotes: data.quotes
            .where((quote) => !DateTime.parse(quote.day).isAfter(asOf))
            .toList(),
      );
      final historicalSummary = AccountSummary(historicalData, null);
      final historicalAssets = ChartData.balances(data, Metric.assets, asOf);
      final historicalLiabilities = ChartData.balances(
        data,
        Metric.liabilities,
        asOf,
      );
      final historicalNetWorth = ChartData.balances(
        data,
        Metric.netWorth,
        asOf,
      );
      expect(
        (historicalSummary.assets, historicalSummary.liabilities),
        (187000, 20000),
      );
      expect(historicalSummary.missing, {'EUR', 'GBP'});
      expect(historicalSummary.incomplete, {'外币'});
      expect(historicalAssets.groups['savings']!.amount, 30000);
      expect(historicalAssets.groups['fund']!.amount, 85000);
      expect(historicalAssets.groups['usd']!.amount, 72000);
      expect(historicalAssets.groups.containsKey('eur'), isFalse);
      expect(historicalAssets.groups.containsKey('zero-jpy'), isFalse);
      expect(historicalAssets.missingCurrencies, {'EUR', 'GBP'});
      expect(
        historicalAssets.missingBalances
            .map((balance) => balance.accountId)
            .toSet(),
        {'eur', 'gbp'},
      );
      final eurMissing = historicalAssets.missingBalances.singleWhere(
        (balance) => balance.accountId == 'eur',
      );
      expect(
        (eurMissing.code, eurMissing.amount, eurMissing.asOf),
        ('EUR', 10000, asOf),
      );
      expect(historicalLiabilities.groups['credit']!.amount, -10000);
      expect(historicalLiabilities.groups['loan']!.amount, 30000);
      expect(historicalNetWorth.groups['credit']!.amount, 10000);
      expect(historicalNetWorth.groups['loan']!.amount, -30000);
      expectBalanceParity(
        historicalSummary,
        historicalAssets,
        historicalLiabilities,
        historicalNetWorth,
      );
    },
  );
}
