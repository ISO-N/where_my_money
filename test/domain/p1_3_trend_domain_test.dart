import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/trend.dart';
import 'package:where_my_money/domain/entities/valuation.dart';
import 'package:where_my_money/domain/value_objects/report_request.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/domain/value_objects/trend_request.dart';

String _id(int value) =>
    '0190f5b0-0000-7000-8000-${value.toString().padLeft(12, '0')}';

ValuedAmount _zero() => ValuedAmount(
  targetCurrency: 'CNY',
  knownSubtotalMinor: BigInt.zero,
  byOriginalCurrency: const {},
  unconverted: const [],
  valuationAsOf: 2000,
  quotesUsed: const [],
);

ReportScope _scope({
  Set<String>? accounts,
  List<TransactionTagFilter> tagFilters = const [],
  bool noTags = false,
}) => ReportScope(
  timezone: 'America/New_York',
  startDate: LocalDate(2024, 1, 1),
  endDateExclusive: LocalDate(2024, 4, 1),
  utcRange: LedgerCalendar('America/New_York')
      .between(LocalDate(2024, 1, 1), LocalDate(2024, 4, 1)),
  accountIds: accounts ?? {_id(1), _id(2)},
  excludedCategoryIds: {_id(9)},
  hiddenAccountIds: const {},
  unavailableAccountIds: const {},
  tagFilters: tagFilters,
  noTags: noTags,
  usesDefaultAccounts: false,
  categoryLevel: 2,
  targetCurrency: 'CNY',
  valuationAsOf: 2000,
);

void main() {
  test(
    'trend requests reject reversed dates, day cashflow and mixed tag modes',
    () {
      expect(
        () => CashFlowTrendRequest(
          startDate: LocalDate(2024, 2, 1),
          endDateExclusive: LocalDate(2024, 1, 1),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => CashFlowTrendRequest(
          startDate: LocalDate(2024, 1, 1),
          endDateExclusive: LocalDate(2024, 2, 1),
          granularity: TrendGranularity.day,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => CashFlowTrendRequest(
          startDate: LocalDate(2024, 1, 1),
          endDateExclusive: LocalDate(2024, 2, 1),
          noTags: true,
          tagFilters: [
            TransactionTagFilter(
              tagIds: {_id(30)},
              mode: TransactionTagMatch.hasAny,
            ),
          ],
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => AssetTrendRequest(
          startDate: LocalDate(2024, 1, 1),
          endDateExclusive: LocalDate(2024, 2, 1),
          granularity: TrendGranularity.day,
        ),
        returnsNormally,
      );
    },
  );

  test(
    'trend period keys labels and clipped boundaries stay deterministic',
    () {
      final quarter = TrendPeriod(
        anchorDate: LocalDate(2024, 4, 1),
        startDate: LocalDate(2024, 5, 10),
        endDateExclusive: LocalDate(2024, 7, 1),
        granularity: TrendGranularity.quarter,
      );
      expect(quarter.key, '2024-Q2');
      expect(quarter.label, '2024 Q2');
      expect(quarter.lastDate, LocalDate(2024, 6, 30));
      final day = TrendPeriod(
        anchorDate: LocalDate(2024, 3, 10),
        startDate: LocalDate(2024, 3, 10),
        endDateExclusive: LocalDate(2024, 3, 11),
        granularity: TrendGranularity.day,
      );
      expect(day.key, '2024-03-10');
      expect(
        () => TrendPeriod(
          anchorDate: LocalDate(2024, 1, 1),
          startDate: LocalDate(2024, 2, 1),
          endDateExclusive: LocalDate(2024, 2, 1),
          granularity: TrendGranularity.month,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    },
  );

  test(
    'report scope tag matching supports AND clauses and independent no-tags',
    () {
      final tagA = _id(31), tagB = _id(32);
      final hasAll = _scope(
        tagFilters: [
          TransactionTagFilter(
            tagIds: {tagA, tagB},
            mode: TransactionTagMatch.hasAll,
          ),
        ],
      );
      expect(hasAll.matchesTags({tagA, tagB}), isTrue);
      expect(hasAll.matchesTags({tagA}), isFalse);
      final mixed = _scope(
        tagFilters: [
          TransactionTagFilter(
            tagIds: {tagA},
            mode: TransactionTagMatch.hasAny,
          ),
          TransactionTagFilter(
            tagIds: {tagB},
            mode: TransactionTagMatch.notHasAny,
          ),
        ],
      );
      expect(mixed.matchesTags({tagA}), isTrue);
      expect(mixed.matchesTags({tagA, tagB}), isFalse);
      final none = _scope(noTags: true);
      expect(none.matchesTags(const {}), isTrue);
      expect(none.matchesTags({tagA}), isFalse);
      final notAll = _scope(
        tagFilters: [
          TransactionTagFilter(
            tagIds: {tagA, tagB},
            mode: TransactionTagMatch.notHasAll,
          ),
        ],
      );
      expect(notAll.matchesTags({tagA}), isTrue);
      expect(notAll.matchesTags({tagA, tagB}), isFalse);
    },
  );

  test('scope contains applies UTC half-open dates, tags and explicit empty accounts', () {
    final calendar = LedgerCalendar('America/New_York');
    final scope = _scope(
      accounts: {_id(1)},
      tagFilters: [
        TransactionTagFilter(
          tagIds: {_id(31)},
          mode: TransactionTagMatch.hasAny,
        ),
      ],
    );
    final atBoundary = LogicalTransaction(
      metadata: const RowMetadata(
        id: '0190f5b0-0000-7000-8000-000000000001',
        createdAt: 0,
        updatedAt: 0,
        revision: 1,
      ),
      creationHash: List.filled(64, '0').join(),
      details: TransactionDetails(
        kind: TransactionKind.income,
        accountId: _id(1),
        currencyCode: 'CNY',
        amountMinor: 100,
        categoryId: _id(20),
        occurredAt: calendar.startOfDate(LocalDate(2024, 1, 1)),
      ),
    );
    expect(scope.contains(atBoundary, tagIds: {_id(31)}), isTrue);
    expect(scope.contains(atBoundary, tagIds: {_id(32)}), isFalse);
    expect(
      scope.contains(atBoundary, ordinaryOnly: true, tagIds: const {}),
      isFalse,
    );
    final empty = _scope(accounts: const {});
    expect(empty.contains(atBoundary, tagIds: const {}), isFalse);
    expect(empty.query().matchNone, isTrue);
  });

  test('cashflow trend drilldown pins dates, scope, tags and metric kinds', () {
    final tag = _id(31);
    final scope = _scope(
      accounts: {_id(1)},
      tagFilters: [
        TransactionTagFilter(tagIds: {tag}, mode: TransactionTagMatch.hasAny),
      ],
    );
    final period = TrendPeriod(
      anchorDate: LocalDate(2024, 2, 1),
      startDate: LocalDate(2024, 2, 10),
      endDateExclusive: LocalDate(2024, 3, 1),
      granularity: TrendGranularity.month,
    );
    final point = CashFlowTrendPoint(
      period: period,
      totalIncome: _zero(),
      totalExpense: _zero(),
      netIncome: _zero(),
      totalInflows: _zero(),
      totalOutflows: _zero(),
      netCashFlow: _zero(),
    );
    final report = CashFlowTrendReport(
      scope: scope,
      granularity: TrendGranularity.month,
      points: [point],
    );
    expect(report.pointFor('2024-02'), same(point));
    final income = report.drilldownQuery(
      point,
      metric: CashFlowTrendMetric.totalIncome,
    );
    expect(income.startDate, LocalDate(2024, 2, 10));
    expect(income.endDateExclusive, LocalDate(2024, 3, 1));
    expect(income.timezone, 'America/New_York');
    expect(income.kinds, {TransactionKind.income});
    expect(income.accountIds, {_id(1)});
    expect(income.excludedCategoryIds, {_id(9)});
    expect(income.tagFilters.single.tagIds, {tag});
    expect(income.noTags, isFalse);
    expect(income.matchNone, isFalse);
    expect(
      report
          .drilldownQuery(point, metric: CashFlowTrendMetric.totalInflows)
          .kinds,
      {TransactionKind.income, TransactionKind.transfer},
    );
    expect(report.drilldownQuery(point).kinds, {
      TransactionKind.income,
      TransactionKind.expense,
      TransactionKind.transfer,
    });
  });

  test('cashflow report completeness combines every metric and quotes', () {
    final period = TrendPeriod(
      anchorDate: LocalDate(2024, 1, 1),
      startDate: LocalDate(2024, 1, 1),
      endDateExclusive: LocalDate(2024, 2, 1),
      granularity: TrendGranularity.month,
    );
    final missing = ValuedAmount(
      targetCurrency: 'CNY',
      knownSubtotalMinor: BigInt.from(100),
      byOriginalCurrency: {'USD': BigInt.from(10)},
      unconverted: [
        UnconvertedAmount(
          currency: 'USD',
          amountMinor: BigInt.from(10),
          itemIds: const ['0190f5b0-0000-7000-8000-000000000099'],
        ),
      ],
      valuationAsOf: 2000,
      quotesUsed: const [],
    );
    final point = CashFlowTrendPoint(
      period: period,
      totalIncome: missing,
      totalExpense: _zero(),
      netIncome: missing,
      totalInflows: missing,
      totalOutflows: _zero(),
      netCashFlow: missing,
    );
    final report = CashFlowTrendReport(
      scope: _scope(),
      granularity: TrendGranularity.month,
      points: [point],
    );
    expect(point.isComplete, isFalse);
    expect(report.isComplete, isFalse);
    expect(report.quotesUsed, isEmpty);
  });
}
