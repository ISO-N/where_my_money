import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/appearance_catalog.dart';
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
  bool _reordering = false;
  Object? _error;

  Future<void> _moveAccount({
    required List<AccountWithBalance> all,
    required List<AccountWithBalance> visible,
    required AccountWithBalance row,
    required int offset,
  }) async {
    if (_reordering) return;
    final visibleIndex = visible.indexWhere(
      (candidate) => candidate.account.id == row.account.id,
    );
    final targetVisibleIndex = visibleIndex + offset;
    if (visibleIndex < 0 ||
        targetVisibleIndex < 0 ||
        targetVisibleIndex >= visible.length) {
      return;
    }
    final targetId = visible[targetVisibleIndex].account.id;
    final ordered = [...all];
    final from = ordered.indexWhere(
      (candidate) => candidate.account.id == row.account.id,
    );
    final to = ordered.indexWhere(
      (candidate) => candidate.account.id == targetId,
    );
    if (from < 0 || to < 0) return;
    final moved = ordered[from];
    ordered[from] = ordered[to];
    ordered[to] = moved;
    setState(() {
      _reordering = true;
      _error = null;
    });
    final ok = await ref
        .read(accountControllerProvider.notifier)
        .reorderAccounts([for (final item in ordered) item.account]);
    if (!mounted) return;
    setState(() {
      _reordering = false;
      _error = ok ? null : ref.read(accountControllerProvider).error;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('账户')),
    body: asyncContent(ref.watch(settingsProvider), (settings) {
      final preferences = LocalPreferences(settings);
      return asyncContent(ref.watch(accountsProvider), (accounts) {
        final visible = accounts
            .where((row) => _showHidden || !row.account.details.isHidden)
            .toList();
        final commandState = ref.watch(accountControllerProvider);
        final busy = _reordering || commandState.busy;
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
            if (_error != null) ErrorNotice(_error!),
            for (var index = 0; index < visible.length; index++)
              Card(
                child: Column(
                  children: [
                    ListTile(
                      key: Key('account-${visible[index].account.id}'),
                      leading: AppearanceIconBadge(
                        key: Key('account-badge-${visible[index].account.id}'),
                        iconKey: visible[index].account.details.iconKey,
                        colorArgb: visible[index].account.details.colorArgb,
                      ),
                      title: Text(visible[index].account.details.name),
                      subtitle: Text(
                        '${visible[index].account.details.nature == AccountNature.asset ? '资产' : '负债'}${visible[index].account.details.isHidden ? ' · 已隐藏' : ''} · ${visible[index].account.details.currencyCode} ${visibleMinor(BigInt.from(visible[index].projection.balanceMinor), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push(
                        '/accounts/${visible[index].account.id}',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 4,
                        children: [
                          TextButton.icon(
                            key: Key(
                              'account-move-up-${visible[index].account.id}',
                            ),
                            onPressed: busy || index == 0
                                ? null
                                : () => _moveAccount(
                                    all: accounts,
                                    visible: visible,
                                    row: visible[index],
                                    offset: -1,
                                  ),
                            icon: const Icon(Icons.arrow_upward, size: 18),
                            label: const Text('上移'),
                          ),
                          TextButton.icon(
                            key: Key(
                              'account-move-down-${visible[index].account.id}',
                            ),
                            onPressed: busy || index == visible.length - 1
                                ? null
                                : () => _moveAccount(
                                    all: accounts,
                                    visible: visible,
                                    row: visible[index],
                                    offset: 1,
                                  ),
                            icon: const Icon(Icons.arrow_downward, size: 18),
                            label: const Text('下移'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      });
    }),
  );
}
