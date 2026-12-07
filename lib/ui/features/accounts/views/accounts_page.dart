import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/statistics.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/account_type.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/custom_icons.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/sortable_list_page.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../ledger/views/ledger_page.dart';
import '../../plans/views/template_dependency_page.dart';
import '../../exchange_rates/views/exchange_rates_page.dart';
import '../../exchange_rates/views/net_worth_page.dart';
import '../../statistics/views/statistics_page.dart';
import '../view_models/accounts_view_model.dart';
import '../view_models/overview_view_model.dart';
import 'account_detail_page.dart';
import 'account_form_page.dart';
import 'overview_dashboard_section.dart';
import '../../../core/motion.dart';

/// Vertical gap between two group cards below the expanded class.
const double _kGroupGap = 14;

/// Vertical and horizontal gap of the expanded two column arrangement.
const double _kGridGap = 16;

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
  late final OverviewViewModel _overview;

  /// Groups folded by the user.
  ///
  /// The shell keeps this partition alive in an `IndexedStack`, so holding the
  /// folded set here makes both the folding and the scroll position survive a
  /// partition switch without a second source of truth.
  final Set<int> _collapsedGroups = <int>{};

  @override
  void initState() {
    super.initState();
    _viewModel = AccountsViewModel(store: widget.store);
    _overview = OverviewViewModel(
      accounts: widget.store.accounts,
      statistics: widget.store.statistics,
      transactions: widget.store.transactions,
      currencies: widget.store.currencies,
      preferences: widget.store.preferences,
      today: widget.store.timeService.deviceNow().localWall,
    );
    widget.refreshSignal?.addListener(_onRefreshSignal);
    _viewModel.initialize();
    _overview.initialize();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefreshSignal);
    _viewModel.dispose();
    _overview.dispose();
    super.dispose();
  }

  void _onRefreshSignal() {
    if (!_viewModel.isLoading) {
      _viewModel.load();
    }
    if (!_overview.isLoading && !_overview.isEditing) {
      _overview.load();
    }
  }

  void _toggleGroup(int groupId) {
    setState(() {
      if (!_collapsedGroups.remove(groupId)) {
        _collapsedGroups.add(groupId);
      }
    });
  }

  Future<void> _createAccount({int? groupId}) async {
    final created = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            AccountFormPage(store: widget.store, initialGroupId: groupId),
      ),
    );
    if (created == true) {
      await _viewModel.load();
    }
  }

  Future<void> _createGroup() async {
    final created = await showAccountGroupFormModal(
      context,
      store: widget.store,
    );
    if (created) {
      await _viewModel.load();
    }
  }

  Future<void> _editGroup(AccountGroup group) async {
    final changed = await showAccountGroupFormModal(
      context,
      store: widget.store,
      groupId: group.id,
    );
    if (changed) {
      await _viewModel.load();
    }
  }

  Future<void> _openAccount(Account account) async {
    final changed = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            AccountDetailPage(store: widget.store, accountId: account.id),
      ),
    );
    if (changed == true) {
      await _viewModel.load();
    }
  }

  Future<void> _openStatistics({
    StatisticsAnalysis? analysis,
    StatisticsRange? range,
  }) async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => StatisticsPage(
          store: widget.store,
          initialAnalysis: analysis,
          initialRange: range,
        ),
      ),
    );
    // The statistics view is read only, but the drill down can edit a
    // transaction; reloading keeps the visible balances and figures honest.
    await _viewModel.load();
    await _overview.load();
  }

  Future<void> _openExchangeRates() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            ExchangeRatesPage(store: widget.store),
      ),
    );
    // Entering the rates page can never change a balance, but a refresh writes
    // the rate table; reloading keeps the visible figures consistent.
    await _viewModel.load();
    await _overview.load();
  }

  Future<void> _openNetWorth() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => NetWorthPage(store: widget.store),
      ),
    );
  }

  Future<void> _openFilteredLedger(TransactionFilter filter) async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            LedgerPage(store: widget.store, initialFilter: filter, title: '流水'),
      ),
    );
    await _viewModel.load();
    await _overview.load();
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

  /// Group actions, reached by long pressing a group header.
  ///
  /// The header row itself only folds the group and shows the aligned totals, so
  /// the management entries live in this sheet and in the page menu instead of
  /// taking a slot next to the amounts.
  Future<void> _showGroupActions(AccountGroup group) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                group.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              key: const Key('groupEdit'),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑账户组'),
              onTap: () => Navigator.of(context).pop('edit'),
            ),
            ListTile(
              key: const Key('groupSort'),
              leading: const Icon(Icons.sort),
              title: const Text('组内排序'),
              onTap: () => Navigator.of(context).pop('sort'),
            ),
            ListTile(
              key: const Key('groupToggleHidden'),
              leading: Icon(
                group.hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              title: Text(group.hidden ? '恢复账户组' : '隐藏账户组'),
              onTap: () => Navigator.of(context).pop('hidden'),
            ),
            ListTile(
              key: const Key('groupDelete'),
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                '删除账户组',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    switch (action) {
      case 'edit':
        await _editGroup(group);
      case 'sort':
        final accounts = await widget.store.accounts.loadAccounts();
        if (!mounted) {
          return;
        }
        await _sortAccounts(
          accounts
              .where((Account account) => account.groupId == group.id)
              .toList(),
          groupId: group.id,
        );
      case 'hidden':
        await _toggleGroupHidden(group);
      case 'delete':
        await _deleteGroup(group);
    }
  }

  Future<void> _sortTypes(List<AccountType> order) async {
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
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
      ledgerPageRoute<bool>(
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
      ledgerPageRoute<bool>(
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
      listenable: Listenable.merge(<Listenable>[_viewModel, _overview]),
      builder: (BuildContext context, Widget? child) {
        // Editing the overview never offers an account write entry.
        final editingOverview = _overview.isEditing;
        return Scaffold(
          appBar: AppBar(
            title: const Text('账户'),
            actions: editingOverview
                ? const <Widget>[]
                : <Widget>[
                    PopupMenuButton<String>(
                      key: const Key('accountsStructureMenu'),
                      tooltip: '管理结构',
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
          floatingActionButton: editingOverview
              ? null
              : FloatingActionButton.extended(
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
      // The exchange rate entry stays reachable before the first account, so a
      // rate can be prepared while the ledger is still empty.
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: <Widget>[
          const SizedBox(height: 32),
          EmptyState(
            layout: StateLayout.compact,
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
          ),
          const SizedBox(height: kSectionGap),
          _buildExchangeRatesEntry(context, _kGroupGap),
        ],
      );
    }

    final overview = _viewModel.overview!;
    // Only the expanded class pairs two group cards per row; the header then
    // also spends one more line on the second currency of a multi currency
    // group, which the narrower arrangement cannot hold.
    final expanded = Breakpoints.isExpanded(context);
    final gap = expanded ? _kGridGap : _kGroupGap;
    final groupCards = <Widget>[
      for (final section in overview.sections)
        _GroupCard(
          key: ValueKey<int>(section.group.id),
          store: widget.store,
          summary: section,
          display: _viewModel.creditCardDisplay,
          collapsed: _collapsedGroups.contains(section.group.id),
          currencyRows: expanded ? 2 : 1,
          gap: gap,
          onToggle: () => _toggleGroup(section.group.id),
          onManage: () => _showGroupActions(section.group),
          onOpenAccount: _openAccount,
          onAddChild: () => _createAccount(groupId: section.group.id),
        ),
    ];
    return ListView(
      key: const Key('accountsList'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: <Widget>[
        ListenableBuilder(
          listenable: _overview,
          builder: (BuildContext context, Widget? child) =>
              OverviewDashboardSection(
                viewModel: _overview,
                onOpenLedger: _openFilteredLedger,
                onOpenStatistics:
                    (StatisticsAnalysis analysis, StatisticsRange range) {
                      _openStatistics(analysis: analysis, range: range);
                    },
              ),
        ),
        _buildStatisticsEntry(context, gap),
        _buildExchangeRatesEntry(context, gap),
        if (expanded)
          _TwoColumnCards(spacing: _kGridGap, children: groupCards)
        else
          ...groupCards,
        if (overview.standaloneAccounts.isNotEmpty)
          _buildStandaloneSection(context, overview, gap),
      ],
    );
  }

  Widget _buildStatisticsEntry(BuildContext context, double gap) {
    return Card(
      margin: EdgeInsets.only(bottom: gap),
      child: ListTile(
        key: const Key('openStatistics'),
        leading: const Icon(Icons.insights_outlined),
        title: const Text('统计'),
        subtitle: const Text('按期间查看收入、支出、净额与分类构成'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openStatistics(),
      ),
    );
  }

  /// Exchange rate maintenance plus the read only converted net worth.
  Widget _buildExchangeRatesEntry(BuildContext context, double gap) {
    return Card(
      margin: EdgeInsets.only(bottom: gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ListTile(
            key: const Key('openExchangeRates'),
            leading: const Icon(Icons.currency_exchange),
            title: const Text('汇率'),
            subtitle: const Text('手工维护汇率，或从官方数据源刷新'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openExchangeRates,
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('openNetWorth'),
            leading: const Icon(Icons.summarize_outlined),
            title: const Text('净资产折算'),
            subtitle: const Text('按当前汇率折算各币种余额，只读'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openNetWorth,
          ),
        ],
      ),
    );
  }

  Widget _buildStandaloneSection(
    BuildContext context,
    AccountsOverview overview,
    double gap,
  ) {
    return Card(
      margin: EdgeInsets.only(bottom: gap),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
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
          for (final account in overview.standaloneAccounts)
            _AccountTile(
              store: widget.store,
              account: account,
              display: _viewModel.creditCardDisplay,
              onTap: () => _openAccount(account),
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// One account group as an outlined card with a foldable body.
///
/// The header carries no row menu: folding is a single tap on the header and the
/// group actions open on a long press, so the totals can end on the same right
/// edge as every child balance.
class _GroupCard extends StatelessWidget {
  const _GroupCard({
    super.key,
    required this.store,
    required this.summary,
    required this.display,
    required this.collapsed,
    required this.currencyRows,
    required this.gap,
    required this.onToggle,
    required this.onManage,
    required this.onOpenAccount,
    required this.onAddChild,
  });

  final LedgerStore store;
  final AccountGroupSummary summary;
  final CreditCardDisplay display;
  final bool collapsed;

  /// How many currency totals the header shows before it counts the rest.
  final int currencyRows;
  final double gap;
  final VoidCallback onToggle;
  final VoidCallback onManage;
  final ValueChanged<Account> onOpenAccount;
  final VoidCallback onAddChild;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final group = summary.group;
    return Card(
      margin: EdgeInsets.only(bottom: gap),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          EntityListRow(
            onTap: onToggle,
            onLongPress: onManage,
            hidden: group.hidden,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            leading: IconSelectionView(
              store: store,
              builtinIconKey: group.builtinIconKey,
              customIconId: group.customIconId,
              fallback: Icons.folder,
            ),
            title: group.name,
            titleTrailing: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(
                collapsed ? Icons.expand_more : Icons.expand_less,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            subtitle: '${summary.accounts.length} 个账户',
            trailing: _GroupTotals(
              store: store,
              summary: summary,
              maxCurrencies: currencyRows,
            ),
          ),
          MotionAnimatedSize(
            expanded: !collapsed,
            child: collapsed
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final account in summary.accounts)
                        _AccountTile(
                          store: store,
                          account: account,
                          display: display,
                          onTap: () => onOpenAccount(account),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: TextButton.icon(
                            onPressed: onAddChild,
                            icon: const Icon(Icons.add),
                            label: const Text('添加子账户'),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Right aligned totals of a group header.
///
/// Each shown currency takes exactly one line, so the header height never grows
/// with the number of currencies; the remaining ones are counted in a badge.
class _GroupTotals extends StatelessWidget {
  const _GroupTotals({
    required this.store,
    required this.summary,
    required this.maxCurrencies,
  });

  final LedgerStore store;
  final AccountGroupSummary summary;
  final int maxCurrencies;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = summary.balancesByCurrency.entries.toList(growable: false);
    if (entries.isEmpty) {
      return Text(
        '暂无账户',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    final shown = entries.take(maxCurrencies).toList(growable: false);
    final hidden = entries.length - shown.length;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        for (int index = 0; index < shown.length; index++)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 2),
            child: _balanceText(theme, shown[index].key, shown[index].value),
          ),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: _CurrencyCountBadge(count: entries.length),
          ),
      ],
    );
  }

  Widget _balanceText(ThemeData theme, String code, BigInt minor) {
    final currency = store.currencies.find(code);
    if (currency == null) {
      return Text(
        '$minor $code',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: withTabularFigures(theme.textTheme.titleSmall),
      );
    }
    return MoneyText(minor, currency: currency);
  }
}

/// Small badge counting the currencies a group header does not show.
class _CurrencyCountBadge extends StatelessWidget {
  const _CurrencyCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(kRadiusBadge),
      ),
      child: Text(
        '等 $count 种币种',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// Two equal columns of cards with a natural card height.
///
/// A fixed extent grid would clip a folded or unfolded group card, so the cards
/// of the expanded class are distributed over two balanced columns instead.
class _TwoColumnCards extends StatelessWidget {
  const _TwoColumnCards({required this.children, required this.spacing});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final left = <Widget>[];
    final right = <Widget>[];
    for (int index = 0; index < children.length; index++) {
      (index.isEven ? left : right).add(children[index]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: left,
          ),
        ),
        SizedBox(width: spacing),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: right,
          ),
        ),
      ],
    );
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
    final theme = Theme.of(context);
    final currency = account.currency;
    final isAvailableView =
        account.isCreditCard &&
        display == CreditCardDisplay.availableCredit &&
        account.availableCreditMinor != null;
    final label = switch ((account.isCreditCard, isAvailableView)) {
      (false, _) => null,
      (true, true) => '可用',
      (true, false) => '欠款',
    };
    final negative =
        (account.isCreditCard && !isAvailableView) ||
        (!account.isCreditCard && account.balanceMinor.isNegative);
    return EntityListRow(
      onTap: onTap,
      hidden: account.effectivelyHidden,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      leading: IconSelectionView(
        store: store,
        builtinIconKey: account.builtinIconKey,
        customIconId: account.customIconId,
        fallback: iconForKey(account.type.iconKey),
      ),
      title: account.name,
      subtitle: _subtitle(),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (label != null) Text(label, style: theme.textTheme.labelSmall),
          MoneyText(
            _headlineMinor(),
            currency: currency,
            color: negative ? kExpenseMoneyColor : theme.colorScheme.onSurface,
          ),
        ],
      ),
    );
  }

  /// Type and currency, plus the credit card metric the right side omits.
  ///
  /// A credit card only ever shows the one amount the setting selected; the
  /// other metric moves to this muted summary line instead of a second amount.
  String _subtitle() {
    final base = '${account.type.label} · ${account.currency.code}';
    if (!account.isCreditCard) {
      return base;
    }
    final currency = account.currency;
    final available = account.availableCreditMinor;
    final String? other;
    if (available != null && display == CreditCardDisplay.availableCredit) {
      other = '欠款 ${Money.formatWithSymbol(account.debtMinor, currency)}';
    } else if (available != null) {
      other = '可用 ${Money.formatWithSymbol(available, currency)}';
    } else {
      other = null;
    }
    return other == null ? base : '$base · $other';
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
