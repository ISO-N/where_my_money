import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/account_type.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/custom_icons.dart';
import '../../../core/list_rows.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/widgets.dart';
import '../../plans/views/template_dependency_page.dart';
import '../../statistics/views/statistics_page.dart';
import '../view_models/accounts_view_model.dart';
import 'account_detail_page.dart';
import 'account_form_page.dart';

/// Account groups and funding accounts with balances.
class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key, required this.store, this.refreshSignal});

  final LedgerStore store;

  /// Bumped by the shell when this partition becomes visible again.
  ///
  /// The partition keeps its scroll position and group expansion state; only
  /// the data is reloaded.
  final Listenable? refreshSignal;

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  late final AccountsViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = AccountsViewModel(store: widget.store);
    widget.refreshSignal?.addListener(_onRefreshSignal);
    _viewModel.initialize();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefreshSignal);
    _viewModel.dispose();
    super.dispose();
  }

  void _onRefreshSignal() {
    if (!_viewModel.isLoading) {
      _viewModel.load();
    }
  }

  Future<void> _createAccount({int? groupId}) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            AccountFormPage(store: widget.store, initialGroupId: groupId),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _createGroup() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            AccountGroupFormPage(store: widget.store),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _editGroup(AccountGroup group) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            AccountGroupFormPage(store: widget.store, groupId: group.id),
      ),
    );
    if (changed == true) {
      await _viewModel.load();
    }
  }

  Future<void> _openAccount(Account account) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            AccountDetailPage(store: widget.store, accountId: account.id),
      ),
    );
    if (changed == true) {
      await _viewModel.load();
    }
  }

  Future<void> _openStatistics() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => StatisticsPage(store: widget.store),
      ),
    );
  }

  Future<void> _toggleGroupHidden(AccountGroup group) async {
    if (!group.hidden) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('隐藏账户组'),
          content: Text(
            '隐藏「${group.name}」后，它的资金账户会从新记账选择器中移除，'
            '历史流水和筛选仍可查看。',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('隐藏'),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        return;
      }
    }
    await _viewModel.toggleGroupHidden(group);
  }

  Future<void> _deleteGroup(AccountGroup group) async {
    final blockers = await widget.store.accounts.groupDeleteBlockers(group.id);
    final templates = await widget.store.accounts.groupTemplateDependencies(
      group.id,
    );
    if (!mounted) {
      return;
    }
    if (blockers.isNotEmpty) {
      final action = await showBlockersDialog(
        context,
        title: '无法删除账户组',
        message: '下列子账户仍被流水或模板引用，请先处理后再删除账户组。',
        blockers: blockers,
        templates: templates,
      );
      if (!mounted) {
        return;
      }
      if (action == BlockerAction.openTemplates) {
        await openTemplateDependency(
          context,
          store: widget.store,
          dependency: templates,
        );
        if (mounted) {
          await _viewModel.load();
        }
      }
      return;
    }
    final children = (await widget.store.accounts.loadAccounts())
        .where((Account account) => account.groupId == group.id)
        .toList();
    if (!mounted) {
      return;
    }
    final childNames = children.isEmpty
        ? '（无子账户）'
        : children.map((Account account) => account.name).join('、');
    final confirmed = await confirmDestructive(
      context,
      title: '删除账户组',
      message: '将删除「${group.name}」及下列空子账户：$childNames。此操作不可撤销。',
    );
    if (!confirmed) {
      return;
    }
    await widget.store.accounts.deleteGroup(group.id);
    if (mounted) {
      showMessage(context, '已删除账户组');
    }
    await _viewModel.load();
  }

  Future<void> _sortTypes(List<AccountType> order) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '账户类型排序',
          entries: <SortEntry>[
            for (final type in order)
              SortEntry(
                id: type.code,
                title: type.label,
                subtitle: type.isLiability ? '负债类' : '资产类',
              ),
          ],
          persistOrder: (List<String> ids) =>
              widget.store.accounts.reorderAccountTypes(ids),
        ),
      ),
    );
    if (saved == true) {
      await _viewModel.load();
    }
  }

  Future<void> _sortGroups(List<AccountGroup> groups) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: '账户组排序',
          entries: <SortEntry>[
            for (final group in groups)
              SortEntry(id: group.id.toString(), title: group.name),
          ],
          persistOrder: (List<String> ids) =>
              widget.store.accounts.reorderGroups(ids.map(int.parse).toList()),
        ),
      ),
    );
    if (saved == true) {
      await _viewModel.load();
    }
  }

  Future<void> _sortAccounts(List<Account> accounts, {int? groupId}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => SortableListPage(
          title: groupId == null ? '独立账户排序' : '组内账户排序',
          entries: <SortEntry>[
            for (final account in accounts)
              SortEntry(
                id: account.id.toString(),
                title: account.name,
                subtitle: account.currency.code,
              ),
          ],
          persistOrder: (List<String> ids) => widget.store.accounts
              .reorderAccounts(ids.map(int.parse).toList(), groupId: groupId),
        ),
      ),
    );
    if (saved == true) {
      await _viewModel.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('账户'),
            actions: <Widget>[
              PopupMenuButton<String>(
                onSelected: (String value) async {
                  switch (value) {
                    case 'group':
                      await _createGroup();
                    case 'types':
                      await _sortTypes(
                        await widget.store.accounts.loadTypeOrder(),
                      );
                    case 'groups':
                      await _sortGroups(
                        await widget.store.accounts.loadGroups(),
                      );
                    case 'standalone':
                      await _sortAccounts(
                        _viewModel.overview?.standaloneAccounts ??
                            const <Account>[],
                      );
                  }
                },
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'group',
                        child: Text('新建账户组'),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem<String>(
                        value: 'types',
                        child: Text('账户类型排序'),
                      ),
                      PopupMenuItem<String>(
                        value: 'groups',
                        child: Text('账户组排序'),
                      ),
                      PopupMenuItem<String>(
                        value: 'standalone',
                        child: Text('独立账户排序'),
                      ),
                    ],
              ),
            ],
          ),
          body: _buildBody(context),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('accountsFab'),
            heroTag: 'accounts-fab',
            onPressed: () => _createAccount(),
            icon: const Icon(Icons.add),
            label: const Text('新建账户'),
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
    if (error != null && _viewModel.overview == null) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '账户加载失败',
        onRetry: _viewModel.load,
      );
    }
    if (_viewModel.isEmpty) {
      return EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: '还没有账户',
        message: '创建独立资金账户，或先建账户组再添加子账户。',
        action: FilledButton.icon(
          onPressed: () => _createAccount(),
          icon: const Icon(Icons.add),
          label: const Text('新建账户'),
        ),
        secondaryAction: TextButton(
          onPressed: _createGroup,
          child: const Text('新建账户组'),
        ),
      );
    }

    final overview = _viewModel.overview!;
    return ListView(
      key: const Key('accountsList'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      children: <Widget>[
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            key: const Key('openStatistics'),
            leading: const Icon(Icons.insights_outlined),
            title: const Text('统计'),
            subtitle: const Text('按期间查看收入、支出、净额与分类构成'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openStatistics,
          ),
        ),
        for (final section in overview.sections)
          _GroupSection(
            store: widget.store,
            summary: section,
            display: _viewModel.creditCardDisplay,
            onOpenAccount: _openAccount,
            onAddChild: () => _createAccount(groupId: section.group.id),
            onEdit: () => _editGroup(section.group),
            onToggleHidden: () => _toggleGroupHidden(section.group),
            onSortChildren: () =>
                _sortAccounts(section.accounts, groupId: section.group.id),
            onDelete: () => _deleteGroup(section.group),
          ),
        if (overview.standaloneAccounts.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
            child: Row(
              children: <Widget>[
                Text('独立账户', style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                IconButton(
                  tooltip: '独立账户排序',
                  onPressed: () => _sortAccounts(overview.standaloneAccounts),
                  icon: const Icon(Icons.sort, size: 20),
                ),
              ],
            ),
          ),
          Card(
            child: Column(
              children: <Widget>[
                for (final account in overview.standaloneAccounts)
                  _AccountTile(
                    store: widget.store,
                    account: account,
                    display: _viewModel.creditCardDisplay,
                    onTap: () => _openAccount(account),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _GroupSection extends StatefulWidget {
  const _GroupSection({
    required this.store,
    required this.summary,
    required this.display,
    required this.onOpenAccount,
    required this.onAddChild,
    required this.onEdit,
    required this.onToggleHidden,
    required this.onSortChildren,
    required this.onDelete,
  });

  final LedgerStore store;
  final AccountGroupSummary summary;
  final CreditCardDisplay display;
  final ValueChanged<Account> onOpenAccount;
  final VoidCallback onAddChild;
  final VoidCallback onEdit;
  final VoidCallback onToggleHidden;
  final VoidCallback onSortChildren;
  final VoidCallback onDelete;

  @override
  State<_GroupSection> createState() => _GroupSectionState();
}

class _GroupSectionState extends State<_GroupSection> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final group = widget.summary.group;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: <Widget>[
          EntityListRow(
            onTap: () => setState(() => _expanded = !_expanded),
            hidden: group.hidden,
            leading: IconSelectionView(
              store: widget.store,
              builtinIconKey: group.builtinIconKey,
              customIconId: group.customIconId,
              fallback: Icons.folder,
            ),
            title: group.name,
            subtitle: _totalsText(),
            subtitleStyle: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
            menu: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                PopupMenuButton<String>(
                  onSelected: (String value) {
                    switch (value) {
                      case 'edit':
                        widget.onEdit();
                      case 'sort':
                        widget.onSortChildren();
                      case 'hidden':
                        widget.onToggleHidden();
                      case 'delete':
                        widget.onDelete();
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: 'edit',
                          child: Text('编辑账户组'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'sort',
                          child: Text('组内排序'),
                        ),
                        PopupMenuItem<String>(
                          value: 'hidden',
                          child: Text(group.hidden ? '恢复账户组' : '隐藏账户组'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('删除账户组'),
                        ),
                      ],
                ),
                IconButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                ),
              ],
            ),
          ),
          if (_expanded) ...<Widget>[
            for (final account in widget.summary.accounts)
              _AccountTile(
                store: widget.store,
                account: account,
                display: widget.display,
                onTap: () => widget.onOpenAccount(account),
              ),
            TextButton.icon(
              onPressed: widget.onAddChild,
              icon: const Icon(Icons.add),
              label: const Text('添加子账户'),
            ),
          ],
        ],
      ),
    );
  }

  /// One currency or a compact count instead of an unbounded joined list, so
  /// the group header never grows with the number of currencies.
  String _totalsText() {
    final balances = widget.summary.balancesByCurrency;
    if (balances.isEmpty) {
      return '暂无资金账户';
    }
    final entries = balances.entries.toList(growable: false);
    return entries.length == 1
        ? _formatBalance(entries.single.key, entries.single.value)
        : '${_formatBalance(entries.first.key, entries.first.value)}'
              ' 等 ${entries.length} 种币种';
  }

  String _formatBalance(String code, BigInt minor) {
    final currency = widget.store.currencies.find(code);
    return currency == null
        ? '$minor $code'
        : Money.formatWithSymbol(minor, currency);
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.store,
    required this.account,
    required this.display,
    required this.onTap,
  });

  final LedgerStore store;
  final Account account;
  final CreditCardDisplay display;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currency = account.currency;
    final isAvailableView =
        account.isCreditCard &&
        display == CreditCardDisplay.availableCredit &&
        account.availableCreditMinor != null;
    final isDebtView = account.isCreditCard && !isAvailableView;
    final label = isDebtView
        ? '欠款'
        : isAvailableView
        ? '可用'
        : null;
    final negative =
        isDebtView ||
        (!account.isCreditCard && account.balanceMinor.isNegative);
    return EntityListRow(
      onTap: onTap,
      hidden: account.effectivelyHidden,
      leading: IconSelectionView(
        store: store,
        builtinIconKey: account.builtinIconKey,
        customIconId: account.customIconId,
        fallback: iconForKey(account.type.iconKey),
      ),
      title: account.name,
      subtitle: '${account.type.label} · ${currency.code}',
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (label != null)
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          MoneyText(
            _headlineMinor(),
            currency: currency,
            color: negative ? scheme.error : scheme.onSurface,
          ),
        ],
      ),
    );
  }

  /// The single primary amount of this account, matching the credit card view.
  BigInt _headlineMinor() {
    if (account.isCreditCard) {
      if (display == CreditCardDisplay.availableCredit) {
        final available = account.availableCreditMinor;
        if (available != null) {
          return available;
        }
      }
      return account.debtMinor;
    }
    return account.balanceMinor;
  }
}
