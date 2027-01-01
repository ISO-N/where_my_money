import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/journal.dart';
import '../../../domain/rates.dart';
import '../../../domain/receipt.dart';
import '../../../domain/statistics.dart';
import '../../core/choice_sheet.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../accounts/accounts_view.dart';
import '../accounts/accounts_view_model.dart';
import '../entries/entry_view.dart';
import '../home/entry_days.dart';
import '../rates/rates_view.dart';
import 'charts.dart';
import 'statistics_view_model.dart'
    show StatisticsViewModel, StatPeriod, StatOrder;

class StatSortButton extends StatelessWidget {
  const StatSortButton(this.model, {super.key, this.compact = false});
  final StatisticsViewModel model;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Future<void> choose() async {
      final order = await showChoices(
        context,
        title: '排序方式',
        selected: model.order,
        options: [for (final o in StatOrder.values) SheetOption(o, o.label)],
      );
      if (context.mounted && order != null) model.selectOrder(order);
    }

    if (compact) {
      return IconButton(
        tooltip: '排序方式',
        onPressed: choose,
        icon: Icon(Icons.sort_rounded, color: context.green),
      );
    }
    return TextButton.icon(
      onPressed: choose,
      icon: const Icon(Icons.sort_rounded, size: 17),
      label: Text(model.order.label),
    );
  }
}

class Breakdown extends StatelessWidget {
  const Breakdown(
    this.store,
    this.model,
    this.period, {
    super.key,
    this.ring = false,
  });
  final MoneyRepository store;
  final StatisticsViewModel model;
  final StatPeriod period;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final chart = model.visibleChart(period);
    final groups = model.sorted(chart.groups.values);
    final colors = {
      for (final (i, group) in model.legend.indexed)
        group.id: context.chartColor(i),
    };
    final metric = chart.metric;
    final data = model.home.data;
    final code = data.base;
    final percent =
        chart.total > 0 &&
        !metric.measure.isFlow &&
        groups.every((g) => g.amount >= 0);
    final minimum = groups.fold<int>(0, (v, g) => math.min(v, g.amount));
    final maximum = percent
        ? chart.total
        : groups.fold<int>(0, (v, g) => math.max(v, g.amount));
    final caption =
        '${chart.incomplete ? '已折算' : metric.measure.label} · $code';
    final amount = displayMoney(chart.total, code: code);
    void open(StatGroup group) =>
        openStatistics(context, store, model, period, group: group);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (groups.isEmpty && chart.missingBalances.isEmpty)
          const ReceiptPlaceholder('本期暂无数据', description: '所选时段和账户下的记录会显示在这里。'),
        if (groups.isNotEmpty) ...[
          if (ring)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 12),
              child: BreakdownRing(
                groups,
                total: chart.total,
                caption: caption,
                amount: amount,
                open: open,
              ),
            )
          else
            AmountRow(
              caption,
              amount,
              style: amountStyle.copyWith(color: context.green, fontSize: 23),
            ),
          Row(
            children: [
              Expanded(
                child: Text('共 ${groups.length} 项', style: context.small),
              ),
              StatSortButton(model),
            ],
          ),
          for (final (i, group) in groups.indexed)
            Builder(
              builder: (ctx) {
                final color = colors[group.id] ?? context.chartColor(i);
                final account = data.accounts[group.id];
                final category = group.category;
                final icon = switch (metric.group) {
                  GroupBy.primary =>
                    categoryIcons[category?.parentIconId ?? category?.iconId],
                  GroupBy.secondary => categoryIcons[category?.iconId],
                  GroupBy.currency => Icons.currency_exchange_rounded,
                  _ => accountIcons[account?.iconId],
                };
                final ratio = chart.total == 0
                    ? 0.0
                    : group.amount / chart.total;
                return Padding(
                  key: ValueKey(group.id),
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LedgerRow(
                        title: group.name,
                        subtitle: [
                          if (metric.group == GroupBy.secondary)
                            group.category!.parent,
                          if (group.receipts.isNotEmpty)
                            '${group.receipts.length} 笔',
                          if (percent) '${(ratio * 100).toStringAsFixed(2)}%',
                        ].join(' · '),
                        value: displayMoney(group.amount, code: code),
                        valueColor: group.amount < 0
                            ? context.caution
                            : context.ink,
                        leading: IconTile(icon, color),
                        inset: const EdgeInsets.symmetric(vertical: 12),
                        onTap: () => open(group),
                      ),
                      if (!ring)
                        Padding(
                          padding: const EdgeInsets.only(left: 54, bottom: 8),
                          child: SignedAmountBar(
                            amount: group.amount,
                            minimum: minimum,
                            maximum: maximum,
                            color: color,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
        if (chart.missingBalances.isNotEmpty) ...[
          const Heading('待补汇率'),
          for (final balance in chart.missingBalances)
            LedgerRow(
              inset: const EdgeInsets.symmetric(vertical: 12),
              title: data.accounts[balance.accountId]!.title,
              subtitle: '${balance.code} · ${dayKey(balance.asOf)}',
              value: currency(balance.amount, code: balance.code),
              detail: '补填汇率',
              valueColor: context.caution,
              onTap: () => editRate(
                context,
                store,
                balance.code,
                balance.asOf,
                transaction: false,
              ),
            ),
        ],
      ],
    );
  }
}

void openStatistics(
  BuildContext context,
  MoneyRepository store,
  StatisticsViewModel model,
  StatPeriod selected, {
  StatGroup? group,
  bool all = false,
}) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final home = model.home;
          final period = model.periods
              .where((p) => p.start == selected.start)
              .firstOrNull;
          final visible = period == null ? null : model.visibleChart(period);
          final chart = all ? period?.chart : visible;
          final current = group == null
              ? chart?.groups['total']
              : chart?.groups[group.id];
          final heading = all ? '相关交易' : group?.name ?? model.metric.label;
          final periodLabel = model.categories || selected.label.contains('年')
              ? selected.label
              : '${selected.start.year}年 · ${selected.label}';
          final missing = [
            ...?chart?.missingEntries,
            ...?chart?.missingTransfers,
          ];
          final base = home.data.base;
          final transactions = all
              ? period?.entries ?? <Entry>[]
              : current?.receipts.keys.toList() ?? <Entry>[];
          final showGroups =
              group == null &&
              (model.balances || model.metric.group != GroupBy.total);
          final balanceRows = !all && !showGroups && current != null
              ? current.balances.entries.toList()
              : <MapEntry<String, int>>[];
          final entryRows = !all && showGroups ? <Entry>[] : transactions;
          final count = balanceRows.length + entryRows.length;
          return Scaffold(
            appBar: AppBar(
              title: Text(heading, overflow: TextOverflow.ellipsis),
            ),
            body: ReadingArea(
              child: ListView.builder(
                padding: padding,
                itemCount: count + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Heading(
                          periodLabel,
                          action: Text(
                            model.balances
                                ? '全部账本'
                                : home.book?.label ?? '全部账本',
                            style: context.small,
                          ),
                        ),
                        if (period == null ||
                            (group != null && current == null))
                          const ReceiptPlaceholder('本期暂无数据')
                        else if (!all && showGroups)
                          Paper(
                            inset: const EdgeInsets.all(16),
                            children: [Breakdown(store, model, period)],
                          )
                        else ...[
                          if (!all && current != null) ...[
                            AmountRow(
                              model.metric.label,
                              displayMoney(current.amount, code: base),
                              style: amountStyle.copyWith(
                                color: context.green,
                                fontSize: 23,
                              ),
                            ),
                            Text('当前筛选计入金额 · $base', style: context.small),
                          ] else
                            Text(
                              '共 ${transactions.length} 笔交易',
                              style: context.small,
                            ),
                          const SizedBox(height: 16),
                        ],
                      ],
                    );
                  }
                  if (index == count + 1) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (group == null && missing.isNotEmpty) ...[
                          const Heading('待补汇率'),
                          Paper(
                            children: [MissingRates(store, missing, home.book)],
                          ),
                        ],
                      ],
                    );
                  }
                  final row = index - 1;
                  final Widget content;
                  if (row < balanceRows.length) {
                    final balance = balanceRows[row];
                    final account = home.data.accounts[balance.key]!;
                    content = LedgerRow(
                      title: account.title,
                      subtitle: account.code,
                      value: displayMoney(balance.value, code: base),
                      valueColor: balance.value < 0
                          ? context.caution
                          : context.ink,
                      onTap: () async {
                        final accounts = AccountsViewModel(store, model.home);
                        try {
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  AccountPage(store, accounts, balance.key),
                            ),
                          );
                        } finally {
                          accounts.dispose();
                        }
                      },
                    );
                  } else {
                    final entry = entryRows[row - balanceRows.length];
                    content = LedgerRow(
                      title: entry.label,
                      subtitle:
                          '${dateTimeLabel(entry.localTime)} · ${entry.typeLabel}',
                      value: all
                          ? currency(
                              entry.amountFor(home.book),
                              code: entry.code,
                            )
                          : displayMoney(current!.receipts[entry]!, code: base),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => EntryPage(
                            store,
                            entry.id,
                            initialBook: home.book,
                          ),
                        ),
                      ),
                    );
                  }
                  return Material(
                    color: context.money.surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(row == 0 ? 18 : 0),
                      bottom: Radius.circular(row == count - 1 ? 18 : 0),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        content,
                        if (row != count - 1)
                          const Divider(indent: 16, endIndent: 16),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    ),
  );
}
