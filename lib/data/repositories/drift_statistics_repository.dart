import 'package:drift/drift.dart';

import '../../domain/models/statistics.dart';
import '../../domain/repositories/statistics_repository.dart';
import '../../domain/services/statistics_rules.dart';
import '../database/app_database.dart';
import 'account_balance_reader.dart';

/// SQL aggregates behind the statistics view.
///
/// The statements only group by their atomic key and sum exactly. Period
/// boundaries arrive as inclusive `local_date` bounds, and flow classification,
/// category normalisation, bucket folding and percentage rounding stay in
/// [StatisticsRules], so the same rules produce the figures of every period.
///
/// Sums are split into two 31 bit halves exactly like [AccountBalanceReader],
/// because one grouped sum can exceed the signed 64 bit range on a large
/// ledger.
class DriftStatisticsRepository implements StatisticsRepository {
  DriftStatisticsRepository({required this.database});

  final AppDatabase database;

  /// Split base of the exact sums, shared with the balance reader.
  static const int splitBase = AccountBalanceReader.splitBase;

  @override
  Future<StatisticsSummary> loadSummary(StatisticsRange range) async {
    final rows = await _summaryRows(range);
    return StatisticsSummary(
      overview: StatisticsRules.overview(range: range, rows: rows),
      expenseCategories: StatisticsRules.categories(
        metric: StatisticsMetric.expense,
        rows: rows,
      ),
      incomeCategories: StatisticsRules.categories(
        metric: StatisticsMetric.income,
        rows: rows,
      ),
    );
  }

  @override
  Future<StatisticsTrend> loadTrend(StatisticsRange range) async {
    final rows = await _dailyRows(range);
    return StatisticsRules.trend(range: range, rows: rows);
  }

  /// One grouped read serving the overview and both category levels.
  Future<List<StatisticsAggregateRow>> _summaryRows(
    StatisticsRange range,
  ) async {
    final variables = <Variable<Object>>[];
    final rows = await database
        .customSelect(buildSummarySql(range, variables), variables: variables)
        .get();
    return <StatisticsAggregateRow>[
      for (final row in rows)
        StatisticsAggregateRow(
          flow: StatisticsFlow.fromCode(row.read<String>('flow'))!,
          currencyCode: row.read<String>('currency_code'),
          rootCategoryId: row.readNullable<int>('root_category_id'),
          categoryId: row.readNullable<int>('category_id'),
          amountMinor: _combine(row.read<int>('hi'), row.read<int>('lo')),
          count: row.read<int>('row_count'),
          categoryName: row.readNullable<String>('category_name'),
          rootCategoryName: row.readNullable<String>('root_category_name'),
          rootColorRgb: row.readNullable<int>('root_color_rgb'),
        ),
    ];
  }

  /// Statement of the overview and category read, filling [variables].
  ///
  /// Each leg filters on its own `local_date` bounds so the range predicate
  /// drives the index; [variables] receives the bound values in statement
  /// order. Public so the query plan test inspects the statement that really
  /// runs instead of a copy of it.
  static String buildSummarySql(
    StatisticsRange range,
    List<Variable<Object>> variables,
  ) {
    final plainPredicate = _rangePredicate(range, variables);
    final transferOutPredicate = _rangePredicate(range, variables);
    final transferInPredicate = _rangePredicate(range, variables);
    return '''
SELECT flow,
       currency_code,
       root_category_id,
       category_id,
       category_name,
       root_category_name,
       root_color_rgb,
       SUM(minor / $splitBase) AS hi,
       SUM(minor - (minor / $splitBase) * $splitBase) AS lo,
       COUNT(*) AS row_count
FROM (
  SELECT CASE t.kind
           WHEN 'income' THEN 'income'
           WHEN 'expense' THEN 'expense'
           ELSE 'adjustment'
         END AS flow,
         t.currency_code AS currency_code,
         CASE
           WHEN t.category_id IS NULL THEN NULL
           ELSE COALESCE(c.parent_id, c.id)
         END AS root_category_id,
         t.category_id AS category_id,
         c.name AS category_name,
         COALESCE(p.name, c.name) AS root_category_name,
         COALESCE(p.color_rgb, c.color_rgb) AS root_color_rgb,
         t.amount_minor AS minor
  FROM transactions t
  LEFT JOIN categories c ON c.id = t.category_id
  LEFT JOIN categories p ON p.id = c.parent_id
  WHERE t.kind <> 'transfer'$plainPredicate
  UNION ALL
  SELECT 'transfer_out',
         t.currency_code,
         NULL,
         NULL,
         NULL,
         NULL,
         NULL,
         t.amount_minor
  FROM transactions t
  WHERE t.kind = 'transfer'$transferOutPredicate
  UNION ALL
  SELECT 'transfer_in',
         t.destination_currency_code,
         NULL,
         NULL,
         NULL,
         NULL,
         NULL,
         t.destination_amount_minor
  FROM transactions t
  WHERE t.kind = 'transfer'
    AND t.destination_account_id IS NOT NULL$transferInPredicate
)
GROUP BY flow,
         currency_code,
         root_category_id,
         category_id,
         category_name,
         root_category_name,
         root_color_rgb
''';
  }

  /// Atomic per day totals; only income and expense feed the trend.
  Future<List<StatisticsDailyAggregate>> _dailyRows(
    StatisticsRange range,
  ) async {
    final variables = <Variable<Object>>[];
    final rows = await database
        .customSelect(buildTrendSql(range, variables), variables: variables)
        .get();
    return <StatisticsDailyAggregate>[
      for (final row in rows)
        StatisticsDailyAggregate(
          localDate: row.read<String>('local_date'),
          flow: StatisticsFlow.fromCode(row.read<String>('flow'))!,
          currencyCode: row.read<String>('currency_code'),
          amountMinor: _combine(row.read<int>('hi'), row.read<int>('lo')),
        ),
    ];
  }

  /// Statement of the per day trend read, filling [variables].
  static String buildTrendSql(
    StatisticsRange range,
    List<Variable<Object>> variables,
  ) {
    final predicate = _rangePredicate(range, variables);
    return '''
SELECT t.local_date AS local_date,
       CASE WHEN t.kind = 'income' THEN 'income' ELSE 'expense' END AS flow,
       t.currency_code AS currency_code,
       SUM(t.amount_minor / $splitBase) AS hi,
       SUM(t.amount_minor - (t.amount_minor / $splitBase) * $splitBase) AS lo
FROM transactions t
WHERE t.kind IN ('income', 'expense')$predicate
GROUP BY t.local_date, flow, t.currency_code
''';
  }

  /// `AND t.local_date …` predicate of [range] plus its bound variables.
  ///
  /// The variables are appended in the same order the fragments are written,
  /// so a statement with three legs can run each leg with its own bounds.
  static String _rangePredicate(
    StatisticsRange range,
    List<Variable<Object>> variables,
  ) {
    if (range.isUnbounded) {
      return '';
    }
    final buffer = StringBuffer();
    final start = range.startLocalDate;
    if (start != null) {
      buffer.write(' AND t.local_date >= ?');
      variables.add(Variable<String>(start));
    }
    final end = range.endLocalDate;
    if (end != null) {
      buffer.write(' AND t.local_date <= ?');
      variables.add(Variable<String>(end));
    }
    return buffer.toString();
  }

  static BigInt _combine(int hi, int lo) =>
      AccountBalanceReader.balance(hi: hi, lo: lo);
}
