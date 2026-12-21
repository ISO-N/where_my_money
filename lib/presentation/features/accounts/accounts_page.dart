import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/valuation.dart';
import '../../../domain/services/account_hierarchy_service.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/valued_amount_view.dart';
import 'account_widgets.dart';

class AccountsPage extends ConsumerStatefulWidget {
  const AccountsPage({super.key});
  @override
  ConsumerState<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<AccountsPage> {
  bool _showHidden = false;
  bool _reordering = false;
  final _collapsedGroups = <String>{};
  Object? _error;

  Future<void> _moveAccount({
    required Account row,
    required List<Account> allSiblings,
    required List<Account> visibleSiblings,
    required int offset,
  }) async {
    if (_reordering) return;
    final visibleIndex = visibleSiblings.indexWhere(
      (candidate) => candidate.id == row.id,
    );
    final targetVisibleIndex = visibleIndex + offset;
    if (visibleIndex < 0 ||
        targetVisibleIndex < 0 ||
        targetVisibleIndex >= visibleSiblings.length) {
      return;
    }
    final targetId = visibleSiblings[targetVisibleIndex].id;
    final ordered = [...allSiblings];
    final from = ordered.indexWhere((candidate) => candidate.id == row.id);
    final to = ordered.indexWhere((candidate) => candidate.id == targetId);
    if (from < 0 || to < 0) return;
    final moved = ordered.removeAt(from);
    ordered.insert(to, moved);
    setState(() {
      _reordering = true;
      _error = null;
    });
    final ok = await ref
        .read(accountControllerProvider.notifier)
        .reorderAccounts(ordered);
    if (!mounted) return;
    setState(() {
      _reordering = false;
      _error = ok ? null : ref.read(accountControllerProvider).error;
    });
  }

  void _toggleGroup(String id) => setState(() {
    if (!_collapsedGroups.add(id)) _collapsedGroups.remove(id);
  });

  @override
  Widget build(BuildContext context) {
    ref.watch(accountsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('账户')),
      body: asyncContent(ref.watch(settingsProvider), (settings) {
        final preferences = LocalPreferences(settings);
        return asyncContent(ref.watch(accountHierarchyProvider), (hierarchy) {
          return asyncContent(ref.watch(accountValuationProvider), (quotes) {
            final roots = hierarchy.roots();
            final visibleRoots = roots
                .where(
                  (account) =>
                      _showHidden || !hierarchy.isEffectivelyHidden(account),
                )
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
                  key: const Key('show-hidden-accounts'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示隐藏账户'),
                  subtitle: const Text('父级隐藏会联动隐藏其子账户的默认可见性，但不会改写子账户统计标记。'),
                  value: _showHidden,
                  onChanged: (value) => setState(() => _showHidden = value),
                ),
                if (visibleRoots.isEmpty) const Text('暂无可见账户，可以先创建一个。'),
                if (_error != null) ErrorNotice(_error!),
                if (commandState.error != null)
                  ErrorNotice(commandState.error!),
                for (var index = 0; index < visibleRoots.length; index++)
                  _rootCard(
                    context,
                    root: visibleRoots[index],
                    allRoots: roots,
                    visibleRoots: visibleRoots,
                    rootIndex: index,
                    hierarchy: hierarchy,
                    quotes: quotes,
                    preferences: preferences,
                    busy: busy,
                  ),
              ],
            );
          });
        });
      }),
    );
  }

  Widget _rootCard(
    BuildContext context, {
    required Account root,
    required List<Account> allRoots,
    required List<Account> visibleRoots,
    required int rootIndex,
    required AccountHierarchy hierarchy,
    required ValuationSnapshot quotes,
    required LocalPreferences preferences,
    required bool busy,
  }) {
    if (root.isGroup) {
      return _groupCard(
        context,
        group: root,
        allRoots: allRoots,
        visibleRoots: visibleRoots,
        rootIndex: rootIndex,
        hierarchy: hierarchy,
        quotes: quotes,
        preferences: preferences,
        busy: busy,
      );
    }
    final projection = hierarchy.projectionOf(root.id);
    return Card(
      key: Key('account-card-${root.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            key: Key('account-${root.id}'),
            leading: AppearanceIconBadge(
              key: Key('account-badge-${root.id}'),
              iconKey: root.details.iconKey,
              colorArgb: root.details.colorArgb,
            ),
            title: Text(root.details.name),
            subtitle: Text(
              '${accountNatureLabel(root.details.nature)} · '
              '${accountTypeLabel(root.details.accountType)} · '
              '${root.details.currencyCode} '
              '${visibleMinor(BigInt.from(projection?.balanceMinor ?? 0), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}'
              '${root.details.isHidden ? ' · 已隐藏' : ''}'
              '${root.details.includeInStatistics ? '' : ' · 不计入统计'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/accounts/${root.id}'),
          ),
          if (root.details.accountType == AccountType.creditCard &&
              projection != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: CreditCardLimitView(
                account: root,
                balanceMinor: projection.balanceMinor,
                hideAmounts: preferences.hideAmounts,
                grouping: preferences.useGrouping,
                timezone: preferences.timezone,
                nowMs: ref.read(clockProvider).nowMs,
                compact: true,
              ),
            ),
          _siblingActions(
            row: root,
            allSiblings: allRoots,
            visibleSiblings: visibleRoots,
            index: rootIndex,
            busy: busy,
          ),
        ],
      ),
    );
  }

  Widget _groupCard(
    BuildContext context, {
    required Account group,
    required List<Account> allRoots,
    required List<Account> visibleRoots,
    required int rootIndex,
    required AccountHierarchy hierarchy,
    required ValuationSnapshot quotes,
    required LocalPreferences preferences,
    required bool busy,
  }) {
    final allChildren = hierarchy.childrenOf(group.id);
    final visibleChildren = allChildren
        .where((child) => _showHidden || !hierarchy.isEffectivelyHidden(child))
        .toList();
    final summary = summarizeAccountGroupBalance(
      hierarchy: hierarchy,
      group: group,
      valuation: ref.read(valuationServiceProvider),
      quotes: quotes,
    );
    final collapsed = _collapsedGroups.contains(group.id);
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
    return Card(
      key: Key('account-group-card-${group.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            key: Key('account-${group.id}'),
            leading: AppearanceIconBadge(
              key: Key('account-badge-${group.id}'),
              iconKey: group.details.iconKey,
              colorArgb: group.details.colorArgb,
            ),
            title: Text('${group.details.name} · 组合账户'),
            subtitle: Text(
              '${accountNatureLabel(group.details.nature)} · '
              '${accountTypeLabel(group.details.accountType)} · '
              '${summary.liveChildCount} 个子账户 · '
              '统计参与 ${summary.statisticsChildCount}/${summary.liveChildCount}'
              '${group.details.isHidden ? ' · 已隐藏' : ''}'
              '${group.details.includeInStatistics ? '' : ' · 父级默认不计统计'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/accounts/${group.id}'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '组合折算余额（${summary.valued.targetCurrency}，估值截至 ${formatLocalDateTime(quotes.valuationAsOf, preferences.timezone, dateFormat: preferences.dateFormat)}）',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '${summary.valued.targetCurrency} ${visibleMinor(summary.valued.knownSubtotalMinor, hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}'
                  '${summary.valued.isComplete ? '' : '（已折算部分）'}',
                  key: Key('account-group-total-${group.id}'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  '原币单列：$originalText',
                  key: Key('account-group-original-${group.id}'),
                ),
                if (!summary.valued.isComplete)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '缺报价未折算：$missingText',
                      key: Key('account-group-missing-${group.id}'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const Text(
                  '父级不保存余额投影或期初；隐藏与统计参与分别保留。',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    key: Key('account-group-toggle-${group.id}'),
                    onPressed: () => _toggleGroup(group.id),
                    icon: Icon(
                      collapsed ? Icons.expand_more : Icons.expand_less,
                      size: 18,
                    ),
                    label: Text(collapsed ? '展开子账户' : '折叠子账户'),
                  ),
                  TextButton.icon(
                    key: Key('account-group-edit-${group.id}'),
                    onPressed: busy
                        ? null
                        : () => context.push('/accounts/${group.id}/edit'),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('管理子账户'),
                  ),
                  ..._siblingButtons(
                    row: group,
                    allSiblings: allRoots,
                    visibleSiblings: visibleRoots,
                    index: rootIndex,
                    busy: busy,
                  ),
                ],
              ),
            ),
          ),
          if (!collapsed)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (visibleChildren.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('当前没有可见子账户；可展开“显示隐藏账户”或管理子账户。'),
                    ),
                  for (var index = 0; index < visibleChildren.length; index++)
                    _childRow(
                      context,
                      child: visibleChildren[index],
                      allChildren: allChildren,
                      visibleChildren: visibleChildren,
                      index: index,
                      hierarchy: hierarchy,
                      preferences: preferences,
                      busy: busy,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _childRow(
    BuildContext context, {
    required Account child,
    required List<Account> allChildren,
    required List<Account> visibleChildren,
    required int index,
    required AccountHierarchy hierarchy,
    required LocalPreferences preferences,
    required bool busy,
  }) {
    final projection = hierarchy.projectionOf(child.id);
    final parentHidden =
        child.parentId != null &&
        hierarchy.byId(child.parentId!)?.details.isHidden == true;
    return Card(
      key: Key('account-child-card-${child.id}'),
      margin: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            key: Key('account-${child.id}'),
            dense: true,
            leading: AppearanceIconBadge(
              key: Key('account-badge-${child.id}'),
              iconKey: child.details.iconKey,
              colorArgb: child.details.colorArgb,
              size: 20,
            ),
            title: Text(child.details.name),
            subtitle: Text(
              '${accountTypeLabel(child.details.accountType)} · '
              '${child.details.currencyCode} '
              '${visibleMinor(BigInt.from(projection?.balanceMinor ?? 0), hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}'
              '${hierarchy.isEffectivelyHidden(child) ? ' · 已隐藏（父级联动或自身隐藏）' : ''}'
              '${child.details.isHidden && !parentHidden ? ' · 自身隐藏' : ''}'
              '${child.details.includeInStatistics ? '' : ' · 不计入统计'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/accounts/${child.id}'),
          ),
          if (child.details.accountType == AccountType.creditCard &&
              projection != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: CreditCardLimitView(
                account: child,
                balanceMinor: projection.balanceMinor,
                hideAmounts: preferences.hideAmounts,
                grouping: preferences.useGrouping,
                timezone: preferences.timezone,
                nowMs: ref.read(clockProvider).nowMs,
                compact: true,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 4, bottom: 4),
            child: _siblingActions(
              row: child,
              allSiblings: allChildren,
              visibleSiblings: visibleChildren,
              index: index,
              busy: busy,
              compact: true,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _siblingButtons({
    required Account row,
    required List<Account> allSiblings,
    required List<Account> visibleSiblings,
    required int index,
    required bool busy,
    bool compact = false,
  }) => [
    TextButton.icon(
      key: Key('account-move-up-${row.id}'),
      onPressed: busy || index == 0
          ? null
          : () => _moveAccount(
              row: row,
              allSiblings: allSiblings,
              visibleSiblings: visibleSiblings,
              offset: -1,
            ),
      icon: const Icon(Icons.arrow_upward, size: 18),
      label: compact ? const SizedBox.shrink() : const Text('上移'),
    ),
    TextButton.icon(
      key: Key('account-move-down-${row.id}'),
      onPressed: busy || index == visibleSiblings.length - 1
          ? null
          : () => _moveAccount(
              row: row,
              allSiblings: allSiblings,
              visibleSiblings: visibleSiblings,
              offset: 1,
            ),
      icon: const Icon(Icons.arrow_downward, size: 18),
      label: compact ? const SizedBox.shrink() : const Text('下移'),
    ),
  ];

  Widget _siblingActions({
    required Account row,
    required List<Account> allSiblings,
    required List<Account> visibleSiblings,
    required int index,
    required bool busy,
    bool compact = false,
  }) => Align(
    alignment: Alignment.centerRight,
    child: Wrap(
      alignment: WrapAlignment.end,
      spacing: 4,
      children: _siblingButtons(
        row: row,
        allSiblings: allSiblings,
        visibleSiblings: visibleSiblings,
        index: index,
        busy: busy,
        compact: compact,
      ),
    ),
  );
}
