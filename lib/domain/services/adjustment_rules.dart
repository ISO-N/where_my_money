import '../money/money.dart';

/// Balance before one adjustment, the target and the storage verdict.
///
/// The single adjustment preview and the batch planner both carry this shape,
/// so the difference rule and the storable check have one implementation.
class AdjustmentDelta {
  const AdjustmentDelta({
    required this.balanceBefore,
    required this.targetBalance,
  });

  final BigInt balanceBefore;
  final BigInt targetBalance;

  /// Signed amount stored as the adjustment transaction.
  BigInt get difference => targetBalance - balanceBefore;

  /// Whether the difference fits the single amount storage limit.
  bool get isStorable => difference.abs() <= BigInt.from(kMaxMinorAmount);

  int? get storableDifference => isStorable ? difference.toInt() : null;
}

/// Result of previewing a single balance adjustment.
class AdjustmentPreview extends AdjustmentDelta {
  const AdjustmentPreview({
    required super.balanceBefore,
    required super.targetBalance,
  });
}

/// One committed row as the balance cursor sees it.
class AdjustmentOrderedRow {
  const AdjustmentOrderedRow({
    required this.id,
    required this.occurredAtMs,
    required this.delta,
  });

  final int id;
  final int occurredAtMs;
  final BigInt delta;
}

/// Ordering and difference rules for balance adjustments.
abstract final class AdjustmentRules {
  /// Orders two events by `(occurred_at_ms, id)`.
  ///
  /// A null [id] is a pending item that has not been stored yet: it sorts after
  /// every committed row at the same instant. Two pending items at the same
  /// instant are indistinguishable here; the batch planner keeps their join
  /// order.
  static int compareOrder({
    required int occurredAtMs,
    required int? id,
    required int otherOccurredAtMs,
    required int? otherId,
  }) {
    final byTime = occurredAtMs.compareTo(otherOccurredAtMs);
    if (byTime != 0) {
      return byTime;
    }
    if (id == null && otherId == null) {
      return 0;
    }
    if (id == null) {
      return 1;
    }
    if (otherId == null) {
      return -1;
    }
    return id.compareTo(otherId);
  }

  /// Whether another transaction sorts before the adjustment being saved.
  ///
  /// A new adjustment sorts after existing rows at the same instant, an edited
  /// adjustment keeps its own id and never counts itself.
  static bool occursBefore({
    required int occurredAtMs,
    required int id,
    required int candidateOccurredAtMs,
    required int? candidateId,
    required int? excludedId,
  }) {
    if (id == excludedId) {
      return false;
    }
    return compareOrder(
          occurredAtMs: occurredAtMs,
          id: id,
          otherOccurredAtMs: candidateOccurredAtMs,
          otherId: candidateId,
        ) <
        0;
  }

  /// Sum of [rows] that sort before the candidate adjustment.
  ///
  /// The caller reads the rows; this cursor owns the ordering decision, so the
  /// single write and the batch planner cannot drift apart.
  static BigInt balanceBefore({
    required Iterable<AdjustmentOrderedRow> rows,
    required int candidateOccurredAtMs,
    required int? candidateId,
    required int? excludedId,
  }) {
    var total = BigInt.zero;
    for (final row in rows) {
      if (row.id == excludedId) {
        continue;
      }
      if (occursBefore(
        occurredAtMs: row.occurredAtMs,
        id: row.id,
        candidateOccurredAtMs: candidateOccurredAtMs,
        candidateId: candidateId,
        excludedId: excludedId,
      )) {
        total += row.delta;
      }
    }
    return total;
  }

  static AdjustmentPreview preview({
    required BigInt balanceBefore,
    required BigInt targetBalance,
  }) => AdjustmentPreview(
    balanceBefore: balanceBefore,
    targetBalance: targetBalance,
  );
}
