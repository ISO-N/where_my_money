import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/money/money.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/widgets.dart';
import '../../accounts/views/account_form_page.dart';
import '../../plans/views/scheduled_plan_detail_page.dart';
import '../view_models/ledger_view_model.dart';
import '../../tags/views/tag_picker_page.dart';
import 'batch_action_pages.dart';
import 'batch_entry_page.dart';
import 'transaction_detail_page.dart';
import 'transaction_filter_page.dart';
import 'transaction_form_page.dart';

/// The transaction list and entry point for new records.
class LedgerPage extends StatefulWidget {
  const LedgerPage({
    super.key,
    required this.store,
    this.initialFilter = TransactionFilter.empty,
    this.title = '流水',
    this.refreshSignal,
  });

  final LedgerStore store;
  final TransactionFilter initialFilter;
  final String title;

  /// Bumped by the shell when the ledger tab becomes visible again so writes
  /// made from other tabs are reflected without losing the current filter.
  final Listenable? refreshSignal;

  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  late final LedgerViewModel _viewModel;
  final ScrollController _scrollController = ScrollController();
  bool _actionInProgress = false;

  @override
  void initState() {
    super.initState();
    _viewModel = LedgerViewModel(
      store: widget.store,
      initialFilter: widget.initialFilter,
    );
    _scrollController.addListener(_onScroll);
    widget.refreshSignal?.addListener(_onRefreshSignal);
    _viewModel.initialize();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefreshSignal);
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
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => AccountFormPage(store: widget.store),
      ),
    );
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
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TransactionFormPage(store: widget.store),
      ),
    );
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
    final categoryId = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (BuildContext context) =>
            BatchCategoryPage(store: widget.store),
      ),
    );
    if (categoryId == null || !mounted) {
      return;
    }
    await _applyAction(ids, BatchChangeCategory(categoryId: categoryId));
  }

  Future<void> _changeSourceAccount(Set<int> ids) async {
    final accountId = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (BuildContext context) =>
            BatchSourceAccountPage(store: widget.store),
      ),
    );
    if (accountId == null || !mounted) {
      return;
    }
    await _applyAction(ids, BatchChangeSourceAccount(accountId: accountId));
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
    final selected = await Navigator.of(context).push<Set<int>>(
      MaterialPageRoute<Set<int>>(
        builder: (BuildContext context) => TagPickerPage(
          store: widget.store,
          selectedIds: const <int>{},
          title: mode == BatchTagSelectionMode.add ? '选择要添加的标签' : '选择要移除的标签',
          allowHiddenSelection: mode == BatchTagSelectionMode.remove,
          originalHiddenIds: hiddenIds,
          candidateIds: candidates,
        ),
      ),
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
  Future<void> _applyAction(
    Set<int> ids,
    BatchHistoryAction action,
  ) async {
    if (ids.isEmpty || _actionInProgress) {
      return;
    }
    setState(() => _actionInProgress = true);
    try {
      final result = await widget.store.batch.applyHistory(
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
        showMessage(context, '整批已保存，但列表刷新失败：$message');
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

  Future<void> _openBatchEntry() async {
    if (!_viewModel.hasAccounts) {
      await _openAccountForm();
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            BatchEntryPage(store: widget.store),
      ),
    );
    if (saved == true) {
      await _refreshAfterWrite();
    }
  }

  Future<void> _openDetail(int id) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TransactionDetailPage(store: widget.store, transactionId: id),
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
    final filter = await Navigator.of(context).push<TransactionFilter>(
      MaterialPageRoute<TransactionFilter>(
        builder: (BuildContext context) => TransactionFilterPage(
          store: widget.store,
          initialFilter: _viewModel.filter,
        ),
      ),
    );
    if (filter != null) {
      await _viewModel.applyFilter(filter);
    }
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
                  actions: <Widget>[
                    IconButton(
                      key: const Key('ledgerBatchActions'),
                      tooltip: '批量操作',
                      onPressed: _busy ? null : _openActions,
                      icon: const Icon(Icons.more_vert),
                    ),
                  ],
                )
              : AppBar(
                  title: Text(widget.title),
                  actions: <Widget>[
                    IconButton(
                      key: const Key('ledgerSelectMode'),
                      tooltip: '选择',
                      onPressed: _viewModel.items.isEmpty
                          ? null
                          : _toggleSelectionMode,
                      icon: const Icon(Icons.checklist),
                    ),
                    IconButton(
                      key: const Key('ledgerBatchEntry'),
                      tooltip: '批量录入',
                      onPressed: _openBatchEntry,
                      icon: const Icon(Icons.playlist_add),
                    ),
                    IconButton(
                      tooltip: '筛选',
                      onPressed: _openFilter,
                      icon: Badge(
                        isLabelVisible: _viewModel.filterActive,
                        smallSize: 8,
                        child: const Icon(Icons.filter_alt_outlined),
                      ),
                    ),
                  ],
                ),
          body: _buildBody(context),
          floatingActionButton: selectionMode
              ? null
              : FloatingActionButton.extended(
                  key: const Key('ledgerFab'),
                  heroTag: 'ledger-fab',
                  onPressed: _viewModel.hasAccounts
                      ? _openTransactionForm
                      : _openAccountForm,
                  icon: Icon(
                    _viewModel.hasAccounts
                        ? Icons.add
                        : Icons.account_balance_wallet,
                  ),
                  label: Text(_viewModel.hasAccounts ? '记一笔' : '创建账户'),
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
    if (error != null && _viewModel.items.isEmpty) {
      return ErrorView(
        message: _errorMessage(error),
        onRetry: _viewModel.refresh,
      );
    }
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

    return Column(
      children: <Widget>[
        _PendingScheduledBanner(store: widget.store),
        if (_viewModel.filterActive)
          _FilterBar(
            summary: _viewModel.filterSummary,
            onClear: _viewModel.clearFilter,
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _viewModel.refresh,
            child: ListView.separated(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: _viewModel.items.length + 1,
              separatorBuilder: (BuildContext context, int index) =>
                  const Divider(height: 1),
              itemBuilder: (BuildContext context, int index) {
                if (index == _viewModel.items.length) {
                  return _ListFooter(
                    loading: _viewModel.isLoadingMore,
                    hasMore: _viewModel.hasMore,
                    count: _viewModel.items.length,
                  );
                }
                final item = _viewModel.items[index];
                final selectionMode = _viewModel.isSelectionMode;
                final selected = _viewModel.isSelected(item.record.id);
                return TransactionTile(
                  store: widget.store,
                  item: item,
                  selectionMode: selectionMode,
                  selected: selected,
                  onTap: () => selectionMode
                      ? _viewModel.toggleSelection(item)
                      : _openDetail(item.record.id),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  String _errorMessage(Object error) {
    if (error is LedgerFailure) {
      return error.message;
    }
    return '流水加载失败';
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.summary, required this.onClear});

  final String summary;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.surfaceContainerHigh,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: <Widget>[
          const Icon(Icons.filter_alt, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton(onPressed: onClear, child: const Text('清除')),
        ],
      ),
    );
  }
}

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

/// One transaction row.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.store,
    required this.item,
    required this.onTap,
    this.selectionMode = false,
    this.selected = false,
  });

  final LedgerStore store;
  final TransactionListItem item;
  final VoidCallback onTap;

  /// Whether the list is in history multi-select mode.
  final bool selectionMode;

  /// Whether this transaction identity is currently selected.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final record = item.record;
    final scheme = Theme.of(context).colorScheme;
    final categoryColor = item.categoryColorRgb == null
        ? scheme.primary
        : Color(0xFF000000 | item.categoryColorRgb!);
    final icon = item.categoryIconKey != null
        ? iconForKey(item.categoryIconKey)
        : switch (record.kind) {
            TransactionKind.transfer => Icons.swap_horiz,
            TransactionKind.adjustment => Icons.tune,
            _ => Icons.receipt_long,
          };
    final title =
        item.categoryName ??
        (record.kind == TransactionKind.transfer ? '转账' : record.kind.label);
    final currency = store.currencies.find(record.currencyCode);

    return ListTile(
      onTap: onTap,
      selected: selectionMode && selected,
      leading: selectionMode
          ? Icon(
              selected
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              color: selected ? scheme.primary : scheme.outline,
            )
          : CircleAvatar(
              backgroundColor: categoryColor.withValues(alpha: 0.15),
              foregroundColor: categoryColor,
              child: Icon(icon, size: 20),
            ),
      title: Row(
        children: <Widget>[
          Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
          if (item.referencesHiddenObject) ...<Widget>[
            const SizedBox(width: 6),
            const HiddenBadge(),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(_subtitle(), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (item.tags.isNotEmpty)
            Text(
              '标签：${item.tags.map((tag) => tag.hidden ? '${tag.name}（已隐藏）' : tag.name).join('、')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (record.note.isNotEmpty)
            Text(
              record.note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (currency != null)
            Text(
              _primaryAmount(currency),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: _amountColor(scheme)),
            ),
          if (record.destinationAmountMinor != null &&
              record.destinationCurrencyCode != null)
            Text(
              _destinationAmount(),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  String _subtitle() {
    final record = item.record;
    final date = record.localDate;
    if (record.kind == TransactionKind.transfer) {
      return '${item.sourceAccountName} → ${item.destinationAccountName ?? ''} · $date';
    }
    return '${item.sourceAccountName} · $date';
  }

  String _primaryAmount(Currency currency) {
    final record = item.record;
    final amount = BigInt.from(record.amountMinor);
    return switch (record.kind) {
      TransactionKind.income => '+${Money.formatWithSymbol(amount, currency)}',
      TransactionKind.expense => '-${Money.formatWithSymbol(amount, currency)}',
      TransactionKind.transfer =>
        '-${Money.formatWithSymbol(amount, currency)}',
      TransactionKind.adjustment => Money.formatWithSymbol(amount, currency),
    };
  }

  String _destinationAmount() {
    final code = item.record.destinationCurrencyCode;
    final amount = item.record.destinationAmountMinor;
    if (code == null || amount == null) {
      return '';
    }
    final currency = store.currencies.find(code);
    if (currency == null) {
      return '+$amount $code';
    }
    return '+${Money.formatWithSymbol(BigInt.from(amount), currency)}';
  }

  Color _amountColor(ColorScheme scheme) {
    return switch (item.record.kind) {
      TransactionKind.income => const Color(0xFF2E7D32),
      TransactionKind.expense || TransactionKind.transfer => scheme.error,
      TransactionKind.adjustment => scheme.onSurface,
    };
  }
}


/// Short entry to the pending plan occurrences of this ledger.
///
/// The plan partition owns the correction UI; this banner only points at it and
/// reads the current pending rows, so the ledger entry never hides a failed
/// occurrence that still waits for a retry.
class _PendingScheduledBanner extends StatefulWidget {
  const _PendingScheduledBanner({required this.store});

  final LedgerStore store;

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
    final pending = await widget.store.scheduledOccurrences
        .loadPendingOccurrences();
    if (mounted) {
      setState(() => _pending = pending);
    }
  }

  Future<void> _open() async {
    if (_pending.isEmpty) {
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ScheduledPlanDetailPage(
          store: widget.store,
          planId: _pending.first.planId,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_pending.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('ledgerPendingBanner'),
      width: double.infinity,
      color: scheme.errorContainer,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(Icons.error_outline, color: scheme.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_pending.length} 个计划期次待处理，点此查看原因并重试',
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onErrorContainer),
            ],
          ),
        ),
      ),
    );
  }
}
