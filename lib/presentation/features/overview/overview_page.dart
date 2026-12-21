import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/overview_layout.dart';
import '../../../domain/entities/statistics.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/valued_amount_view.dart';
import '../transactions/transaction_widgets.dart';

class OverviewPage extends ConsumerStatefulWidget {
  const OverviewPage({super.key});

  @override
  ConsumerState<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<OverviewPage> {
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
        title: const Text('总览'),
        actions: [
          IconButton(
            key: const Key('overview-layout-entry'),
            tooltip: '总览布局',
            onPressed: () => context.push('/settings/overview-layout'),
            icon: const Icon(Icons.dashboard_customize_outlined),
          ),
          if (preferences?.hideAmounts == true)
            IconButton(
              key: const Key('overview-toggle-amounts'),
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
      body: asyncContent(ref.watch(settingsProvider), (rows) {
        final preferences = LocalPreferences(rows);
        final hidden = preferences.hideAmounts && !_revealed;
        return asyncContent(ref.watch(overviewProvider), (overview) {
          final theme = Theme.of(context);
          final scope = overview.scope;
          final quoteDates =
              overview.quotesUsed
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
              overview.quotesUsed.map((quote) => quote.source).toSet().toList()
                ..sort();
          final accountSummary = _accountScopeSummary(overview);
          final categories = <String, Category>{
            for (final category
                in ref.watch(categoriesProvider).asData?.value ?? [])
              category.id: category,
          };
          final accounts = <String, Account>{
            for (final row in ref.watch(accountsProvider).asData?.value ?? [])
              row.account.id: row.account,
          };
          final children = <Widget>[
            Text('账本总览', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('统计范围：$accountSummary'),
            Text('目标币种：${scope.targetCurrency} · 账本时区：${scope.timezone}'),
            Text(
              '所用报价日期：${quoteDates.isEmpty ? (overview.isComplete ? '未使用报价（本币或零金额无需折算）' : '尚无可用本地报价') : quoteDates.join('、')}${quoteSources.isEmpty ? '' : '（来源：${quoteSources.join('、')}）'}',
            ),
            const SizedBox(height: 6),
            Text(
              '当前资产包含全部已入账交易（含未来日期）；净资产按“总资产 − 总负债”复用同一报价快照。',
              style: theme.textTheme.bodySmall,
            ),
            if (!overview.isComplete) ...[
              const SizedBox(height: 12),
              Card(
                key: const Key('overview-incomplete-warning'),
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '存在未折算金额',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '下方指标仅显示「已折算部分」，未折算原币分组单独列出，不代表完整总额。',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        key: const Key('overview-complete-rates'),
                        onPressed: () =>
                            context.push('/settings/exchange-rates'),
                        icon: const Icon(Icons.currency_exchange),
                        label: const Text('补录缺失报价'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ];

          final layout = preferences.overviewLayout;
          for (final card in layout.cards.where((card) => card.visible)) {
            final block = switch (card.id) {
              OverviewCardId.assets => _assetsCard(
                theme,
                overview,
                preferences,
                hidden,
              ),
              OverviewCardId.month => _monthCard(
                theme,
                overview,
                preferences,
                hidden,
              ),
              OverviewCardId.quickActions => _quickActions(theme),
              OverviewCardId.recentTransactions => _recentTransactions(
                theme,
                overview,
                preferences,
                hidden,
                categories,
                accounts,
              ),
              OverviewCardId.quotes => _quotesCard(
                theme,
                overview,
                preferences,
                quoteDates,
                quoteSources,
              ),
            };
            if (block.isNotEmpty) {
              children.add(const SizedBox(height: 16));
              children.addAll(block);
            }
          }
          return PageList(children: children);
        });
      }),
    );
  }

  List<Widget> _assetsCard(
    ThemeData theme,
    OverviewSnapshot overview,
    LocalPreferences preferences,
    bool hidden,
  ) => [
    Card(
      key: const Key('overview-assets-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValuedAmountView(
              key: const Key('overview-net-assets'),
              label: '净资产',
              value: overview.assets.netAssets,
              hidden: hidden,
              grouping: preferences.useGrouping,
              emphasize: true,
            ),
            const Divider(height: 28),
            ValuedAmountView(
              key: const Key('overview-assets'),
              label: '总资产',
              value: overview.assets.assets,
              hidden: hidden,
              grouping: preferences.useGrouping,
            ),
            const Divider(height: 28),
            ValuedAmountView(
              key: const Key('overview-liabilities'),
              label: '总负债',
              value: overview.assets.liabilities,
              hidden: hidden,
              grouping: preferences.useGrouping,
            ),
            const SizedBox(height: 10),
            Text(
              '负债按各负债账户原币余额取反汇总，不使用绝对值；正余额会显示为负负债（例如信用卡溢缴款）。',
              key: const Key('overview-liability-note'),
              style: theme.textTheme.bodySmall,
            ),
            if (overview.assets.liabilities.knownSubtotalMinor <
                BigInt.zero) ...[
              const SizedBox(height: 6),
              Text(
                '当前为负负债：通常表示信用卡溢缴款或多还款，净资产按“资产 − 负债”正确增加。',
                key: const Key('overview-negative-liability'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  ];

  List<Widget> _monthCard(
    ThemeData theme,
    OverviewSnapshot overview,
    LocalPreferences preferences,
    bool hidden,
  ) {
    final scope = overview.scope;
    final monthStart = formatDate(
      scope.startDate,
      pattern: preferences.dateFormat,
    );
    final monthEnd = formatDate(
      previousDate(scope.endDateExclusive),
      pattern: preferences.dateFormat,
    );
    return [
      Card(
        key: const Key('overview-month-card'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('本月已入账（含本月未来日期）', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                '当地月份：$monthStart 至 $monthEnd（${scope.timezone}）；按完整当地月界统计已保存入账事实。',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              ValuedAmountView(
                key: const Key('overview-month-income'),
                label: '本月收入',
                value: overview.month.income,
                hidden: hidden,
                grouping: preferences.useGrouping,
              ),
              const Divider(height: 28),
              ValuedAmountView(
                key: const Key('overview-month-expense'),
                label: '本月支出',
                value: overview.month.expense,
                hidden: hidden,
                grouping: preferences.useGrouping,
              ),
              const Divider(height: 28),
              ValuedAmountView(
                key: const Key('overview-month-balance'),
                label: '本月结余（收入 − 支出）',
                value: overview.month.balance,
                hidden: hidden,
                grouping: preferences.useGrouping,
                emphasize: true,
              ),
              if (!overview.month.isComplete) ...[
                const SizedBox(height: 8),
                Text(
                  '收入或支出缺报价时，结余仅代表已折算部分。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _quickActions(ThemeData theme) => [
    Text(
      '快捷记账',
      key: const Key('overview-quick-actions'),
      style: theme.textTheme.titleLarge,
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          key: const Key('overview-new-transaction'),
          onPressed: () => context.push('/transactions/new'),
          icon: const Icon(Icons.add),
          label: const Text('记一笔'),
        ),
        OutlinedButton(
          key: const Key('overview-new-income'),
          onPressed: () => context.push('/transactions/new?kind=income'),
          child: const Text('记收入'),
        ),
        OutlinedButton(
          key: const Key('overview-new-expense'),
          onPressed: () => context.push('/transactions/new?kind=expense'),
          child: const Text('记支出'),
        ),
        OutlinedButton(
          key: const Key('overview-new-transfer'),
          onPressed: () => context.push('/transactions/new?kind=transfer'),
          child: const Text('记转账'),
        ),
      ],
    ),
  ];

  List<Widget> _recentTransactions(
    ThemeData theme,
    OverviewSnapshot overview,
    LocalPreferences preferences,
    bool hidden,
    Map<String, Category> categories,
    Map<String, Account> accounts,
  ) => [
    Text('近期账单', style: theme.textTheme.titleLarge),
    const SizedBox(height: 8),
    if (overview.recentTransactions.isEmpty)
      const Text('当前统计范围内暂无账单。')
    else
      for (final transaction in overview.recentTransactions)
        TransactionTile(
          transaction: transaction,
          timezone: preferences.timezone,
          hideAmounts: hidden,
          revealAmounts: _revealed,
          dateFormat: preferences.dateFormat,
          useGrouping: preferences.useGrouping,
          category: categories[transaction.details.categoryId],
          account: accounts[transaction.details.accountId],
        ),
  ];

  List<Widget> _quotesCard(
    ThemeData theme,
    OverviewSnapshot overview,
    LocalPreferences preferences,
    List<String> quoteDates,
    List<String> quoteSources,
  ) => [
    Card(
      key: const Key('overview-quotes-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('报价与统计', style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              '固定估值时点：${formatLocalDateTime(overview.scope.valuationAsOf, preferences.timezone, dateFormat: preferences.dateFormat, includeSeconds: false)}',
            ),
            Text(
              quoteDates.isEmpty
                  ? '当前估值未使用本地报价。'
                  : '报价日期：${quoteDates.join('、')}${quoteSources.isEmpty ? '' : '（来源：${quoteSources.join('、')}）'}',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('overview-manage-rates'),
                  onPressed: () => context.push('/settings/exchange-rates'),
                  icon: const Icon(Icons.currency_exchange),
                  label: const Text('管理手工报价'),
                ),
                OutlinedButton.icon(
                  key: const Key('overview-open-statistics'),
                  onPressed: () => context.go('/statistics'),
                  icon: const Icon(Icons.bar_chart),
                  label: const Text('查看统计趋势'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  ];

  String _accountScopeSummary(OverviewSnapshot overview) {
    final scope = overview.scope;
    if (scope.accountIds.isEmpty) {
      return '未选择账户（明确无匹配范围，不回退全选）';
    }
    final names = overview.assets.accounts
        .map((item) => item.account.details.name)
        .toList();
    final visibleNames = names.length <= 4
        ? names.join('、')
        : '${names.take(4).join('、')} 等';
    final notes = <String>[
      scope.usesDefaultAccounts ? '默认范围' : '显式范围',
      if (scope.hiddenAccountIds.isNotEmpty)
        '含 ${scope.hiddenAccountIds.length} 个隐藏账户',
      if (scope.excludedCategoryIds.isNotEmpty)
        '已排除 ${scope.excludedCategoryIds.length} 个分类',
      if (scope.unavailableAccountIds.isNotEmpty)
        '${scope.unavailableAccountIds.length} 个失效选择已忽略',
    ];
    return '$visibleNames（${scope.accountIds.length} 个账户，${notes.join('，')}）';
  }
}
