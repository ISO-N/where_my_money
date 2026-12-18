import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/logical_transaction.dart';
import 'currency.dart';

enum TransferAmountSide { source, target, either }

final class OriginalAmountRange {
  OriginalAmountRange({
    required this.currencyCode,
    this.minMinor,
    this.maxMinor,
    this.transferSide = TransferAmountSide.either,
  }) {
    Currency(currencyCode);
    if (minMinor != null && maxMinor != null && minMinor! > maxMinor!) {
      throw const ValidationFailure(
        'Amount range is reversed.',
        field: 'amount',
      );
    }
  }
  final String currencyCode;
  final int? minMinor;
  final int? maxMinor;
  final TransferAmountSide transferSide;
}

final class TransactionCursor {
  TransactionCursor(this.occurredAt, this.id) {
    UuidV7.parse(id);
    if (occurredAt < 0) throw const ValidationFailure('Invalid cursor time.');
  }
  final int occurredAt;
  final String id;
}

/// Dates are half-open local dates in the persisted ledger timezone. An empty
/// filter set means all. Currency is mandatory whenever an amount filter exists.
final class TransactionQuery {
  TransactionQuery({
    this.timezone,
    this.matchNone = false,
    this.startDate,
    this.endDateExclusive,
    Set<TransactionKind> kinds = const {},
    Set<String> accountIds = const {},
    Set<String> categoryIds = const {},
    Set<String> excludedCategoryIds = const {},
    this.amount,
    this.noteKeyword,
    this.cursor,
    this.limit = 50,
  }) : kinds = Set.unmodifiable(kinds),
       accountIds = Set.unmodifiable(accountIds),
       categoryIds = Set.unmodifiable(categoryIds),
       excludedCategoryIds = Set.unmodifiable(excludedCategoryIds) {
    if (timezone != null) LedgerCalendar.validateTimezone(timezone!);
    if (limit < 1 || limit > 500) {
      throw const ValidationFailure('Page size must be 1..500.');
    }
    if (startDate != null &&
        endDateExclusive != null &&
        startDate!.compareTo(endDateExclusive!) > 0) {
      throw const ValidationFailure('Date range is reversed.');
    }
    for (final id in {...accountIds, ...categoryIds, ...excludedCategoryIds}) {
      UuidV7.parse(id);
    }
    if (noteKeyword?.contains(String.fromCharCode(0)) == true) {
      throw const ValidationFailure('Search cannot contain NUL.');
    }
  }
  final LocalDate? startDate;
  final String? timezone;
  final bool matchNone;
  final Set<String> excludedCategoryIds;
  final LocalDate? endDateExclusive;
  final Set<TransactionKind> kinds;
  final Set<String> accountIds;
  final Set<String> categoryIds;
  final OriginalAmountRange? amount;
  final String? noteKeyword;
  final TransactionCursor? cursor;
  final int limit;
}

final class Page<T> {
  Page(Iterable<T> items, this.nextCursor) : items = List.unmodifiable(items);
  final List<T> items;
  final TransactionCursor? nextCursor;
}

final class AccountQuery {
  AccountQuery({this.includeHidden = false, Set<String> ids = const {}})
    : ids = Set.unmodifiable(ids);
  final bool includeHidden;
  final Set<String> ids;
}

enum PostingDirection { opening, income, expense, transferOut, transferIn }

final class AccountPosting {
  const AccountPosting({
    required this.transaction,
    required this.accountId,
    required this.currencyCode,
    required this.deltaMinor,
    required this.direction,
  });
  final LogicalTransaction transaction;
  final String accountId;
  final String currencyCode;
  final int deltaMinor;
  final PostingDirection direction;
  String get transactionId => transaction.id;
}
