import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/statistics.dart';
import '../../shared/feedback.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/valued_amount_view.dart';
import '../transactions/transaction_query_route.dart';
import 'statistics_controller.dart';
import 'statistics_widgets.dart';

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
            return PageList(
              children: [
                Text('基础统计', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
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
                asyncContent(ref.watch(statisticsReportProvider), (report) {
                  return _ReportView(
                    report: report,
                    options: options,
                    preferences: preferences,
                    hidden: hidden,
                    accounts: accounts,
                    categories: categories,
                    onEditScope: () => _editScope(report, accounts, categories),
                  );
                }),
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
    GroupedReport report,
    List<Account> accounts,
    List<Category> categories,
  ) async {
    final result = await showDialog<StatisticsScopeResult>(
      context: context,
      builder: (_) => StatisticsScopeDialog(
        accounts: accounts,
        categories: categories,
        initialAccountIds: report.scope.accountIds,
        initialExcludedCategoryIds: report.scope.excludedCategoryIds,
      ),
    );
    if (result == null || !mounted) return;
    final controller = ref.read(statisticsOptionsProvider.notifier);
    if (result.resetToDefault) {
      controller.useSavedScope();
      return;
    }
    final accountChanged = !_sameSet(
      result.accountIds,
      report.scope.accountIds,
    );
    final excludedChanged = !_sameSet(
      result.excludedCategoryIds,
      report.scope.excludedCategoryIds,
    );
    if (accountChanged) controller.setAccounts(result.accountIds);
    if (excludedChanged) {
      controller.setExcludedCategories(result.excludedCategoryIds);
    }
  }

  bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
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
    final quoteDates =
        report.netTotal.quotesUsed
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
        report.netTotal.quotesUsed.map((quote) => quote.source).toSet().toList()
          ..sort();
    final accountNames = [
      for (final account in accounts)
        if (scope.accountIds.contains(account.id)) account.details.name,
    ];
    final accountSummary = scope.accountIds.isEmpty
        ? '明确未选择任何账户（不回退全选）'
        : '${accountNames.length <= 4 ? accountNames.join('、') : '${accountNames.take(4).join('、')} 等'}（${scope.accountIds.length} 个账户）';
    final scopeMode =
        options.accountIds == null && options.excludedCategoryIds == null
        ? '使用偏好中的默认范围'
        : '已手动覆盖范围（仅本次浏览）';
    final rangeStart = formatDate(
      scope.startDate,
      pattern: preferences.dateFormat,
    );
    final rangeEnd = formatDate(
      previousDate(scope.endDateExclusive),
      pattern: preferences.dateFormat,
    );
    final missingGroups = unconvertedCurrencyGroups(report.netTotal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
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
                Text(
                  '分类排除：${scope.excludedCategoryIds.length} 项（含一级分类展开后的二级 ID）',
                ),
                Text('范围来源：$scopeMode'),
                const SizedBox(height: 8),
                Text('目标币种：${scope.targetCurrency}'),
                Text(
                  '所用报价日期：${quoteDates.isEmpty ? (report.isComplete ? '未使用报价（本币或零金额无需折算）' : '尚无可用本地报价') : quoteDates.join('、')}${quoteSources.isEmpty ? '' : '（来源：${quoteSources.join('、')}）'}',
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
                      label: const Text('调整账户与分类排除'),
                    ),
                    if (options.accountIds != null ||
                        options.excludedCategoryIds != null)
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
