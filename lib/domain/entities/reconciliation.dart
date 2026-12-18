import '../value_objects/transaction_query.dart';
import 'account.dart';
import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/ledger_calendar.dart';

final class AccountStatementQuery {
  AccountStatementQuery({
    required this.accountId,
    this.startDate,
    this.endDateExclusive,
    this.timezone,
  }) {
    UuidV7.parse(accountId);
    if (timezone != null) LedgerCalendar.validateTimezone(timezone!);
    if (startDate != null &&
        endDateExclusive != null &&
        startDate!.compareTo(endDateExclusive!) > 0) {
      throw const ValidationFailure(
        'Statement date range is reversed.',
        field: 'dateRange',
      );
    }
  }

  final AccountId accountId;
  final LocalDate? startDate;
  final LocalDate? endDateExclusive;
  final String? timezone;

  @override
  bool operator ==(Object other) =>
      other is AccountStatementQuery &&
      other.accountId == accountId &&
      other.startDate == startDate &&
      other.endDateExclusive == endDateExclusive &&
      other.timezone == timezone;

  @override
  int get hashCode =>
      Object.hash(accountId, startDate, endDateExclusive, timezone);
}

final class AccountStatementEntry {
  const AccountStatementEntry({
    required this.posting,
    required this.openingBalance,
    required this.closingBalance,
    required this.inflow,
    required this.outflow,
  });

  final AccountPosting posting;
  final BigInt openingBalance;
  final BigInt closingBalance;
  final BigInt inflow;
  final BigInt outflow;

  BigInt get delta => BigInt.from(posting.deltaMinor);
}

final class AccountStatement {
  const AccountStatement({
    required this.accountId,
    required this.currencyCode,
    required this.openingBalance,
    required this.closingBalance,
    required this.totalInflows,
    required this.totalOutflows,
    required this.entries,
    required this.unreconciledCount,
    required this.reconciledUntilAt,
  });

  final AccountId accountId;
  final String currencyCode;
  final BigInt openingBalance;
  final BigInt closingBalance;
  final BigInt totalInflows;
  final BigInt totalOutflows;
  final List<AccountStatementEntry> entries;
  final int unreconciledCount;
  final int? reconciledUntilAt;

  BigInt get netChange => totalInflows - totalOutflows;
}

/// Accumulates live postings forward from the account baseline (zero).
///
/// Postings passed in may be in any order; they are sorted by
/// `(occurredAt, transactionId)` and only postings before [endExclusive] count.
/// Opening balance is the accumulated value before [startInclusive], closing
/// balance is the accumulated value after all included pre-end postings, and
/// each entry carries the balance immediately before and after that posting.
AccountStatement computeAccountStatement({
  required Account account,
  required Iterable<AccountPosting> postings,
  int? startInclusive,
  int? endExclusive,
  int unreconciledCount = 0,
}) {
  final sorted =
      postings
          .where(
            (posting) =>
                posting.transaction.metadata.isDeleted == false &&
                posting.accountId == account.id,
          )
          .where(
            (posting) =>
                endExclusive == null ||
                posting.transaction.details.occurredAt < endExclusive,
          )
          .toList()
        ..sort((left, right) {
          final time = left.transaction.details.occurredAt.compareTo(
            right.transaction.details.occurredAt,
          );
          if (time != 0) return time;
          return left.transaction.id.compareTo(right.transaction.id);
        });

  var running = BigInt.zero;
  var openingBalance = BigInt.zero;
  var totalInflows = BigInt.zero;
  var totalOutflows = BigInt.zero;
  final entries = <AccountStatementEntry>[];
  for (final posting in sorted) {
    final before = running;
    running += BigInt.from(posting.deltaMinor);
    final occurredAt = posting.transaction.details.occurredAt;
    if (startInclusive != null && occurredAt < startInclusive) {
      openingBalance = running;
      continue;
    }
    final (inflow, outflow) = _periodFlow(account.details.nature, posting);
    totalInflows += inflow;
    totalOutflows += outflow;
    entries.add(
      AccountStatementEntry(
        posting: posting,
        openingBalance: before,
        closingBalance: running,
        inflow: inflow,
        outflow: outflow,
      ),
    );
  }
  return AccountStatement(
    accountId: account.id,
    currencyCode: account.details.currencyCode,
    openingBalance: openingBalance,
    closingBalance: running,
    totalInflows: totalInflows,
    totalOutflows: totalOutflows,
    entries: List.unmodifiable(entries),
    unreconciledCount: unreconciledCount,
    reconciledUntilAt: account.reconciledUntilAt,
  );
}

(BigInt, BigInt) _periodFlow(AccountNature nature, AccountPosting posting) {
  final d = posting.transaction.details;
  final primary = BigInt.from(d.amountMinor);
  return switch (posting.direction) {
    PostingDirection.opening =>
      nature == AccountNature.asset
          ? (primary, BigInt.zero)
          : (BigInt.zero, -primary),
    PostingDirection.income => (primary, BigInt.zero),
    PostingDirection.expense => (BigInt.zero, primary),
    PostingDirection.transferOut => (BigInt.zero, BigInt.from(d.amountMinor)),
    PostingDirection.transferIn => (
      BigInt.from(d.counterAmountMinor ?? posting.deltaMinor),
      BigInt.zero,
    ),
  };
}
