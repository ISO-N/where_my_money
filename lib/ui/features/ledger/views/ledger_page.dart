import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../ledger_deps.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/money/money.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../accounts/views/account_picker_page.dart';
import '../view_models/ledger_view_model.dart';
import '../../tags/views/tag_picker_page.dart';
import 'batch_action_pages.dart';
import '../../categories/views/category_picker_page.dart';
import 'batch_entry_page.dart';
import 'transaction_detail_page.dart';
import 'transaction_filter_page.dart';

/// Height of the pinned natural day header.
const double kLedgerDayHeaderHeight = 32;

/// Height of the single line pending plan notice.
const double kLedgerPendingRowHeight = 40;

/// Height of one row of the medium class three segment arrangement.
const double kLedgerWideRowHeight = 58;

/// Narrowest title column of a compact row.
const double kLedgerMinTitleWidth = 160;

/// Cross fade between two transactions in the expanded detail pane.
const Duration kLedgerDetailCrossFade = Duration(milliseconds: 140);

/// The transaction list and entry point for new records.
///
/// The list is grouped by natural day, each day being its own sliver group with
/// a pinned header: the current day sticks to the top until its own rows leave
/// the viewport. From the expanded width up the page turns into a master
/// detail: the list keeps the left pane and the selected transaction is shown
/// inline on the right, while compact and medium windows keep the pushed detail
/// page.
class LedgerPage extends StatefulWidget {
  const LedgerPage({
    super.key,
    required this.deps,
    this.initialFilter = TransactionFilter.empty,
    this.title = '流水',
    this.refreshSignal,
    this.selectionResetSignal,
  });

  final LedgerDeps deps;
  final TransactionFilter initialFilter;
  final String title;

  /// Bumped by the shell when the ledger tab becomes visible again so writes
  /// made from other tabs are reflected without losing the current filter.
  final Listenable? refreshSignal;

  /// Bumped by the shell when another partition is opened, so a gathered
  /// selection never survives a partition switch.
  final Listenable? selectionResetSignal;

  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  late final LedgerViewModel _viewModel;
  final ScrollController _scrollController = ScrollController();
  bool _actionInProgress = false;

  /// Transaction shown in the expanded detail pane, null for the overview.
  int? _paneTransactionId;

  @override
  void initState() {
    super.initState();
    _viewModel = LedgerViewModel(
      accounts: widget.deps.accounts,
      tags: widget.deps.tags,
      transactions: widget.deps.transactions,
      initialFilter: widget.initialFilter,
    );
    _scrollController.addListener(_onScroll);
    widget.refreshSignal?.addListener(_onRefreshSignal);
    widget.selectionResetSignal?.addListener(_onSelectionReset);
    _viewModel.initialize();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefreshSignal);
    widget.selectionResetSignal?.removeListener(_onSelectionReset);
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _viewModel.dispose();
    super.dispose();
  }

  void _onRefreshSignal() {
    if (!_viewModel.isLoading) {
      _viewModel.refresh();
    }
  }

  void _onSelectionReset() {
    if (_viewModel.isSelectionMode) {
      _viewModel.endSelection();
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      _viewModel.loadMore();
    }
  }

  Future<void> _openAccountForm() async {
    final created = await widget.deps.navigation.openAccountForm(context);
    if (created == true) {
      await _viewModel.refresh();
      if (!mounted) {
        return;
      }
      // A brand new ledger continues into its first transaction.
      await _openTransactionForm();
    }
  }

  Future<void> _openTransactionForm() async {
    if (!_viewModel.hasAccounts) {
      await _openAccountForm();
      return;
    }
    final saved = await widget.deps.navigation.openTransactionForm(context);
    if (saved == true) {
      await _refreshAfterWrite();
    }
  }

  bool get _busy => _actionInProgress || !_viewModel.hasSelection;

  Future<void> _openActions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                key: const Key('batchActionCategory'),
                leading: const Icon(Icons.category_outlined),
                title: const Text('改分类'),
                onTap: () => Navigator.of(context).pop('category'),
              ),
              ListTile(
                key: const Key('batchActionAccount'),
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: const Text('改来源账户'),
                onTap: () => Navigator.of(context).pop('account'),
              ),
              ListTile(
                key: const Key('batchActionAddTags'),
                leading: const Icon(Icons.sell_outlined),
                title: const Text('添加标签'),
                onTap: () => Navigator.of(context).pop('addTags'),
              ),
              ListTile(
                key: const Key('batchActionRemoveTags'),
                leading: const Icon(Icons.label_off_outlined),
                title: const Text('移除选定标签'),
                onTap: () => Navigator.of(context).pop('removeTags'),
              ),
              ListTile(
                key: const Key('batchActionClearTags'),
                leading: const Icon(Icons.clear_all),
                title: const Text('清空标签'),
                onTap: () => Navigator.of(context).pop('clearTags'),
              ),
              ListTile(
                key: const Key('batchActionDelete'),
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  '删除',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: () => Navigator.of(context).pop('delete'),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null || _busy) {
      return;
    }
    // Bind every action to the ids selected right now.
    final ids = _viewModel.selectedIds;
    switch (action) {
      case 'category':
        await _changeCategory(ids);
      case 'account':
        await _changeSourceAccount(ids);
      case 'addTags':
        await _changeTags(ids, BatchTagSelectionMode.add);
      case 'removeTags':
        await _changeTags(ids, BatchTagSelectionMode.remove);
      case 'clearTags':
        await _applyAction(
          ids,
          BatchChangeTags(mode: BatchTagSelectionMode.clear, tagIds: <int>{}),
        );
      case 'delete':
        await _deleteSelected(ids);
    }
  }

  Future<void> _changeCategory(Set<int> ids) async {
    final category = await showCategoryPicker(
      context,
      categories: widget.deps.categories,
      icons: widget.deps.icons,
      mediaFiles: widget.deps.mediaFiles,
      picker: widget.deps.picker,
      kind: TransactionKind.expense,
      batchMode: true,
    );
    if (category == null || !mounted) {
      return;
    }
    await _applyAction(ids, BatchChangeCategory(categoryId: category.id));
  }

  Future<void> _changeSourceAccount(Set<int> ids) async {
    final account = await showAccountPicker(
      context,
      accounts: widget.deps.accounts,
      title: '批量改来源账户',
    );
    if (account == null || !mounted) {
      return;
    }
    await _applyAction(ids, BatchChangeSourceAccount(accountId: account.id));
  }

  Future<void> _changeTags(Set<int> ids, BatchTagSelectionMode mode) async {
    final hiddenIds = <int>{};
    Set<int>? candidates;
    if (mode == BatchTagSelectionMode.remove) {
      final union = await _viewModel.selectedTagUnion();
      if (!mounted) {
        return;
      }
      candidates = <int>{for (final tag in union) tag.id};
      hiddenIds.addAll(<int>{
        for (final tag in union)
          if (tag.hidden) tag.id,
      });
      if (candidates.isEmpty) {
        showMessage(context, '所选流水还没有标签');
        return;
      }
    }
    final selected = await showTagPicker(
      context,
      tags: widget.deps.tags,
      selectedIds: const <int>{},
      title: mode == BatchTagSelectionMode.add ? '选择要添加的标签' : '选择要移除的标签',
      allowHiddenSelection: mode == BatchTagSelectionMode.remove,
      originalHiddenIds: hiddenIds,
      candidateIds: candidates,
    );
    if (selected == null || selected.isEmpty || !mounted) {
      return;
    }
    await _applyAction(ids, BatchChangeTags(mode: mode, tagIds: selected));
  }

  Future<void> _deleteSelected(Set<int> ids) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        key: const Key('batchDeleteDialog'),
        title: Text('删除 ${ids.length} 笔流水？'),
        content: const Text('删除后对应的标签关联一并移除，账户余额按这些流水撤销。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('batchDeleteConfirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _applyAction(ids, const BatchDeleteTransactions());
  }

  /// Applies one action to a fixed id set and reports the outcome.
  Future<void> _applyAction(Set<int> ids, BatchHistoryAction action) async {
    if (ids.isEmpty || _actionInProgress) {
      return;
    }
    setState(() => _actionInProgress = true);
    try {
      final result = await widget.deps.batch.applyHistory(
        BatchHistoryRequest(transactionIds: ids, action: action),
      );
      if (!mounted) {
        return;
      }
      if (!result.committed) {
        final retry = await showBatchIssuesDialog(
          context,
          issues: result.issues,
          onDeselect: _viewModel.deselect,
          onOpenTransaction: (int id) => _openTransactionDetail(id),
        );
        if (retry && mounted) {
          await _applyAction(_viewModel.selectedIds, action);
        }
        return;
      }
      // Success: leave selection mode, then reload the source first page.
      _viewModel.endSelection();
      final message = await _viewModel.refreshAfterWrite();
      if (!mounted) {
        return;
      }
      if (message != null) {
        // The batch is committed: only offer reading again, never a resubmit.
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('整批已保存，但列表刷新失败：$message'),
              action: SnackBarAction(
                label: '重新读取',
                onPressed: _viewModel.refresh,
              ),
            ),
          );
      } else {
        showMessage(context, '已处理 ${result.changedCount} 笔');
      }
    } on LedgerFailure catch (failure) {
      if (mounted) {
        showMessage(context, failure.message);
      }
    } on Object {
      if (mounted) {
        // The result is unknown: reload the ledger and let the user verify
        // instead of replaying the action.
        showMessage(context, '提交结果未知，请重新打开账本核对是否已保存');
      }
      await _viewModel.refresh();
    } finally {
      if (mounted) {
        setState(() => _actionInProgress = false);
      }
    }
  }

  Future<void> _toggleSelectionMode() {
    _viewModel.setSelectionMode(!_viewModel.isSelectionMode);
    return Future<void>.value();
  }

  /// Selects every loaded row, or drops the loaded rows when all are selected.
  ///
  /// The entry says "已加载" on purpose: it never implies the whole ledger, so a
  /// paged list can not silently include rows the user has not seen.
  void _toggleSelectAllLoaded() {
    final items = _viewModel.items;
    final allSelected = items.every(
      (TransactionListItem item) => _viewModel.isSelected(item.record.id),
    );
    for (final item in items) {
      final selected = _viewModel.isSelected(item.record.id);
      if (allSelected ? selected : !selected) {
        _viewModel.toggleSelection(item);
      }
    }
  }

  Future<void> _openBatchEntry() async {
    if (!_viewModel.hasAccounts) {
      await _openAccountForm();
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => BatchEntryPage(deps: widget.deps),
      ),
    );
    if (saved == true) {
      await _refreshAfterWrite();
    }
  }

  bool get _isExpanded => Breakpoints.isExpanded(context);

  /// Opens one transaction: inline in the detail pane on expanded windows, as a
  /// pushed page everywhere else.
  Future<void> _openTransactionDetail(int id) async {
    if (_isExpanded) {
      setState(() => _paneTransactionId = id);
      return;
    }
    final changed = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            TransactionDetailPage(deps: widget.deps, transactionId: id),
      ),
    );
    if (changed == true) {
      await _refreshAfterWrite();
    }
  }

  Future<void> _refreshAfterWrite() async {
    final message = await _viewModel.refreshAfterWrite();
    if (message != null && mounted) {
      showMessage(context, message);
    }
  }

  Future<void> _openFilter() async {
    final filter = await showTransactionFilter(
      context,
      accounts: widget.deps.accounts,
      categories: widget.deps.categories,
      tags: widget.deps.tags,
      icons: widget.deps.icons,
      mediaFiles: widget.deps.mediaFiles,
      initialFilter: _viewModel.filter,
    );
    if (filter != null) {
      setState(() => _paneTransactionId = null);
      await _viewModel.applyFilter(filter);
    }
  }

  /// Transaction the detail pane shows, null when the list no longer holds it.
  int? _visiblePaneId() {
    final id = _paneTransactionId;
    if (id == null) {
      return null;
    }
    final visible = _viewModel.items.any(
      (TransactionListItem item) => item.record.id == id,
    );
    return visible ? id : null;
  }

  /// Reloads after a form pushed from the inline detail pane returned.
  void _onPaneRouteReturned() {
    if (_viewModel.isLoading) {
      return;
    }
    _viewModel.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        final selectionMode = _viewModel.isSelectionMode;
        return Scaffold(
          appBar: selectionMode
              ? AppBar(
                  title: Text('已选 ${_viewModel.selectedCount} 笔'),
                  leading: IconButton(
                    key: const Key('ledgerSelectionClose'),
                    tooltip: '退出多选',
                    onPressed: _viewModel.endSelection,
                    icon: const Icon(Icons.close),
                  ),
                )
              : AppBar(
                  title: Text(widget.title),
                  actions: <Widget>[
                    IconButton(
                      key: const Key('ledgerFilter'),
                      tooltip: '筛选',
                      onPressed: _openFilter,
                      icon: Badge(
                        isLabelVisible: _viewModel.filterActive,
                        smallSize: 8,
                        child: const Icon(Icons.filter_alt_outlined),
                      ),
                    ),
                    // Selecting and batch entry are low frequency entries; the
                    // row long press is the fast path into selection mode.
                    PopupMenuButton<String>(
                      key: const Key('ledgerOverflowMenu'),
                      tooltip: '更多操作',
                      onSelected: (String value) async {
                        switch (value) {
                          case 'select':
                            await _toggleSelectionMode();
                          case 'batch':
                            await _openBatchEntry();
                        }
                      },
                      itemBuilder: (BuildContext context) =>
                          <PopupMenuEntry<String>>[
                            PopupMenuItem<String>(
                              key: const Key('ledgerSelectMode'),
                              value: 'select',
                              enabled: _viewModel.items.isNotEmpty,
                              child: const Text('选择流水'),
                            ),
                            const PopupMenuItem<String>(
                              key: Key('ledgerBatchEntry'),
                              value: 'batch',
                              child: Text('批量录入'),
                            ),
                          ],
                    ),
                  ],
                ),
          body: _buildBody(context),
          floatingActionButton: _buildFloatingAction(context, selectionMode),
          bottomNavigationBar: selectionMode
              ? _SelectionBarHost(
                  child: _SelectionActionBar(
                    loadedCount: _viewModel.items.length,
                    allLoadedSelected:
                        _viewModel.items.isNotEmpty &&
                        _viewModel.items.every(
                          (TransactionListItem item) =>
                              _viewModel.isSelected(item.record.id),
                        ),
                    enabled: !_busy,
                    canSelectAll:
                        !_actionInProgress && _viewModel.items.isNotEmpty,
                    onSelectAll: _toggleSelectAllLoaded,
                    onCategory: () => _changeCategory(_viewModel.selectedIds),
                    onAccount: () =>
                        _changeSourceAccount(_viewModel.selectedIds),
                    onTags: () => _changeTags(
                      _viewModel.selectedIds,
                      BatchTagSelectionMode.add,
                    ),
                    onDelete: () => _deleteSelected(_viewModel.selectedIds),
                    onMore: _openActions,
                  ),
                )
              : null,
        );
      },
    );
  }

  /// Record action of the ledger.
  ///
  /// Wide windows record through the side navigation, and entering history
  /// selection shrinks the action away for 120ms instead of hiding it at once.
  Widget _buildFloatingAction(BuildContext context, bool selectionMode) {
    final visible =
        !selectionMode && Breakpoints.of(context) == ResponsiveClass.compact;
    return AnimatedSwitcher(
      duration: motionDuration(context, kMotionMicro),
      switchInCurve: kMotionEmphasizedDecelerate,
      switchOutCurve: kMotionEmphasizedAccelerate,
      transitionBuilder: (Widget child, Animation<double> animation) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: kMotionStandard,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(scale: curved, child: child),
        );
      },
      child: visible
          ? _buildRecordButton()
          : const SizedBox.shrink(key: ValueKey<String>('ledgerFabHidden')),
    );
  }

  Widget _buildRecordButton() {
    return FloatingActionButton.extended(
      key: const Key('ledgerFab'),
      heroTag: 'ledger-fab',
      onPressed: _viewModel.hasAccounts
          ? _openTransactionForm
          : _openAccountForm,
      icon: Icon(
        _viewModel.hasAccounts ? Icons.add : Icons.account_balance_wallet,
      ),
      label: Text(_viewModel.hasAccounts ? '记一笔' : '创建账户'),
    );
  }

  Widget _buildBody(BuildContext context) {
    return AsyncSection<List<TransactionListItem>>(
      part: _viewModel.part,
      isEmpty: false,
      onRetry: _viewModel.refresh,
      fallbackMessage: '流水加载失败',
      child: _buildLoadedBody(context),
    );
  }

  Widget _buildLoadedBody(BuildContext context) {
    if (!_viewModel.hasAccounts) {
      return EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: '还没有资金账户',
        message: '先创建一个资金账户，再记录第一笔流水。',
        action: FilledButton.icon(
          onPressed: _openAccountForm,
          icon: const Icon(Icons.add),
          label: const Text('创建账户'),
        ),
      );
    }
    if (_viewModel.items.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildTopRows(context),
          Expanded(child: _buildEmptyList(context)),
        ],
      );
    }

    final expanded = Breakpoints.isExpanded(context);
    if (!expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildTopRows(context),
          Expanded(child: _buildList(context)),
        ],
      );
    }

    // Master detail: the same list stays in the left pane while the right pane
    // shows the overview or one transaction. A row that a refresh removed falls
    // back to the overview instead of leaving a stale pane behind.
    final pane = _visiblePaneId();
    final overview = _LedgerOverviewPane(
      loadedCount: _viewModel.items.length,
      hasMore: _viewModel.hasMore,
      filterActive: _viewModel.filterActive,
      filterSummary: _viewModel.filterSummary,
      onRecord: _openTransactionForm,
    );
    return MasterDetailScaffold(
      gap: 16,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      master: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(kRadiusCard),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildTopRows(context),
            Expanded(child: _buildList(context)),
          ],
        ),
      ),
      detail: AnimatedSwitcher(
        duration: motionDuration(context, kLedgerDetailCrossFade),
        switchInCurve: kMotionStandard,
        switchOutCurve: kMotionStandard,
        layoutBuilder: (Widget? current, List<Widget> previous) {
          return Stack(
            alignment: Alignment.topLeft,
            fit: StackFit.expand,
            children: <Widget>[...previous, ?current],
          );
        },
        child: pane == null
            ? KeyedSubtree(
                key: const ValueKey<String>('ledgerPaneOverview'),
                child: overview,
              )
            : _PaneReturnListener(
                key: ValueKey<String>('ledgerPane-$pane'),
                onReturn: _onPaneRouteReturned,
                child: TransactionDetailPage(
                  deps: widget.deps,
                  transactionId: pane,
                  embedded: true,
                  onDeleted: () {
                    setState(() => _paneTransactionId = null);
                    _refreshAfterWrite();
                  },
                ),
              ),
      ),
    );
  }

  Widget _buildEmptyList(BuildContext context) {
    if (_viewModel.filterActive) {
      return EmptyState(
        icon: Icons.search_off,
        title: '没有符合条件的流水',
        message: _viewModel.filterSummary,
        action: OutlinedButton(
          onPressed: _viewModel.clearFilter,
          child: const Text('清除筛选'),
        ),
      );
    }
    return EmptyState(
      icon: Icons.receipt_long_outlined,
      title: '还没有流水',
      message: '记下第一笔收入、支出或转账，余额会随流水更新。',
      action: FilledButton.icon(
        onPressed: _openTransactionForm,
        icon: const Icon(Icons.add),
        label: const Text('记一笔'),
      ),
    );
  }

  /// Filter conditions and the pending plan notice above the list.
  ///
  /// The condition bar only exists while a filter is active and the notice is a
  /// single 40dp row, so both together never cost more than two short rows.
  Widget _buildTopRows(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _PendingScheduledBanner(deps: widget.deps),
        if (_viewModel.filterActive)
          FilterChipBar(
            labels: _filterLabels(),
            onClear: _viewModel.clearFilter,
            onTap: _openFilter,
          ),
      ],
    );
  }

  /// Year the ledger treats as the current one, so only older days print it.
  int _currentYear() {
    final now = widget.deps.timeService.deviceNow();
    return int.tryParse(now.localDate.split('-').first) ?? now.localWall.year;
  }

  /// Split the condition summary into one capsule per condition.
  List<String> _filterLabels() {
    final summary = _viewModel.filterSummary;
    if (summary.isEmpty) {
      return const <String>[];
    }
    return summary.split(' · ');
  }

  Widget _buildList(BuildContext context) {
    final groups = _groupByDay(_viewModel.items);
    final wide = Breakpoints.of(context) == ResponsiveClass.medium;
    final slivers = <Widget>[
      // One sliver group per natural day: the group bounds its pinned header,
      // so a day that scrolled away takes its header with it. Independent
      // pinned headers would each keep painting below the previous one, and a
      // long ledger would slowly cover the rows with old day headers.
      for (final group in groups)
        SliverMainAxisGroup(
          slivers: <Widget>[
            SliverPersistentHeader(
              pinned: true,
              delegate: _DayHeaderDelegate(
                child: _DayHeader(
                  key: Key('ledgerDayHeader-${group.localDate}'),
                  localDate: group.localDate,
                  items: group.items,
                  currencies: widget.deps.currencies,
                  currentYear: _currentYear(),
                ),
              ),
            ),
            SliverList(
              delegate: SliverChildBuilderDelegate((
                BuildContext context,
                int index,
              ) {
                final item = group.items[index];
                return _buildRow(context, item, wide: wide);
              }, childCount: group.items.length),
            ),
          ],
        ),
      SliverToBoxAdapter(
        child: _ListFooter(
          loading: _viewModel.isLoadingMore,
          hasMore: _viewModel.hasMore,
          count: _viewModel.items.length,
        ),
      ),
    ];
    final scrollView = CustomScrollView(
      key: const Key('ledgerList'),
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: slivers,
    );
    return RefreshIndicator(
      onRefresh: _viewModel.refresh,
      // Pulling is frozen while rows are gathered, so the selection and the
      // loaded page can not change under the user.
      notificationPredicate: (ScrollNotification notification) =>
          notification.depth == 0 && !_viewModel.isSelectionMode,
      child: scrollView,
    );
  }

  Widget _buildRow(
    BuildContext context,
    TransactionListItem item, {
    required bool wide,
  }) {
    final selectionMode = _viewModel.isSelectionMode;
    final selected = _viewModel.isSelected(item.record.id);
    return TransactionTile(
      key: Key('ledgerRow-${item.record.id}'),
      deps: widget.deps,
      item: item,
      wide: wide,
      selectionMode: selectionMode,
      selected: selected,
      active:
          _paneTransactionId != null &&
          _paneTransactionId == item.record.id &&
          !selectionMode,
      onTap: () => selectionMode
          ? _viewModel.toggleSelection(item)
          : _openTransactionDetail(item.record.id),
      onLongPress: selectionMode
          ? null
          : () {
              pickupHaptic();
              _viewModel.beginSelection();
              _viewModel.toggleSelection(item);
            },
    );
  }

  /// One group per natural day, in the order the repository returned them.
  List<_DayGroup> _groupByDay(List<TransactionListItem> items) {
    final groups = <_DayGroup>[];
    for (final item in items) {
      final date = item.record.localDate;
      if (groups.isEmpty || groups.last.localDate != date) {
        groups.add(_DayGroup(localDate: date, items: <TransactionListItem>[]));
      }
      groups.last.items.add(item);
    }
    return groups;
  }
}

/// Rows of one natural day.
class _DayGroup {
  _DayGroup({required this.localDate, required this.items});

  final String localDate;
  final List<TransactionListItem> items;
}

/// Pins one fixed height day header at the top of the list.
class _DayHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _DayHeaderDelegate({required this.child});

  final Widget child;

  @override
  double get minExtent => kLedgerDayHeaderHeight;

  @override
  double get maxExtent => kLedgerDayHeaderHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return child;
  }

  @override
  bool shouldRebuild(covariant _DayHeaderDelegate oldDelegate) {
    return oldDelegate.child != child;
  }
}

/// Left date and weekday, right the net of that day.
///
/// The net is expressed as a word plus an unsigned amount so the header can not
/// be confused with a row amount, and a multi currency day reports its count
/// instead of netting currencies that have no rate.
class _DayHeader extends StatelessWidget {
  const _DayHeader({
    super.key,
    required this.localDate,
    required this.items,
    required this.currencies,
    required this.currentYear,
  });

  final String localDate;
  final List<TransactionListItem> items;
  final CurrencyLookup currencies;
  final int currentYear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final net = _netLabel();
    // The pinned header has a fixed extent, so its two short labels are the one
    // place where the text scale is clamped instead of growing the row.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Material(
        color: scheme.surface,
        child: Container(
          height: kLedgerDayHeaderHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Row(
            children: <Widget>[
              Text(
                _dateLabel(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: withTabularFigures(
                  theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  net,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: withTabularFigures(
                    theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _dateLabel() {
    final parts = localDate.split('-');
    if (parts.length != 3) {
      return localDate;
    }
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) {
      return localDate;
    }
    const weekdays = <String>['一', '二', '三', '四', '五', '六', '日'];
    final weekday = weekdays[DateTime.utc(year, month, day).weekday - 1];
    final prefix = year == currentYear ? '' : '$year年';
    return '$prefix$month月$day日 周$weekday';
  }

  /// Net of the day, empty when the day only moved money between accounts.
  String _netLabel() {
    final byCurrency = <String, BigInt>{};
    for (final item in items) {
      final record = item.record;
      final amount = BigInt.from(record.amountMinor);
      switch (record.kind) {
        case TransactionKind.income:
          byCurrency.update(
            record.currencyCode,
            (BigInt value) => value + amount,
            ifAbsent: () => amount,
          );
        case TransactionKind.expense:
          byCurrency.update(
            record.currencyCode,
            (BigInt value) => value - amount,
            ifAbsent: () => -amount,
          );
        case TransactionKind.transfer:
        case TransactionKind.adjustment:
          break;
      }
    }
    if (byCurrency.isEmpty) {
      return '';
    }
    if (byCurrency.length > 1) {
      return '${byCurrency.length} 种币种';
    }
    final entry = byCurrency.entries.single;
    final currency = currencies.find(entry.key);
    if (currency == null) {
      return '';
    }
    final net = entry.value;
    if (net == BigInt.zero) {
      return '收支相抵';
    }
    final amount = Money.formatWithSymbol(net.abs(), currency);
    return net.isNegative ? '净支出 $amount' : '净收入 +$amount';
  }
}

/// End of the list: loading, more to load or the loaded count.
class _ListFooter extends StatelessWidget {
  const _ListFooter({
    required this.loading,
    required this.hasMore,
    required this.count,
  });

  final bool loading;
  final bool hasMore;
  final int count;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (hasMore) {
      return const SizedBox(height: 48);
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Text('共 $count 笔', style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }
}

/// Right pane of the expanded arrangement while no row is selected.
class _LedgerOverviewPane extends StatelessWidget {
  const _LedgerOverviewPane({
    required this.loadedCount,
    required this.hasMore,
    required this.filterActive,
    required this.filterSummary,
    required this.onRecord,
  });

  final int loadedCount;
  final bool hasMore;
  final bool filterActive;
  final String filterSummary;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(kRadiusCard),
      clipBehavior: Clip.antiAlias,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.receipt_long_outlined,
                size: 56,
                color: scheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                filterActive ? '当前筛选区间' : '当前账本',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                loadedCount == 0
                    ? '这个区间还没有流水'
                    : hasMore
                    ? '已加载 $loadedCount 笔，继续滚动可加载更多'
                    : '已加载 $loadedCount 笔',
                style: withTabularFigures(
                  theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                textAlign: TextAlign.center,
              ),
              if (filterActive && filterSummary.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  filterSummary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                '从左侧选择一笔流水查看详情',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('ledgerPaneEntry'),
                onPressed: onRecord,
                icon: const Icon(Icons.add),
                label: const Text('记一笔'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reports that a route pushed from the detail pane came back, so the list can
/// catch up with an edit that only the pane saw.
///
/// The pane rebuilds whenever the route it belongs to stops or becomes current
/// again, which is exactly the moment the pushed form has been left.
class _PaneReturnListener extends StatefulWidget {
  const _PaneReturnListener({
    super.key,
    required this.onReturn,
    required this.child,
  });

  final VoidCallback onReturn;
  final Widget child;

  @override
  State<_PaneReturnListener> createState() => _PaneReturnListenerState();
}

class _PaneReturnListenerState extends State<_PaneReturnListener> {
  bool _wasCurrent = true;

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (!current) {
      _wasCurrent = false;
    } else if (!_wasCurrent) {
      _wasCurrent = true;
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) {
          widget.onReturn();
        }
      });
    }
    return widget.child;
  }
}

/// Slides the selection action bar in 60ms after the record action shrank.
///
/// The stagger is part of the curve instead of a timer, so the bar can never be
/// left parked off screen when a frame is skipped.
class _SelectionBarHost extends StatefulWidget {
  const _SelectionBarHost({required this.child});

  final Widget child;

  @override
  State<_SelectionBarHost> createState() => _SelectionBarHostState();
}

class _SelectionBarHostState extends State<_SelectionBarHost>
    with SingleTickerProviderStateMixin {
  /// 60ms of stagger plus the 180ms slide of the bar.
  static const Duration _enter = Duration(milliseconds: 240);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _enter,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_controller.isDismissed || _controller.isAnimating) {
      return;
    }
    if (prefersReducedMotion(context)) {
      _controller
        ..duration = kMotionReduced
        ..forward();
      return;
    }
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = prefersReducedMotion(context);
    final curved = CurvedAnimation(
      parent: _controller,
      curve: reduced
          ? Curves.linear
          : const Interval(0.25, 1, curve: kMotionEmphasizedDecelerate),
    );
    return SlideTransition(
      position: Tween<Offset>(
        begin: reduced ? Offset.zero : const Offset(0, 1),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(opacity: curved, child: widget.child),
    );
  }
}

/// Bottom action bar of the history multi selection.
///
/// Three equal weight actions and the delete entry stay on the bar; the full
/// action sheet with all six entries keeps living behind the overflow button.
class _SelectionActionBar extends StatelessWidget {
  const _SelectionActionBar({
    required this.loadedCount,
    required this.allLoadedSelected,
    required this.enabled,
    required this.canSelectAll,
    required this.onSelectAll,
    required this.onCategory,
    required this.onAccount,
    required this.onTags,
    required this.onDelete,
    required this.onMore,
  });

  final int loadedCount;
  final bool allLoadedSelected;
  final bool enabled;
  final bool canSelectAll;
  final VoidCallback onSelectAll;
  final VoidCallback onCategory;
  final VoidCallback onAccount;
  final VoidCallback onTags;
  final VoidCallback onDelete;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      key: const Key('ledgerSelectionBar'),
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: <Widget>[
                    const SizedBox(width: 4),
                    TextButton.icon(
                      key: const Key('ledgerSelectAll'),
                      onPressed: canSelectAll ? onSelectAll : null,
                      icon: Icon(
                        allLoadedSelected
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        size: 18,
                      ),
                      label: Text(
                        allLoadedSelected
                            ? '取消全选当前已加载 ($loadedCount)'
                            : '全选当前已加载 ($loadedCount)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: _SelectionBarAction(
                        actionKey: const Key('ledgerBatchBarCategory'),
                        icon: Icons.category_outlined,
                        label: '改分类',
                        onPressed: enabled ? onCategory : null,
                      ),
                    ),
                    Expanded(
                      child: _SelectionBarAction(
                        actionKey: const Key('ledgerBatchBarAccount'),
                        icon: Icons.account_balance_wallet_outlined,
                        label: '改账户',
                        onPressed: enabled ? onAccount : null,
                      ),
                    ),
                    Expanded(
                      child: _SelectionBarAction(
                        actionKey: const Key('ledgerBatchBarTags'),
                        icon: Icons.sell_outlined,
                        label: '改标签',
                        onPressed: enabled ? onTags : null,
                      ),
                    ),
                    Expanded(
                      child: _SelectionBarAction(
                        actionKey: const Key('ledgerBatchBarDelete'),
                        icon: Icons.delete_outline,
                        label: '删除',
                        color: scheme.error,
                        onPressed: enabled ? onDelete : null,
                      ),
                    ),
                    IconButton(
                      key: const Key('ledgerBatchActions'),
                      tooltip: '批量操作',
                      onPressed: enabled ? onMore : null,
                      icon: const Icon(Icons.more_vert),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One icon over label action of the selection bar.
class _SelectionBarAction extends StatelessWidget {
  const _SelectionBarAction({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
  });

  final Key actionKey;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onPressed != null;
    final tint = color ?? scheme.onSurfaceVariant;
    return InkWell(
      key: actionKey,
      onTap: onPressed,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 22, color: enabled ? tint : scheme.outline),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: enabled ? tint : scheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

/// One transaction row.
///
/// Two lines in the compact arrangement: category and amount, then account, at
/// most one tag with the rest counted, and the note in a lighter tone. The
/// medium arrangement spreads the same information over three segments on one
/// line. The amount column never takes the title below [kLedgerMinTitleWidth]
/// and the leading slot keeps its size in selection mode, so gathering rows
/// never shifts any text.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.deps,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
    this.active = false,
    this.wide = false,
  });

  final LedgerDeps deps;
  final TransactionListItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Whether the list is in history multi-select mode.
  final bool selectionMode;

  /// Whether this transaction identity is currently selected.
  final bool selected;

  /// Whether the expanded detail pane shows this transaction.
  final bool active;

  /// Whether the row uses the medium class three segment arrangement.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final highlighted = selected || active;
    final scheme = Theme.of(context).colorScheme;
    // Gathering rows tints the whole row; the row that the expanded pane shows
    // gets a lighter green and a short primary bar on its left edge.
    final highlightColor = selected
        ? scheme.primaryContainer.withValues(alpha: 0.45)
        : scheme.primaryContainer.withValues(alpha: 0.22);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Stack(
          children: <Widget>[
            if (highlighted)
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: highlightColor,
                      borderRadius: BorderRadius.circular(kRadiusMedia),
                    ),
                  ),
                ),
              ),
            if (active)
              Positioned(
                left: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Container(
                    width: 3,
                    height: 28,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            wide ? _buildWide(context) : _buildCompact(context),
          ],
        ),
      ),
    );
  }

  Widget _buildCompact(BuildContext context) {
    const double padding = 16;
    const double leadingSize = 40;
    const double leadingGap = 12;
    const double amountGap = 8;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final available = math.max(
          0.0,
          constraints.maxWidth - padding * 2 - leadingSize - leadingGap,
        );
        // Cap the amount column so the title keeps its minimum width even when
        // a fifteen digit amount is on screen.
        final amountMax = math.max(
          0.0,
          math.min(
            available * kAmountColumnMaxWidthFactor,
            available - amountGap - kLedgerMinTitleWidth,
          ),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: padding,
            vertical: 12,
          ),
          child: Row(
            children: <Widget>[
              _leading(context, size: leadingSize),
              const SizedBox(width: leadingGap),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _title(context),
                    const SizedBox(height: 2),
                    _summary(context),
                  ],
                ),
              ),
              const SizedBox(width: amountGap),
              ConstrainedBox(
                key: Key('ledgerRowAmount-${item.record.id}'),
                constraints: BoxConstraints(maxWidth: amountMax),
                child: _amounts(context, small: false),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWide(BuildContext context) {
    const double padding = 16;
    const double gap = 12;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        height: kLedgerWideRowHeight,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final usable = math.max(
              0.0,
              constraints.maxWidth - padding * 2 - gap * 2,
            );
            final leftWidth = usable * 0.40;
            final middleWidth = usable * 0.30;
            final rightWidth = usable * 0.30;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: padding),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: leftWidth,
                    child: Row(
                      children: <Widget>[
                        _leading(context, size: 32),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _title(context),
                              if (item.record.note.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 2),
                                _note(context),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: gap),
                  SizedBox(
                    width: middleWidth,
                    child: Row(
                      children: <Widget>[
                        if (item.referencesHiddenObject) ...<Widget>[
                          const HiddenBadge(),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          flex: 3,
                          child: Text(
                            _accountLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _summaryStyle(context),
                          ),
                        ),
                        for (final tag in item.tags.take(2)) ...<Widget>[
                          const SizedBox(width: 6),
                          Flexible(flex: 2, child: _tagChip(context, tag.name)),
                        ],
                        if (item.tags.length > 2) ...<Widget>[
                          const SizedBox(width: 4),
                          Text(
                            '+${item.tags.length - 2}',
                            style: _summaryStyle(context),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: gap),
                  SizedBox(
                    key: Key('ledgerRowAmount-${item.record.id}'),
                    width: rightWidth,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _amounts(context, small: true),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Category icon that turns into a check without moving the text.
  Widget _leading(BuildContext context, {required double size}) {
    final scheme = Theme.of(context).colorScheme;
    final categoryColor = item.categoryColorRgb == null
        ? scheme.primary
        : Color(0xFF000000 | item.categoryColorRgb!);
    final icon = item.categoryIconKey != null
        ? iconForKey(item.categoryIconKey)
        : switch (item.record.kind) {
            TransactionKind.transfer => Icons.swap_horiz,
            TransactionKind.adjustment => Icons.tune,
            _ => Icons.receipt_long,
          };
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedSwitcher(
        duration: motionDuration(context, kMotionMicro),
        switchInCurve: kMotionStandard,
        switchOutCurve: kMotionStandard,
        transitionBuilder: (Widget child, Animation<double> animation) {
          return ScaleTransition(
            scale: animation,
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: selectionMode
            ? Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                key: ValueKey<bool>(selected),
                size: size * 0.75,
                color: selected ? scheme.primary : scheme.outline,
              )
            : CircleAvatar(
                key: const ValueKey<String>('category'),
                radius: size / 2,
                backgroundColor: categoryColor.withValues(alpha: 0.15),
                foregroundColor: categoryColor,
                child: Icon(icon, size: size * 0.5),
              ),
      ),
    );
  }

  Widget _title(BuildContext context) {
    return Text(
      _titleLabel,
      key: Key('ledgerRowTitle-${item.record.id}'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodyLarge
          ?.copyWith(fontWeight: FontWeight.w500),
    );
  }

  /// Account, at most one tag with the rest counted, and the note in a lighter
  /// tone. The account is always named; the tag and the note are only appended
  /// when present, so a missing fact never reserves a blank segment.
  Widget _summary(BuildContext context) {
    final base = _summaryStyle(context);
    final noteStyle = base?.copyWith(color: kNeutralMoneyColor);
    final record = item.record;
    final note = record.note.trim();
    final tags = item.tags;
    final spans = <InlineSpan>[
      TextSpan(text: _accountLabel),
      if (tags.isNotEmpty)
        TextSpan(
          text: tags.length > 1
              ? ' · ${tags.first.name} (+${tags.length - 1})'
              : ' · ${tags.first.name}',
        ),
      if (note.isNotEmpty) ...<InlineSpan>[
        const TextSpan(text: ' · '),
        TextSpan(text: note, style: noteStyle),
      ],
    ];
    return Row(
      children: <Widget>[
        if (item.referencesHiddenObject) ...<Widget>[
          const HiddenBadge(),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text.rich(
            TextSpan(style: base, children: spans),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _note(BuildContext context) {
    return Text(
      item.record.note,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _summaryStyle(context)?.copyWith(color: kNeutralMoneyColor),
    );
  }

  TextStyle? _summaryStyle(BuildContext context) {
    return Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
  }

  Widget _tagChip(BuildContext context, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(kRadiusBadge),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }

  /// Primary amount and, for a cross currency transfer, the received amount.
  Widget _amounts(BuildContext context, {required bool small}) {
    final theme = Theme.of(context);
    final record = item.record;
    final currency = deps.currencies.find(record.currencyCode);
    final destinationCurrency = record.destinationCurrencyCode == null
        ? null
        : deps.currencies.find(record.destinationCurrencyCode!);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        if (currency != null)
          MoneyText(
            BigInt.from(record.amountMinor),
            currency: currency,
            tone: _tone,
            style: withTabularFigures(
              (small ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge)
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        if (record.destinationAmountMinor != null &&
            destinationCurrency != null)
          MoneyText(
            BigInt.from(record.destinationAmountMinor!),
            currency: destinationCurrency,
            tone: MoneyTone.muted,
            sign: '+',
            style: theme.textTheme.labelMedium,
          ),
      ],
    );
  }

  MoneyTone get _tone {
    return switch (item.record.kind) {
      TransactionKind.income => MoneyTone.income,
      TransactionKind.expense => MoneyTone.expense,
      TransactionKind.transfer ||
      TransactionKind.adjustment => MoneyTone.neutral,
    };
  }

  String get _titleLabel {
    final record = item.record;
    return item.categoryName ??
        (record.kind == TransactionKind.transfer ? '转账' : record.kind.label);
  }

  /// Account, or both sides of a transfer.
  String get _accountLabel {
    final record = item.record;
    if (record.kind == TransactionKind.transfer) {
      final destination = item.destinationAccountName;
      return destination == null
          ? item.sourceAccountName
          : '${item.sourceAccountName} → $destination';
    }
    return item.sourceAccountName;
  }
}

/// Short entry to the pending plan occurrences of this ledger.
///
/// The plan partition owns the correction UI; this row only points at it and
/// reads the current pending rows, so the ledger entry never hides a failed
/// occurrence that still waits for a retry.
class _PendingScheduledBanner extends StatefulWidget {
  const _PendingScheduledBanner({required this.deps});

  final LedgerDeps deps;

  @override
  State<_PendingScheduledBanner> createState() =>
      _PendingScheduledBannerState();
}

class _PendingScheduledBannerState extends State<_PendingScheduledBanner> {
  List<ScheduledOccurrence> _pending = const <ScheduledOccurrence>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final pending = await widget.deps.scheduledOccurrences
        .loadPendingOccurrences();
    if (mounted) {
      setState(() => _pending = pending);
    }
  }

  Future<void> _open() async {
    if (_pending.isEmpty) {
      return;
    }
    await widget.deps.navigation.openScheduledPlanDetail(
      context,
      _pending.first.planId,
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_pending.isEmpty) {
      return const SizedBox.shrink();
    }
    // One short row: the minimum height carries the usual single line, while a
    // large system text size grows it instead of clipping the message.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: ConstrainedBox(
        key: const Key('ledgerPendingBanner'),
        constraints: const BoxConstraints(minHeight: kLedgerPendingRowHeight),
        child: InlineBannerCard(
          message: '${_pending.length} 个计划期次待处理',
          tone: BannerTone.warning,
          onTap: _open,
        ),
      ),
    );
  }
}
