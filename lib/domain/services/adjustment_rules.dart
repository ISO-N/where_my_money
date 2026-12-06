import '../money/money.dart';

/// Result of previewing a balance adjustment.
class AdjustmentPreview {
  AdjustmentPreview({required this.balanceBefore, required this.targetBalance});

  final BigInt balanceBefore;
  final BigInt targetBalance;

  /// Signed amount stored as the adjustment transaction.
  BigInt get difference => targetBalance - balanceBefore;

  /// Whether the difference fits the single amount storage limit.
  bool get isStorable => difference.abs() <= BigInt.from(kMaxMinorAmount);

  int? get storableDifference => isStorable ? difference.toInt() : null;
}

/// Ordering and difference rules for balance adjustments.
abstract final class AdjustmentRules {
  /// Whether another transaction sorts before the adjustment being saved.
  ///
  /// Ordering is `(occurred_at_ms, id)` ascending. A new adjustment sorts after
  /// existing rows at the same instant, an edited adjustment keeps its own id
  /// and never counts itself.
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
    if (occurredAtMs != candidateOccurredAtMs) {
      return occurredAtMs < candidateOccurredAtMs;
    }
    if (candidateId == null) {
      return true;
    }
    return id < candidateId;
  }

  static AdjustmentPreview preview({
    required BigInt balanceBefore,
    required BigInt targetBalance,
  }) => AdjustmentPreview(
    balanceBefore: balanceBefore,
    targetBalance: targetBalance,
  );
}
