import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/ledger_calendar.dart';
import 'currency.dart';
import 'report_request.dart';
import 'transaction_query.dart';

enum TrendGranularity { day, month, quarter, year }

void _validateTrendBase({
  required LocalDate startDate,
  required LocalDate endDateExclusive,
  required String? timezone,
  required Set<String>? accountIds,
  required Set<String>? excludedCategoryIds,
  required String? targetCurrency,
  required int? valuationAsOf,
}) {
  if (startDate.compareTo(endDateExclusive) > 0) {
    throw const ValidationFailure(
      'Trend dates must form a half-open local interval.',
      field: 'dateRange',
    );
  }
  if (timezone != null) LedgerCalendar.validateTimezone(timezone);
  if (targetCurrency != null) Currency(targetCurrency);
  if (valuationAsOf != null && valuationAsOf < 0) {
    throw const ValidationFailure('Invalid valuation time.');
  }
  for (final id in {...?accountIds, ...?excludedCategoryIds}) {
    UuidV7.parse(id);
  }
}

/// Cash-flow and income/expense trends always aggregate by Sum.
final class CashFlowTrendRequest {
  CashFlowTrendRequest({
    required this.startDate,
    required this.endDateExclusive,
    this.timezone,
    Set<String>? accountIds,
    Set<String>? excludedCategoryIds,
    List<TransactionTagFilter> tagFilters = const [],
    this.noTags = false,
    this.granularity = TrendGranularity.month,
    this.targetCurrency,
    this.valuationAsOf,
  }) : accountIds = accountIds == null ? null : Set.unmodifiable(accountIds),
       excludedCategoryIds = excludedCategoryIds == null
           ? null
           : Set.unmodifiable(excludedCategoryIds),
       tagFilters = List.unmodifiable(tagFilters) {
    _validateTrendBase(
      startDate: startDate,
      endDateExclusive: endDateExclusive,
      timezone: timezone,
      accountIds: this.accountIds,
      excludedCategoryIds: this.excludedCategoryIds,
      targetCurrency: targetCurrency,
      valuationAsOf: valuationAsOf,
    );
    if (granularity == TrendGranularity.day) {
      throw const ValidationFailure(
        'Cash-flow trends support month, quarter, or year.',
        field: 'granularity',
      );
    }
    if (noTags && this.tagFilters.isNotEmpty) {
      throw const ValidationFailure(
        'No-tag filter cannot be combined with tag clauses.',
        field: 'tag',
      );
    }
  }

  final LocalDate startDate, endDateExclusive;
  final String? timezone;

  /// Null uses saved/default statistics participation; empty is explicitly none.
  final Set<String>? accountIds, excludedCategoryIds;
  final List<TransactionTagFilter> tagFilters;
  final bool noTags;
  final TrendGranularity granularity;
  final String? targetCurrency;
  final int? valuationAsOf;

  ReportRequest asReportRequest() => ReportRequest(
    startDate: startDate,
    endDateExclusive: endDateExclusive,
    timezone: timezone,
    accountIds: accountIds,
    excludedCategoryIds: excludedCategoryIds,
    tagFilters: tagFilters,
    noTags: noTags,
    targetCurrency: targetCurrency,
    valuationAsOf: valuationAsOf,
  );
}

/// Asset trends reconstruct every account from all live history and use Last.
final class AssetTrendRequest {
  AssetTrendRequest({
    required this.startDate,
    required this.endDateExclusive,
    this.timezone,
    Set<String>? accountIds,
    this.granularity = TrendGranularity.day,
    this.targetCurrency,
    this.valuationAsOf,
  }) : accountIds = accountIds == null ? null : Set.unmodifiable(accountIds) {
    _validateTrendBase(
      startDate: startDate,
      endDateExclusive: endDateExclusive,
      timezone: timezone,
      accountIds: this.accountIds,
      excludedCategoryIds: null,
      targetCurrency: targetCurrency,
      valuationAsOf: valuationAsOf,
    );
  }

  final LocalDate startDate, endDateExclusive;
  final String? timezone;

  /// Null uses saved/default statistics participation; empty is explicitly none.
  final Set<String>? accountIds;
  final TrendGranularity granularity;
  final String? targetCurrency;
  final int? valuationAsOf;

  ReportRequest asReportRequest() => ReportRequest(
    startDate: startDate,
    endDateExclusive: endDateExclusive,
    timezone: timezone,
    accountIds: accountIds,
    excludedCategoryIds: const {},
    targetCurrency: targetCurrency,
    valuationAsOf: valuationAsOf,
  );
}
