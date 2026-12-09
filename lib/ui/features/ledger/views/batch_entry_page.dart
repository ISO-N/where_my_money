import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../ledger_deps.dart';
import '../../../../domain/models/batch_item_issue.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../view_models/batch_entry_view_model.dart';
import 'transaction_form_page.dart';
import '../../../core/motion.dart';

/// Height of the dashed add card at the end of the pending list.
const double kBatchAddCardHeight = 48;

/// Vertical gap between two pending cards.
const double kBatchCardGap = 10;

/// Gap between the two pending card columns.
const double kBatchGridGap = 14;

/// The in-memory pending list for batch entry.
///
/// Adding, editing and removing items never writes to the ledger; the only
/// write path is the single "保存整批" action, which hands the whole snapshot to
/// the batch use case. The page has no floating action: the pending list ends
/// in its own add card and the bottom bar carries the add action next to the
/// single primary save action.
class BatchEntryPage extends StatefulWidget {
  const BatchEntryPage({
    super.key,
    required this.deps,
    this.initialItems = const <BatchPendingItem>[],
  });

  final LedgerDeps deps;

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
    _viewModel = BatchEntryViewModel(
      media: widget.deps.media,
      drafts: widget.deps.drafts,
      timeService: widget.deps.timeService,
      batch: widget.deps.batch,
      timeSource: widget.deps.timeSource,
      settings: widget.deps.settings,
      mediaFiles: widget.deps.mediaFiles,
      currencies: widget.deps.currencies,
      accounts: widget.deps.accounts,
    );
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
      ledgerPageRoute<BatchPendingItem>(
        builder: (BuildContext context) => TransactionFormPage(
          deps: widget.deps,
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
      ledgerPageRoute<BatchPendingItem>(
        builder: (BuildContext context) => TransactionFormPage(
          deps: widget.deps,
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
        ledgerPageRoute<bool>(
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
        landedHaptic();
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

  /// Asks before leaving the pending list and discards its draft on confirm.
  Future<bool> _confirmDiscard() async {
    final discard = await confirmDestructive(
      context,
      title: '放弃待提交列表',
      message: '还有 ${_viewModel.itemCount} 笔待提交项，离开后将丢失。',
      confirmLabel: '放弃',
    );
    if (!discard || !mounted) {
      return false;
    }
    // Discarding the list is also the explicit discard of its draft.
    await _viewModel.discardDraft();
    if (!mounted) {
      return false;
    }
    setState(() => _allowPop = true);
    return true;
  }

  /// One primary save action and the add action of the pending list.
  String get _saveLabel => '保存整批 (${_viewModel.itemCount} 笔)';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        return FormScaffold(
          title: '批量录入',
          submitKey: const Key('batchSave'),
          submitLabel: _saveLabel,
          onSubmit: _viewModel.canSave ? _save : null,
          submitting: _viewModel.isSubmitting,
          formError: _viewModel.formError,
          canLeave:
              _allowPop || (_viewModel.isEmpty && !_viewModel.isSubmitting),
          onLeaveBlocked: _confirmDiscard,
          bottomBar: StickyActionBar(
            secondary: OutlinedButton(
              key: const Key('batchAdd'),
              onPressed: _viewModel.isSubmitting ? null : _add,
              child: const Text('添加一笔'),
            ),
            primary: FilledButton(
              key: const Key('batchSave'),
              onPressed: _viewModel.canSave && !_viewModel.isSubmitting
                  ? _save
                  : null,
              child: _viewModel.isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _saveLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ),
          body: _buildBody(context),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_viewModel.isEmpty) {
      // The only add entry of the page is the secondary bottom action; the
      // empty state never competes with it.
      return const EmptyState(
        icon: Icons.playlist_add,
        title: '待提交列表为空',
        message: '逐笔填写收入、支出、转账或余额调整，确认后统一保存。',
      );
    }
    // Wide windows pair two pending cards per row; the error explanation of one
    // card never changes the height of its neighbour.
    final columns = Breakpoints.isExpanded(context) ? 2 : 1;
    final items = _viewModel.items;
    final rows = (items.length / columns).ceil();
    return ListView.builder(
      key: const Key('batchPendingList'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: rows + 1,
      itemBuilder: (BuildContext context, int rowIndex) {
        if (rowIndex == rows) {
          return _DashedAddCard(enabled: !_viewModel.isSubmitting, onTap: _add);
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: kBatchCardGap),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var column = 0; column < columns; column++) ...<Widget>[
                if (column > 0) const SizedBox(width: kBatchGridGap),
                Expanded(child: _cardAt(rowIndex * columns + column, items)),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _cardAt(int index, List<BatchPendingItem> items) {
    if (index >= items.length) {
      return const SizedBox.shrink();
    }
    final item = items[index];
    return _BatchItemCard(
      index: index + 1,
      item: item,
      subtitle: _subtitle(item),
      issue: _viewModel.issueFor(item.itemKey),
      enabled: !_viewModel.isSubmitting,
      onTap: () => _edit(item),
      onRemove: () => _viewModel.remove(item.itemKey),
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
}

/// One pending item as an outlined card.
///
/// A rejected item gets an error border and shows its full explanation inside
/// the card instead of a single truncated line.
class _BatchItemCard extends StatelessWidget {
  const _BatchItemCard({
    required this.index,
    required this.item,
    required this.subtitle,
    required this.issue,
    required this.enabled,
    required this.onTap,
    required this.onRemove,
  });

  final int index;
  final BatchPendingItem item;
  final String subtitle;
  final BatchItemIssue? issue;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final issue = this.issue;
    return Card(
      key: Key('batchItem-${item.itemKey}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadiusCard),
        side: BorderSide(
          color: issue == null ? scheme.outlineVariant : scheme.error,
        ),
      ),
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                radius: 16,
                backgroundColor: scheme.primary.withValues(alpha: 0.12),
                child: Icon(
                  _iconFor(item.kind),
                  size: 18,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '$index. ${item.kind.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (issue != null)
                          Icon(
                            Icons.error_outline,
                            size: 16,
                            color: scheme.error,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: withTabularFigures(
                        theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (issue != null) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        issue.message,
                        key: Key('batchIssue-${item.itemKey}'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                key: Key('batchRemove-${item.itemKey}'),
                tooltip: '移除',
                onPressed: enabled ? onRemove : null,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(TransactionKind kind) {
    return switch (kind) {
      TransactionKind.income => Icons.south_west,
      TransactionKind.expense => Icons.north_east,
      TransactionKind.transfer => Icons.swap_horiz,
      TransactionKind.adjustment => Icons.tune,
    };
  }
}

/// Dashed 48dp card that appends one more pending item.
class _DashedAddCard extends StatelessWidget {
  const _DashedAddCard({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = enabled ? scheme.primary : scheme.outline;
    return SizedBox(
      height: kBatchAddCardHeight,
      child: CustomPaint(
        painter: _DashedBorderPainter(
          color: enabled ? scheme.outline : scheme.outlineVariant,
          radius: kRadiusControl,
        ),
        child: InkWell(
          key: const Key('batchAddCard'),
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(kRadiusControl),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(Icons.add, size: 20, color: color),
              const SizedBox(width: 8),
              Text(
                '添加一笔待提交记录',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws the dashed outline of the add card.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final border = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.5),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(border);
    const double dash = 6;
    const double gap = 4;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}

/// Concentrated confirmation of every adjustment inside the batch.
///
/// The user confirms the complete input snapshot; editing any item afterwards
/// invalidates this confirmation. Each card stacks the three balances as
/// vertical rows, so a maximum length amount never collides with its label, and
/// wide windows pair two cards per row.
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
    final twoColumns = Breakpoints.isExpanded(context);
    final cards = <Widget>[
      for (final line in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: kBatchCardGap + 2),
          child: _AdjustmentCard(line: line),
        ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('确认整批调整')),
      body: ListView(
        key: const Key('batchAdjustmentList'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          Text(
            '本批共 $itemCount 笔，其中 ${lines.length} 笔余额调整按发生顺序计算如下。',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          if (twoColumns)
            for (var index = 0; index < cards.length; index += 2)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: cards[index]),
                  const SizedBox(width: kBatchGridGap),
                  Expanded(
                    child: index + 1 < cards.length
                        ? cards[index + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              )
          else
            ...cards,
        ],
      ),
      bottomNavigationBar: StickyActionBar(
        secondary: OutlinedButton(
          key: const Key('batchConfirmCancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('返回修改'),
        ),
        primary: FilledButton(
          key: const Key('batchConfirmSave'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('确认保存整批'),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      key: Key('batchAdjustment-${line.itemKey}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    line.accountName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: 8),
                CurrencyPill(code: line.currencyCode),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              line.occurredLabel,
              style: withTabularFigures(theme.textTheme.bodySmall),
            ),
            const SizedBox(height: 4),
            InfoRow(label: '调整前余额', value: line.balanceBeforeLabel),
            InfoRow(label: '目标余额', value: line.targetLabel),
            InfoRow(
              label: '调整差额',
              value: line.differenceLabel,
              valueColor: line.differenceIsNegative ? scheme.error : null,
            ),
          ],
        ),
      ),
    );
  }
}
