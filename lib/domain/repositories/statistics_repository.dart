import '../models/statistics.dart';

/// Read only statistics queries over committed transactions.
///
/// The interface has no write method on purpose: every figure is derived from
/// the ledger as it is, so opening the statistics view can never change a
/// balance, a reconciliation state or a setting.
///
/// Both methods take the inclusive local date bounds resolved by
/// `StatisticsRules.rangeFor`, so the period a figure belongs to is decided by
/// the caller and shared with the transaction list.
abstract interface class StatisticsRepository {
  /// Overview and both category levels of [range].
  ///
  /// One grouped read serves the overview and the category breakdowns, so the
  /// three figures of a period can never drift apart. Hidden accounts,
  /// categories and tags are included.
  Future<StatisticsSummary> loadSummary(StatisticsRange range);

  /// Income and expense trend of [range], split by currency.
  ///
  /// The implementation reads atomic per day totals and folds them into the
  /// period buckets, zero filling every bucket without a transaction.
  Future<StatisticsTrend> loadTrend(StatisticsRange range);
}
