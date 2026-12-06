import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/statistics.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/widgets.dart';
import '../view_models/statistics_view_model.dart';

/// Read only period statistics of one ledger.
///
/// The page only reads: it has no edit, delete or batch entry, so opening it
/// and switching periods can never change a transaction, a balance or a
/// reconciliation state.
class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  late final StatisticsViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = StatisticsViewModel(
      repository: widget.store.statistics,
      currencies: widget.store.currencies,
      today: widget.store.timeService.deviceNow().localWall,
    );
    _viewModel.initialize();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: AppBar(title: const Text('统计')),
          body: ContentWidth(
            child: Column(
              children: <Widget>[
                _PeriodSelector(
                  period: _viewModel.period,
                  onChanged: _viewModel.setPeriod,
                ),
                Expanded(child: _buildBody(context)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_viewModel.isInitialLoad) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _viewModel.error;
    if (error != null && _viewModel.summary == null) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '统计加载失败',
        onRetry: _viewModel.load,
      );
    }
    final summary = _viewModel.summary;
    if (summary == null) {
      return const SizedBox.shrink();
    }
    if (summary.overview.isEmpty) {
      return EmptyState(
        icon: Icons.insights_outlined,
        title: '本期暂无流水',
        message: '收入、支出与净额均为 0。可以切换到「全部」或上一个月查看。',
      );
    }
    final showCurrency = summary.overview.singleCurrency == null;
    return ListView(
      key: const Key('statisticsList'),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
      children: <Widget>[
        _OverviewSection(
          overview: summary.overview,
          rangeLabel: _rangeLabel,
          currencyFor: _viewModel.requireCurrency,
        ),
        _CategorySection(
          metric: _viewModel.categoryMetric,
          breakdown: _viewModel.categories,
          showCurrency: showCurrency,
          onMetricChanged: _viewModel.setCategoryMetric,
          currencyFor: _viewModel.requireCurrency,
        ),
        _TrendSection(
          trend: _viewModel.trend,
          showCurrency: showCurrency,
          currencyFor: _viewModel.requireCurrency,
        ),
        const _CaliberNote(),
      ],
    );
  }

  String get _rangeLabel {
    final range = _viewModel.range;
    final start = range.startLocalDate;
    final end = range.endLocalDate;
    if (start == null || end == null) {
      return '全部期间';
    }
    return '$start 至 $end';
  }
}

/// Month, year or the whole ledger.
class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.period, required this.onChanged});

  final StatisticsPeriod period;
  final ValueChanged<StatisticsPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: SegmentedButton<StatisticsPeriod>(
        key: const Key('statisticsPeriod'),
        showSelectedIcon: false,
        segments: <ButtonSegment<StatisticsPeriod>>[
          for (final value in StatisticsPeriod.values)
            ButtonSegment<StatisticsPeriod>(
              value: value,
              label: Text(value.label),
            ),
        ],
        selected: <StatisticsPeriod>{period},
        onSelectionChanged: (Set<StatisticsPeriod> selection) =>
            onChanged(selection.single),
      ),
    );
  }
}

/// Income, expense, net and the two separately reported metrics.
class _OverviewSection extends StatelessWidget {
  const _OverviewSection({
    required this.overview,
    required this.rangeLabel,
    required this.currencyFor,
  });

  final StatisticsOverview overview;
  final String rangeLabel;
  final Currency Function(String code) currencyFor;

  @override
  Widget build(BuildContext context) {
    final showCurrency = overview.singleCurrency == null;
    return FormSection(
      title: '本期总览',
      icon: Icons.summarize_outlined,
      summary: rangeLabel,
      children: <Widget>[
        for (final currencyCode in overview.currencyCodes)
          _CurrencyOverviewBlock(
            overview: overview,
            currencyCode: currencyCode,
            currency: currencyFor(currencyCode),
            showCurrency: showCurrency,
          ),
      ],
    );
  }
}

class _CurrencyOverviewBlock extends StatelessWidget {
  const _CurrencyOverviewBlock({
    required this.overview,
    required this.currencyCode,
    required this.currency,
    required this.showCurrency,
  });

  final StatisticsOverview overview;
  final String currencyCode;
  final Currency currency;
  final bool showCurrency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final transferIn = currencyTotalIn(overview.transferIn, currencyCode);
    final transferOut = currencyTotalIn(overview.transferOut, currencyCode);
    final adjustment = currencyTotalIn(overview.adjustment, currencyCode);
    final hasTransfers = transferIn != null || transferOut != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showCurrency)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              currencyCode,
              key: Key('statisticsCurrency_$currencyCode'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        _AmountLine(
          label: '收入',
          total: currencyTotalIn(overview.income, currencyCode),
          currency: currency,
          tone: MoneyTone.income,
        ),
        _AmountLine(
          label: '支出',
          total: currencyTotalIn(overview.expense, currencyCode),
          currency: currency,
          tone: MoneyTone.expense,
        ),
        _AmountLine(
          label: '净额',
          total: currencyTotalIn(overview.net, currencyCode),
          currency: currency,
          tone: MoneyTone.neutral,
        ),
        if (hasTransfers) ...<Widget>[
          const Divider(height: 16),
          _AmountLine(
            label: '流入',
            total: transferIn,
            currency: currency,
            tone: MoneyTone.income,
          ),
          _AmountLine(
            label: '流出',
            total: transferOut,
            currency: currency,
            tone: MoneyTone.expense,
          ),
        ],
        if (adjustment != null) ...<Widget>[
          if (!hasTransfers) const Divider(height: 16),
          _AmountLine(
            label: '余额变动',
            total: adjustment,
            currency: currency,
            tone: MoneyTone.neutral,
          ),
        ],
      ],
    );
  }
}

/// One labelled amount with its transaction count.
class _AmountLine extends StatelessWidget {
  const _AmountLine({
    required this.label,
    required this.total,
    required this.currency,
    required this.tone,
  });

  final String label;
  final StatisticsCurrencyTotal? total;
  final Currency currency;
  final MoneyTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = this.total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          if (total != null && total.count > 0)
            Text(
              '${total.count} 笔',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(width: 12),
          Flexible(
            child: MoneyText(
              total?.amountMinor ?? BigInt.zero,
              currency: currency,
              tone: tone,
            ),
          ),
        ],
      ),
    );
  }
}

/// Root categories of the selected metric with their share bars.
class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.metric,
    required this.breakdown,
    required this.showCurrency,
    required this.onMetricChanged,
    required this.currencyFor,
  });

  final StatisticsMetric metric;
  final StatisticsCategoryBreakdown? breakdown;
  final bool showCurrency;
  final ValueChanged<StatisticsMetric> onMetricChanged;
  final Currency Function(String code) currencyFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final breakdown = this.breakdown;
    return FormSection(
      title: '分类构成',
      icon: Icons.account_tree_outlined,
      children: <Widget>[
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SegmentedButton<StatisticsMetric>(
            key: const Key('statisticsCategoryMetric'),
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
            selected: <StatisticsMetric>{metric},
            onSelectionChanged: (Set<StatisticsMetric> selection) =>
                onMetricChanged(selection.single),
          ),
        ),
        if (breakdown == null || breakdown.isEmpty)
          Text(
            '本期没有${metric.label}流水',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final group in breakdown.currencies)
            _CurrencyCategoryList(
              group: group,
              currency: currencyFor(group.currencyCode),
              showCurrency: showCurrency,
            ),
      ],
    );
  }
}

class _CurrencyCategoryList extends StatelessWidget {
  const _CurrencyCategoryList({
    required this.group,
    required this.currency,
    required this.showCurrency,
  });

  final StatisticsCurrencyCategories group;
  final Currency currency;
  final bool showCurrency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showCurrency)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              group.currencyCode,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        for (final root in group.roots)
          _CategoryRootTile(root: root, currency: currency),
        if (showCurrency)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: <Widget>[
                Expanded(child: Text('合计', style: theme.textTheme.bodySmall)),
                Flexible(
                  child: MoneyText(
                    group.totalMinor,
                    currency: currency,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CategoryRootTile extends StatelessWidget {
  const _CategoryRootTile({required this.root, required this.currency});

  final StatisticsCategoryRoot root;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = root.colorRgb == null
        ? theme.colorScheme.primary
        : Color(0xFF000000 | root.colorRgb!);
    final name = root.name ?? '未命名分类';
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${(root.shareTenthsPercent / 10).toStringAsFixed(1)}%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: MoneyText(
                root.amountMinor,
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
            value: (root.shareTenthsPercent / 1000).clamp(0.0, 1.0),
            minHeight: 4,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            color: color,
          ),
        ),
      ],
    );
    if (root.children.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: content,
      );
    }
    return ExpansionTile(
      key: Key('statisticsCategoryRoot_${root.categoryId}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(left: 18, bottom: 6),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      shape: const Border(),
      collapsedShape: const Border(),
      title: content,
      children: <Widget>[
        if (root.directCount > 0)
          _CategoryChildRow(
            name: '直接计入本类',
            amountMinor: root.directAmountMinor,
            count: root.directCount,
            currency: currency,
          ),
        for (final child in root.children)
          _CategoryChildRow(
            name: child.name ?? '未命名分类',
            amountMinor: child.amountMinor,
            count: child.count,
            currency: currency,
          ),
      ],
    );
  }
}

class _CategoryChildRow extends StatelessWidget {
  const _CategoryChildRow({
    required this.name,
    required this.amountMinor,
    required this.count,
    required this.currency,
  });

  final String name;
  final BigInt amountMinor;
  final int count;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              name,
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
    );
  }
}

/// Income and expense bars of the selected period.
class _TrendSection extends StatelessWidget {
  const _TrendSection({
    required this.trend,
    required this.showCurrency,
    required this.currencyFor,
  });

  final StatisticsTrend? trend;
  final bool showCurrency;
  final Currency Function(String code) currencyFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = this.trend;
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
    return FormSection(
      title: '收支趋势',
      icon: Icons.show_chart,
      children: <Widget>[
        Row(
          children: <Widget>[
            _LegendDot(color: kIncomeMoneyColor, label: '收入'),
            const SizedBox(width: 12),
            _LegendDot(color: theme.colorScheme.error, label: '支出'),
          ],
        ),
        for (final series in trend.series) ...<Widget>[
          if (showCurrency)
            Text(
              series.currencyCode,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          SizedBox(
            height: 120,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  for (final bucket in series.buckets)
                    _TrendBucketBar(
                      bucket: bucket,
                      maxValue: series.maxValueMinor,
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _TrendBucketBar extends StatelessWidget {
  const _TrendBucketBar({required this.bucket, required this.maxValue});

  final StatisticsTrendBucket bucket;
  final BigInt maxValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = maxValue.toDouble();
    double ratio(BigInt value) =>
        scale == 0 ? 0 : (value.abs().toDouble() / scale).clamp(0.0, 1.0);
    // Four digit year labels need more room than a day number.
    final width = bucket.label.length <= 2
        ? 30.0
        : 30.0 + (bucket.label.length - 2) * 8;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: _TrendBar(
                    ratio: ratio(bucket.incomeMinor),
                    color: kIncomeMoneyColor,
                  ),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: _TrendBar(
                    ratio: ratio(bucket.expenseMinor),
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            bucket.label,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: theme.textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _TrendBar extends StatelessWidget {
  const _TrendBar({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final height = constraints.maxHeight * ratio;
        if (height <= 0) {
          return const SizedBox.shrink();
        }
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: 8,
            height: height,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      },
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
          Text('分类占比逐行四舍五入到 0.1%，各行之和可能不是 100.0%。', style: style),
        ],
      ),
    );
  }
}
