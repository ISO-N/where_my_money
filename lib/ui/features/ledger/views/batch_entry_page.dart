import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/widgets.dart';
import '../view_models/batch_entry_view_model.dart';
import 'transaction_form_page.dart';

/// The in-memory pending list for batch entry.
///
/// Adding, editing and removing items never writes to the ledger; the only
/// write path is the single "保存 N 笔" action, which hands the whole snapshot to
/// the batch use case.
class BatchEntryPage extends StatefulWidget {
  const BatchEntryPage({
    super.key,
    required this.store,
    this.initialItems = const <BatchPendingItem>[],
  });

  final LedgerStore store;

  /// Items restored into the session, e.g. a draft handed in by the caller.
  final List<BatchPendingItem> initialItems;

  @override
  State<BatchEntryPage> createState() => _BatchEntryPageState();
}

class _BatchEntryPageState extends State<BatchEntryPage> {
  late final BatchEntryViewModel _viewModel;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _viewModel = BatchEntryViewModel(store: widget.store);
    _load();
  }

  Future<void> _load() async {
    await _viewModel.initialize();
    if (!mounted) {
      return;
    }
    if (widget.initialItems.isNotEmpty) {
      _viewModel.seed(widget.initialItems);
      return;
    }
    final draft = await _viewModel.findDraft();
    if (draft == null || !mounted || draft.payload.items.isEmpty) {
      return;
    }
    final resume = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('继续上次的待提交列表'),
        content: Text('上次有 ${draft.payload.items.length} 笔待提交项，是否继续？'),
        actions: <Widget>[
          TextButton(
            key: const Key('batchDraftDiscard'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('丢弃'),
          ),
          FilledButton(
            key: const Key('batchDraftResume'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('继续'),
          ),
        ],
      ),
    );
    if (!mounted) {
      return;
    }
    if (resume ?? false) {
      final problems = await _viewModel.restoreDraft(draft);
      if (problems.isNotEmpty && mounted) {
        showMessage(context, problems.first);
      }
    } else {
      await _viewModel.discardDraft();
    }
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final identity = _viewModel.nextIdentity();
    final item = await Navigator.of(context).push<BatchPendingItem>(
      MaterialPageRoute<BatchPendingItem>(
        builder: (BuildContext context) => TransactionFormPage(
          store: widget.store,
          collectItemKey: identity.itemKey,
          collectJoinSequence: identity.joinSequence,
        ),
      ),
    );
    if (item != null) {
      _viewModel.upsert(item);
    }
  }

  Future<void> _edit(BatchPendingItem item) async {
    final edited = await Navigator.of(context).push<BatchPendingItem>(
      MaterialPageRoute<BatchPendingItem>(
        builder: (BuildContext context) => TransactionFormPage(
          store: widget.store,
          collectItemKey: item.itemKey,
          collectJoinSequence: item.joinSequence,
          pendingItem: item,
        ),
      ),
    );
    if (edited != null) {
      _viewModel.upsert(edited);
    }
  }

  Future<void> _save() async {
    var result = await _viewModel.save();
    while (result.status == BatchSaveStatus.needsConfirmation) {
      if (!mounted) {
        return;
      }
      final confirmed = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (BuildContext context) => BatchAdjustmentConfirmPage(
            lines: _viewModel.adjustmentLines,
            itemCount: _viewModel.itemCount,
          ),
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
      result = await _viewModel.confirmSave();
    }
    if (!mounted) {
      return;
    }
    switch (result.status) {
      case BatchSaveStatus.saved:
        setState(() => _allowPop = true);
        Navigator.of(context).pop(true);
      case BatchSaveStatus.failed:
        showMessage(
          context,
          result.message ?? _viewModel.formError ?? '整批未保存，请检查标出的项目',
        );
      case BatchSaveStatus.idle:
      case BatchSaveStatus.needsConfirmation:
        break;
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await confirmDestructive(
      context,
      title: '放弃待提交列表',
      message: '还有 ${_viewModel.itemCount} 笔待提交项，离开后将丢失。',
      confirmLabel: '放弃',
    );
    if (discard && mounted) {
      // Discarding the list is also the explicit discard of its draft.
      await _viewModel.discardDraft();
      if (!mounted) {
        return;
      }
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        return PopScope<Object?>(
          canPop: _allowPop || (_viewModel.isEmpty && !_viewModel.isSubmitting),
          onPopInvokedWithResult: (bool didPop, Object? result) async {
            if (didPop || _viewModel.isSubmitting) {
              return;
            }
            await _confirmDiscard();
          },
          child: Scaffold(
            appBar: AppBar(
              title: const Text('批量录入'),
              actions: <Widget>[
                TextButton(
                  key: const Key('batchSave'),
                  onPressed: _viewModel.canSave ? _save : null,
                  child: _viewModel.isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_viewModel.saveLabel),
                ),
              ],
            ),
            body: _buildBody(context),
            floatingActionButton: FloatingActionButton.extended(
              key: const Key('batchAdd'),
              heroTag: 'batch-add-fab',
              onPressed: _viewModel.isSubmitting ? null : _add,
              icon: const Icon(Icons.add),
              label: const Text('添加一笔'),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_viewModel.isEmpty) {
      return const EmptyState(
        icon: Icons.playlist_add,
        title: '待提交列表为空',
        message: '逐笔填写收入、支出、转账或余额调整，确认后统一保存。',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: _viewModel.items.length + 1,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        if (index == _viewModel.items.length) {
          return _Footer(
            count: _viewModel.itemCount,
            error: _viewModel.formError,
          );
        }
        final item = _viewModel.items[index];
        final issue = _viewModel.issueFor(item.itemKey);
        return ListTile(
          key: Key('batchItem-${item.itemKey}'),
          onTap: () => _edit(item),
          leading: CircleAvatar(
            backgroundColor: Theme.of(
              context,
            ).colorScheme.primary.withValues(alpha: 0.12),
            child: Icon(_iconFor(item.kind), size: 20),
          ),
          title: Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  '${index + 1}. ${item.kind.label}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (issue != null) ...<Widget>[
                const SizedBox(width: 6),
                Icon(
                  Icons.error_outline,
                  size: 16,
                  color: Theme.of(context).colorScheme.error,
                ),
              ],
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(_subtitle(item), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (issue != null)
                Text(
                  issue.message,
                  key: Key('batchIssue-${item.itemKey}'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
          trailing: IconButton(
            key: Key('batchRemove-${item.itemKey}'),
            tooltip: '移除',
            onPressed: _viewModel.isSubmitting
                ? null
                : () => _viewModel.remove(item.itemKey),
            icon: const Icon(Icons.delete_outline),
          ),
        );
      },
    );
  }

  String _subtitle(BatchPendingItem item) {
    final account = _viewModel.accountNameFor(item.sourceAccountId);
    final when = item.occurredAt.localDateTimeLabel;
    if (item.isTransfer) {
      final destination = item.destinationAccountId == null
          ? ''
          : ' → ${_viewModel.accountNameFor(item.destinationAccountId!)}';
      return '$account$destination · $when';
    }
    return '$account · $when';
  }

  IconData _iconFor(TransactionKind kind) {
    return switch (kind) {
      TransactionKind.income => Icons.south_west,
      TransactionKind.expense => Icons.north_east,
      TransactionKind.transfer => Icons.swap_horiz,
      TransactionKind.adjustment => Icons.tune,
    };
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.count, required this.error});

  final int count;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('共 $count 笔待提交', style: Theme.of(context).textTheme.bodySmall),
          if (error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(error!, style: TextStyle(color: scheme.error)),
          ],
        ],
      ),
    );
  }
}

/// Concentrated confirmation of every adjustment inside the batch.
///
/// The user confirms the complete input snapshot; editing any item afterwards
/// invalidates this confirmation.
class BatchAdjustmentConfirmPage extends StatelessWidget {
  const BatchAdjustmentConfirmPage({
    super.key,
    required this.lines,
    required this.itemCount,
  });

  final List<BatchAdjustmentLine> lines;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('确认整批调整')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            '本批共 $itemCount 笔，其中 ${lines.length} 笔余额调整按发生顺序计算如下。',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          for (final line in lines) _AdjustmentCard(line: line),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  key: const Key('batchConfirmCancel'),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('返回修改'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('batchConfirmSave'),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('确认保存整批'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdjustmentCard extends StatelessWidget {
  const _AdjustmentCard({required this.line});

  final BatchAdjustmentLine line;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: Key('batchAdjustment-${line.itemKey}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              line.accountName,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(line.occurredLabel, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            InfoRow(label: '调整前余额', value: line.balanceBeforeLabel),
            InfoRow(label: '目标余额', value: line.targetLabel),
            InfoRow(
              label: '差额',
              value: line.differenceLabel,
              valueColor: line.differenceIsNegative ? scheme.error : null,
            ),
          ],
        ),
      ),
    );
  }
}
