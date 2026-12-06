import 'ledger_time.dart';
import 'transaction_kind.dart';

/// A date range of natural days reconciled in one explicit time zone.
///
/// [startDate] and [endDate] keep the nominal dates the user selected, both
/// inclusive. Boundaries are already resolved to concrete instants:
/// `[startAtMs, endExclusiveMs)` uses the first valid moment of the start day
/// and the first valid moment after the last day, so daylight saving changes,
/// skipped days and repeated midnights are handled by the calendar rather than
/// by adding 24 hours.
class ReconciliationRange {
  ReconciliationRange({
    required this.startDate,
    required this.endDate,
    required this.timezoneId,
    required this.startAtMs,
    required this.endExclusiveMs,
  });

  /// First nominal day, using UTC calendar components only.
  final DateTime startDate;

  /// Last nominal day, inclusive.
  final DateTime endDate;

  /// Canonical zone identifier the range was resolved in.
  final String timezoneId;

  /// Inclusive start instant in UTC milliseconds.
  final int startAtMs;

  /// Exclusive end instant in UTC milliseconds.
  final int endExclusiveMs;

  String get startDateText => formatLocalDate(startDate);

  String get endDateText => formatLocalDate(endDate);

  /// True when both boundaries fall on the same instant.
  ///
  /// Reconciling only a calendar day that was skipped entirely produces this
  /// valid empty range; it is not an inverted range.
  bool get isEmpty => startAtMs >= endExclusiveMs;

  /// Number of milliseconds the range actually spans.
  int get lengthMs => endExclusiveMs - startAtMs;

  /// Whether [occurredAtMs] belongs to this range.
  bool contains(int occurredAtMs) =>
      occurredAtMs >= startAtMs && occurredAtMs < endExclusiveMs;

  /// Whether this range cuts off at or after [cutoffAtMs].
  bool endsAtOrAfter(int cutoffAtMs) => endExclusiveMs >= cutoffAtMs;
}

/// Last confirmed reconciliation state of one funding account.
///
/// A missing state means the account was never reconciled: the application
/// never invents a confirmation date for it.
class AccountReconciliationState {
  const AccountReconciliationState({
    required this.confirmedLocalDate,
    required this.timezoneId,
    required this.cutoffAtMs,
    required this.confirmedAtMs,
    required this.reviewFromMs,
    required this.stateRevision,
  });

  /// Fixed width `YYYY-MM-DD` of the confirmed cutoff day.
  final String confirmedLocalDate;

  /// Zone the confirmation was saved in.
  final String timezoneId;

  /// Exclusive cutoff instant: everything earlier counts as checked.
  final int cutoffAtMs;

  /// When the confirmation was committed.
  final int confirmedAtMs;

  /// Earliest instant that invalidated the confirmation, null when clean.
  final int? reviewFromMs;

  /// Monotonic state version, 1 after the first confirmation.
  final int stateRevision;

  bool get needsReview => reviewFromMs != null;

  /// First instant that must be re-counted to confirm again.
  ///
  /// The review start always wins when it is earlier than the cutoff.
  int get unreconciledFromMs {
    final review = reviewFromMs;
    if (review == null || review > cutoffAtMs) {
      return cutoffAtMs;
    }
    return review;
  }

  /// Same state with a different review marker, used by the write helpers.
  AccountReconciliationState withReviewFrom(int? reviewFromMs) {
    return AccountReconciliationState(
      confirmedLocalDate: confirmedLocalDate,
      timezoneId: timezoneId,
      cutoffAtMs: cutoffAtMs,
      confirmedAtMs: confirmedAtMs,
      reviewFromMs: reviewFromMs,
      stateRevision: stateRevision,
    );
  }

  AccountReconciliationState withRevision(int stateRevision) {
    return AccountReconciliationState(
      confirmedLocalDate: confirmedLocalDate,
      timezoneId: timezoneId,
      cutoffAtMs: cutoffAtMs,
      confirmedAtMs: confirmedAtMs,
      reviewFromMs: reviewFromMs,
      stateRevision: stateRevision,
    );
  }
}

/// Account plus reconciliation state read from one ledger snapshot.
class AccountReconciliationSummary {
  AccountReconciliationSummary({
    required this.accountId,
    required this.accountName,
    required this.currencyCode,
    required this.currencyMinorDigits,
    required this.balanceMinor,
    required this.ledgerRevision,
    required this.state,
    required this.unreconciledCount,
  });

  final int accountId;
  final String accountName;
  final String currencyCode;
  final int currencyMinorDigits;

  /// Book balance of the whole account, computed from committed rows.
  final BigInt balanceMinor;

  /// Version of the account's transactions the snapshot was read at.
  final int ledgerRevision;

  /// Null when the account was never reconciled.
  final AccountReconciliationState? state;

  /// Every currently unreconciled row of the account, not just the visible
  /// range. A transfer row of this account counts once.
  final int unreconciledCount;
}

/// One transaction inside a reconciliation preview.
class ReconciliationEntry {
  const ReconciliationEntry({
    required this.transactionId,
    required this.kind,
    required this.occurredAtMs,
    required this.localDate,
    required this.timeLabel,
    required this.deltaMinor,
    required this.balanceAfterMinor,
    required this.note,
    required this.counterpartyName,
  });

  final int transactionId;
  final TransactionKind kind;

  /// Recorded instant in UTC milliseconds, used for ordering.
  final int occurredAtMs;

  /// `YYYY-MM-DD` rendered in the reconciliation zone.
  final String localDate;

  /// `HH:mm` rendered in the reconciliation zone.
  final String timeLabel;

  /// Signed change of this account, in the account currency minor units.
  final BigInt deltaMinor;

  /// Account balance after applying this row.
  final BigInt balanceAfterMinor;

  final String note;

  /// Transfer counterpart, null for the other kinds.
  final String? counterpartyName;

  bool get isZeroChange => deltaMinor == BigInt.zero;
}

/// Immutable preview of a reconciliation range for one account.
///
/// Everything in here was read from the same ledger snapshot, including the
/// unreconciled count and the account transaction revision. Confirming compares
/// exactly these values again inside the write transaction.
class ReconciliationPreview {
  ReconciliationPreview({
    required this.range,
    required this.accountId,
    required this.accountName,
    required this.currencyCode,
    required this.currencyMinorDigits,
    required this.ledgerRevision,
    required this.state,
    required this.openingBalanceMinor,
    required List<ReconciliationEntry> entries,
    required this.closingBalanceMinor,
    required this.unreconciledCount,
    required this.coveredReviewFromMs,
    required this.requiredReviewCutoffAtMs,
  }) : entries = List<ReconciliationEntry>.unmodifiable(entries);

  final ReconciliationRange range;
  final int accountId;
  final String accountName;
  final String currencyCode;
  final int currencyMinorDigits;

  /// Account transaction version at preview time.
  final int ledgerRevision;

  /// Reconciliation state at preview time, null when never reconciled.
  final AccountReconciliationState? state;

  final BigInt openingBalanceMinor;

  /// Rows of `[range.startAtMs, range.endExclusiveMs)` ordered by
  /// `(occurredAtMs, id)`.
  final List<ReconciliationEntry> entries;

  final BigInt closingBalanceMinor;

  /// The account's whole unreconciled row count at preview time.
  final int unreconciledCount;

  /// Earliest instant the outstanding review still needs, null when clean.
  final int? coveredReviewFromMs;

  /// Original cutoff the outstanding review must reach, null when clean.
  final int? requiredReviewCutoffAtMs;

  bool get isEmpty => entries.isEmpty;

  bool get needsReview => state?.needsReview ?? false;

  /// Whether this range covers the outstanding review so confirming clears it.
  ///
  /// The comparison is on real instants: a range whose nominal dates look wide
  /// enough but whose converted boundaries fall short is not covered.
  bool get coversReview {
    final reviewFrom = coveredReviewFromMs;
    final cutoff = requiredReviewCutoffAtMs;
    if (reviewFrom == null || cutoff == null) {
      return true;
    }
    return range.startAtMs <= reviewFrom && range.endExclusiveMs >= cutoff;
  }

  /// Whether the user may confirm this preview right now.
  bool get canConfirm => coversReview;

  /// Token binding this preview's account, currency, conditions and versions.
  ReconciliationPreviewToken get token => ReconciliationPreviewToken(
    accountId: accountId,
    currencyCode: currencyCode,
    currencyMinorDigits: currencyMinorDigits,
    startDate: range.startDate,
    endDate: range.endDate,
    timezoneId: range.timezoneId,
    startAtMs: range.startAtMs,
    endExclusiveMs: range.endExclusiveMs,
    ledgerRevision: ledgerRevision,
    stateRevision: state?.stateRevision,
    stateCutoffAtMs: state?.cutoffAtMs,
    stateConfirmedLocalDate: state?.confirmedLocalDate,
    stateTimezoneId: state?.timezoneId,
    stateReviewFromMs: state?.reviewFromMs,
  );
}

/// Immutable confirmation token of one reconciliation preview.
///
/// It repeats the account, currency, explicit conditions and both versions, so
/// the write transaction can rebuild the boundaries instead of trusting a caller
/// supplied cutoff and can reject a stale preview.
class ReconciliationPreviewToken {
  ReconciliationPreviewToken({
    required this.accountId,
    required this.currencyCode,
    required this.currencyMinorDigits,
    required this.startDate,
    required this.endDate,
    required this.timezoneId,
    required this.startAtMs,
    required this.endExclusiveMs,
    required this.ledgerRevision,
    required this.stateRevision,
    required this.stateCutoffAtMs,
    required this.stateConfirmedLocalDate,
    required this.stateTimezoneId,
    required this.stateReviewFromMs,
  });

  final int accountId;
  final String currencyCode;
  final int currencyMinorDigits;
  final DateTime startDate;
  final DateTime endDate;
  final String timezoneId;
  final int startAtMs;
  final int endExclusiveMs;

  /// Account transaction version the preview was read at.
  final int ledgerRevision;

  /// Reconciliation state version at preview time, null when never reconciled.
  final int? stateRevision;
  final int? stateCutoffAtMs;
  final String? stateConfirmedLocalDate;
  final String? stateTimezoneId;
  final int? stateReviewFromMs;

  String get startDateText => formatLocalDate(startDate);

  String get endDateText => formatLocalDate(endDate);

  /// The nominal dates and zone as user facing text.
  String get conditionsLabel => '$startDateText – $endDateText · $timezoneId';

  /// Rebuilds the state part of the token, null when never reconciled.
  AccountReconciliationState? get state {
    final revision = stateRevision;
    final cutoff = stateCutoffAtMs;
    final date = stateConfirmedLocalDate;
    final zone = stateTimezoneId;
    if (revision == null || cutoff == null || date == null || zone == null) {
      return null;
    }
    return AccountReconciliationState(
      confirmedLocalDate: date,
      timezoneId: zone,
      cutoffAtMs: cutoff,
      confirmedAtMs: 0,
      reviewFromMs: stateReviewFromMs,
      stateRevision: revision,
    );
  }
}

/// Outcome of one confirmation attempt.
sealed class ReconciliationConfirmResult {
  const ReconciliationConfirmResult();
}

/// The confirmation was committed.
final class ReconciliationConfirmed extends ReconciliationConfirmResult {
  const ReconciliationConfirmed({
    required this.state,
    required this.unreconciledCount,
  });

  final AccountReconciliationState state;

  /// The account's unreconciled count after the confirmation.
  final int unreconciledCount;
}

/// The preview is stale; nothing was written.
///
/// [preview] is the freshly read snapshot the user has to confirm again.
final class ReconciliationStale extends ReconciliationConfirmResult {
  ReconciliationStale({required this.preview, required this.message});

  final ReconciliationPreview preview;
  final String message;
}

/// The account disappeared or changed currency; nothing was written.
final class ReconciliationAccountRejected
    extends ReconciliationConfirmResult {
  const ReconciliationAccountRejected({required this.message});

  final String message;
}

/// The range does not cover the outstanding review; nothing was written and the
/// review marker is kept.
final class ReconciliationCoverageInsufficient
    extends ReconciliationConfirmResult {
  ReconciliationCoverageInsufficient({
    required this.preview,
    required this.message,
  });

  /// Fresh preview of the same conditions, showing what must be widened.
  final ReconciliationPreview preview;
  final String message;
}
