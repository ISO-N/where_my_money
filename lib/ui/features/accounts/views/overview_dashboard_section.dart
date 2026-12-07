import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/overview_dashboard.dart';
import '../../../../domain/services/statistics_rules.dart';
import '../../../../domain/models/statistics.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../statistics/views/statistics_charts.dart';
import '../view_models/overview_view_model.dart';

/// Editable overview component area above the account list.
///
/// The area is a view: it reads the figures the view model already loaded and
/// never writes an account. Edit mode works on a draft layout, so a component
/// can be added, copied, moved, resized or configured and still be discarded
/// without leaving a trace.
class OverviewDashboardSection extends StatelessWidget {
  const OverviewDashboardSection({
    super.key,
    required this.viewModel,
    required this.onOpenLedger,
    required this.onOpenStatistics,
  });

  final OverviewViewModel viewModel;

  /// Opens the transaction list with a filter matching the tapped figure.
  final ValueChanged<TransactionFilter> onOpenLedger;

  /// Opens the statistics view on [analysis] with [range].
  final void Function(StatisticsAnalysis analysis, StatisticsRange range)
  onOpenStatistics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = viewModel.draft ?? viewModel.layout;
    // A ledger that never customised the area starts folded so the account
    // list keeps its first screen rows.
    final collapsed = viewModel.isCollapsed;
    if (viewModel.layout.isEmpty && !viewModel.isEditing) {
      return Card(
        key: const Key('overviewEmpty'),
        margin: const EdgeInsets.only(bottom: kSectionGap),
        child: ListTile(
          leading: const Icon(Icons.dashboard_outlined),
          title: const Text('概览组件已全部移除'),
          subtitle: const Text('账户列表保持可用；可重新添加概览组件。'),
          trailing: TextButton(
            key: const Key('overviewStartEditing'),
            onPressed: viewModel.beginEdit,
            child: const Text('添加'),
          ),
        ),
      );
    }
    return Card(
      key: const Key('overviewDashboard'),
      margin: const EdgeInsets.only(bottom: kSectionGap),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            child: Row(
              children: <Widget>[
                Text('概览', style: theme.textTheme.titleSmall),
                const SizedBox(width: 8),
                if (viewModel.isEditing)
                  Text(
                    '编辑中',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                const Spacer(),
                if (!viewModel.isEditing)
                  IconButton(
                    key: const Key('overviewToggleCollapsed'),
                    tooltip: collapsed ? '展开概览' : '折叠概览',
                    onPressed: () => viewModel.setCollapsed(!collapsed),
                    icon: Icon(
                      collapsed ? Icons.expand_more : Icons.expand_less,
                    ),
                  ),
                if (!viewModel.isEditing)
                  IconButton(
                    key: const Key('overviewEdit'),
                    tooltip: '编辑概览布局',
                    onPressed: viewModel.beginEdit,
                    icon: const Icon(Icons.edit_outlined),
                  ),
              ],
            ),
          ),
          if (viewModel.isEditing) _EditBar(viewModel: viewModel),
          if (!viewModel.isEditing && collapsed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                '概览已折叠，${layout.components.length} 个组件隐藏',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (viewModel.isEditing || !collapsed)
            MotionAnimatedSize(
              expanded: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (!viewModel.isEditing && viewModel.isInitialLoad)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...<Widget>[
                      if (viewModel.error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            '概览读取失败，可点击重试',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                      for (
                        var index = 0;
                        index < layout.components.length;
                        index++
                      )
                        _ComponentCard(
                          key: Key(
                            'overviewComponent_${layout.components[index].id}',
                          ),
                          viewModel: viewModel,
                          component: layout.components[index],
                          index: index,
                          onOpenLedger: onOpenLedger,
                          onOpenStatistics: onOpenStatistics,
                        ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Save, cancel and component insertion while editing.
class _EditBar extends StatelessWidget {
  const _EditBar({required this.viewModel});

  final OverviewViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: PopupMenuButton<OverviewComponentType>(
                  key: const Key('overviewAdd'),
                  tooltip: '添加组件',
                  onSelected: viewModel.addComponent,
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<OverviewComponentType>>[
                        for (final type in viewModel.missingTypes)
                          PopupMenuItem<OverviewComponentType>(
                            value: type,
                            child: Text(type.label),
                          ),
                      ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(kRadiusBadge),
                      border: Border.all(color: theme.colorScheme.outline),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Icon(Icons.add, size: 18),
                        const SizedBox(width: 6),
                        Text('添加组件', style: theme.textTheme.labelLarge),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: const Key('overviewCancel'),
                onPressed: () async {
                  if (!viewModel.hasUnsavedChanges) {
                    viewModel.discardEdit();
                    return;
                  }
                  final discard = await confirmDestructive(
                    context,
                    title: '放弃概览改动',
                    message: '本次对概览布局的改动尚未保存，确认放弃？',
                    confirmLabel: '放弃',
                  );
                  if (discard) {
                    viewModel.discardEdit();
                  }
                },
                child: const Text('取消'),
              ),
              const SizedBox(width: 4),
              FilledButton(
                key: const Key('overviewSave'),
                onPressed: viewModel.hasUnsavedChanges
                    ? () => viewModel.saveEdit()
                    : null,
                child: const Text('保存'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '编辑状态不提供账户的新增、编辑或删除；账户列表的入口保持原位。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// One component card with its edit controls while editing.
class _ComponentCard extends StatelessWidget {
  const _ComponentCard({
    super.key,
    required this.viewModel,
    required this.component,
    required this.index,
    required this.onOpenLedger,
    required this.onOpenStatistics,
  });

  final OverviewViewModel viewModel;
  final OverviewComponent component;
  final int index;
  final ValueChanged<TransactionFilter> onOpenLedger;
  final void Function(StatisticsAnalysis analysis, StatisticsRange range)
  onOpenStatistics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = viewModel.isEditing;
    final height = component.height;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  component.type.label,
                  style: theme.textTheme.labelLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (editing) ...<Widget>[
                IconButton(
                  key: Key('overviewUp_${component.id}'),
                  tooltip: '上移',
                  visualDensity: VisualDensity.compact,
                  onPressed: index == 0
                      ? null
                      : () => viewModel.moveComponent(component.id, -1),
                  icon: const Icon(Icons.arrow_upward, size: 18),
                ),
                IconButton(
                  key: Key('overviewDown_${component.id}'),
                  tooltip: '下移',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      index == (viewModel.draft?.components.length ?? 1) - 1
                      ? null
                      : () => viewModel.moveComponent(component.id, 1),
                  icon: const Icon(Icons.arrow_downward, size: 18),
                ),
                IconButton(
                  key: Key('overviewDuplicate_${component.id}'),
                  tooltip: '复制',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => viewModel.duplicateComponent(component.id),
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                ),
                IconButton(
                  key: Key('overviewDelete_${component.id}'),
                  tooltip: '删除',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => viewModel.removeComponent(component.id),
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ],
          ),
          if (editing) ...<Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (final option in OverviewHeight.values)
                  ChoiceChip(
                    key: Key('overviewHeight_${component.id}_${option.name}'),
                    label: Text(option.label),
                    selected: component.height == option,
                    onSelected: (bool selected) {
                      if (selected) {
                        viewModel.setComponentHeight(component.id, option);
                      }
                    },
                  ),
                if (component.type.hasMonthParam)
                  for (final months in <int>[3, 6, 12])
                    ChoiceChip(
                      key: Key('overviewMonths_${component.id}_$months'),
                      label: Text('$months 个月'),
                      selected: component.param('months') == months,
                      onSelected: (bool selected) {
                        if (selected) {
                          viewModel.setComponentParam(
                            component.id,
                            'months',
                            months,
                          );
                        }
                      },
                    ),
                if (component.type.hasLimitParam)
                  for (final limit in <int>[3, 5, 10])
                    ChoiceChip(
                      key: Key('overviewLimit_${component.id}_$limit'),
                      label: Text('$limit 条'),
                      selected: component.param('limit') == limit,
                      onSelected: (bool selected) {
                        if (selected) {
                          viewModel.setComponentParam(
                            component.id,
                            'limit',
                            limit,
                          );
                        }
                      },
                    ),
              ],
            ),
            const SizedBox(height: 8),
            _Preview(
              viewModel: viewModel,
              component: component,
              onOpenLedger: onOpenLedger,
              onOpenStatistics: onOpenStatistics,
            ),
          ] else
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: height.extent * 0.6),
              child: _Preview(
                viewModel: viewModel,
                component: component,
                onOpenLedger: onOpenLedger,
                onOpenStatistics: onOpenStatistics,
              ),
            ),
        ],
      ),
    );
  }
}

/// The component body itself; shared by preview and normal mode.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.viewModel,
    required this.component,
    required this.onOpenLedger,
    required this.onOpenStatistics,
  });

  final OverviewViewModel viewModel;
  final OverviewComponent component;
  final ValueChanged<TransactionFilter> onOpenLedger;
  final void Function(StatisticsAnalysis analysis, StatisticsRange range)
  onOpenStatistics;

  @override
  Widget build(BuildContext context) {
    if (viewModel.isInitialLoad || viewModel.isLoading) {
      return const SizedBox(
        height: 64,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    switch (component.type) {
      case OverviewComponentType.assetsSummary:
        return _assetsSummary(context);
      case OverviewComponentType.accountBalances:
        return _accountBalances(context);
      case OverviewComponentType.monthOverview:
        return _overview(context, viewModel.currentMonthRange, '本月');
      case OverviewComponentType.periodFlow:
        return _overview(context, viewModel.planRange, '所选期间');
      case OverviewComponentType.monthExpenseProgress:
        return _expenseProgress(context);
      case OverviewComponentType.flowTrend:
        return _flowTrend(context);
      case OverviewComponentType.netWorthTrend:
        return _netWorthTrend(context);
      case OverviewComponentType.expenseRanking:
        return _expenseRanking(context);
      case OverviewComponentType.recentTransactions:
        return _recent(context);
      case OverviewComponentType.tradingCalendar:
        return _calendar(context, heatmap: false);
      case OverviewComponentType.calendarHeatmap:
        return _calendar(context, heatmap: true);
    }
  }

  Widget _empty(BuildContext context, String message) {
    return Text(
      message,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  Widget _assetsSummary(BuildContext context) {
    final trend = viewModel.assetTrend;
    if (trend == null || trend.currencies.isEmpty) {
      return _empty(context, '还没有账户余额可汇总');
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final currency in trend.currencies) ...<Widget>[
          if (trend.currencies.length > 1)
            Text(
              currency.currencyCode,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          if (currency.totals.isNotEmpty) ...<Widget>[
            _Row(
              label: '资产',
              child: MoneyText(
                currency.totals.last.assetsMinor,
                currency: viewModel.requireCurrency(currency.currencyCode),
              ),
            ),
            _Row(
              label: '负债',
              child: MoneyText(
                currency.totals.last.liabilitiesMinor,
                currency: viewModel.requireCurrency(currency.currencyCode),
                tone: MoneyTone.expense,
              ),
            ),
            _Row(
              label: '净值',
              child: MoneyText(
                currency.totals.last.netMinor,
                currency: viewModel.requireCurrency(currency.currencyCode),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _accountBalances(BuildContext context) {
    final overview = viewModel.accountOverview;
    if (overview == null) {
      return _empty(context, '还没有账户');
    }
    final accounts = <AccountLike>[
      for (final section in overview.sections)
        for (final account in section.accounts) AccountLike.of(account),
      for (final account in overview.standaloneAccounts)
        AccountLike.of(account),
    ];
    if (accounts.isEmpty) {
      return _empty(context, '还没有账户');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final account in accounts)
          InkWell(
            onTap: () =>
                onOpenLedger(TransactionFilter(accountIds: <int>{account.id})),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouchTarget),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  MoneyText(account.balance, currency: account.currency),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _overview(BuildContext context, StatisticsRange range, String label) {
    final overview = viewModel.overviewOf(range);
    if (overview.isEmpty) {
      return _empty(context, '$label没有流水');
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final code in overview.currencyCodes) ...<Widget>[
          if (overview.currencyCodes.length > 1)
            Text(
              code,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          _Row(
            label: '收入',
            child: MoneyText(
              currencyTotalIn(overview.income, code)?.amountMinor ??
                  BigInt.zero,
              currency: viewModel.requireCurrency(code),
              tone: MoneyTone.income,
            ),
          ),
          _Row(
            label: '支出',
            child: MoneyText(
              currencyTotalIn(overview.expense, code)?.amountMinor ??
                  BigInt.zero,
              currency: viewModel.requireCurrency(code),
              tone: MoneyTone.expense,
            ),
          ),
          _Row(
            label: '净额',
            child: MoneyText(
              currencyTotalIn(overview.net, code)?.amountMinor ?? BigInt.zero,
              currency: viewModel.requireCurrency(code),
            ),
          ),
        ],
      ],
    );
  }

  Widget _expenseProgress(BuildContext context) {
    final month = viewModel.currentMonthRange;
    final current = viewModel.overviewOf(month);
    final previousRange = StatisticsRules.previousRange(month);
    final previous = previousRange == null
        ? null
        : viewModel.overviewOf(previousRange);
    final theme = Theme.of(context);
    if (current.expense.isEmpty) {
      return _empty(context, '本月没有支出');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final total in current.expense) ...<Widget>[
          _Row(
            label: '本月支出',
            child: MoneyText(
              total.amountMinor,
              currency: viewModel.requireCurrency(total.currencyCode),
              tone: MoneyTone.expense,
            ),
          ),
          Builder(
            builder: (BuildContext context) {
              final before = previous == null
                  ? null
                  : currencyTotalIn(previous.expense, total.currencyCode);
              final ratio = before == null || before.amountMinor == BigInt.zero
                  ? null
                  : total.amountMinor.toDouble() /
                        before.amountMinor.toDouble();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: ratio == null ? 0 : ratio.clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                      color: kExpenseMoneyColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ratio == null
                        ? '上月无支出，无可比进度'
                        : '约为上月的 ${(ratio * 100).toStringAsFixed(0)}%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _flowTrend(BuildContext context) {
    final trend = viewModel.flowTrend;
    if (trend.isEmpty) {
      return _empty(context, '所选期间没有收入或支出');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final series in trend.series) ...<Widget>[
          StatisticsTrendChart(
            points: <StatisticsChartPoint>[
              for (final bucket in series.buckets)
                StatisticsChartPoint(
                  label: bucket.label,
                  primary: bucket.incomeMinor.toDouble(),
                  secondary: bucket.expenseMinor.toDouble(),
                ),
            ],
            kind: StatisticsChartType.column,
            onPointTap: (int index) {
              final bucket = series.buckets[index];
              onOpenLedger(
                TransactionFilter(
                  startLocalDate: bucket.startLocalDate,
                  endLocalDate: bucket.endLocalDate,
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _netWorthTrend(BuildContext context) {
    final byCurrency = viewModel.netWorthByCurrency;
    if (byCurrency.isEmpty) {
      return _empty(context, '还没有可重放的余额');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final entry in byCurrency.entries)
          if (entry.value.isNotEmpty)
            InkWell(
              key: const Key('overviewNetWorth'),
              onTap: () => onOpenStatistics(
                StatisticsAnalysis.assets,
                viewModel.trendRange,
              ),
              child: StatisticsTrendChart(
                points: <StatisticsChartPoint>[
                  for (final point in entry.value)
                    StatisticsChartPoint(
                      label: point.label,
                      primary: point.assetsMinor.toDouble(),
                      secondary: point.liabilitiesMinor.toDouble(),
                      tertiary: point.netMinor.toDouble(),
                    ),
                ],
                kind: StatisticsChartType.line,
                primaryLabel: '资产',
                secondaryLabel: '负债',
                tertiaryLabel: '净值',
                onPointTap: (int index) {},
              ),
            ),
      ],
    );
  }

  Widget _expenseRanking(BuildContext context) {
    final breakdown = viewModel.categoryBreakdownOf(
      viewModel.currentMonthRange,
    );
    if (breakdown.isEmpty) {
      return _empty(context, '本月没有支出分类');
    }
    final limit = component.type.hasLimitParam ? component.param('limit') : 5;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final group in breakdown.currencies)
          for (final root in group.roots.take(limit))
            InkWell(
              key: Key('overviewRanking_${root.categoryId}'),
              onTap: () => onOpenLedger(
                TransactionFilter(
                  startLocalDate: viewModel.currentMonthRange.startLocalDate,
                  endLocalDate: viewModel.currentMonthRange.endLocalDate,
                  kinds: const <TransactionKind>{TransactionKind.expense},
                  categoryRootIds: <int>{root.categoryId},
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouchTarget),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        root.name ?? '未命名分类',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Text(
                      '${(root.shareTenthsPercent / 10).toStringAsFixed(1)}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    MoneyText(
                      root.amountMinor,
                      currency: viewModel.requireCurrency(group.currencyCode),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _recent(BuildContext context) {
    final items = viewModel.recentTransactions;
    if (items.isEmpty) {
      return _empty(context, '还没有流水');
    }
    final theme = Theme.of(context);
    final limit = component.type.hasLimitParam ? component.param('limit') : 5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final item in items.take(limit))
          InkWell(
            onTap: () => onOpenLedger(
              TransactionFilter(
                startLocalDate: item.record.occurredAt.localDate,
                endLocalDate: item.record.occurredAt.localDate,
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouchTarget),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      item.categoryName ?? item.sourceAccountName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    item.record.occurredAt.localDate,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  MoneyText(
                    BigInt.from(item.record.amountMinor),
                    currency: viewModel.requireCurrency(
                      item.record.currencyCode,
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _calendar(BuildContext context, {required bool heatmap}) {
    final days = viewModel.currentMonthDays;
    if (days.isEmpty) {
      return _empty(context, '本月还没有交易日');
    }
    final month = viewModel.currentMonthRange;
    final start = parseLocalDate(month.startLocalDate!);
    final length = parseLocalDate(month.endLocalDate!).day;
    final theme = Theme.of(context);
    final maximum = days.values.reduce((int a, int b) => a > b ? a : b);
    // Leading blanks keep the weekday columns aligned.
    final leading = (start.weekday + 1) % 7;
    final cells = <Widget>[
      for (var index = 0; index < leading; index++) const SizedBox.shrink(),
      for (var day = 1; day <= length; day++)
        Builder(
          builder: (BuildContext context) {
            final date = formatLocalDate(
              DateTime.utc(start.year, start.month, day),
            );
            final count = days[date] ?? 0;
            final intensity = maximum == 0 ? 0.0 : count / maximum;
            return InkWell(
              key: Key('overviewCalendar_$date'),
              onTap: () => onOpenLedger(
                TransactionFilter(startLocalDate: date, endLocalDate: date),
              ),
              child: Container(
                margin: const EdgeInsets.all(1),
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: count == 0
                      ? theme.colorScheme.surfaceContainerHighest
                      : (heatmap
                            ? kExpenseMoneyColor.withValues(
                                alpha: 0.25 + 0.75 * intensity,
                              )
                            : theme.colorScheme.primary.withValues(alpha: 0.2)),
                ),
                child: Text(
                  count == 0 ? '$day' : '$day',
                  style: theme.textTheme.labelSmall,
                ),
              ),
            );
          },
        ),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: cells,
    );
  }
}

/// Minimal account shape the account list component needs.
class AccountLike {
  const AccountLike({
    required this.id,
    required this.name,
    required this.balance,
    required this.currency,
  });

  final int id;
  final String name;
  final BigInt balance;
  final Currency currency;

  static AccountLike of(Account account) => AccountLike(
    id: account.id,
    name: account.name,
    balance: account.balanceMinor,
    currency: account.currency,
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          child,
        ],
      ),
    );
  }
}
