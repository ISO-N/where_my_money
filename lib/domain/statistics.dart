import 'balance.dart';
import 'journal.dart';
import 'presets.dart';
import 'receipt.dart';

enum Measure {
  expense('总支出'),
  income('总收入'),
  surplus('结余'),
  outflow('总流出'),
  inflow('总流入'),
  cashFlow('净现金流'),
  assets('总资产'),
  liabilities('总负债'),
  netWorth('净资产');

  const Measure(this.label);
  final String label;
  bool get isBalance =>
      this == assets || this == liabilities || this == netWorth;
  bool get isFlow => this == outflow || this == inflow || this == cashFlow;
}

enum GroupBy { primary, secondary, account, currency, total }

enum Metric {
  primaryExpense('一级分类支出', Measure.expense, GroupBy.primary),
  secondaryExpense('二级分类支出', Measure.expense, GroupBy.secondary),
  accountExpense('账户支出', Measure.expense, GroupBy.account),
  primaryIncome('一级分类收入', Measure.income, GroupBy.primary),
  secondaryIncome('二级分类收入', Measure.income, GroupBy.secondary),
  accountIncome('账户收入', Measure.income, GroupBy.account),
  accountOutflow('账户流出', Measure.outflow, GroupBy.account),
  accountInflow('账户流入', Measure.inflow, GroupBy.account),
  assets('账户总资产', Measure.assets, GroupBy.account),
  liabilities('账户总负债', Measure.liabilities, GroupBy.account),
  currencyAssets('按币种的总资产', Measure.assets, GroupBy.currency),
  currencyLiabilities('按币种的总负债', Measure.liabilities, GroupBy.currency),
  expense('总支出', Measure.expense, GroupBy.total),
  income('总收入', Measure.income, GroupBy.total),
  surplus('收支结余', Measure.surplus, GroupBy.total),
  outflow('总流出', Measure.outflow, GroupBy.total),
  inflow('总流入', Measure.inflow, GroupBy.total),
  cashFlow('净现金流', Measure.cashFlow, GroupBy.total),
  netWorth('净资产', Measure.netWorth, GroupBy.total);

  const Metric(this.label, this.measure, this.group);
  final String label;
  final Measure measure;
  final GroupBy group;
}

// Each receipt can contribute several lines to the same row. The drill-down shows
// the receipt once, with only the amount that contributed to that row.
class StatGroup {
  StatGroup(this.id, this.name, {this.category});
  final String id, name;
  final Category? category;
  final Map<Entry, int> receipts = {};
  final Map<String, int> balances = {};
  int amount = 0;

  void add(Entry entry, int value) {
    receipts[entry] = (receipts[entry] ?? 0) + value;
    amount += value;
  }
}

class ChartData {
  ChartData(this.metric);
  final Metric metric;
  final Map<String, StatGroup> groups = {};
  final List<({String accountId, String code, int amount, DateTime asOf})>
  missingBalances = [];
  final List<Entry> missingEntries = [];
  final List<Entry> missingTransfers = [];
  final Map<Entry, String> _missingTransferGroups = {};
  final Map<Entry, Set<String>> _missingEntryGroups = {};
  int total = 0;

  bool get incomplete =>
      missingBalances.isNotEmpty ||
      missingEntries.isNotEmpty ||
      missingTransfers.isNotEmpty;

  Set<String> get missingCurrencies => {
    for (final balance in missingBalances) balance.code,
    for (final entry in missingEntries) entry.code,
    for (final entry in missingTransfers) entry.code,
  };

  ChartData visible(Set<String> hidden) {
    if (hidden.isEmpty) return this;
    final chart = ChartData(metric);
    for (final group in groups.values) {
      if (hidden.contains(group.id)) continue;
      chart.groups[group.id] = group;
      chart.total += group.amount;
    }
    for (final balance in missingBalances) {
      final group = switch (metric.group) {
        GroupBy.account => balance.accountId,
        GroupBy.currency => balance.code,
        _ => null,
      };
      if (group == null || !hidden.contains(group)) {
        chart.missingBalances.add(balance);
      }
    }
    for (final entry in missingTransfers) {
      final group = _missingTransferGroups[entry];
      if (group == null || !hidden.contains(group)) {
        chart.missingTransfers.add(entry);
        if (group != null) chart._missingTransferGroups[entry] = group;
      }
    }
    for (final entry in missingEntries) {
      final entryGroups = _missingEntryGroups[entry];
      if (entryGroups == null ||
          entryGroups.isEmpty ||
          entryGroups.any((group) => !hidden.contains(group))) {
        chart.missingEntries.add(entry);
        if (entryGroups != null) {
          chart._missingEntryGroups[entry] = entryGroups;
        }
      }
    }
    return chart;
  }

  factory ChartData.transactions(Journal data, Metric metric, Report report) {
    final chart = ChartData(metric);
    final measure = metric.measure;
    final accountId = report.accountId;
    for (final MapEntry(key: entry, value: lines)
        in report.linesByEntry.entries) {
      if (metric.group == GroupBy.account ||
          (measure.isFlow && accountId != null)) {
        final parts = chart._accountShares(entry, lines, report);
        for (final (i, movement) in entry.movements.indexed) {
          if (accountId != null && movement.accountId != accountId) continue;
          chart._payment(data, entry, movement.accountId, parts[i]);
        }
        continue;
      }
      var amount = 0;
      for (final (:item, amount: lineAmount) in lines) {
        if (report.ledger != null && item.ledger != report.ledger) continue;
        final category = item.category;
        final delta = _contribution(
          measure,
          category.kind,
          lineAmount,
          report.gross,
        );
        if (delta == 0) continue;
        amount += delta;
        if (metric.group == GroupBy.primary ||
            metric.group == GroupBy.secondary) {
          final primary = metric.group == GroupBy.primary;
          final group = data.categories.parentOf(category);
          final key = primary ? (group?.id ?? category.parent) : category.id;
          final label = primary
              ? (group?.label ?? category.parent)
              : category.label;
          (chart.groups[key] ??= StatGroup(
            key,
            label,
            category: category,
          )).add(entry, delta);
        }
      }
      if (amount == 0) continue;
      chart.total += amount;
      if (metric.group == GroupBy.total) chart._totalGroup.add(entry, amount);
    }
    for (final entry in report.missing) {
      chart.missingEntries.add(entry);
      chart._missingEntryGroups[entry] = chart._groupsForMissingEntry(
        data,
        entry,
        report,
      );
    }
    if (measure.isFlow) {
      for (final entry in report.entries.where((entry) => entry.transfer)) {
        chart._transfer(data, entry, accountId);
      }
    }
    return chart;
  }

  Set<String> _groupsForMissingEntry(Journal data, Entry entry, Report report) {
    if (metric.group == GroupBy.account ||
        (metric.measure.isFlow && report.accountId != null)) {
      if (report.accountId case final id?) return {id};
      return {for (final movement in entry.movements) movement.accountId};
    }
    if (metric.group != GroupBy.primary && metric.group != GroupBy.secondary) {
      return const {};
    }
    return {
      for (final line in entry.totals.lines)
        if ((report.ledger == null || line.item.ledger == report.ledger) &&
            _contribution(
                  metric.measure,
                  line.item.category.kind,
                  entry.isRefund ? -line.amount : line.amount,
                  report.gross,
                ) !=
                0)
          metric.group == GroupBy.primary
              ? (data.categories.parentOf(line.item.category)?.id ??
                    line.item.category.parent)
              : line.item.category.id,
    };
  }

  List<int> _accountShares(Entry entry, List<PricedItem> lines, Report report) {
    final weights = [for (final movement in entry.movements) movement.settled];
    final kind = entry.type == CategoryType.expense
        ? LineKind.product
        : LineKind.addition;
    final byBook = <Ledger, int>{};
    final deductions = <Ledger, int>{};
    for (final (:item, :amount) in lines) {
      final book = item.ledger;
      byBook[book] = (byBook[book] ?? 0) + amount;
      if (item.category.kind == LineKind.deduction) {
        deductions[book] = (deductions[book] ?? 0) - amount;
      }
    }
    final net = _splitPayments(byBook, weights, report.ledger);
    // Gross pay adds the same withholding to income and expense. Cash flow uses net pay.
    final withheld =
        report.gross && !metric.measure.isFlow && deductions.isNotEmpty
        ? _splitPayments(deductions, weights, report.ledger)
        : null;
    return [
      for (final (i, amount) in net.indexed)
        _contribution(metric.measure, kind, amount, false) +
            (withheld?[i] ?? 0),
    ];
  }

  // Allocate the whole receipt once. Each ledger draws from what is left on each
  // account, so two one-cent lines cannot both claim the same rounding cent.
  static List<int> _splitPayments(
    Map<Ledger, int> amounts,
    List<int> weights,
    Ledger? selected,
  ) {
    final total = amounts.values.fold(0, (sum, value) => sum + value);
    if (total < 0 && amounts.values.every((value) => value <= 0)) {
      return [
        for (final value in _splitPayments(
          {for (final row in amounts.entries) row.key: -row.value},
          weights,
          selected,
        ))
          -value,
      ];
    }
    final remaining = allocateAmount(total, weights);
    if (selected == null) return remaining;
    if (weights.length == 1) return [amounts[selected] ?? 0];
    // A deduction-only ledger increases the amount still to distribute as gross pay.
    final ordered = [
      ...amounts.entries.where((row) => row.value < 0),
      ...amounts.entries.where((row) => row.value >= 0),
    ];
    for (final row in ordered) {
      final share = allocateAmount(
        row.value,
        row.value < 0 ? weights : remaining,
      );
      if (row.key == selected) return share;
      for (final (i, amount) in share.indexed) {
        remaining[i] -= amount;
      }
    }
    return List.filled(weights.length, 0);
  }

  static int _contribution(
    Measure measure,
    LineKind kind,
    int value,
    bool gross,
  ) {
    final expense = kind == LineKind.product;
    final withheld = kind == LineKind.deduction;
    return switch (measure) {
      Measure.expense => expense ? value : (gross && withheld ? -value : 0),
      Measure.income => expense || (gross && withheld) ? 0 : value,
      Measure.surplus || Measure.cashFlow => expense ? -value : value,
      Measure.outflow => expense && value > 0 ? value : 0,
      Measure.inflow => expense ? (value < 0 ? -value : 0) : value,
      _ => throw ArgumentError('余额需要使用期末账户估值'),
    };
  }

  StatGroup get _totalGroup =>
      groups['total'] ??= StatGroup('total', metric.label);

  void _payment(
    Journal data,
    Entry entry,
    String id,
    int value, {
    bool internal = false,
  }) {
    if (value == 0) return;
    if (!internal) total += value;
    if (metric.group == GroupBy.total) {
      _totalGroup.add(entry, value);
    } else {
      (groups[id] ??= StatGroup(
        id,
        data.accounts[id]!.title,
      )).add(entry, value);
    }
  }

  void _transfer(Journal data, Entry entry, String? accountId) {
    // When both endpoints are in scope only the per-account bars include the transfer.
    final internal = accountId == null;
    if (internal && metric.group == GroupBy.total) return;
    final source = entry.movements.first;
    final target = entry.movements.last;
    final incoming =
        metric.measure == Measure.inflow ||
        (metric.measure == Measure.cashFlow && target.accountId == accountId);
    final id = incoming ? target.accountId : source.accountId;
    if (accountId != null && id != accountId) return;
    final amount = entry.code == data.base
        ? entry.total
        : data.accounts[target.accountId]!.code == data.base
        ? target.amount
        : entry.fx[data.base]?.convert(entry.total);
    if (amount == null) {
      missingTransfers.add(entry);
      _missingTransferGroups[entry] = id;
      return;
    }
    final signed = metric.measure == Measure.cashFlow && !incoming
        ? -amount
        : amount;
    _payment(data, entry, id, signed, internal: internal);
  }

  factory ChartData.balances(
    Journal data,
    Metric metric,
    DateTime asOf, {
    String? accountId,
  }) {
    final chart = ChartData(metric);
    final side = switch (metric.measure) {
      Measure.assets => BalanceSide.assets,
      Measure.liabilities => BalanceSide.liabilities,
      Measure.netWorth => BalanceSide.netWorth,
      _ => throw ArgumentError('交易指标需要使用期间收支数据'),
    };
    final positions = data.positions(asOf: asOf);
    for (final MapEntry(key: id, value: account) in data.accounts.entries) {
      if (!account.includeInAssets) continue;
      if (accountId != null && accountId != id) continue;
      final liability = account.type.isLiability;
      if (!balanceBelongsTo(side, liability: liability)) {
        continue;
      }
      final valued = valueBalance(
        accountCode: account.code,
        balance: positions[id]!.value,
        targetCode: data.base,
        findQuote: () => data.quote(account.code, on: asOf),
      );
      if (valued.missing) {
        chart.missingBalances.add((
          accountId: id,
          code: account.code,
          amount: valued.balance,
          asOf: asOf,
        ));
        continue;
      }
      final amount = signedBalance(
        valued.converted!,
        liability: liability,
        side: side,
      );
      if (amount == 0) continue;
      final groupByCurrency = metric.group == GroupBy.currency;
      final key = groupByCurrency ? account.code : id;
      final label = groupByCurrency ? account.code : account.title;
      final group = chart.groups[key] ??= StatGroup(key, label);
      group.balances[id] = amount;
      group.amount += amount;
      chart.total += amount;
    }
    return chart;
  }
}
