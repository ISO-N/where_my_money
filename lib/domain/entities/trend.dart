import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../value_objects/report_request.dart';
import '../value_objects/transaction_query.dart';
import '../value_objects/trend_request.dart';
import 'account.dart';
import 'logical_transaction.dart';
import 'valuation.dart';

final class TrendPeriod {
  TrendPeriod({
    required this.anchorDate,
    required this.startDate,
    required this.endDateExclusive,
    required this.granularity,
  }) {
    if (startDate.compareTo(endDateExclusive) >= 0) {
      throw const ValidationFailure(
        'Trend period range must be non-empty.',
        field: 'dateRange',
      );
    }
  }

  /// Natural calendar period start before clipping to the requested range.
  final LocalDate anchorDate;
  final LocalDate startDate, endDateExclusive;
  final TrendGranularity granularity;

  LocalDate get lastDate => endDateExclusive.previous;

  String get key => switch (granularity) {
    TrendGranularity.day => anchorDate.toString(),
    TrendGranularity.month =>
      '${anchorDate.year.toString().padLeft(4, '0')}-${anchorDate.month.toString().padLeft(2, '0')}',
    TrendGranularity.quarter =>
      '${anchorDate.year.toString().padLeft(4, '0')}-Q${((anchorDate.month - 1) ~/ 3) + 1}',
    TrendGranularity.year => anchorDate.year.toString().padLeft(4, '0'),
  };

  String get label => switch (granularity) {
    TrendGranularity.quarter =>
      '${anchorDate.year.toString().padLeft(4, '0')} Q${((anchorDate.month - 1) ~/ 3) + 1}',
    _ => key,
  };
}

enum CashFlowTrendMetric {
  totalIncome,
  totalExpense,
  netIncome,
  totalInflows,
  totalOutflows,
  netCashFlow,
}

final class CashFlowTrendPoint {
  const CashFlowTrendPoint({
    required this.period,
    required this.totalIncome,
    required this.totalExpense,
    required this.netIncome,
    required this.totalInflows,
    required this.totalOutflows,
    required this.netCashFlow,
  });

  final TrendPeriod period;
  final ValuedAmount totalIncome;
  final ValuedAmount totalExpense;
  final ValuedAmount netIncome;
  final ValuedAmount totalInflows;
  final ValuedAmount totalOutflows;
  final ValuedAmount netCashFlow;

  ValuedAmount valueFor(CashFlowTrendMetric metric) => switch (metric) {
    CashFlowTrendMetric.totalIncome => totalIncome,
    CashFlowTrendMetric.totalExpense => totalExpense,
    CashFlowTrendMetric.netIncome => netIncome,
    CashFlowTrendMetric.totalInflows => totalInflows,
    CashFlowTrendMetric.totalOutflows => totalOutflows,
    CashFlowTrendMetric.netCashFlow => netCashFlow,
  };

  bool get isComplete =>
      totalIncome.isComplete &&
      totalExpense.isComplete &&
      netIncome.isComplete &&
      totalInflows.isComplete &&
      totalOutflows.isComplete &&
      netCashFlow.isComplete;
}

final class CashFlowTrendReport {
  CashFlowTrendReport({
    required this.scope,
    required this.granularity,
    required Iterable<CashFlowTrendPoint> points,
  }) : points = List.unmodifiable(points);

  final ReportScope scope;
  final TrendGranularity granularity;
  final List<CashFlowTrendPoint> points;

  bool get isComplete => points.every((point) => point.isComplete);

  List<QuoteUsed> get quotesUsed {
    final used = <String, QuoteUsed>{};
    for (final point in points) {
      for (final value in [
        point.totalIncome,
        point.totalExpense,
        point.netIncome,
        point.totalInflows,
        point.totalOutflows,
        point.netCashFlow,
      ]) {
        for (final quote in value.quotesUsed) {
          used.putIfAbsent(quote.identity, () => quote);
        }
      }
    }
    return List.unmodifiable(used.values);
  }

  CashFlowTrendPoint? pointFor(String periodKey) =>
      points.where((point) => point.period.key == periodKey).firstOrNull;

  /// Pins the period date range, account/category/tag scope, and timezone.
  TransactionQuery drilldownQuery(
    CashFlowTrendPoint point, {
    CashFlowTrendMetric? metric,
  }) {
    final kinds = switch (metric) {
      null => const {
        TransactionKind.income,
        TransactionKind.expense,
        TransactionKind.transfer,
      },
      CashFlowTrendMetric.totalIncome => const {TransactionKind.income},
      CashFlowTrendMetric.totalExpense => const {TransactionKind.expense},
      CashFlowTrendMetric.netIncome => const {
        TransactionKind.income,
        TransactionKind.expense,
      },
      CashFlowTrendMetric.totalInflows => const {
        TransactionKind.income,
        TransactionKind.transfer,
      },
      CashFlowTrendMetric.totalOutflows => const {
        TransactionKind.expense,
        TransactionKind.transfer,
      },
      CashFlowTrendMetric.netCashFlow => const {
        TransactionKind.income,
        TransactionKind.expense,
        TransactionKind.transfer,
      },
    };
    return scope.query(
      startDate: point.period.startDate,
      endDateExclusive: point.period.endDateExclusive,
      kinds: kinds,
    );
  }
}

enum AssetTrendMetric { assets, liabilities, netAssets }

final class TrendAccountBalance {
  const TrendAccountBalance({
    required this.account,
    required this.balanceMinor,
    required this.value,
  });

  final Account account;
  final BigInt balanceMinor;
  final ValuedAmount value;
}

final class AssetTrendPoint {
  AssetTrendPoint({
    required this.period,
    required this.assets,
    required this.liabilities,
    required this.netAssets,
    required Iterable<TrendAccountBalance> accounts,
  }) : accounts = List.unmodifiable(accounts);

  final TrendPeriod period;
  final ValuedAmount assets;
  final ValuedAmount liabilities;
  final ValuedAmount netAssets;
  final List<TrendAccountBalance> accounts;

  ValuedAmount valueFor(AssetTrendMetric metric) => switch (metric) {
    AssetTrendMetric.assets => assets,
    AssetTrendMetric.liabilities => liabilities,
    AssetTrendMetric.netAssets => netAssets,
  };

  bool get isComplete =>
      assets.isComplete && liabilities.isComplete && netAssets.isComplete;
}

final class AssetTrendReport {
  AssetTrendReport({
    required this.scope,
    required this.granularity,
    required Iterable<AssetTrendPoint> points,
  }) : points = List.unmodifiable(points);

  final ReportScope scope;
  final TrendGranularity granularity;
  final List<AssetTrendPoint> points;

  bool get isComplete => points.every((point) => point.isComplete);

  List<QuoteUsed> get quotesUsed {
    final used = <String, QuoteUsed>{};
    for (final point in points) {
      for (final value in [point.assets, point.liabilities, point.netAssets]) {
        for (final quote in value.quotesUsed) {
          used.putIfAbsent(quote.identity, () => quote);
        }
      }
    }
    return List.unmodifiable(used.values);
  }

  AssetTrendPoint? pointFor(String periodKey) =>
      points.where((point) => point.period.key == periodKey).firstOrNull;
}
