import '../models/transaction_kind.dart';

/// Pure balance aggregation rules.
///
/// A transaction row contributes a signed delta to its source account and,
/// for transfers, an additional positive delta to its destination account.
abstract final class BalanceRules {
  /// Signed balance change on the source side.
  static BigInt sourceDelta(TransactionKind kind, int amountMinor) {
    final amount = BigInt.from(amountMinor);
    return switch (kind) {
      TransactionKind.income => amount,
      TransactionKind.expense => -amount,
      TransactionKind.transfer => -amount,
      TransactionKind.adjustment => amount,
    };
  }

  /// Signed balance change on the destination side of a transfer.
  static BigInt destinationDelta(int destinationAmountMinor) =>
      BigInt.from(destinationAmountMinor);
}
