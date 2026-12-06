import '../models/batch_item_issue.dart';
import '../models/transaction_kind.dart';
import '../money/money.dart';
import 'balance_rules.dart';

/// One committed transaction the planner has to merge in.
///
/// Only the fields the balance aggregation needs are carried; the planner never
/// reads the database.
class BatchPlannerTransaction {
  const BatchPlannerTransaction({
    required this.id,
    required this.kind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.amountMinor,
    required this.destinationAmountMinor,
    required this.occurredAtMs,
  });

  final int id;
  final TransactionKind kind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int amountMinor;
  final int? destinationAmountMinor;
  final int occurredAtMs;
}

/// One pending batch item as the planner sees it.
class BatchPlannerItem {
  const BatchPlannerItem({
    required this.itemKey,
    required this.joinSequence,
    required this.kind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.amountMinor,
    required this.destinationAmountMinor,
    required this.targetBalance,
    required this.occurredAtMs,
    this.isBlocked = false,
  });

  final String itemKey;
  final int joinSequence;
  final TransactionKind kind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int amountMinor;
  final int? destinationAmountMinor;
  final BigInt? targetBalance;
  final int occurredAtMs;

  /// A blocked item has at least one located problem, so its effect is unknown.
  ///
  /// It still occupies its place in the merge order: every later adjustment on
  /// the same account cannot be computed and is reported as blocked instead of
  /// silently using a wrong "balance before".
  final bool isBlocked;
}

/// Difference the planner computed for one pending adjustment.
class BatchPlannedAdjustment {
  const BatchPlannedAdjustment({
    required this.itemKey,
    required this.accountId,
    required this.balanceBefore,
    required this.targetBalance,
  });

  final String itemKey;
  final int accountId;
  final BigInt balanceBefore;
  final BigInt targetBalance;

  BigInt get difference => targetBalance - balanceBefore;

  bool get isStorable => difference.abs() <= BigInt.from(kMaxMinorAmount);

  int? get storableDifference => isStorable ? difference.toInt() : null;
}

/// Complete result of planning one batch against one ledger snapshot.
class BatchPlanResult {
  BatchPlanResult({
    required Iterable<BatchPlannedAdjustment> adjustments,
    required Iterable<BatchItemIssue> issues,
    required Iterable<String> insertOrder,
    required Map<int, BigInt> balances,
  }) : adjustments = List<BatchPlannedAdjustment>.unmodifiable(adjustments),
       issues = List<BatchItemIssue>.unmodifiable(issues),
       insertOrder = List<String>.unmodifiable(insertOrder),
       balances = Map<int, BigInt>.unmodifiable(balances);

  /// One entry per adjustment item the planner could compute, in execution
  /// order.
  final List<BatchPlannedAdjustment> adjustments;

  final List<BatchItemIssue> issues;

  /// Pending item keys in the order the rows must be inserted so the stored
  /// `(occurred_at_ms, id)` order equals the previewed order.
  final List<String> insertOrder;

  /// Resulting balance per account after the whole batch.
  final Map<int, BigInt> balances;

  bool get hasIssues => issues.isNotEmpty;

  BatchPlannedAdjustment? adjustmentFor(String itemKey) {
    for (final adjustment in adjustments) {
      if (adjustment.itemKey == itemKey) {
        return adjustment;
      }
    }
    return null;
  }
}

/// Computes batch balance adjustments from committed rows plus pending items.
///
/// Ordering is `(occurred_at_ms, id)` ascending for committed rows and
/// `(occurred_at_ms, joinSequence)` ascending for pending items. At the same
/// instant every committed row sorts before every pending item, and pending
/// items keep their join order. That single rule is what makes the preview and
/// the stored order identical without inventing transaction ids.
abstract final class BatchBalancePlanner {
  static BatchPlanResult plan({
    required Iterable<BatchPlannerTransaction> existing,
    required Iterable<BatchPlannerItem> items,
  }) {
    final events = <_BatchEvent>[
      for (final row in existing) _BatchEvent.existing(row),
      for (final item in items) _BatchEvent.pending(item),
    ]..sort(_compareEvents);

    final balances = <int, BigInt>{};
    final taintedAccounts = <int>{};
    final adjustments = <BatchPlannedAdjustment>[];
    final issues = <BatchItemIssue>[];
    final insertOrder = <String>[];

    for (final event in events) {
      final row = event.existing;
      if (row != null) {
        _applyDelta(
          balances,
          row.sourceAccountId,
          BalanceRules.sourceDelta(row.kind, row.amountMinor),
        );
        final destinationId = row.destinationAccountId;
        final destinationAmount = row.destinationAmountMinor;
        if (destinationId != null && destinationAmount != null) {
          _applyDelta(
            balances,
            destinationId,
            BalanceRules.destinationDelta(destinationAmount),
          );
        }
        continue;
      }

      final item = event.item!;
      insertOrder.add(item.itemKey);
      final destinationId = item.destinationAccountId;
      if (item.isBlocked) {
        taintedAccounts.add(item.sourceAccountId);
        if (destinationId != null) {
          taintedAccounts.add(destinationId);
        }
        continue;
      }

      if (item.kind == TransactionKind.adjustment) {
        final target = item.targetBalance;
        if (target == null) {
          continue;
        }
        if (taintedAccounts.contains(item.sourceAccountId)) {
          issues.add(
            BatchItemIssue(
              kind: BatchIssueKind.blockedByEarlierItem,
              message: '同批较早的项目需要修正，暂时无法计算该调整差额',
              itemKey: item.itemKey,
              fieldErrors: const <String, String>{
                'targetBalance': '请先修正同批较早的项目',
              },
            ),
          );
          taintedAccounts.add(item.sourceAccountId);
          continue;
        }
        final balanceBefore = balances[item.sourceAccountId] ?? BigInt.zero;
        final planned = BatchPlannedAdjustment(
          itemKey: item.itemKey,
          accountId: item.sourceAccountId,
          balanceBefore: balanceBefore,
          targetBalance: target,
        );
        if (!planned.isStorable) {
          issues.add(
            BatchItemIssue(
              kind: BatchIssueKind.validation,
              message: '差额超出可保存范围',
              itemKey: item.itemKey,
              fieldErrors: const <String, String>{
                'targetBalance': '差额超出可保存范围',
              },
            ),
          );
          taintedAccounts.add(item.sourceAccountId);
          continue;
        }
        adjustments.add(planned);
        _applyDelta(
          balances,
          item.sourceAccountId,
          BalanceRules.sourceDelta(item.kind, planned.difference.toInt()),
        );
        continue;
      }

      _applyDelta(
        balances,
        item.sourceAccountId,
        BalanceRules.sourceDelta(item.kind, item.amountMinor),
      );
      final destinationAmount = item.destinationAmountMinor;
      if (destinationId != null && destinationAmount != null) {
        _applyDelta(
          balances,
          destinationId,
          BalanceRules.destinationDelta(destinationAmount),
        );
      }
    }

    return BatchPlanResult(
      adjustments: adjustments,
      issues: issues,
      insertOrder: insertOrder,
      balances: balances,
    );
  }

  static void _applyDelta(
    Map<int, BigInt> balances,
    int accountId,
    BigInt delta,
  ) {
    balances[accountId] = (balances[accountId] ?? BigInt.zero) + delta;
  }

  static int _compareEvents(_BatchEvent a, _BatchEvent b) {
    final byTime = a.occurredAtMs.compareTo(b.occurredAtMs);
    if (byTime != 0) {
      return byTime;
    }
    // Committed rows at the same instant always precede new items.
    if (a.isExisting != b.isExisting) {
      return a.isExisting ? -1 : 1;
    }
    if (a.isExisting) {
      return a.existing!.id.compareTo(b.existing!.id);
    }
    return a.item!.joinSequence.compareTo(b.item!.joinSequence);
  }
}

class _BatchEvent {
  const _BatchEvent._({this.existing, this.item});

  factory _BatchEvent.existing(BatchPlannerTransaction row) =>
      _BatchEvent._(existing: row);

  factory _BatchEvent.pending(BatchPlannerItem item) =>
      _BatchEvent._(item: item);

  final BatchPlannerTransaction? existing;
  final BatchPlannerItem? item;

  bool get isExisting => existing != null;

  int get occurredAtMs =>
      existing?.occurredAtMs ?? item!.occurredAtMs;
}
