import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';

class AccountsPage extends ConsumerStatefulWidget {
  const AccountsPage({super.key});
  @override
  ConsumerState<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<AccountsPage> {
  bool _showHidden = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('账户')),
    body: asyncContent(ref.watch(settingsProvider), (settings) {
      final preferences = LocalPreferences(settings);
      return asyncContent(ref.watch(accountsProvider), (accounts) {
        final visible = accounts
            .where((row) => _showHidden || !row.account.details.isHidden)
            .toList();
        return PageList(
          children: [
            FilledButton.icon(
              key: const Key('new-account'),
              onPressed: () => context.push('/accounts/new'),
              icon: const Icon(Icons.add),
              label: const Text('新建账户'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('显示隐藏账户'),
              value: _showHidden,
              onChanged: (value) => setState(() => _showHidden = value),
            ),
            if (visible.isEmpty) const Text('暂无可见账户，可以先创建一个。'),
            for (final row in visible)
              Card(
                child: ListTile(
                  key: Key('account-${row.account.id}'),
                  title: Text(row.account.details.name),
                  subtitle: Text(
                    '${row.account.details.nature == AccountNature.asset ? '资产' : '负债'}${row.account.details.isHidden ? ' · 已隐藏' : ''} · ${row.account.details.currencyCode} ${visibleMinor(BigInt.from(row.projection.balanceMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/accounts/${row.account.id}'),
                ),
              ),
          ],
        );
      });
    }),
  );
}
