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
    List<TransactionTagFilter> tagFilters = const [],
    this.noTags = false,
    this.categoryLevel = 2,
    this.targetCurrency,
    this.valuationAsOf,
    this.groupKind = TransactionKind.expense,
    this.topN,
    this.recentLimit = 10,
  }) : accountIds = accountIds == null ? null : Set.unmodifiable(accountIds),
       excludedCategoryIds = excludedCategoryIds == null
           ? null
           : Set.unmodifiable(excludedCategoryIds),
       tagFilters = List.unmodifiable(tagFilters) {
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
        (noTags && this.tagFilters.isNotEmpty) ||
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
  final List<TransactionTagFilter> tagFilters;
  final bool noTags;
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
    Iterable<TransactionTagFilter> tagFilters = const [],
    this.noTags = false,
    required this.usesDefaultAccounts,
    required this.categoryLevel,
    required this.targetCurrency,
    required this.valuationAsOf,
  }) : accountIds = Set.unmodifiable(accountIds),
       excludedCategoryIds = Set.unmodifiable(excludedCategoryIds),
       hiddenAccountIds = Set.unmodifiable(hiddenAccountIds),
       unavailableAccountIds = Set.unmodifiable(unavailableAccountIds),
       tagFilters = List.unmodifiable(tagFilters);
  final String timezone, targetCurrency;
  final LocalDate startDate, endDateExclusive;
  final UtcDateRange utcRange;
  final Set<String> accountIds,
      excludedCategoryIds,
      hiddenAccountIds,
      unavailableAccountIds;
  final List<TransactionTagFilter> tagFilters;
  final bool noTags;
  final bool usesDefaultAccounts;
  final int categoryLevel, valuationAsOf;

  bool matchesTags(Set<String> tagIds) {
    if (noTags && tagIds.isNotEmpty) return false;
    for (final filter in tagFilters) {
      final matched = tagIds.intersection(filter.tagIds).length;
      final passes = switch (filter.mode) {
        TransactionTagMatch.hasAny => matched > 0,
        TransactionTagMatch.hasAll => matched == filter.tagIds.length,
        TransactionTagMatch.notHasAny => matched == 0,
        TransactionTagMatch.notHasAll => matched < filter.tagIds.length,
      };
      if (!passes) return false;
    }
    return true;
  }

  bool contains(
    LogicalTransaction t, {
    bool ordinaryOnly = true,
    Set<String> tagIds = const {},
  }) {
    final d = t.details;
    return !t.metadata.isDeleted &&
        (!ordinaryOnly ||
            d.kind == TransactionKind.income ||
            d.kind == TransactionKind.expense) &&
        d.occurredAt >= utcRange.startInclusiveMs &&
        d.occurredAt < utcRange.endExclusiveMs &&
        d.accountIds.any(accountIds.contains) &&
        !excludedCategoryIds.contains(d.categoryId) &&
        matchesTags(tagIds);
  }

  /// Pins timezone and empty/excluded scope so ledger drilldown cannot widen it.
  TransactionQuery query({
    Set<TransactionKind> kinds = const {
      TransactionKind.income,
      TransactionKind.expense,
    },
    Set<String> categoryIds = const {},
    Set<String>? accounts,
    LocalDate? startDate,
    LocalDate? endDateExclusive,
    TransactionCursor? cursor,
    int limit = 50,
  }) {
    final selected = accounts == null
        ? accountIds
        : accounts.intersection(accountIds);
    return TransactionQuery(
      startDate: startDate ?? this.startDate,
      endDateExclusive: endDateExclusive ?? this.endDateExclusive,
      timezone: timezone,
      matchNone: selected.isEmpty,
      accountIds: selected,
      kinds: kinds,
      categoryIds: categoryIds,
      excludedCategoryIds: excludedCategoryIds,
      tagFilters: tagFilters,
      noTags: noTags,
      cursor: cursor,
      limit: limit,
    );
  }
}
