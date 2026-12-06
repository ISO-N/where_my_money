import '../models/account_reconciliation.dart';
import '../models/transaction_change.dart';
import '../models/transaction_record.dart';

/// Pure reconciliation rules shared by every write path.
///
/// The rules never read or write the database: callers collect the actual
/// before/after rows of one commit together with the current reconciliation
/// states and get back the review markers to store in the same transaction.
abstract final class ReconciliationRules {
  /// Earliest instant each affected account must review, keyed by account id.
  ///
  /// Only an actually stored field or tag change counts. Each row is examined
  /// with its own accounts, so moving a row from account A at time t1 to
  /// account B at time t2 marks A with t1 and B with t2 and never checks B
  /// against A's old instant. Every non-null side of a change is checked with
  /// that account's own cutoff, which covers transfers, deletes and edits that
  /// cross the cutoff in either direction.
  ///
  /// Existing markers only move earlier: a later change never postpones a
  /// review the ledger still owes. Accounts without a confirmation are skipped,
  /// because a never reconciled account must stay never reconciled.
  static Map<int, int> reviewStarts({
    required Iterable<TransactionWriteChange> changes,
    required Map<int, AccountReconciliationState> states,
  }) {
    final candidates = <int, int>{};
    for (final change in changes) {
      if (!change.changesStoredRow) {
        continue;
      }
      for (final row in <TransactionRecord?>[change.before, change.after]) {
        if (row == null) {
          continue;
        }
        _considerRow(candidates, states, row, row.sourceAccountId);
        final destinationId = row.destinationAccountId;
        if (destinationId != null) {
          _considerRow(candidates, states, row, destinationId);
        }
      }
    }
    return candidates;
  }

  static void _considerRow(
    Map<int, int> candidates,
    Map<int, AccountReconciliationState> states,
    TransactionRecord row,
    int accountId,
  ) {
    final state = states[accountId];
    if (state == null) {
      return;
    }
    final occurredAtMs = row.occurredAt.occurredAtMs;
    if (occurredAtMs >= state.cutoffAtMs) {
      // A row at or after the cutoff is simply not reconciled yet; it does not
      // retroactively reopen an already checked range.
      return;
    }
    final current = candidates[accountId];
    if (current == null || occurredAtMs < current) {
      candidates[accountId] = occurredAtMs;
    }
  }

  /// Merges the new markers of [reviewStarts] with existing ones.
  ///
  /// The result keeps the earliest instant ever recorded, so a second, later
  /// historical change cannot hide an older review.
  static Map<int, AccountReconciliationState> applyReviewStarts({
    required Map<int, AccountReconciliationState> states,
    required Map<int, int> reviewStarts,
  }) {
    final updated = <int, AccountReconciliationState>{};
    for (final entry in reviewStarts.entries) {
      final state = states[entry.key];
      if (state == null) {
        continue;
      }
      final existing = state.reviewFromMs;
      final merged = existing == null || entry.value < existing
          ? entry.value
          : existing;
      if (merged == existing) {
        continue;
      }
      updated[entry.key] = state.withReviewFrom(merged);
    }
    return updated;
  }

  /// Whether [range] actually covers the outstanding review of [state].
  ///
  /// Compared on real instants, not on nominal date text, so switching the
  /// reconciliation zone cannot fake coverage.
  static bool coversReview({
    required ReconciliationRange range,
    required AccountReconciliationState? state,
  }) {
    final reviewFrom = state?.reviewFromMs;
    if (reviewFrom == null) {
      return true;
    }
    return range.startAtMs <= reviewFrom &&
        range.endExclusiveMs >= state!.cutoffAtMs;
  }

  /// First instant the account still owes a check for, null when it owes none.
  ///
  /// Null means "count every row", i.e. the account was never reconciled.
  static int? unreconciledFromMs(AccountReconciliationState? state) =>
      state?.unreconciledFromMs;
}
