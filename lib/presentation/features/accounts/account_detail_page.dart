import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/valuation.dart';
import '../../../domain/services/account_hierarchy_service.dart';
import '../../../domain/value_objects/credit_card.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/valued_amount_view.dart';
import '../transactions/transaction_query_route.dart';
import '../transactions/transactions_page.dart';
import 'account_widgets.dart';

class AccountDetailPage extends ConsumerWidget {
  const AccountDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('账户详情')),
    body: asyncContent(ref.watch(settingsProvider), (settings) {
      final preferences = LocalPreferences(settings);
      return asyncContent(ref.watch(accountHierarchyProvider), (hierarchy) {
        final account = hierarchy.byId(id);
        if (account == null) {
          return const PageList(children: [Text('账户不存在或已删除。')]);
        }
        if (account.isGroup) {
          return asyncContent(ref.watch(accountValuationProvider), (quotes) {
            return _groupDetail(
              context,
              ref,
              account,
              hierarchy,
              quotes,
              preferences,
            );
          });
        }
        return _leafDetail(context, ref, account, hierarchy, preferences);
      });
    }),
  );

  Widget _leafDetail(
    BuildContext context,
    WidgetRef ref,
    Account account,
    AccountHierarchy hierarchy,
    LocalPreferences preferences,
  ) {
    final projection = hierarchy.projectionOf(account.id);
    if (projection == null) {
      return const PageList(children: [Text('叶子账户缺少余额投影，请先执行完整性检查。')]);
    }
    final nowMs = ref.read(clockProvider).nowMs;
    final unreconciled = ref
        .watch(unreconciledCountProvider(account.id))
        .asData
        ?.value;
    final parent = hierarchy.parentOf(account);
    final effectivelyHidden = hierarchy.isEffectivelyHidden(account);
    final statementDay = account.details.statementDay;
    final cycle = statementDay == null
        ? null
        : currentCreditCardStatementCycleAt(
            nowMs: nowMs,
            timezone: preferences.timezone,
            statementDay: statementDay,
          );
    return TransactionFeedView(
      accountId: account.id,
      preferences: preferences,
      header: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AppearanceIconBadge(
              key: Key('account-detail-badge-${account.id}'),
              iconKey: account.details.iconKey,
              colorArgb: account.details.colorArgb,
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                account.details.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        Text(
          '原币余额：${account.details.currencyCode} '
          '${visibleMinor(BigInt.from(projection.balanceMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
        ),
        Text(
          '${accountNatureLabel(account.details.nature)} · '
          '${accountTypeLabel(account.details.accountType)}'
          '${effectivelyHidden ? ' · 当前不可见（自身或父级隐藏）' : ''}'
          '${account.details.includeInStatistics ? '' : ' · 不计入统计'}',
        ),
        if (parent != null)
          Card(
            key: Key('account-parent-${parent.id}'),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text('所属组合账户：${parent.details.name}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/accounts/${parent.id}'),
            ),
          ),
        if (account.details.note.isNotEmpty) Text('备注：${account.details.note}'),
        if (account.details.accountType == AccountType.creditCard)
          CreditCardLimitView(
            account: account,
            balanceMinor: projection.balanceMinor,
            hideAmounts: preferences.hideAmounts,
            grouping: preferences.useGrouping,
            timezone: preferences.timezone,
            nowMs: nowMs,
          ),
        if (account.details.accountType == AccountType.creditCard)
          Card(
            key: Key('credit-statement-actions-${account.id}'),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    cycle == null
                        ? '尚未设置账单日；编辑信用卡时可设置 1～31 日。'
                        : '本期账单区间：${cycle.startInclusive} 至 ${cycle.endExclusive.previous}（${preferences.timezone}，半开结束 ${cycle.endExclusive}）',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        key: const Key('credit-current-cycle-transactions'),
                        onPressed: cycle == null
                            ? null
                            : () => context.go(
                                transactionDrilldownLocation(
                                  TransactionQuery(
                                    timezone: preferences.timezone,
                                    startDate: cycle.startInclusive,
                                    endDateExclusive: cycle.endExclusive,
                                    accountIds: {account.id},
                                  ),
                                ),
                              ),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('查看本期账单交易'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('credit-current-cycle-reconciliation'),
                        onPressed: () => context.push(
                          '/accounts/${account.id}/reconciliation',
                        ),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('进入对账单'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Card(
          key: Key('account-reconciliation-${account.id}'),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('对账单与对账进度'),
            subtitle: Text(
              '未对账 ${unreconciled ?? '…'} 笔 · '
              '${account.reconciledUntilAt == null ? '尚未对账' : '最近对账 ${formatLocalDateTime(account.reconciledUntilAt!, preferences.timezone, dateFormat: preferences.dateFormat)}'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/accounts/${account.id}/reconciliation'),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('account-migrate-transactions'),
              onPressed: () => context.push('/accounts/${account.id}/migrate'),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('迁移交易'),
            ),
            OutlinedButton.icon(
              key: const Key('account-clear-transactions'),
              onPressed: () => context.push('/accounts/${account.id}/clear'),
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('清理交易'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              key: const Key('edit-account'),
              onPressed: () => context.push('/accounts/${account.id}/edit'),
              child: const Text('编辑账户'),
            ),
            if (!effectivelyHidden)
              FilledButton(
                key: const Key('account-new-transaction'),
                onPressed: () =>
                    context.push('/transactions/new?accountId=${account.id}'),
                child: const Text('在此账户记一笔'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _groupDetail(
    BuildContext context,
    WidgetRef ref,
    Account group,
    AccountHierarchy hierarchy,
    ValuationSnapshot quotes,
    LocalPreferences preferences,
  ) {
    final children = hierarchy.childrenOf(group.id);
    final summary = summarizeAccountGroupBalance(
      hierarchy: hierarchy,
      group: group,
      valuation: ref.read(valuationServiceProvider),
      quotes: quotes,
    );
    final originalText = summary.byOriginalCurrency.entries.isEmpty
        ? '暂无子账户余额'
        : summary.byOriginalCurrency.entries
              .map(
                (entry) =>
                    '${entry.key} ${visibleMinor(entry.value, hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
              )
              .join(' · ');
    final missingText = unconvertedSummaryText(
      summary.valued,
      hidden: preferences.hideAmounts,
      grouping: preferences.useGrouping,
    );
    return PageList(
      children: [
        Row(
          children: [
            AppearanceIconBadge(
              key: Key('account-detail-badge-${group.id}'),
              iconKey: group.details.iconKey,
              colorArgb: group.details.colorArgb,
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${group.details.name} · 组合账户',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        Text(
          '${accountNatureLabel(group.details.nature)} · '
          '${accountTypeLabel(group.details.accountType)}'
          '${group.details.isHidden ? ' · 已隐藏' : ''}'
          '${group.details.includeInStatistics ? '' : ' · 父级默认不计统计'}',
        ),
        const Text(
          '父账户不设币种、期初余额、账单日、信用额度或独立余额投影；以下汇总来自由全部存活子账户，统计参与仍按各子账户独立标记。',
        ),
        if (group.details.note.isNotEmpty) Text('备注：${group.details.note}'),
        Card(
          key: Key('group-balance-summary-${group.id}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '组合余额（折算目标币：${summary.valued.targetCurrency}）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${summary.valued.targetCurrency} ${visibleMinor(summary.valued.knownSubtotalMinor, hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}'
                  '${summary.valued.isComplete ? '' : '（已折算部分）'}',
                  key: const Key('group-balance-total'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text('原币单列：$originalText'),
                if (!summary.valued.isComplete)
                  Text(
                    '缺报价未折算：$missingText',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Text(
                  '存活子账户 ${summary.liveChildCount} 个，其中 ${summary.statisticsChildCount} 个默认计入统计。'
                  '父级隐藏不会改写子账户隐藏或统计字段。',
                ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              key: const Key('account-group-combined-feed'),
              onPressed: children.isEmpty
                  ? null
                  : () => context.go(
                      transactionDrilldownLocation(
                        TransactionQuery(
                          timezone: preferences.timezone,
                          accountIds: {for (final child in children) child.id},
                        ),
                      ),
                    ),
              icon: const Icon(Icons.merge_type),
              label: Text('查看全部子账户合并流水（${children.length}）'),
            ),
            OutlinedButton.icon(
              key: const Key('account-group-manage'),
              onPressed: () => context.push('/accounts/${group.id}/edit'),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('管理子账户'),
            ),
          ],
        ),
        const Divider(),
        Text('存活子账户', style: Theme.of(context).textTheme.titleMedium),
        if (children.isEmpty) const Text('当前没有存活子账户；可在“管理子账户”中添加，或删除组合账户。'),
        for (final child in children) ...[
          Card(
            key: Key('group-child-${child.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  leading: AppearanceIconBadge(
                    iconKey: child.details.iconKey,
                    colorArgb: child.details.colorArgb,
                    size: 20,
                  ),
                  title: Text(child.details.name),
                  subtitle: Text(
                    '${accountTypeLabel(child.details.accountType)} · '
                    '${child.details.currencyCode} '
                    '${visibleMinor(BigInt.from(hierarchy.projectionOf(child.id)?.balanceMinor ?? 0), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}'
                    '${hierarchy.isEffectivelyHidden(child) ? ' · 当前不可见' : ''}'
                    '${child.details.includeInStatistics ? '' : ' · 不计入统计'}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/accounts/${child.id}'),
                ),
                if (child.details.accountType == AccountType.creditCard)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: CreditCardLimitView(
                      account: child,
                      balanceMinor:
                          hierarchy.projectionOf(child.id)?.balanceMinor ?? 0,
                      hideAmounts: preferences.hideAmounts,
                      grouping: preferences.useGrouping,
                      timezone: preferences.timezone,
                      nowMs: ref.read(clockProvider).nowMs,
                      compact: true,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
