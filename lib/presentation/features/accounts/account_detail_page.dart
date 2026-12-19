import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../transactions/transactions_page.dart';

class AccountDetailPage extends ConsumerWidget {
  const AccountDetailPage({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('账户流水')),
    body: asyncContent(ref.watch(accountEditorProvider(id)), (snapshot) {
      if (snapshot == null) return const PageList(children: [Text('账户不存在。')]);
      return asyncContent(ref.watch(accountsProvider), (rows) {
        final row = rows.where((r) => r.account.id == id).firstOrNull;
        if (row == null) return const PageList(children: [Text('该账户已删除。')]);
        final preferences = LocalPreferences(
          ref.watch(settingsProvider).asData?.value ?? [],
        );
        final unreconciled = ref
            .watch(unreconciledCountProvider(id))
            .asData
            ?.value;
        final a = row.account;
        return TransactionFeedView(
          accountId: id,
          preferences: preferences,
          header: [
            Row(
              children: [
                AppearanceIconBadge(
                  key: Key('account-detail-badge-${a.id}'),
                  iconKey: a.details.iconKey,
                  colorArgb: a.details.colorArgb,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    a.details.name,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            Text(
              '原币余额：${a.details.currencyCode} ${visibleMinor(BigInt.from(row.projection.balanceMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
            ),
            Text(
              '类型：${a.details.accountType.name} · ${a.details.nature.name}${a.details.isHidden ? ' · 已隐藏' : ''}',
            ),
            Text('备注：${a.details.note}'),
            Card(
              key: Key('account-reconciliation-${a.id}'),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text('对账单与对账进度'),
                subtitle: Text(
                  '未对账 ${unreconciled ?? '…'} 笔 · '
                  '${a.reconciledUntilAt == null ? '尚未对账' : '最近对账 ${formatLocalDateTime(a.reconciledUntilAt!, preferences.timezone, dateFormat: preferences.dateFormat)}'}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/accounts/$id/reconciliation'),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('account-migrate-transactions'),
                  onPressed: () => context.push('/accounts/$id/migrate'),
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('迁移交易'),
                ),
                OutlinedButton.icon(
                  key: const Key('account-clear-transactions'),
                  onPressed: () => context.push('/accounts/$id/clear'),
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('清理交易'),
                ),
              ],
            ),
            TextButton(
              onPressed: () => context.push('/accounts/$id/edit'),
              child: const Text('编辑账户'),
            ),
            if (!a.details.isHidden)
              FilledButton(
                key: const Key('account-new-transaction'),
                onPressed: () =>
                    context.push('/transactions/new?accountId=$id'),
                child: const Text('在此账户记一笔'),
              ),
          ],
        );
      });
    }),
  );
}
