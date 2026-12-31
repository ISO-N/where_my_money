import 'package:material_ui/material_ui.dart' hide Interval;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/journal.dart';
import '../../../domain/statistics.dart';
import '../../core/choice_sheet.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../accounts/account_navigation.dart';
import '../home/entry_days.dart';
import 'charts.dart';
import 'statistics_details.dart';
import 'statistics_view_model.dart';

class StatisticsView extends StatelessWidget {
  const StatisticsView(this.store, this.model, {super.key});
  final MoneyRepository store;
  final StatisticsViewModel model;

  Future<void> _chooseDate(BuildContext context) async {
    if (model.interval == Interval.day || model.interval == Interval.year) {
      final date = await pickDate(context, model.anchor);
      if (context.mounted && date != null) model.jump(date);
      return;
    }
    final range = await showChoices(
      context,
      title: '统计时段',
      selected: model.canAdvance ? null : model.range,
      options: [
        for (final value in model.rangeOptions) SheetOption(value, value.label),
      ],
    );
    if (!context.mounted || range == null) return;
    if (range != StatRange.custom) {
      model.selectRange(range);
      return;
    }
    final dates = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      helpText: '选择统计时段',
    );
    if (context.mounted && dates != null) {
      model.selectRange(range, first: dates.start, last: dates.end);
    }
  }

  Future<void> _chooseAccount(BuildContext context) async {
    final home = model.home;
    final accounts = home.data.accounts;
    final id = await showChoices(
      context,
      title: model.byAccount ? '统计账户' : '交易涉及的账户',
      selected: home.accountFilter ?? 'all',
      searchHint: accounts.length > 8 ? '搜索账户或币种' : null,
      options: [
        const SheetOption(
          'all',
          '全部账户',
          icon: Icons.account_balance_wallet_outlined,
        ),
        ...accountOptions(accounts, includeHidden: true),
      ],
    );
    if (context.mounted && id != null) {
      home.setAccountFilter(id == 'all' ? null : id);
    }
  }

  Future<void> _chooseMetric(BuildContext context) async {
    final options = Metric.values.where(model.mode.includes).toList();
    if (model.mode == Analysis.trends) {
      // Put the six totals before the corresponding breakdowns.
      final totals = options.where((m) => m.group == GroupBy.total).toList();
      options.removeWhere((m) => m.group == GroupBy.total);
      options.insertAll(0, totals);
    }
    final metric = await showChoices(
      context,
      title: model.mode.label,
      selected: model.metric,
      options: [
        for (final m in options)
          SheetOption(
            m,
            m.label,
            group: model.mode == Analysis.assets
                ? null
                : m.group == GroupBy.total
                ? '汇总'
                : m.measure.isBalance
                ? '资产与负债'
                : m.measure.isFlow
                ? '资金流动'
                : m.measure == Measure.income
                ? '收入'
                : '支出',
            icon: switch (m.group) {
              GroupBy.total => Icons.bar_chart_rounded,
              GroupBy.primary => Icons.category_outlined,
              GroupBy.secondary => Icons.account_tree_outlined,
              GroupBy.account => Icons.account_balance_wallet_outlined,
              GroupBy.currency => Icons.currency_exchange_rounded,
            },
          ),
      ],
    );
    if (context.mounted && metric != null) model.selectMetric(metric);
  }

  Future<void> _chooseInterval(BuildContext context) async {
    final interval = await showChoices(
      context,
      title: '汇总周期',
      selected: model.interval,
      options: [
        for (final v in Interval.values)
          if (v != Interval.day || model.balances) SheetOption(v, v.label),
      ],
    );
    if (context.mounted && interval != null) model.selectInterval(interval);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
        child: MoneySegments(
          options: {for (final mode in Analysis.values) mode: mode.label},
          selected: model.mode,
          onSelect: model.selectAnalysis,
        ),
      ),
      Expanded(child: _charts(context)),
    ],
  );

  Widget _scope(BuildContext context) {
    final account = model.home.data.accounts[model.home.accountFilter];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    onPressed: () => _chooseDate(context),
                    icon: const Icon(Icons.date_range_outlined, size: 19),
                    label: Text(model.rangeLabel, style: strong),
                  ),
                ),
              ),
              IconButton(
                tooltip: '上一期',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: model.canGoBack ? () => model.shift(-1) : null,
              ),
              IconButton(
                tooltip: '下一期',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: model.canAdvance ? () => model.shift(1) : null,
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _chooseAccount(context),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, size: 18),
                  Flexible(
                    child: Text(
                      account?.title ?? '全部账户',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.expand_more_rounded, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricControls(
    BuildContext context,
    bool canShowRing,
  ) => LayoutBuilder(
    builder: (context, bounds) {
      final title = TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          foregroundColor: ink,
        ),
        onPressed: () => _chooseMetric(context),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(model.metric.label, style: strong)),
            const Icon(Icons.expand_more_rounded, size: 22, color: green),
          ],
        ),
      );
      final controls = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!model.categories && model.metric.group != GroupBy.total)
            StatSortButton(model, compact: true),
          if (!model.categories)
            TextButton.icon(
              onPressed: () => _chooseInterval(context),
              icon: const Icon(Icons.calendar_view_month_outlined, size: 18),
              label: Text(model.interval.label),
            )
          else if (canShowRing)
            for (final ring in [true, false])
              Semantics(
                selected: ring == model.ring,
                child: IconButton(
                  tooltip: ring ? '饼图' : '条形图',
                  isSelected: ring == model.ring,
                  style: IconButton.styleFrom(
                    foregroundColor: ring == model.ring ? green : muted,
                    backgroundColor: ring == model.ring
                        ? mint
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(
                    ring
                        ? Icons.donut_large_rounded
                        : Icons.format_list_bulleted_rounded,
                  ),
                  onPressed: () => model.showRing(ring),
                ),
              ),
        ],
      );
      if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 260) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: title),
            Align(alignment: Alignment.centerRight, child: controls),
          ],
        );
      }
      return Row(
        children: [
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: title),
          ),
          controls,
        ],
      );
    },
  );

  Widget _charts(BuildContext context) {
    final periods = model.periods;
    final home = model.home;
    final base = home.data.base;
    final chart = periods.firstOrNull?.chart;
    final account = home.data.accounts[home.accountFilter];
    final canShowRing =
        chart != null &&
        chart.total > 0 &&
        !model.metric.measure.isFlow &&
        chart.groups.values.every((g) => g.amount >= 0);
    final missing = model.visibleMissingCurrencies;
    final header = <Widget>[
      _metricControls(context, canShowRing),
      if (model.balances)
        Text(
          model.categories ? '期末余额 · $base' : '各期期末余额 · $base',
          style: small,
        ),
      if (model.metric.measure.isFlow && account == null)
        const Text('内部转账只计入各账户流水，汇总时抵消。', style: small),
      if (model.metric.group == GroupBy.account &&
          !model.balances &&
          home.book != null)
        const Text('跨账本收付按各账户的结算比例分摊。', style: small),
      if (missing.isNotEmpty)
        Text('部分期间缺少 ${missing.join('、')} 汇率，仅显示已折算金额', style: small),
    ];
    return CustomScrollView(
      key: ValueKey((
        model.mode,
        model.metric,
        model.rangeLabel,
        model.interval,
        model.ring,
        home.accountFilter,
      )),
      primary: false,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(child: _scope(context)),
        ),
        if (model.categories || chart == null)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: Paper(
                inset: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                children: [
                  ...header,
                  if (chart == null)
                    const ReceiptPlaceholder('本期暂无数据')
                  else
                    Breakdown(
                      store,
                      model,
                      periods.first,
                      ring: model.ring && canShowRing,
                    ),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: DecoratedSliver(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              sliver: SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [...header, const SizedBox(height: 12)],
                      ),
                    ),
                    TrendBars(
                      model: model,
                      code: base,
                      open: (p) => openStatistics(context, store, model, p),
                    ),
                  ],
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (model.categories && chart != null && !model.balances) ...[
                  if (model.visibleChart(periods.first).incomplete) ...[
                    const Heading('待补汇率'),
                    Paper(
                      children: [
                        MissingRates(
                          store,
                          model.visibleMissingEntries(periods.first),
                          home.book,
                        ),
                      ],
                    ),
                  ],
                  _PeriodReport(store, model),
                ] else if (!model.categories &&
                    !model.balances &&
                    !model.metric.measure.isFlow) ...[
                  const SizedBox(height: 12),
                  _IncomeBasis(model),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _IncomeBasis extends StatelessWidget {
  const _IncomeBasis(this.model);
  final StatisticsViewModel model;
  @override
  Widget build(BuildContext context) => MoneySegments(
    options: const {false: '净收入', true: '毛收入'},
    selected: model.home.gross,
    onSelect: model.home.setGross,
  );
}

class _PeriodReport extends StatelessWidget {
  const _PeriodReport(this.store, this.model);
  final MoneyRepository store;
  final StatisticsViewModel model;
  @override
  Widget build(BuildContext context) {
    final home = model.home;
    final period = model.periods.first;
    final Report report = period.report!;
    final base = home.data.base;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          '本期收支',
          action: Text('${period.entries.length} 笔', style: small),
        ),
        Paper(
          inset: const EdgeInsets.all(16),
          children: [
            _IncomeBasis(model),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                [
                  if (home.accountFilter != null) '统计涉及该账户的交易',
                  home.gross ? '收入按应发计算，扣款计入支出。' : '收入按实际到账计算。',
                ].join('，'),
                style: small,
              ),
            ),
            AmountRow('收入', displayMoney(report.income, code: base)),
            AmountRow('支出', displayMoney(report.expenses, code: base)),
            AmountRow('结余', displayMoney(report.surplus, code: base)),
            const Divider(),
            AmountRow('应发收入', displayMoney(report.additions, code: base)),
            AmountRow('收入扣款', displayMoney(report.deductions, code: base)),
            AmountRow('消费实付', displayMoney(report.purchases, code: base)),
            AmountRow('结余率', report.savingsRate),
            if (period.entries.isNotEmpty)
              TextButton(
                onPressed: () => openStatistics(
                  context,
                  store,
                  model,
                  model.periods.first,
                  all: true,
                ),
                child: const Text('相关交易'),
              ),
          ],
        ),
      ],
    );
  }
}
