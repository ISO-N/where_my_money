import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/money/money.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/widgets.dart';
import '../../accounts/views/account_form_page.dart';
import '../view_models/ledger_view_model.dart';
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
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.title),
            actions: <Widget>[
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
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('ledgerFab'),
            heroTag: 'ledger-fab',
            onPressed: _viewModel.hasAccounts
                ? _openTransactionForm
                : _openAccountForm,
            icon: Icon(
              _viewModel.hasAccounts ? Icons.add : Icons.account_balance_wallet,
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
                return TransactionTile(
                  store: widget.store,
                  item: item,
                  onTap: () => _openDetail(item.record.id),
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
  });

  final LedgerStore store;
  final TransactionListItem item;
  final VoidCallback onTap;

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
      leading: CircleAvatar(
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
