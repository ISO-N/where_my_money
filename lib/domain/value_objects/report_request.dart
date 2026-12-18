import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/logical_transaction.dart';
import 'currency.dart';
import 'transaction_query.dart';

final class ReportRequest {
  ReportRequest({
    this.startDate,
    this.endDateExclusive,
    this.timezone,
    Set<String>? accountIds,
    Set<String>? excludedCategoryIds,
    this.categoryLevel = 2,
    this.targetCurrency,
    this.valuationAsOf,
    this.groupKind = TransactionKind.expense,
    this.topN,
    this.recentLimit = 10,
  }) : accountIds = accountIds == null ? null : Set.unmodifiable(accountIds),
       excludedCategoryIds = excludedCategoryIds == null
           ? null
           : Set.unmodifiable(excludedCategoryIds) {
    if ((startDate == null) != (endDateExclusive == null) ||
        (startDate != null && startDate!.compareTo(endDateExclusive!) > 0)) {
      throw const ValidationFailure(
        'Report dates must form a half-open local interval.',
      );
    }
    if (timezone != null) LedgerCalendar.validateTimezone(timezone!);
    if (targetCurrency != null) Currency(targetCurrency!);
    if ((valuationAsOf != null && valuationAsOf! < 0) ||
        !{1, 2}.contains(categoryLevel) ||
        (topN != null && topN! < 1) ||
        recentLimit < 0 ||
        recentLimit > 100 ||
        !{
          TransactionKind.income,
          TransactionKind.expense,
        }.contains(groupKind)) {
      throw const ValidationFailure('Invalid report options.');
    }
    for (final id in {...?accountIds, ...?excludedCategoryIds}) {
      UuidV7.parse(id);
    }
  }
  final LocalDate? startDate, endDateExclusive;
  final String? timezone, targetCurrency;

  /// Null uses saved default scope, then statistics participation flags. Empty is none.
  final Set<String>? accountIds, excludedCategoryIds;
  final int categoryLevel;
  final int? valuationAsOf, topN;
  final TransactionKind groupKind;
  final int recentLimit;
}

final class AssetReportRequest {
  AssetReportRequest({
    Set<String>? accountIds,
    this.targetCurrency,
    this.valuationAsOf,
  }) : accountIds = accountIds == null ? null : Set.unmodifiable(accountIds) {
    asReportRequest();
  }
  final Set<String>? accountIds;
  final String? targetCurrency;
  final int? valuationAsOf;
  ReportRequest asReportRequest() => ReportRequest(
    accountIds: accountIds,
    targetCurrency: targetCurrency,
    valuationAsOf: valuationAsOf,
  );
}

final class ReportScope {
  ReportScope({
    required this.timezone,
    required this.startDate,
    required this.endDateExclusive,
    required this.utcRange,
    required Set<String> accountIds,
    required Set<String> excludedCategoryIds,
    required Set<String> hiddenAccountIds,
    required Set<String> unavailableAccountIds,
    required this.usesDefaultAccounts,
    required this.categoryLevel,
    required this.targetCurrency,
    required this.valuationAsOf,
  }) : accountIds = Set.unmodifiable(accountIds),
       excludedCategoryIds = Set.unmodifiable(excludedCategoryIds),
       hiddenAccountIds = Set.unmodifiable(hiddenAccountIds),
       unavailableAccountIds = Set.unmodifiable(unavailableAccountIds);
  final String timezone, targetCurrency;
  final LocalDate startDate, endDateExclusive;
  final UtcDateRange utcRange;
  final Set<String> accountIds,
      excludedCategoryIds,
      hiddenAccountIds,
      unavailableAccountIds;
  final bool usesDefaultAccounts;
  final int categoryLevel, valuationAsOf;

  bool contains(LogicalTransaction t, {bool ordinaryOnly = true}) {
    final d = t.details;
    return !t.metadata.isDeleted &&
        (!ordinaryOnly ||
            d.kind == TransactionKind.income ||
            d.kind == TransactionKind.expense) &&
        d.occurredAt >= utcRange.startInclusiveMs &&
        d.occurredAt < utcRange.endExclusiveMs &&
        d.accountIds.any(accountIds.contains) &&
        !excludedCategoryIds.contains(d.categoryId);
  }

  /// Pins timezone and empty/excluded scope so ledger drilldown cannot widen it.
  TransactionQuery query({
    Set<TransactionKind> kinds = const {
      TransactionKind.income,
      TransactionKind.expense,
    },
    Set<String> categoryIds = const {},
    Set<String>? accounts,
    TransactionCursor? cursor,
    int limit = 50,
  }) {
    final selected = accounts == null
        ? accountIds
        : accounts.intersection(accountIds);
    return TransactionQuery(
      startDate: startDate,
      endDateExclusive: endDateExclusive,
      timezone: timezone,
      matchNone: selected.isEmpty,
      accountIds: selected,
      kinds: kinds,
      categoryIds: categoryIds,
      excludedCategoryIds: excludedCategoryIds,
      cursor: cursor,
      limit: limit,
    );
  }
}
