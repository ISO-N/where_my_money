import 'transaction_record.dart';

/// Rows touched by one write, expressed as before/after state.
///
/// Callers collect every change of a commit and hand the list to the shared
/// write helper, which derives account revisions and reconciliation review
/// markers from the same explicit old/new pair.
///
/// * a create has only [after],
/// * a delete has only [before],
/// * an edit has both, and [tagIdsBefore]/[tagIdsAfter] make a tag-only change
///   visible,
/// * a no-op edit has both, identical values, and an unchanged tag set, so
///   [changesStoredRow] is false and nothing is written for that item.
class TransactionWriteChange {
  const TransactionWriteChange({
    required this.before,
    required this.after,
    required this.tagIdsBefore,
    required this.tagIdsAfter,
  });

  /// The saved row before this write, null when creating.
  final TransactionRecord? before;

  /// The row as it will be stored, null when deleting.
  final TransactionRecord? after;

  final Set<int> tagIdsBefore;
  final Set<int> tagIdsAfter;

  bool get createsRow => before == null && after != null;

  bool get deletesRow => before != null && after == null;

  bool get replacesRow => before != null && after != null;

  /// Accounts whose balance and revision are affected by this change.
  Set<int> get affectedAccountIds => <int>{
    if (before != null) before!.sourceAccountId,
    if (before?.destinationAccountId != null) before!.destinationAccountId!,
    if (after != null) after!.sourceAccountId,
    if (after?.destinationAccountId != null) after!.destinationAccountId!,
  };

  /// Whether a stored field or a tag link actually changes.
  bool get changesStoredRow {
    if (before == null || after == null) {
      return true;
    }
    final old = before!;
    final updated = after!;
    return old.kind != updated.kind ||
        old.sourceAccountId != updated.sourceAccountId ||
        old.currencyCode != updated.currencyCode ||
        old.amountMinor != updated.amountMinor ||
        old.destinationAccountId != updated.destinationAccountId ||
        old.destinationCurrencyCode != updated.destinationCurrencyCode ||
        old.destinationAmountMinor != updated.destinationAmountMinor ||
        old.categoryId != updated.categoryId ||
        old.occurredAt.occurredAtMs != updated.occurredAt.occurredAtMs ||
        old.occurredAt.timezoneId != updated.occurredAt.timezoneId ||
        old.occurredAt.utcOffsetMinutes != updated.occurredAt.utcOffsetMinutes ||
        old.note != updated.note ||
        old.isOpeningBalance != updated.isOpeningBalance ||
        !sameIntSet(tagIdsBefore, tagIdsAfter);
  }

  /// Whether any row of this change contains [accountId] on either side.
  bool touchesAccount(int accountId) => affectedAccountIds.contains(accountId);
}

/// Value equality for sets, used by confirmations and change detection.
bool sameIntSet<T>(Set<T> a, Set<T> b) {
  if (a.length != b.length) {
    return false;
  }
  for (final value in a) {
    if (!b.contains(value)) {
      return false;
    }
  }
  return true;
}
