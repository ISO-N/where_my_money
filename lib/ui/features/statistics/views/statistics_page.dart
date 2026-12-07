import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/asset_trends.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/models/statistics.dart';
import '../../../../domain/models/statistics_preferences.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/balance_visibility.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../ledger/views/ledger_page.dart';
import '../../ledger/views/transaction_filter_page.dart';
import '../view_models/statistics_view_model.dart';
import 'statistics_charts.dart';

/// Width at or above which the statistics page pairs controls and results.
const double kStatisticsTwoColumnBreakpoint = 840;

/// Read only statistics of one ledger.
///
/// The page only reads: it has no edit, delete or batch entry, so opening it and
/// switching any selection can never change a transaction, a balance or a
/// reconciliation state. Every number can be drilled into the transaction list
/// with the same period and filter, which is the only navigation it offers.
class StatisticsPage extends StatefulWidget {
  const StatisticsPage({
    super.key,
    required this.store,
    this.initialAnalysis,
    this.initialRange,
  });

  final LedgerStore store;

  /// Analysis the page opens on, used by overview drill downs.
  final StatisticsAnalysis? initialAnalysis;

  /// Period the page opens on, used by overview drill downs.
  final StatisticsRange? initialRange;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  late final StatisticsViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    final range = widget.initialRange;
    final analysis = widget.initialAnalysis;
    final override = analysis == null && range == null
        ? null
        : _initialPreferences(range: range, analysis: analysis);
    _viewModel = StatisticsViewModel(
      repository: widget.store.statistics,
      currencies: widget.store.currencies,
      today: widget.store.timeService.deviceNow().localWall,
      preferences: widget.store.preferences,
      initial: override,
    );
    _viewModel.initialize();
  }

  /// Saved preferences with the drill down selections applied over them.
  StatisticsPreferences _initialPreferences({
    required StatisticsRange? range,
    required StatisticsAnalysis? analysis,
  }) {
    final saved =
        widget.store.preferences.statisticsPreferences ??
        StatisticsPreferences.defaults;
    return saved.copyWith(
      analysis: analysis,
      period: range?.period,
      customStartLocalDate: range?.startLocalDate,
      customEndLocalDate: range?.endLocalDate,
      clearCustomRange:
          range == null || range.period != StatisticsPeriod.custom,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  /// Filter shared by every drill down.
  ///
  /// The view's own filter is the base: the currency and note conditions always
  /// survive, and so does every dimension the tapped figure does not name. A
  /// category row replaces both category selections, an account row replaces
  /// both account selections, a tag row replaces the tag selection, and a trend
  /// bucket only changes the dates.
  TransactionFilter _drillFilter({
    Set<int>? accountIds,
    Set<int>? accountGroupIds,
    Set<int>? categoryIds,
    Set<int>? categoryRootIds,
    Set<int>? tagIds,
    Set<TransactionKind>? kinds,
    String? startLocalDate,
    String? endLocalDate,
    TagMatchMode? tagMatchMode,
  }) {
    final base = _viewModel.filter;
    final range = _viewModel.range;
    final start = startLocalDate ?? range.startLocalDate;
    final end = endLocalDate ?? range.endLocalDate;
    return base.copyWith(
      startLocalDate: start,
      endLocalDate: end,
      clearStartDate: start == null,
      clearEndDate: end == null,
      kinds: kinds ?? base.kinds,
      accountIds: accountIds ?? base.accountIds,
      accountGroupIds: accountGroupIds ?? base.accountGroupIds,
      categoryIds: categoryIds ?? base.categoryIds,
      categoryRootIds: categoryRootIds ?? base.categoryRootIds,
      tagIds: tagIds ?? base.tagIds,
      tagMatchMode: tagMatchMode ?? base.tagMatchMode,
    );
  }

  Future<void> _openLedger(TransactionFilter filter) async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            LedgerPage(store: widget.store, initialFilter: filter, title: '流水'),
      ),
    );
  }

  Future<void> _editFilter() async {
    final applied = await showTransactionFilter(
      context,
      store: widget.store,
      initialFilter: _viewModel.filter,
    );
    if (applied != null) {
      await _viewModel.setFilter(applied);
    }
  }

  TransactionKind? _kindOf(StatisticsMetric metric) {
    return switch (metric) {
      StatisticsMetric.income => TransactionKind.income,
      StatisticsMetric.expense => TransactionKind.expense,
      StatisticsMetric.transfer || StatisticsMetric.adjustment => null,
    };
  }

  void _openMetric(StatisticsMetric metric) {
    final kind = _kindOf(metric);
    _openLedger(
      _drillFilter(kinds: kind == null ? null : <TransactionKind>{kind}),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The page republishes the hidden balance switch itself, so masking works
      // even when the view is opened outside the ledger shell.
      listenable: Listenable.merge(<Listenable>[
        _viewModel,
        widget.store.preferences,
      ]),
      builder: (BuildContext context, Widget? child) {
        final wide =
            MediaQuery.sizeOf(context).width >= kStatisticsTwoColumnBreakpoint;
        final controls = _SelectionPanel(
          viewModel: _viewModel,
          onEditFilter: _editFilter,
        );
        return Scaffold(
          appBar: AppBar(
            title: const Text('统计'),
            actions: <Widget>[
              ListenableBuilder(
                listenable: widget.store.preferences,
                builder: (BuildContext context, Widget? child) {
                  final hidden = widget.store.preferences.hideBalances;
                  return IconButton(
                    key: const Key('statisticsHideBalances'),
                    tooltip: hidden ? '显示金额' : '隐藏金额',
                    onPressed: () =>
                        widget.store.preferences.setHideBalances(!hidden),
                    icon: Icon(
                      hidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  );
                },
              ),
              IconButton(
                key: const Key('statisticsFilter'),
                tooltip: '筛选',
                onPressed: _editFilter,
                icon: Badge(
                  isLabelVisible: _viewModel.hasFilter,
                  child: const Icon(Icons.filter_alt_outlined),
                ),
              ),
            ],
          ),
          body: BalanceVisibility(
            hidden: widget.store.preferences.hideBalances,
            child: ContentWidth(
              maxWidth: kContentMaxWidth * 2,
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 320,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                            child: controls,
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                            child: _buildResults(context),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      key: const Key('statisticsList'),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[controls, _buildResults(context)],
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildResults(BuildContext context) {
    if (_viewModel.isInitialLoad) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final error = _viewModel.error;
    final overview = _viewModel.overview;
    if (error != null && overview == null) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '统计加载失败',
        onRetry: _viewModel.load,
      );
    }
    if (overview == null) {
      return const SizedBox.shrink();
    }
    final failureBanner = error == null
        ? null
        : _FailureBanner(
            message: error is LedgerFailure ? error.message : '统计加载失败',
            onRetry: _viewModel.load,
          );
    if (overview.isEmpty && _viewModel.analysis != StatisticsAnalysis.assets) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ?failureBanner,
          EmptyState(
            icon: Icons.insights_outlined,
            title: '本期暂无流水',
            message: '收入、支出与净额均为 0。可以切换期间、清空过滤器，或选择「全部」查看。',
            action: _viewModel.hasFilter
                ? TextButton(
                    onPressed: _viewModel.clearFilter,
                    child: const Text('清除过滤器'),
                  )
                : null,
          ),
        ],
      );
    }
    final results = <Widget>[
      _OverviewSection(viewModel: _viewModel, onOpenMetric: _openMetric),
      if (_viewModel.analysis == StatisticsAnalysis.categories)
        _BreakdownSection(
          viewModel: _viewModel,
          onOpenRoot: (int rootId) => _openLedger(
            _drillFilter(
              kinds: <TransactionKind>{?_kindOf(_viewModel.metric)},
              categoryRootIds: <int>{rootId},
            ),
          ),
          onOpenAccountGroup: (int groupId) =>
              _openLedger(_drillFilter(accountGroupIds: <int>{groupId})),
          onOpenAccount: (int accountId) =>
              _openLedger(_drillFilter(accountIds: <int>{accountId})),
          onOpenTag: (int tagId) =>
              _openLedger(_drillFilter(tagIds: <int>{tagId})),
        ),
      if (_viewModel.analysis == StatisticsAnalysis.categories)
        _DistributionSection(viewModel: _viewModel),
      if (_viewModel.analysis == StatisticsAnalysis.trend)
        _TrendSection(
          viewModel: _viewModel,
          onOpenBucket: (StatisticsTrendBucket bucket) => _openLedger(
            _drillFilter(
              startLocalDate: bucket.startLocalDate,
              endLocalDate: bucket.endLocalDate,
            ),
          ),
        ),
      if (_viewModel.analysis == StatisticsAnalysis.assets)
        _AssetTrendSection(viewModel: _viewModel),
      const _CaliberNote(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[?failureBanner, ...results],
    );
  }
}

/// Inline failure that keeps the shown figures and offers a retry.
class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('statisticsFailure'),
      color: theme.colorScheme.errorContainer,
      margin: const EdgeInsets.only(bottom: kSectionGap),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '$message，已保留上次结果',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            TextButton(
              key: const Key('statisticsRetry'),
              onPressed: onRetry,
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Controls
// -----------------------------------------------------------------------------

/// Period, filter, analysis and the four view selectors.
class _SelectionPanel extends StatelessWidget {
  const _SelectionPanel({required this.viewModel, required this.onEditFilter});

  final StatisticsViewModel viewModel;
  final Future<void> Function() onEditFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FormSection(
          title: '期间',
          icon: Icons.event_outlined,
          summary: viewModel.rangeLabel,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final period in StatisticsPeriod.values)
                  ChoiceChip(
                    key: Key('statisticsPeriod_${period.name}'),
                    label: Text(period.label),
                    selected: viewModel.period == period,
                    onSelected: (bool selected) {
                      if (!selected) {
                        return;
                      }
                      if (period.isCustom) {
                        _pickCustomRange(context);
                      } else {
                        viewModel.setPeriod(period);
                      }
                    },
                  ),
              ],
            ),
            if (viewModel.period == StatisticsPeriod.custom) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('statisticsCustomRange'),
                onPressed: () => _pickCustomRange(context),
                icon: const Icon(Icons.date_range),
                label: Text(viewModel.rangeLabel),
              ),
            ],
          ],
        ),
        FormSection(
          title: '过滤器',
          icon: Icons.filter_alt_outlined,
          summary: viewModel.hasFilter ? '已生效' : '未限制',
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('statisticsEditFilter'),
                    onPressed: onEditFilter,
                    icon: const Icon(Icons.tune),
                    label: Text(viewModel.hasFilter ? '修改过滤器' : '添加过滤器'),
                  ),
                ),
                if (viewModel.hasFilter) ...<Widget>[
                  const SizedBox(width: 8),
                  TextButton(
                    key: const Key('statisticsClearFilter'),
                    onPressed: viewModel.clearFilter,
                    child: const Text('清除'),
                  ),
                ],
              ],
            ),
            if (viewModel.hasFilter)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _filterSummary(viewModel.filter),
                  key: const Key('statisticsFilterSummary'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        FormSection(
          title: '分析类型',
          icon: Icons.tune,
          children: <Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<StatisticsAnalysis>(
                key: const Key('statisticsAnalysis'),
                showSelectedIcon: false,
                segments: <ButtonSegment<StatisticsAnalysis>>[
                  for (final analysis in StatisticsAnalysis.values)
                    ButtonSegment<StatisticsAnalysis>(
                      value: analysis,
                      label: Text(analysis.label),
                    ),
                ],
                selected: <StatisticsAnalysis>{viewModel.analysis},
                onSelectionChanged: (Set<StatisticsAnalysis> selection) =>
                    viewModel.setAnalysis(selection.single),
              ),
            ),
            if (viewModel.analysis ==
                StatisticsAnalysis.categories) ...<Widget>[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<StatisticsMetric>(
                  key: const Key('statisticsMetric'),
                  showSelectedIcon: false,
                  segments: const <ButtonSegment<StatisticsMetric>>[
                    ButtonSegment<StatisticsMetric>(
                      value: StatisticsMetric.expense,
                      label: Text('支出'),
                    ),
                    ButtonSegment<StatisticsMetric>(
                      value: StatisticsMetric.income,
                      label: Text('收入'),
                    ),
                  ],
                  selected: <StatisticsMetric>{viewModel.metric},
                  onSelectionChanged: (Set<StatisticsMetric> selection) =>
                      viewModel.setMetric(selection.single),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<StatisticsDimension>(
                  key: const Key('statisticsDimension'),
                  showSelectedIcon: false,
                  segments: <ButtonSegment<StatisticsDimension>>[
                    for (final dimension in viewModel.availableDimensions)
                      ButtonSegment<StatisticsDimension>(
                        value: dimension,
                        label: Text(dimension.label),
                      ),
                  ],
                  selected: <StatisticsDimension>{viewModel.dimension},
                  onSelectionChanged: (Set<StatisticsDimension> selection) =>
                      viewModel.setDimension(selection.single),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<StatisticsSort>(
                  key: const Key('statisticsSort'),
                  showSelectedIcon: false,
                  segments: <ButtonSegment<StatisticsSort>>[
                    for (final sort in StatisticsSort.values)
                      ButtonSegment<StatisticsSort>(
                        value: sort,
                        label: Text(sort.label),
                      ),
                  ],
                  selected: <StatisticsSort>{viewModel.sort},
                  onSelectionChanged: (Set<StatisticsSort> selection) =>
                      viewModel.setSort(selection.single),
                ),
              ),
            ],
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<StatisticsChartType>(
                key: const Key('statisticsChart'),
                showSelectedIcon: false,
                segments: <ButtonSegment<StatisticsChartType>>[
                  for (final chart in viewModel.availableCharts)
                    ButtonSegment<StatisticsChartType>(
                      value: chart,
                      label: Text(chart.label),
                    ),
                ],
                selected: <StatisticsChartType>{viewModel.chart},
                onSelectionChanged: (Set<StatisticsChartType> selection) =>
                    viewModel.setChart(selection.single),
              ),
            ),
            if (viewModel.analysis != StatisticsAnalysis.assets &&
                viewModel.canCompare)
              SwitchListTile(
                key: const Key('statisticsComparison'),
                contentPadding: EdgeInsets.zero,
                value: viewModel.comparison,
                title: const Text('与上一期对比'),
                subtitle: const Text('收支趋势同时叠加上一年同期'),
                onChanged: viewModel.setComparison,
              ),
          ],
        ),
      ],
    );
  }

  static String _filterSummary(TransactionFilter filter) {
    final parts = <String>[
      if (filter.accountGroupIds.isNotEmpty)
        '账户组 ${filter.accountGroupIds.length}',
      if (filter.accountIds.isNotEmpty) '账户 ${filter.accountIds.length}',
      if (filter.categoryRootIds.isNotEmpty)
        '一级分类 ${filter.categoryRootIds.length}',
      if (filter.categoryIds.isNotEmpty) '子分类 ${filter.categoryIds.length}',
      if (filter.tagIds.isNotEmpty)
        '标签 ${filter.tagIds.length} · ${filter.tagMatchMode.label}',
      if (filter.noteKeyword.trim().isNotEmpty)
        '备注含「${filter.noteKeyword.trim()}」',
      if (filter.currencyCodes.isNotEmpty)
        '币种 ${(filter.currencyCodes.toList()..sort()).join('、')}',
      if (filter.kinds.isNotEmpty)
        '类型 ${filter.kinds.map((TransactionKind kind) => kind.label).join('、')}',
    ];
    return parts.join(' · ');
  }

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final initialStart = viewModel.customStartLocalDate == null
        ? now
        : parseLocalDate(viewModel.customStartLocalDate!);
    final initialEnd = viewModel.customEndLocalDate == null
        ? now
        : parseLocalDate(viewModel.customEndLocalDate!);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
    );
    if (picked == null) {
      return;
    }
    final applied = await viewModel.setCustomRange(
      startLocalDate: formatLocalDate(picked.start),
      endLocalDate: formatLocalDate(picked.end),
    );
    if (!applied && context.mounted) {
      _showReverseRange(context);
    }
  }

  static void _showReverseRange(BuildContext context) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('起始日期不能晚于结束日期')));
  }
}

// -----------------------------------------------------------------------------
// Overview
// -----------------------------------------------------------------------------

class _OverviewSection extends StatelessWidget {
  const _OverviewSection({required this.viewModel, required this.onOpenMetric});

  final StatisticsViewModel viewModel;
  final ValueChanged<StatisticsMetric> onOpenMetric;

  @override
  Widget build(BuildContext context) {
    final overview = viewModel.overview!;
    final showCurrency = overview.singleCurrency == null;
    final comparison = viewModel.comparisonData;
    return FormSection(
      title: '本期总览',
      icon: Icons.summarize_outlined,
      summary: viewModel.rangeLabel,
      children: <Widget>[
        for (final code in overview.currencyCodes) ...<Widget>[
          if (showCurrency)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Text(
                code,
                key: Key('statisticsCurrency_$code'),
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: Theme.of(context).colorScheme.primary),
              ),
            ),
          _AmountRow(
            label: StatisticsMetric.income.label,
            total: currencyTotalIn(overview.income, code),
            currency: viewModel.requireCurrency(code),
            tone: MoneyTone.income,
            delta: _deltaFor(comparison, StatisticsMetric.income, code),
            onTap: () => onOpenMetric(StatisticsMetric.income),
          ),
          _AmountRow(
            label: StatisticsMetric.expense.label,
            total: currencyTotalIn(overview.expense, code),
            currency: viewModel.requireCurrency(code),
            tone: MoneyTone.expense,
            delta: _deltaFor(comparison, StatisticsMetric.expense, code),
            onTap: () => onOpenMetric(StatisticsMetric.expense),
          ),
          _AmountRow(
            label: '净额',
            total: currencyTotalIn(overview.net, code),
            currency: viewModel.requireCurrency(code),
            tone: MoneyTone.neutral,
            delta: comparison == null ? null : _netDelta(comparison, code),
          ),
          if (currencyTotalIn(overview.transferIn, code) != null ||
              currencyTotalIn(overview.transferOut, code) != null) ...<Widget>[
            const Divider(height: 16),
            _AmountRow(
              label: '流入',
              total: currencyTotalIn(overview.transferIn, code),
              currency: viewModel.requireCurrency(code),
              tone: MoneyTone.income,
              onTap: () => onOpenMetric(StatisticsMetric.transfer),
            ),
            _AmountRow(
              label: '流出',
              total: currencyTotalIn(overview.transferOut, code),
              currency: viewModel.requireCurrency(code),
              tone: MoneyTone.expense,
              onTap: () => onOpenMetric(StatisticsMetric.transfer),
            ),
          ],
          if (currencyTotalIn(overview.adjustment, code) != null) ...<Widget>[
            const Divider(height: 16),
            _AmountRow(
              label: '余额变动',
              total: currencyTotalIn(overview.adjustment, code),
              currency: viewModel.requireCurrency(code),
              tone: MoneyTone.neutral,
              onTap: () => onOpenMetric(StatisticsMetric.adjustment),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  static StatisticsDelta? _deltaFor(
    StatisticsComparison? comparison,
    StatisticsMetric metric,
    String code,
  ) {
    if (comparison == null) {
      return null;
    }
    for (final delta in comparison.deltasFor(metric)) {
      if (delta.currencyCode == code) {
        return delta;
      }
    }
    return null;
  }

  static StatisticsDelta? _netDelta(
    StatisticsComparison comparison,
    String code,
  ) {
    for (final delta in comparison.net) {
      if (delta.currencyCode == code) {
        return delta;
      }
    }
    return null;
  }
}

/// One labelled amount with its count, comparison and drill down.
class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.total,
    required this.currency,
    required this.tone,
    this.delta,
    this.onTap,
  });

  final String label;
  final StatisticsCurrencyTotal? total;
  final Currency currency;
  final MoneyTone tone;
  final StatisticsDelta? delta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = this.total;
    final delta = this.delta;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 64,
                child: Text(label, style: theme.textTheme.bodyMedium),
              ),
              if (total != null && total.count > 0)
                Text(
                  '${total.count} 笔',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  MoneyText(
                    total?.amountMinor ?? BigInt.zero,
                    currency: currency,
                    tone: tone,
                  ),
                  if (delta != null)
                    _DeltaLine(delta: delta, currency: currency),
                ],
              ),
              if (onTap != null) ...<Widget>[
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Difference and change rate of one currency against the previous period.
class _DeltaLine extends StatelessWidget {
  const _DeltaLine({required this.delta, required this.currency});

  final StatisticsDelta delta;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = delta.changeTenthsPercent;
    final sign = delta.changeMinor.isNegative ? '' : '+';
    final changeText =
        '$sign${Money.formatWithSymbol(delta.changeMinor, currency)}';
    final percentText = percent == null
        ? '—'
        : '$sign${(percent / 10).toStringAsFixed(1)}%';
    return Text(
      '差 $changeText · $percentText',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Breakdown
// -----------------------------------------------------------------------------

class _BreakdownSection extends StatelessWidget {
  const _BreakdownSection({
    required this.viewModel,
    required this.onOpenRoot,
    required this.onOpenAccountGroup,
    required this.onOpenAccount,
    required this.onOpenTag,
  });

  final StatisticsViewModel viewModel;
  final ValueChanged<int> onOpenRoot;
  final ValueChanged<int> onOpenAccountGroup;
  final ValueChanged<int> onOpenAccount;
  final ValueChanged<int> onOpenTag;

  @override
  Widget build(BuildContext context) {
    final metric = viewModel.metric;
    switch (viewModel.dimension) {
      case StatisticsDimension.category:
        final breakdown = viewModel.categories;
        return _section(
          context,
          title: '分类构成',
          emptyMessage: '本期没有${metric.label}流水',
          currencyGroups: _categoryGroups(context, breakdown),
        );
      case StatisticsDimension.account:
        final breakdown = viewModel.accounts;
        return _section(
          context,
          title: '账户构成',
          emptyMessage: '本期没有${metric.label}流水',
          currencyGroups: _accountGroups(context, breakdown),
        );
      case StatisticsDimension.tag:
        final breakdown = viewModel.tags;
        return _section(
          context,
          title: '标签构成',
          emptyMessage: '本期没有${metric.label}流水',
          currencyGroups: _tagGroups(context, breakdown),
          note: '同一笔流水命中多个标签时在每个标签下各计一次，各行金额之和可能超过合计。',
        );
    }
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required String emptyMessage,
    required List<Widget> currencyGroups,
    String? note,
  }) {
    final theme = Theme.of(context);
    return FormSection(
      key: Key('statisticsBreakdown_${viewModel.dimension.name}'),
      title: title,
      icon: Icons.account_tree_outlined,
      summary: viewModel.metric.label,
      children: <Widget>[
        if (currencyGroups.isEmpty)
          Text(
            emptyMessage,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final group in currencyGroups) group,
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              note,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  /// Chart plus rows of one currency's category roots.
  List<Widget> _categoryGroups(
    BuildContext context,
    StatisticsCategoryBreakdown? breakdown,
  ) {
    if (breakdown == null) {
      return const <Widget>[];
    }
    final showCurrency = viewModel.singleCurrency == null;
    final groups = <Widget>[];
    for (final group in breakdown.currencies) {
      final currency = viewModel.requireCurrency(group.currencyCode);
      final slices = <StatisticsChartSlice>[
        for (var index = 0; index < group.roots.length; index++)
          StatisticsChartSlice(
            label: group.roots[index].name ?? '未命名分类',
            value: group.roots[index].amountMinor.abs(),
            color: group.roots[index].colorRgb == null
                ? statisticsSeriesColor(context, index)
                : Color(0xFF000000 | group.roots[index].colorRgb!),
          ),
      ];
      groups.add(
        _CurrencyGroup(
          title: showCurrency ? group.currencyCode : null,
          chart: _chart(
            context,
            slices,
            onTap: (int index) => onOpenRoot(group.roots[index].categoryId),
          ),
          rows: <Widget>[
            for (final root in group.roots)
              _BreakdownRow(
                key: Key('statisticsCategory_${root.categoryId}'),
                title: root.name ?? '未命名分类',
                color: root.colorRgb == null
                    ? null
                    : Color(0xFF000000 | root.colorRgb!),
                amountMinor: root.amountMinor,
                currency: currency,
                count: root.count,
                shareTenthsPercent: root.shareTenthsPercent,
                children: <Widget>[
                  if (root.directCount > 0)
                    _ChildRow(
                      title: '直接计入本类',
                      amountMinor: root.directAmountMinor,
                      count: root.directCount,
                      currency: currency,
                    ),
                  for (final child in root.children)
                    _ChildRow(
                      title: child.name ?? '未命名分类',
                      amountMinor: child.amountMinor,
                      count: child.count,
                      currency: currency,
                    ),
                ],
                onTap: () => onOpenRoot(root.categoryId),
              ),
            _TotalRow(totalMinor: group.totalMinor, currency: currency),
          ],
        ),
      );
    }
    return groups;
  }

  /// Chart plus rows of one currency's account groups.
  List<Widget> _accountGroups(
    BuildContext context,
    StatisticsAccountBreakdown? breakdown,
  ) {
    if (breakdown == null) {
      return const <Widget>[];
    }
    final showCurrency = viewModel.singleCurrency == null;
    final groups = <Widget>[];
    for (final group in breakdown.currencies) {
      final currency = viewModel.requireCurrency(group.currencyCode);
      final slices = <StatisticsChartSlice>[
        for (var index = 0; index < group.groups.length; index++)
          StatisticsChartSlice(
            label: group.groups[index].name,
            value: group.groups[index].amountMinor.abs(),
            color: statisticsSeriesColor(context, index),
          ),
      ];
      groups.add(
        _CurrencyGroup(
          title: showCurrency ? group.currencyCode : null,
          chart: _chart(
            context,
            slices,
            onTap: (int index) {
              final groupId = group.groups[index].groupId;
              if (groupId != null) {
                onOpenAccountGroup(groupId);
              }
            },
          ),
          rows: <Widget>[
            for (final accountGroup in group.groups)
              _BreakdownRow(
                key: Key(
                  'statisticsAccountGroup_${accountGroup.groupId ?? 'none'}',
                ),
                title: accountGroup.name,
                amountMinor: accountGroup.amountMinor,
                currency: currency,
                count: accountGroup.count,
                shareTenthsPercent: accountGroup.shareTenthsPercent,
                onTap: accountGroup.groupId == null
                    ? null
                    : () => onOpenAccountGroup(accountGroup.groupId!),
                children: <Widget>[
                  for (final account in accountGroup.accounts)
                    _ChildRow(
                      key: Key('statisticsAccount_${account.accountId}'),
                      title: account.name,
                      amountMinor: account.amountMinor,
                      count: account.count,
                      currency: currency,
                      onTap: () => onOpenAccount(account.accountId),
                    ),
                ],
              ),
            _TotalRow(totalMinor: group.totalMinor, currency: currency),
          ],
        ),
      );
    }
    return groups;
  }

  /// Chart plus rows of one currency's tags.
  List<Widget> _tagGroups(
    BuildContext context,
    StatisticsTagBreakdown? breakdown,
  ) {
    if (breakdown == null) {
      return const <Widget>[];
    }
    final showCurrency = viewModel.singleCurrency == null;
    final groups = <Widget>[];
    for (final group in breakdown.currencies) {
      final currency = viewModel.requireCurrency(group.currencyCode);
      final slices = <StatisticsChartSlice>[
        for (var index = 0; index < group.rows.length; index++)
          StatisticsChartSlice(
            label: group.rows[index].name,
            value: group.rows[index].amountMinor.abs(),
            color: statisticsSeriesColor(context, index),
          ),
      ];
      groups.add(
        _CurrencyGroup(
          title: showCurrency ? group.currencyCode : null,
          chart: _chart(
            context,
            slices,
            onTap: (int index) {
              final tagId = group.rows[index].tagId;
              if (tagId != null) {
                onOpenTag(tagId);
              }
            },
          ),
          rows: <Widget>[
            for (final row in group.rows)
              _BreakdownRow(
                key: Key('statisticsTag_${row.tagId ?? 'none'}'),
                title: row.tagGroupName == null
                    ? row.name
                    : '${row.name} · ${row.tagGroupName}',
                amountMinor: row.amountMinor,
                currency: currency,
                count: row.count,
                shareTenthsPercent: row.shareTenthsPercent,
                onTap: row.tagId == null ? null : () => onOpenTag(row.tagId!),
              ),
            _TotalRow(totalMinor: group.totalMinor, currency: currency),
          ],
        ),
      );
    }
    return groups;
  }

  Widget _chart(
    BuildContext context,
    List<StatisticsChartSlice> slices, {
    required ValueChanged<int> onTap,
  }) {
    if (slices.length < 2) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _ChartSlot(
        pointCount: slices.length,
        onRetry: viewModel.load,
        builder: () => viewModel.chart.isCircular
            ? StatisticsCircularChart(
                slices: slices,
                doughnut: viewModel.chart == StatisticsChartType.doughnut,
                onSliceTap: onTap,
              )
            : StatisticsBarChart(slices: slices, onSliceTap: onTap),
      ),
    );
  }
}

/// One currency group of the breakdown: optional heading, chart and rows.
class _CurrencyGroup extends StatelessWidget {
  const _CurrencyGroup({
    required this.title,
    required this.chart,
    required this.rows,
  });

  final String? title;
  final Widget chart;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (title != null)
          Text(
            title!,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        chart,
        ...rows,
      ],
    );
  }
}

/// One tappable breakdown row with a share bar and expandable children.
class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    super.key,
    required this.title,
    required this.amountMinor,
    required this.currency,
    required this.count,
    required this.shareTenthsPercent,
    this.color,
    this.children = const <Widget>[],
    this.onTap,
  });

  final String title;
  final BigInt amountMinor;
  final Currency currency;
  final int count;
  final int shareTenthsPercent;
  final Color? color;
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final barColor = color ?? theme.colorScheme.primary;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Text(
              '${(shareTenthsPercent / 10).toStringAsFixed(1)}%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$count 笔',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: MoneyText(
                amountMinor,
                currency: currency,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: (shareTenthsPercent / 1000).clamp(0.0, 1.0),
            minHeight: 4,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            color: barColor,
          ),
        ),
      ],
    );
    final row = InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: content,
        ),
      ),
    );
    if (children.isEmpty) {
      return row;
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(left: 16, bottom: 4),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      shape: const Border(),
      collapsedShape: const Border(),
      title: row,
      children: children,
    );
  }
}

/// One child row inside an expanded breakdown row.
class _ChildRow extends StatelessWidget {
  const _ChildRow({
    super.key,
    required this.title,
    required this.amountMinor,
    required this.count,
    required this.currency,
    this.onTap,
  });

  final String title;
  final BigInt amountMinor;
  final int count;
  final Currency currency;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTouchTarget),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            Text(
              '$count 笔',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: MoneyText(
                amountMinor,
                currency: currency,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.totalMinor, required this.currency});

  final BigInt totalMinor;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: <Widget>[
          Expanded(child: Text('合计', style: theme.textTheme.bodySmall)),
          Flexible(
            child: MoneyText(
              totalMinor,
              currency: currency,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Distribution
// -----------------------------------------------------------------------------

class _DistributionSection extends StatelessWidget {
  const _DistributionSection({required this.viewModel});

  final StatisticsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final distribution = viewModel.distribution;
    final theme = Theme.of(context);
    if (distribution == null || distribution.isEmpty) {
      return const SizedBox.shrink();
    }
    final showCurrency = distribution.currencies.length > 1;
    return FormSection(
      key: const Key('statisticsDistribution'),
      title: '派生指标',
      icon: Icons.functions,
      summary: viewModel.metric.label,
      children: <Widget>[
        for (final group in distribution.currencies) ...<Widget>[
          if (showCurrency)
            Text(
              group.currencyCode,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          _FigureRow(
            figure: StatisticsFigure.average,
            amountMinor: group.averageMinor,
            currency: viewModel.requireCurrency(group.currencyCode),
          ),
          _FigureRow(
            figure: StatisticsFigure.maximum,
            amountMinor: group.maximumMinor,
            currency: viewModel.requireCurrency(group.currencyCode),
          ),
          _FigureRow(
            figure: StatisticsFigure.activeDayAverage,
            amountMinor: group.activeDayAverageMinor,
            currency: viewModel.requireCurrency(group.currencyCode),
          ),
          _FigureRow(
            figure: StatisticsFigure.median,
            amountMinor: group.medianMinor,
            currency: viewModel.requireCurrency(group.currencyCode),
          ),
          _FigureRow(
            figure: StatisticsFigure.p90,
            amountMinor: group.p90Minor,
            currency: viewModel.requireCurrency(group.currencyCode),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    StatisticsFigure.top5Share.label,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                Text(
                  '${(group.top5ShareTenthsPercent / 10).toStringAsFixed(1)}%',
                  key: Key('statisticsTop5_${group.currencyCode}'),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          Text(
            '共 ${group.count} 笔',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _FigureRow extends StatelessWidget {
  const _FigureRow({
    required this.figure,
    required this.amountMinor,
    required this.currency,
  });

  final StatisticsFigure figure;
  final BigInt amountMinor;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              figure.label,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Flexible(child: MoneyText(amountMinor, currency: currency)),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Trend
// -----------------------------------------------------------------------------

class _TrendSection extends StatelessWidget {
  const _TrendSection({required this.viewModel, required this.onOpenBucket});

  final StatisticsViewModel viewModel;
  final ValueChanged<StatisticsTrendBucket> onOpenBucket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = viewModel.trend;
    if (trend == null || trend.isEmpty) {
      return FormSection(
        title: '收支趋势',
        icon: Icons.show_chart,
        children: <Widget>[
          Text(
            '本期没有收入或支出流水',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    final showCurrency = trend.series.length > 1;
    return FormSection(
      key: const Key('statisticsTrend'),
      title: '收支趋势',
      icon: Icons.show_chart,
      summary: '${trend.range.bucket.label}分桶',
      children: <Widget>[
        for (final series in trend.series) ...<Widget>[
          if (showCurrency)
            Text(
              series.currencyCode,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          _ChartSlot(
            pointCount: series.buckets.length,
            onRetry: viewModel.load,
            builder: () => StatisticsTrendChart(
              points: <StatisticsChartPoint>[
                for (final bucket in series.buckets)
                  StatisticsChartPoint(
                    label: bucket.label,
                    primary: bucket.incomeMinor.toDouble(),
                    secondary: bucket.expenseMinor.toDouble(),
                    priorPrimary: bucket.priorIncomeMinor?.toDouble(),
                    priorSecondary: bucket.priorExpenseMinor?.toDouble(),
                  ),
              ],
              kind: viewModel.chart.isCircular
                  ? StatisticsChartType.column
                  : viewModel.chart,
              onPointTap: (int index) => onOpenBucket(series.buckets[index]),
            ),
          ),
          const SizedBox(height: 8),
          for (final bucket in series.buckets)
            if (!bucket.isEmpty)
              InkWell(
                key: Key('statisticsBucket_${bucket.key}'),
                onTap: () => onOpenBucket(bucket),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: kMinTouchTarget),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            bucket.label,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        MoneyText(
                          bucket.incomeMinor,
                          currency: viewModel.requireCurrency(
                            series.currencyCode,
                          ),
                          tone: MoneyTone.income,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(width: 8),
                        MoneyText(
                          bucket.expenseMinor,
                          currency: viewModel.requireCurrency(
                            series.currencyCode,
                          ),
                          tone: MoneyTone.expense,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          if (series.hasPrior)
            Text(
              '虚线与淡色柱为上年同期；点击桶仍按本期区间下钻。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Asset trend
// -----------------------------------------------------------------------------

class _AssetTrendSection extends StatelessWidget {
  const _AssetTrendSection({required this.viewModel});

  final StatisticsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = viewModel.assetTrend;
    if (trend == null || trend.isEmpty) {
      return FormSection(
        title: '资产走势',
        icon: Icons.trending_up,
        children: <Widget>[
          Text(
            '没有可重放的流水',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FormSection(
          key: const Key('statisticsAssets'),
          title: '资产与净值',
          icon: Icons.trending_up,
          summary: trend.range.label,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final bucket in <StatisticsBucket>[
                  StatisticsBucket.day,
                  StatisticsBucket.month,
                  StatisticsBucket.quarter,
                  StatisticsBucket.year,
                ])
                  ChoiceChip(
                    key: Key('statisticsAssetBucket_${bucket.name}'),
                    label: Text('按${bucket.label}'),
                    selected: trend.range.bucket == bucket,
                    onSelected: (bool selected) {
                      if (selected) {
                        viewModel.setAssetBucket(bucket);
                      }
                    },
                  ),
              ],
            ),
            for (final currency in trend.currencies) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                currency.currencyCode,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              _assetTotals(context, currency),
              const SizedBox(height: 8),
              for (final account in currency.accounts)
                _AccountAssetRow(
                  account: account,
                  currency: viewModel.requireCurrency(currency.currencyCode),
                ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _assetTotals(BuildContext context, AssetTrendCurrency currency) {
    final theme = Theme.of(context);
    if (currency.totals.isEmpty) {
      return const SizedBox.shrink();
    }
    final last = currency.totals.last;
    final formatter = viewModel.requireCurrency(currency.currencyCode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _MetricLabelRow(
          label: '资产',
          child: MoneyText(
            last.assetsMinor,
            currency: formatter,
            tone: MoneyTone.neutral,
          ),
        ),
        _MetricLabelRow(
          label: '负债',
          child: MoneyText(
            last.liabilitiesMinor,
            currency: formatter,
            tone: MoneyTone.expense,
          ),
        ),
        _MetricLabelRow(
          label: '净值',
          child: MoneyText(
            last.netMinor,
            currency: formatter,
            tone: MoneyTone.neutral,
          ),
        ),
        const SizedBox(height: 8),
        StatisticsTrendChart(
          points: <StatisticsChartPoint>[
            for (final point in currency.totals)
              StatisticsChartPoint(
                label: point.label,
                primary: point.assetsMinor.toDouble(),
                secondary: point.liabilitiesMinor.toDouble(),
                tertiary: point.netMinor.toDouble(),
              ),
          ],
          kind: viewModel.chart == StatisticsChartType.column
              ? StatisticsChartType.column
              : StatisticsChartType.line,
          primaryLabel: '资产',
          secondaryLabel: '负债',
          tertiaryLabel: '净值',
          tertiaryColor: theme.colorScheme.primary,
          onPointTap: (int index) {},
        ),
      ],
    );
  }
}

class _MetricLabelRow extends StatelessWidget {
  const _MetricLabelRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          child,
        ],
      ),
    );
  }
}

class _AccountAssetRow extends StatelessWidget {
  const _AccountAssetRow({required this.account, required this.currency});

  final AssetTrendAccountSeries account;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinTouchTarget),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              account.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: account.hidden
                    ? theme.colorScheme.onSurfaceVariant
                    : null,
              ),
            ),
          ),
          if (account.isLiability)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text('负债', style: theme.textTheme.labelSmall),
            ),
          MoneyText(account.closingMinor, currency: currency),
        ],
      ),
    );
  }
}

/// Renders a chart, or the complete fallback text when it cannot be drawn.
///
/// A chart is an extra reading of the same figures the list below already
/// shows. When the data scale is beyond what the chart can draw legibly, the
/// slot states why and offers a retry that re-reads the view; the text rows
/// stay visible either way, so no figure is ever lost.
class _ChartSlot extends StatefulWidget {
  const _ChartSlot({
    required this.builder,
    required this.pointCount,
    required this.onRetry,
  });

  final Widget Function() builder;

  /// Number of points the chart would draw.
  final int pointCount;
  final Future<void> Function() onRetry;

  /// Largest point count a chart still draws legibly.
  static const int maxPoints = 124;

  @override
  State<_ChartSlot> createState() => _ChartSlotState();
}

class _ChartSlotState extends State<_ChartSlot> {
  bool _retrying = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.pointCount <= _ChartSlot.maxPoints) {
      return widget.builder();
    }
    return Card(
      key: const Key('statisticsChartFallback'),
      color: theme.colorScheme.surfaceContainerHighest,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.bar_chart_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '数据点过多，图表暂不呈现；下方文字列表是完整结果。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            TextButton(
              key: const Key('statisticsChartRetry'),
              onPressed: _retrying
                  ? null
                  : () async {
                      setState(() => _retrying = true);
                      try {
                        await widget.onRetry();
                      } finally {
                        if (mounted) {
                          setState(() => _retrying = false);
                        }
                      }
                    },
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fixed caliber note of the whole view.
class _CaliberNote extends StatelessWidget {
  const _CaliberNote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '统计按每笔流水保存的日期归入期间，包含隐藏账户与分类；'
            '各币种分别显示，不做任何折算。',
            style: style,
          ),
          const SizedBox(height: 4),
          Text('占比逐行四舍五入到 0.1%，各行之和可能不是 100.0%。', style: style),
        ],
      ),
    );
  }
}
