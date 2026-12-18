import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/statistics.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/entities/trend.dart';
import '../../../domain/entities/valuation.dart';
import '../../../domain/value_objects/report_request.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../../domain/value_objects/trend_request.dart';
import '../../shared/feedback.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/valued_amount_view.dart';
import '../transactions/transaction_query_route.dart';
import 'statistics_controller.dart';
import 'statistics_widgets.dart';
import 'trend_widgets.dart';

class StatisticsPage extends ConsumerStatefulWidget {
  const StatisticsPage({super.key});
  @override
  ConsumerState<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends ConsumerState<StatisticsPage> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).asData?.value;
    final preferences = settings == null ? null : LocalPreferences(settings);
    if (preferences != null && !preferences.hideAmounts) {
      _revealed = false;
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('统计'),
        actions: [
          if (preferences?.hideAmounts == true)
            IconButton(
              key: const Key('statistics-toggle-amounts'),
              tooltip: _revealed ? '重新隐藏金额' : '临时显示金额',
              onPressed: () => setState(() => _revealed = !_revealed),
              icon: Icon(
                _revealed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
        ],
      ),
      body: asyncContent(ref.watch(settingsProvider), (settings) {
        final preferences = LocalPreferences(settings);
        final hidden = preferences.hideAmounts && !_revealed;
        return asyncContent(ref.watch(accountsProvider), (accountRows) {
          final accounts = accountRows.map((row) => row.account).toList();
          return asyncContent(ref.watch(categoriesProvider), (categories) {
            final options = ref.watch(statisticsOptionsProvider);
            final tags = ref.watch(tagsProvider).asData?.value ?? const <Tag>[];
            return PageList(
              children: [
                Text(
                  '统计分析与趋势',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                _ChipSection(
                  title: '分析维度',
                  children: [
                    ChoiceChip(
                      key: const Key('stats-mode-categorical'),
                      label: const Text('分类/账户占比'),
                      selected:
                          options.mode == StatisticsAnalysisMode.categorical,
                      onSelected: (_) => ref
                          .read(statisticsOptionsProvider.notifier)
                          .setMode(StatisticsAnalysisMode.categorical),
                    ),
                    ChoiceChip(
                      key: const Key('stats-mode-cashflow'),
                      label: const Text('收支趋势'),
                      selected: options.mode == StatisticsAnalysisMode.cashFlow,
                      onSelected: (_) => ref
                          .read(statisticsOptionsProvider.notifier)
                          .setMode(StatisticsAnalysisMode.cashFlow),
                    ),
                    ChoiceChip(
                      key: const Key('stats-mode-asset'),
                      label: const Text('资产趋势'),
                      selected: options.mode == StatisticsAnalysisMode.asset,
                      onSelected: (_) => ref
                          .read(statisticsOptionsProvider.notifier)
                          .setMode(StatisticsAnalysisMode.asset),
                    ),
                  ],
                ),
                _ChipSection(
                  title: '日期区间（账本时区：${preferences.timezone}）',
                  children: [
                    for (final preset in StatisticsDatePreset.values)
                      ChoiceChip(
                        key: Key('stats-range-${preset.name}'),
                        label: Text(switch (preset) {
                          StatisticsDatePreset.thisMonth => '本月',
                          StatisticsDatePreset.lastMonth => '上月',
                          StatisticsDatePreset.thisYear => '今年',
                          StatisticsDatePreset.custom => '自定义',
                        }),
                        selected: options.preset == preset,
                        onSelected: (_) => _selectPreset(preset, preferences),
                      ),
                  ],
                ),
                if (options.mode == StatisticsAnalysisMode.categorical) ...[
                  _ChipSection(
                    title: '类型（仅收入/支出，不含期初与转账）',
                    children: [
                      ChoiceChip(
                        key: const Key('stats-kind-expense'),
                        label: const Text('支出'),
                        selected: options.kind == TransactionKind.expense,
                        onSelected: (_) => ref
                            .read(statisticsOptionsProvider.notifier)
                            .setKind(TransactionKind.expense),
                      ),
                      ChoiceChip(
                        key: const Key('stats-kind-income'),
                        label: const Text('收入'),
                        selected: options.kind == TransactionKind.income,
                        onSelected: (_) => ref
                            .read(statisticsOptionsProvider.notifier)
                            .setKind(TransactionKind.income),
                      ),
                    ],
                  ),
                  _ChipSection(
                    title: '维度',
                    children: [
                      ChoiceChip(
                        key: const Key('stats-dimension-category-level1'),
                        label: const Text('一级分类'),
                        selected:
                            options.dimension ==
                            StatisticsDimension.categoryLevel1,
                        onSelected: (_) => ref
                            .read(statisticsOptionsProvider.notifier)
                            .setDimension(StatisticsDimension.categoryLevel1),
                      ),
                      ChoiceChip(
                        key: const Key('stats-dimension-category-level2'),
                        label: const Text('二级分类'),
                        selected:
                            options.dimension ==
                            StatisticsDimension.categoryLevel2,
                        onSelected: (_) => ref
                            .read(statisticsOptionsProvider.notifier)
                            .setDimension(StatisticsDimension.categoryLevel2),
                      ),
                      ChoiceChip(
                        key: const Key('stats-dimension-account'),
                        label: const Text('账户'),
                        selected:
                            options.dimension == StatisticsDimension.account,
                        onSelected: (_) => ref
                            .read(statisticsOptionsProvider.notifier)
                            .setDimension(StatisticsDimension.account),
                      ),
                    ],
                  ),
                ],
                if (options.mode == StatisticsAnalysisMode.cashFlow) ...[
                  _ChipSection(
                    title: '收支趋势聚合粒度（Sum）',
                    children: [
                      for (final granularity in const [
                        TrendGranularity.month,
                        TrendGranularity.quarter,
                        TrendGranularity.year,
                      ])
                        ChoiceChip(
                          key: Key(
                            'stats-cashflow-granularity-${granularity.name}',
                          ),
                          label: Text(granularity.label),
                          selected: options.cashFlowGranularity == granularity,
                          onSelected: (_) => ref
                              .read(statisticsOptionsProvider.notifier)
                              .setCashFlowGranularity(granularity),
                        ),
                    ],
                  ),
                  _ChipSection(
                    title: '趋势指标',
                    children: [
                      for (final metric in CashFlowTrendMetric.values)
                        ChoiceChip(
                          key: Key('stats-cashflow-metric-${metric.name}'),
                          label: Text(metric.label),
                          selected: options.cashFlowMetric == metric,
                          onSelected: (_) => ref
                              .read(statisticsOptionsProvider.notifier)
                              .setCashFlowMetric(metric),
                        ),
                    ],
                  ),
                ],
                if (options.mode == StatisticsAnalysisMode.asset) ...[
                  _ChipSection(
                    title: '资产趋势聚合粒度（期末 Last）',
                    children: [
                      for (final granularity in TrendGranularity.values)
                        ChoiceChip(
                          key: Key(
                            'stats-asset-granularity-${granularity.name}',
                          ),
                          label: Text(granularity.label),
                          selected: options.assetGranularity == granularity,
                          onSelected: (_) => ref
                              .read(statisticsOptionsProvider.notifier)
                              .setAssetGranularity(granularity),
                        ),
                    ],
                  ),
                  _ChipSection(
                    title: '资产趋势指标',
                    children: [
                      for (final metric in AssetTrendMetric.values)
                        ChoiceChip(
                          key: Key('stats-asset-metric-${metric.name}'),
                          label: Text(metric.label),
                          selected: options.assetMetric == metric,
                          onSelected: (_) => ref
                              .read(statisticsOptionsProvider.notifier)
                              .setAssetMetric(metric),
                        ),
                    ],
                  ),
                ],
                if (options.preset == StatisticsDatePreset.custom)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OutlinedButton.icon(
                      key: const Key('stats-edit-custom-range'),
                      onPressed: () => _openCustomRange(preferences),
                      icon: const Icon(Icons.date_range),
                      label: const Text('调整自定义日期'),
                    ),
                  ),
                switch (options.mode) {
                  StatisticsAnalysisMode.categorical => asyncContent(
                    ref.watch(statisticsReportProvider),
                    (report) => _ReportView(
                      report: report,
                      options: options,
                      preferences: preferences,
                      hidden: hidden,
                      accounts: accounts,
                      categories: categories,
                      onEditScope: () => _editScope(
                        report.scope,
                        accounts,
                        categories,
                        tags,
                        showTransactionFilters: true,
                      ),
                    ),
                  ),
                  StatisticsAnalysisMode.cashFlow => asyncContent(
                    ref.watch(cashFlowTrendProvider),
                    (report) => _CashFlowTrendView(
                      report: report,
                      options: options,
                      preferences: preferences,
                      hidden: hidden,
                      accounts: accounts,
                      onEditScope: () => _editScope(
                        report.scope,
                        accounts,
                        categories,
                        tags,
                        showTransactionFilters: true,
                      ),
                    ),
                  ),
                  StatisticsAnalysisMode.asset => asyncContent(
                    ref.watch(assetTrendProvider),
                    (report) => _AssetTrendView(
                      report: report,
                      options: options,
                      preferences: preferences,
                      hidden: hidden,
                      accounts: accounts,
                      onEditScope: () => _editScope(
                        report.scope,
                        accounts,
                        categories,
                        tags,
                        showTransactionFilters: false,
                      ),
                    ),
                  ),
                },
              ],
            );
          });
        });
      }),
    );
  }

  Future<void> _selectPreset(
    StatisticsDatePreset preset,
    LocalPreferences preferences,
  ) async {
    final controller = ref.read(statisticsOptionsProvider.notifier);
    if (preset == StatisticsDatePreset.custom) {
      await _openCustomRange(preferences);
      return;
    }
    controller.setPreset(preset);
  }

  Future<void> _openCustomRange(LocalPreferences preferences) async {
    final options = ref.read(statisticsOptionsProvider);
    final request = buildStatisticsRequest(
      options: options,
      nowMs: ref.read(clockProvider).nowMs,
      timezone: preferences.timezone,
    );
    final result = await showDialog<StatisticsCustomRange>(
      context: context,
      builder: (_) => StatisticsCustomRangeDialog(
        initialStart: request.startDate!,
        initialEndExclusive: request.endDateExclusive!,
        preferences: preferences,
      ),
    );
    if (result != null && mounted) {
      ref
          .read(statisticsOptionsProvider.notifier)
          .setCustomRange(result.start, result.endExclusive);
    }
  }

  Future<void> _editScope(
    ReportScope scope,
    List<Account> accounts,
    List<Category> categories,
    List<Tag> tags, {
    required bool showTransactionFilters,
  }) async {
    final result = await showDialog<StatisticsScopeResult>(
      context: context,
      builder: (_) => StatisticsScopeDialog(
        accounts: accounts,
        categories: categories,
        tags: tags,
        initialAccountIds: scope.accountIds,
        initialExcludedCategoryIds: scope.excludedCategoryIds,
        initialTagFilters: scope.tagFilters,
        initialNoTags: scope.noTags,
        showTransactionFilters: showTransactionFilters,
      ),
    );
    if (result == null || !mounted) return;
    final controller = ref.read(statisticsOptionsProvider.notifier);
    if (result.resetToDefault) {
      controller.useSavedScope();
      return;
    }
    final accountChanged = !_sameSet(result.accountIds, scope.accountIds);
    final excludedChanged = !_sameSet(
      result.excludedCategoryIds,
      scope.excludedCategoryIds,
    );
    final tagsChanged =
        !_sameTagFilters(result.tagFilters, scope.tagFilters) ||
        result.noTags != scope.noTags;
    if (accountChanged) controller.setAccounts(result.accountIds);
    if (showTransactionFilters) {
      if (excludedChanged) {
        controller.setExcludedCategories(result.excludedCategoryIds);
      }
      if (tagsChanged) {
        controller.setTagFilters(result.tagFilters, noTags: result.noTags);
      }
    }
  }

  bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  bool _sameTagFilters(
    List<TransactionTagFilter> a,
    List<TransactionTagFilter> b,
  ) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}

class _ChipSection extends StatelessWidget {
  const _ChipSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: children),
      ],
    ),
  );
}

class _ScopeSummaryCard extends StatelessWidget {
  const _ScopeSummaryCard({
    required this.scope,
    required this.options,
    required this.preferences,
    required this.accounts,
    required this.quotesUsed,
    required this.isComplete,
    required this.onEditScope,
  });

  final ReportScope scope;
  final StatisticsOptions options;
  final LocalPreferences preferences;
  final List<Account> accounts;
  final List<QuoteUsed> quotesUsed;
  final bool isComplete;
  final VoidCallback onEditScope;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quoteDates =
        quotesUsed
            .map(
              (quote) => formatLocalDateTime(
                quote.quotedAt,
                preferences.timezone,
                dateFormat: preferences.dateFormat,
                includeSeconds: false,
              ),
            )
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final quoteSources =
        quotesUsed.map((quote) => quote.source).toSet().toList()..sort();
    final accountNames = [
      for (final account in accounts)
        if (scope.accountIds.contains(account.id)) account.details.name,
    ];
    final accountSummary = scope.accountIds.isEmpty
        ? '明确未选择任何账户（不回退全选）'
        : '${accountNames.length <= 4 ? accountNames.join('、') : '${accountNames.take(4).join('、')} 等'}（${scope.accountIds.length} 个账户）';
    final scopeMode = options.hasScopeOverride
        ? '已手动覆盖范围（仅本次浏览）'
        : '使用偏好中的默认范围';
    final rangeStart = formatDate(
      scope.startDate,
      pattern: preferences.dateFormat,
    );
    final rangeEnd = formatDate(
      previousDate(scope.endDateExclusive),
      pattern: preferences.dateFormat,
    );
    final tagSummary = options.noTags
        ? '仅无标签'
        : options.tagFilters.isEmpty
        ? '无'
        : '${options.tagFilters.length} 组条件';
    final isAssetTrend = options.mode == StatisticsAnalysisMode.asset;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('当前统计范围', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '日期：$rangeStart 至 $rangeEnd（按 ${scope.timezone} 当地日期，半开上界 ${formatDate(scope.endDateExclusive, pattern: preferences.dateFormat)}）',
            ),
            Text('账户：$accountSummary'),
            if (scope.hiddenAccountIds.isNotEmpty)
              Text(
                '其中 ${scope.hiddenAccountIds.length} 个为隐藏账户；is_hidden 不自动排除统计。',
              ),
            if (scope.unavailableAccountIds.isNotEmpty)
              Text(
                '${scope.unavailableAccountIds.length} 个失效账户选择已忽略，不会扩大范围。',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (!isAssetTrend) ...[
              Text(
                '分类排除：${scope.excludedCategoryIds.length} 项（含一级分类展开后的二级 ID）',
              ),
              Text('标签筛选：$tagSummary'),
            ] else
              const Text('分类/标签：资产趋势基于全部历史流水，不使用分类排除或标签筛选。'),
            Text('范围来源：$scopeMode'),
            const SizedBox(height: 8),
            Text('目标币种：${scope.targetCurrency}'),
            Text(
              '所用报价日期：${quoteDates.isEmpty ? (isComplete ? '未使用报价（本币或零金额无需折算）' : '尚无可用本地报价') : quoteDates.join('、')}${quoteSources.isEmpty ? '' : '（来源：${quoteSources.join('、')}）'}',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('stats-edit-scope'),
                  onPressed: onEditScope,
                  icon: const Icon(Icons.tune),
                  label: Text(
                    isAssetTrend
                        ? '调整账户范围'
                        : options.mode == StatisticsAnalysisMode.cashFlow
                        ? '调整账户、分类与标签'
                        : '调整账户与分类排除',
                  ),
                ),
                if (options.hasScopeOverride)
                  TextButton(
                    key: const Key('stats-restore-default-scope'),
                    onPressed: () =>
                        ProviderScope.containerOf(context)
                            .read(statisticsOptionsProvider.notifier)
                            .useSavedScope(),
                    child: const Text('恢复默认范围'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({
    required this.report,
    required this.options,
    required this.preferences,
    required this.hidden,
    required this.accounts,
    required this.categories,
    required this.onEditScope,
  });

  final GroupedReport report;
  final StatisticsOptions options;
  final LocalPreferences preferences;
  final bool hidden;
  final List<Account> accounts;
  final List<Category> categories;
  final VoidCallback onEditScope;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scope = report.scope;
    final kindLabel = report.kind == TransactionKind.expense ? '支出' : '收入';
    final fallbackColors = statisticsPalette(context, report.groups.length);
    ({IconData icon, Color color}) visualFor(
      ReportGroup group,
      Color fallback,
    ) {
      if (group.isOther) {
        return (icon: fallbackBuiltInIcon, color: fallback);
      }
      if (report.dimension == ReportDimension.account) {
        final account = accounts
            .where((candidate) => candidate.id == group.id)
            .firstOrNull;
        if (account != null) {
          return (
            icon: builtInIconData(account.details.iconKey),
            color: adaptiveAppearanceColor(
              account.details.colorArgb,
              theme.brightness,
            ),
          );
        }
      } else {
        final category = categories
            .where((candidate) => candidate.id == group.id)
            .firstOrNull;
        if (category != null) {
          return (
            icon: builtInIconData(category.details.iconKey),
            color: adaptiveAppearanceColor(
              category.details.colorArgb,
              theme.brightness,
            ),
          );
        }
      }
      return (icon: fallbackBuiltInIcon, color: fallback);
    }

    final appearances = [
      for (var index = 0; index < report.groups.length; index++)
        visualFor(report.groups[index], fallbackColors[index]),
    ];
    final colors = [for (final appearance in appearances) appearance.color];
    final missingGroups = unconvertedCurrencyGroups(report.netTotal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ScopeSummaryCard(
          scope: scope,
          options: options,
          preferences: preferences,
          accounts: accounts,
          quotesUsed: report.netTotal.quotesUsed,
          isComplete: report.isComplete,
          onEditScope: onEditScope,
        ),
        if (!report.isComplete) ...[
          const SizedBox(height: 12),
          Card(
            key: const Key('statistics-incomplete-warning'),
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '已折算部分（存在未折算项）',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '以下净额与正向占比仅基于已折算部分；未折算原币单列如下，不宣称完整总额。',
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                  const SizedBox(height: 8),
                  for (final group in missingGroups)
                    Text(
                      '${group.currency} ${visibleMinor(group.amountMinor, hidden: hidden, grouping: preferences.useGrouping)}（${group.itemCount} 笔原币交易）',
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    key: const Key('statistics-complete-rates'),
                    onPressed: () => context.push('/settings/exchange-rates'),
                    icon: const Icon(Icons.currency_exchange),
                    label: const Text('补录缺失报价'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          key: const Key('statistics-summary'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.isComplete ? '$kindLabel净额' : '$kindLabel净额（已折算部分）',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${scope.targetCurrency} ${visibleMinor(report.netTotal.knownSubtotalMinor, hidden: hidden, grouping: preferences.useGrouping)}',
                  key: const Key('statistics-net-total'),
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 14),
                Text(
                  report.isComplete ? '正向占比分母' : '正向占比分母（已折算部分）',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${scope.targetCurrency} ${visibleMinor(report.positiveBase, hidden: hidden, grouping: preferences.useGrouping)}',
                  key: const Key('statistics-positive-base'),
                  style: theme.textTheme.titleMedium,
                ),
                if (report.positiveBase == BigInt.zero)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '无正向占比',
                      key: const Key('statistics-no-positive-share'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  '占比 = 正值条目净额 ÷ 正向占比分母。零值与负值保留在明细中，不绘制负扇区/负进度。',
                  style: theme.textTheme.bodySmall,
                ),
                if (report.positiveBase > BigInt.zero) ...[
                  const SizedBox(height: 12),
                  PositiveShareChart(
                    key: const Key('statistics-positive-chart'),
                    groups: report.groups,
                    colors: colors,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '排行明细（净额与图形共用 ${scope.targetCurrency} ${visibleMinor(report.positiveBase, hidden: hidden, grouping: preferences.useGrouping)} 正向占比分母）',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text('点击任一分类或账户条目，携带完全一致的筛选条件下钻到账单。'),
        const SizedBox(height: 8),
        if (report.groups.isEmpty)
          Card(
            key: const Key('statistics-empty'),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('当前范围内没有符合条件的收支明细。'),
            ),
          )
        else
          for (var index = 0; index < report.groups.length; index++)
            _GroupCard(
              group: report.groups[index],
              positiveBase: report.positiveBase,
              color: colors[index],
              icon: appearances[index].icon,
              hidden: hidden,
              preferences: preferences,
              targetCurrency: scope.targetCurrency,
            ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.positiveBase,
    required this.color,
    required this.icon,
    required this.hidden,
    required this.preferences,
    required this.targetCurrency,
  });
  final ReportGroup group;
  final BigInt positiveBase;
  final Color color;
  final IconData icon;
  final bool hidden;
  final LocalPreferences preferences;
  final String targetCurrency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = group.share;
    final missing = unconvertedSummaryText(
      group.amount,
      hidden: hidden,
      grouping: preferences.useGrouping,
    );
    return Card(
      key: Key('statistics-group-${group.id}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go(transactionDrilldownLocation(group.drilldown)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppearanceIconBadge(
                    key: Key('statistics-group-badge-${group.id}'),
                    icon: icon,
                    color: color,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      group.isOther ? '${group.label}（合并其余正值）' : group.label,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${group.amount.isComplete ? '净额' : '净额（已折算部分）'}：$targetCurrency ${visibleMinor(group.amount.knownSubtotalMinor, hidden: hidden, grouping: preferences.useGrouping)}',
              ),
              const SizedBox(height: 4),
              if (share != null) ...[
                Text('正向占比：${share.percentageText}'),
                const SizedBox(height: 6),
                ShareProgressBar(share: share, color: color),
              ] else
                Text(
                  positiveBase == BigInt.zero
                      ? '正向占比：无正向占比'
                      : '正向占比：不参与（净额不大于 0）',
                ),
              if (missing.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '未折算原币：$missing',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                '点击查看同范围账单',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CashFlowTrendView extends StatelessWidget {
  const _CashFlowTrendView({
    required this.report,
    required this.options,
    required this.preferences,
    required this.hidden,
    required this.accounts,
    required this.onEditScope,
  });

  final CashFlowTrendReport report;
  final StatisticsOptions options;
  final LocalPreferences preferences;
  final bool hidden;
  final List<Account> accounts;
  final VoidCallback onEditScope;

  Set<String> get _unconvertedCurrencies {
    final currencies = <String>{};
    for (final point in report.points) {
      for (final value in [
        point.totalIncome,
        point.totalExpense,
        point.netIncome,
        point.totalInflows,
        point.totalOutflows,
        point.netCashFlow,
      ]) {
        for (final item in value.unconverted) {
          currencies.add(item.currency);
        }
      }
    }
    return currencies;
  }

  Future<void> _showDetail(
    BuildContext context,
    CashFlowTrendPoint point,
  ) => showDialog<void>(
    context: context,
    builder: (_) => TrendPointDetailDialog(
      title: '收支趋势 · ${point.period.label}',
      periodRange:
          '${formatDate(point.period.startDate, pattern: preferences.dateFormat)} 至 '
          '${formatDate(point.period.lastDate, pattern: preferences.dateFormat)}'
          '（${report.scope.timezone}；半开上界 '
          '${formatDate(point.period.endDateExclusive, pattern: preferences.dateFormat)}）',
      rows: [
        for (final metric in CashFlowTrendMetric.values)
          TrendDetailRowData(
            id: metric.name,
            label: metric.label,
            value: point.valueFor(metric),
          ),
      ],
      hidden: hidden,
      preferences: preferences,
      onDrilldown: () => context.go(
        transactionDrilldownLocation(report.drilldownQuery(point)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metric = options.cashFlowMetric;
    final points = report.points;
    final incompleteCount = points.where((point) => !point.isComplete).length;
    final selectedIncomplete = points.any(
      (point) => !point.valueFor(metric).isComplete,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ScopeSummaryCard(
          scope: report.scope,
          options: options,
          preferences: preferences,
          accounts: accounts,
          quotesUsed: report.quotesUsed,
          isComplete: report.isComplete,
          onEditScope: onEditScope,
        ),
        if (!report.isComplete) ...[
          const SizedBox(height: 12),
          TrendIncompleteNotice(
            incompletePeriods: incompleteCount,
            currencies: _unconvertedCurrencies,
          ),
        ],
        const SizedBox(height: 12),
        if (points.isEmpty)
          Card(
            key: const Key('trend-cashflow-empty'),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('当前范围没有可展示的收支趋势周期。'),
            ),
          )
        else ...[
          Card(
            key: const Key('statistics-cashflow-trend-card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '收支与现金流趋势（${options.cashFlowGranularity.label} Sum）',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '当前指标：${metric.label}${selectedIncomplete ? '（已折算部分）' : ''}。${metric.explanation}',
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '范围边界口径：内部转账双边均在所选账户范围内时从流入/流出同时剔除，仅一侧在范围内才计入边界流量。',
                  ),
                  const SizedBox(height: 8),
                  TrendBarChart(
                    keyPrefix: 'trend-cashflow',
                    data: [
                      for (final point in points)
                        TrendChartDatum(
                          periodKey: point.period.key,
                          label: point.period.label,
                          value: point.valueFor(metric).knownSubtotalMinor,
                          isComplete: point.valueFor(metric).isComplete,
                        ),
                    ],
                    targetCurrency: report.scope.targetCurrency,
                    color: theme.colorScheme.primary,
                    hidden: hidden,
                    preferences: preferences,
                    onPointTap: (index) => _showDetail(context, points[index]),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            key: const Key('statistics-cashflow-periods'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '周期明细（点击任一周期查看六项数值）',
                    style: theme.textTheme.titleMedium,
                  ),
                  const Divider(),
                  for (final point in points)
                    TrendPeriodSummaryTile(
                      key: Key('trend-cashflow-row-${point.period.key}'),
                      label: point.period.label,
                      metricLabel: metric.label,
                      value: point.valueFor(metric),
                      hidden: hidden,
                      preferences: preferences,
                      onTap: () => _showDetail(context, point),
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

class _AssetTrendView extends StatelessWidget {
  const _AssetTrendView({
    required this.report,
    required this.options,
    required this.preferences,
    required this.hidden,
    required this.accounts,
    required this.onEditScope,
  });

  final AssetTrendReport report;
  final StatisticsOptions options;
  final LocalPreferences preferences;
  final bool hidden;
  final List<Account> accounts;
  final VoidCallback onEditScope;

  Set<String> get _unconvertedCurrencies {
    final currencies = <String>{};
    for (final point in report.points) {
      for (final value in [point.assets, point.liabilities, point.netAssets]) {
        for (final item in value.unconverted) {
          currencies.add(item.currency);
        }
      }
    }
    return currencies;
  }

  Future<void> _showDetail(
    BuildContext context,
    AssetTrendPoint point,
  ) => showDialog<void>(
    context: context,
    builder: (_) => TrendPointDetailDialog(
      title: '资产趋势 · ${point.period.label}',
      periodRange:
          '期末 ${formatDate(point.period.lastDate, pattern: preferences.dateFormat)}'
          '（${report.scope.timezone}；周期 '
          '${formatDate(point.period.startDate, pattern: preferences.dateFormat)} 至 '
          '${formatDate(point.period.endDateExclusive, pattern: preferences.dateFormat)}）',
      rows: [
        for (final metric in AssetTrendMetric.values)
          TrendDetailRowData(
            id: metric.name,
            label: metric.label,
            value: point.valueFor(metric),
          ),
      ],
      hidden: hidden,
      preferences: preferences,
      extra: TrendAccountBalancesView(
        accounts: point.accounts,
        hidden: hidden,
        preferences: preferences,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metric = options.assetMetric;
    final points = report.points;
    final incompleteCount = points.where((point) => !point.isComplete).length;
    final selectedIncomplete = points.any(
      (point) => !point.valueFor(metric).isComplete,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ScopeSummaryCard(
          scope: report.scope,
          options: options,
          preferences: preferences,
          accounts: accounts,
          quotesUsed: report.quotesUsed,
          isComplete: report.isComplete,
          onEditScope: onEditScope,
        ),
        if (!report.isComplete) ...[
          const SizedBox(height: 12),
          TrendIncompleteNotice(
            incompletePeriods: incompleteCount,
            currencies: _unconvertedCurrencies,
          ),
        ],
        const SizedBox(height: 12),
        if (points.isEmpty)
          Card(
            key: const Key('trend-asset-empty'),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('当前范围没有可展示的资产趋势周期。'),
            ),
          )
        else ...[
          Card(
            key: const Key('statistics-asset-trend-card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '资产 / 负债 / 净资产趋势（${options.assetGranularity.label} Last）',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '当前指标：${metric.label}${selectedIncomplete ? '（已折算部分）' : ''}。',
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '全部历史存活流水（含期初、收支、转账双侧）按账户用 BigInt 重建日终余额后折算；周期严格取期末 Last，绝不将多日余额相加，空白周期延续前值。资产按 nature=asset 汇总，负债按 nature=liability 有符号求和后取反，净资产 = 资产 − 负债。',
                  ),
                  const SizedBox(height: 8),
                  TrendBarChart(
                    keyPrefix: 'trend-asset',
                    data: [
                      for (final point in points)
                        TrendChartDatum(
                          periodKey: point.period.key,
                          label: point.period.label,
                          value: point.valueFor(metric).knownSubtotalMinor,
                          isComplete: point.valueFor(metric).isComplete,
                        ),
                    ],
                    targetCurrency: report.scope.targetCurrency,
                    color: theme.colorScheme.tertiary,
                    hidden: hidden,
                    preferences: preferences,
                    onPointTap: (index) => _showDetail(context, points[index]),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            key: const Key('statistics-asset-periods'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '周期明细（点击查看资产、负债、净资产与账户余额）',
                    style: theme.textTheme.titleMedium,
                  ),
                  const Divider(),
                  for (final point in points)
                    TrendPeriodSummaryTile(
                      key: Key('trend-asset-row-${point.period.key}'),
                      label: point.period.label,
                      metricLabel: metric.label,
                      value: point.valueFor(metric),
                      hidden: hidden,
                      preferences: preferences,
                      onTap: () => _showDetail(context, point),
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
