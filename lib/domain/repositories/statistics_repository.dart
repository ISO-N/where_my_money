import '../models/statistics.dart';
import '../models/statistics_facts.dart';

/// Read only statistics queries over committed transactions.
///
/// The interface has no write method on purpose: every figure is derived from
/// the ledger as it is, so opening a statistics view can never change a
/// balance, a reconciliation state or a setting.
///
/// The four reads return atomic facts only. Period boundaries, flow
/// classification, dimensional folding, bucket generation, comparisons and
/// rounding stay in `StatisticsRules`, which is why the same filter always
/// produces the same figures for the list and for every view.
abstract interface class StatisticsRepository {
  /// Exact flow facts: local date × flow × currency × account × category.
  ///
  /// One transfer yields a source side fact and a destination side fact, so a
  /// cross currency transfer appears under both currencies. Hidden accounts,
  /// categories and tags are included.
  Future<List<StatisticsFlowFact>> loadFlowFacts(StatisticsQuery query);

  /// Exact tag facts: local date × flow × currency × tag.
  ///
  /// A transaction with several tags contributes to each of them once; a
  /// transaction without tags contributes to the「无标签」sentinel.
  Future<List<StatisticsTagFact>> loadTagFacts(StatisticsQuery query);

  /// One projection per transaction amount, for the derived distribution
  /// figures. The rows serve median, P90 and top five shares only and never
  /// replace the exact flow facts.
  Future<List<StatisticsAmountFact>> loadAmountFacts(StatisticsQuery query);

  /// Daily opening and closing balances of every account, replayed from the
  /// committed transactions.
  ///
  /// The replay starts at the first transaction of the ledger and stops at the
  /// end of [StatisticsQuery.range], so a range that starts later still reports
  /// the balance it inherited. Creating this read never writes a row.
  Future<StatisticsBalanceFacts> loadBalanceFacts(StatisticsQuery query);
}
