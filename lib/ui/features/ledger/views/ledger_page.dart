import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/list_rows.dart';
import '../../../core/widgets.dart';
import '../../accounts/views/account_form_page.dart';
import '../../accounts/views/account_picker_page.dart';
import '../../plans/views/scheduled_plan_detail_page.dart';
import '../view_models/ledger_view_model.dart';
import '../../tags/views/tag_picker_page.dart';
import 'batch_action_pages.dart';
import '../../categories/views/category_picker_page.dart';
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
    final category = await Navigator.of(context).push<Category>(
      MaterialPageRoute<Category>(
        builder: (BuildContext context) => CategoryPickerPage(
          store: widget.store,
          kind: TransactionKind.expense,
          batchMode: true,
        ),
      ),
    );
    if (category == null || !mounted) {
      return;
    }
    await _applyAction(ids, BatchChangeCategory(categoryId: category.id));
  }

  Future<void> _changeSourceAccount(Set<int> ids) async {
    final account = await Navigator.of(context).push<Account>(
      MaterialPageRoute<Account>(
        builder: (BuildContext context) =>
            AccountPickerPage(store: widget.store, title: '批量改来源账户'),
      ),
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
                  onLongPress: selectionMode
                      ? null
                      : () {
                          _viewModel.beginSelection();
                          _viewModel.toggleSelection(item);
                        },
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
///
/// Two lines: category and amount, then account, date and at most one extra
/// fact (tags or note). The amount column is capped by [EntityListRow] and the
/// hidden marker lives on the summary line, so neither competes with the title.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.store,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
  });

  final LedgerStore store;
  final TransactionListItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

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
    final destinationCurrency = store.currencies.find(
      record.destinationCurrencyCode ?? '',
    );

    return EntityListRow(
      selected: selectionMode && selected,
      hidden: item.referencesHiddenObject,
      onTap: onTap,
      onLongPress: onLongPress,
      leading: selectionMode
          ? Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? scheme.primary : scheme.outline,
            )
          : CircleAvatar(
              backgroundColor: categoryColor.withValues(alpha: 0.15),
              foregroundColor: categoryColor,
              child: Icon(icon, size: 20),
            ),
      title: title,
      subtitle: _summaryLine(),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (currency != null)
            MoneyText(
              BigInt.from(record.amountMinor),
              currency: currency,
              tone: _tone(),
            ),
          if (record.destinationAmountMinor != null &&
              destinationCurrency != null)
            MoneyText(
              BigInt.from(record.destinationAmountMinor!),
              currency: destinationCurrency,
              tone: MoneyTone.muted,
              sign: '+',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  MoneyTone _tone() {
    return switch (item.record.kind) {
      TransactionKind.income => MoneyTone.income,
      TransactionKind.expense || TransactionKind.transfer => MoneyTone.expense,
      TransactionKind.adjustment => MoneyTone.neutral,
    };
  }

  /// Account, date and at most one extra fact.
  String _summaryLine() {
    final record = item.record;
    final parts = <String>[
      if (record.kind == TransactionKind.transfer)
        '${item.sourceAccountName} → ${item.destinationAccountName ?? ''}'
      else
        item.sourceAccountName,
      record.localDate,
    ];
    if (item.tags.isNotEmpty) {
      parts.add(
        '标签：${item.tags.map((tag) => tag.hidden ? '${tag.name}（已隐藏）' : tag.name).join('、')}',
      );
    } else if (record.note.isNotEmpty) {
      parts.add(record.note);
    }
    return parts.join(' · ');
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
