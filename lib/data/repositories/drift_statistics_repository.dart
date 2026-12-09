import 'package:drift/drift.dart';

import '../../domain/models/statistics.dart';
import '../../domain/models/statistics_facts.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/services/balance_rules.dart';
import '../../domain/repositories/statistics_repository.dart';
import '../../domain/models/account_type.dart';
import '../database/app_database.dart';
import 'account_balance_reader.dart';
import 'transaction_filter_expansion.dart';
import 'transaction_predicates.dart';

/// A statement and the values bound to its placeholders, in order.
class StatisticsStatement {
  const StatisticsStatement({required this.sql, required this.variables});

  final String sql;
  final List<Variable<Object>> variables;
}

/// SQL facts behind the statistics views.
///
/// The statements only group by their atomic key and sum exactly. Period
/// boundaries arrive as inclusive `local_date` bounds, and flow classification,
/// dimensional folding, bucket folding, comparisons, distribution figures and
/// percentage rounding stay in `StatisticsRules`, so the same rules produce the
/// figures of every period.
///
/// Sums are split into two 31 bit halves exactly like [AccountBalanceReader],
/// because one grouped sum can exceed the signed 64 bit range on a large
/// ledger. Every leg runs the shared `TransactionPredicates` of the transaction
/// list, so a filter means the same rows in both places.
class DriftStatisticsRepository implements StatisticsRepository {
  DriftStatisticsRepository({required this.database});

  final AppDatabase database;

  /// Split base of the exact sums, shared with the balance reader.
  static const int splitBase = AccountBalanceReader.splitBase;

  @override
  Future<List<StatisticsFlowFact>> loadFlowFacts(StatisticsQuery query) async {
    final expanded = await expandTransactionFilter(database, query.filter);
    final statement = buildFlowFactsSql(query: query, expanded: expanded);
    final rows = await database
        .customSelect(statement.sql, variables: statement.variables)
        .get();
    return <StatisticsFlowFact>[
      for (final row in rows)
        StatisticsFlowFact(
          localDate: row.read<String>('local_date'),
          flow: StatisticsFlow.fromCode(row.read<String>('flow'))!,
          currencyCode: row.read<String>('currency_code'),
          amountMinor: _combine(row.read<int>('hi'), row.read<int>('lo')),
          count: row.read<int>('row_count'),
          accountId: row.readNullable<int>('account_id'),
          accountName: row.readNullable<String>('account_name'),
          accountSortOrder: row.readNullable<int>('account_sort_order') ?? 0,
          accountGroupId: row.readNullable<int>('account_group_id'),
          accountGroupName: row.readNullable<String>('account_group_name'),
          accountGroupSortOrder:
              row.readNullable<int>('account_group_sort_order') ?? 0,
          categoryId: row.readNullable<int>('category_id'),
          categoryName: row.readNullable<String>('category_name'),
          categorySortOrder: row.readNullable<int>('category_sort_order') ?? 0,
          rootCategoryId: row.readNullable<int>('root_category_id'),
          rootCategoryName: row.readNullable<String>('root_category_name'),
          rootColorRgb: row.readNullable<int>('root_color_rgb'),
          rootSortOrder: row.readNullable<int>('root_sort_order') ?? 0,
        ),
    ];
  }

  @override
  Future<List<StatisticsTagFact>> loadTagFacts(StatisticsQuery query) async {
    final expanded = await expandTransactionFilter(database, query.filter);
    final statement = buildTagFactsSql(query: query, expanded: expanded);
    final rows = await database
        .customSelect(statement.sql, variables: statement.variables)
        .get();
    return <StatisticsTagFact>[
      for (final row in rows)
        StatisticsTagFact(
          localDate: row.read<String>('local_date'),
          flow: StatisticsFlow.fromCode(row.read<String>('flow'))!,
          currencyCode: row.read<String>('currency_code'),
          amountMinor: _combine(row.read<int>('hi'), row.read<int>('lo')),
          count: row.read<int>('row_count'),
          tagId: row.readNullable<int>('tag_id'),
          tagName: row.readNullable<String>('tag_name'),
          tagSortOrder: row.readNullable<int>('tag_sort_order') ?? 0,
          tagGroupId: row.readNullable<int>('tag_group_id'),
          tagGroupName: row.readNullable<String>('tag_group_name'),
          tagGroupSortOrder: row.readNullable<int>('tag_group_sort_order') ?? 0,
        ),
    ];
  }

  @override
  Future<List<StatisticsAmountFact>> loadAmountFacts(
    StatisticsQuery query,
  ) async {
    final expanded = await expandTransactionFilter(database, query.filter);
    final statement = buildAmountFactsSql(query: query, expanded: expanded);
    final rows = await database
        .customSelect(statement.sql, variables: statement.variables)
        .get();
    return <StatisticsAmountFact>[
      for (final row in rows)
        StatisticsAmountFact(
          flow: StatisticsFlow.fromCode(row.read<String>('flow'))!,
          currencyCode: row.read<String>('currency_code'),
          localDate: row.read<String>('local_date'),
          amountMinor: BigInt.from(row.read<int>('amount_minor')),
        ),
    ];
  }

  @override
  Future<StatisticsBalanceFacts> loadBalanceFacts(StatisticsQuery query) async {
    final accounts = await _accountInfos();
    final end = query.range.endLocalDate;
    final rows = await database
        .customSelect(
          '''
SELECT id, kind, source_account_id, amount_minor,
       destination_account_id, destination_amount_minor, local_date
FROM transactions
${end == null ? '' : 'WHERE local_date <= ?'}
ORDER BY local_date, occurred_at_ms, id
''',
          variables: <Variable<Object>>[if (end != null) Variable<String>(end)],
        )
        .get();
    // The replay runs in saved local date order, so the sequence of the view
    // is the calendar the user sees. Balances are sums, so the closing balance
    // of the last day equals the account balance reader for the same ledger.
    final opening = <int, BigInt>{};
    final days = <int, Map<String, List<BigInt>>>{};
    for (final row in rows) {
      final kind = TransactionKind.fromCode(row.read<String>('kind'));
      if (kind == null) {
        continue;
      }
      final localDate = row.read<String>('local_date');
      final sourceId = row.read<int>('source_account_id');
      final sourceDelta = BalanceRules.sourceDelta(
        kind,
        row.read<int>('amount_minor'),
      );
      _appendBalance(opening, days, sourceId, localDate, sourceDelta);
      final destinationId = row.readNullable<int>('destination_account_id');
      final destinationAmount = row.readNullable<int>(
        'destination_amount_minor',
      );
      if (kind == TransactionKind.transfer &&
          destinationId != null &&
          destinationAmount != null) {
        _appendBalance(
          opening,
          days,
          destinationId,
          localDate,
          BalanceRules.destinationDelta(destinationAmount),
        );
      }
    }
    final facts = <StatisticsBalanceDay>[];
    for (final account in accounts) {
      final byDate = days[account.accountId];
      if (byDate == null) {
        continue;
      }
      final dates = byDate.keys.toList()..sort();
      for (final date in dates) {
        final balances = byDate[date]!;
        facts.add(
          StatisticsBalanceDay(
            accountId: account.accountId,
            localDate: date,
            balances: List<BigInt>.unmodifiable(balances),
          ),
        );
      }
    }
    return StatisticsBalanceFacts(
      accounts: accounts,
      days: facts,
      replayEndLocalDate: end,
    );
  }

  /// Appends the balance after one delta of [localDate] to [days].
  ///
  /// The list holds the opening balance first and every balance after a
  /// transaction of the day, so minimum, maximum and closing are read from the
  /// same per transaction sequence.
  static void _appendBalance(
    Map<int, BigInt> opening,
    Map<int, Map<String, List<BigInt>>> days,
    int accountId,
    String localDate,
    BigInt delta,
  ) {
    final current = opening[accountId] ?? BigInt.zero;
    final after = current + delta;
    opening[accountId] = after;
    final byDate = days.putIfAbsent(accountId, () => <String, List<BigInt>>{});
    final balances = byDate.putIfAbsent(localDate, () => <BigInt>[current]);
    balances.add(after);
  }

  /// Every account with the group and liability data the asset trend needs.
  Future<List<StatisticsAccountInfo>> _accountInfos() async {
    final rows = await database.customSelect('''
SELECT a.id, a.name, a.currency_code, a.type_code, a.hidden,
       a.group_id, g.name AS group_name, a.sort_order,
       COALESCE(g.sort_order, 2147483647) AS group_sort_order
FROM accounts a
LEFT JOIN account_groups g ON g.id = a.group_id
ORDER BY group_sort_order, a.sort_order, a.id
''').get();
    return <StatisticsAccountInfo>[
      for (final row in rows)
        StatisticsAccountInfo(
          accountId: row.read<int>('id'),
          name: row.read<String>('name'),
          currencyCode: row.read<String>('currency_code'),
          isLiability: AccountType.values
              .firstWhere(
                (AccountType type) =>
                    type.code == row.read<String>('type_code'),
                orElse: () => AccountType.checking,
              )
              .isLiability,
          hidden: row.read<int>('hidden') == 1,
          groupId: row.readNullable<int>('group_id'),
          groupName: row.readNullable<String>('group_name'),
          sortOrder: row.read<int>('sort_order'),
          groupSortOrder: row.read<int>('group_sort_order'),
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Statements
  // ---------------------------------------------------------------------------

  /// Flow label of one non-transfer row.
  static const String _flowCase =
      "CASE t.kind "
      "WHEN 'income' THEN 'income' "
      "WHEN 'expense' THEN 'expense' "
      "ELSE 'adjustment' END";

  /// Builds the three legs every facts statement shares.
  ///
  /// Leg order, the source and transfer filters, the transfer-in guard and the
  /// statement order live here once; each statement supplies only the
  /// projection it needs and the joins that projection requires.
  static String _flowLegsSql({
    required String sourceProjection,
    required String transferOutProjection,
    required String transferInProjection,
    required String sourceFrom,
    required String transferOutFrom,
    required String transferInFrom,
    required TransactionPredicate out,
    required TransactionPredicate transferOut,
    required TransactionPredicate transferIn,
  }) =>
      '''
  SELECT $sourceProjection
  $sourceFrom
  WHERE t.kind <> 'transfer'${_and(out)}
  UNION ALL
  SELECT $transferOutProjection
  $transferOutFrom
  WHERE t.kind = 'transfer'${_and(transferOut)}
  UNION ALL
  SELECT $transferInProjection
  $transferInFrom
  WHERE t.kind = 'transfer'
    AND t.destination_account_id IS NOT NULL${_and(transferIn)}
''';

  /// Builds the three predicates in statement order and fills [variables].
  static ({
    TransactionPredicate out,
    TransactionPredicate transferOut,
    TransactionPredicate transferIn,
  })
  _flowPredicates({
    required StatisticsQuery query,
    required ExpandedTransactionFilter expanded,
    required List<Variable<Object>> variables,
  }) {
    final out = _predicate(
      query: query,
      expanded: expanded,
      leg: TransactionPredicateLeg.source,
    );
    final transferOut = _predicate(
      query: query,
      expanded: expanded,
      leg: TransactionPredicateLeg.source,
    );
    final transferIn = _predicate(
      query: query,
      expanded: expanded,
      leg: TransactionPredicateLeg.destination,
    );
    variables.addAll(out.variables);
    variables.addAll(transferOut.variables);
    variables.addAll(transferIn.variables);
    return (out: out, transferOut: transferOut, transferIn: transferIn);
  }

  /// Statement of the exact flow facts, filling [StatisticsStatement.variables].
  ///
  /// Public so the query plan test inspects the statement that really runs.
  static StatisticsStatement buildFlowFactsSql({
    required StatisticsQuery query,
    required ExpandedTransactionFilter expanded,
  }) {
    final variables = <Variable<Object>>[];
    final predicates = _flowPredicates(
      query: query,
      expanded: expanded,
      variables: variables,
    );
    final sql =
        '''
SELECT local_date,
       flow,
       currency_code,
       account_id,
       account_name,
       account_sort_order,
       account_group_id,
       account_group_name,
       account_group_sort_order,
       category_id,
       category_name,
       category_sort_order,
       root_category_id,
       root_category_name,
       root_color_rgb,
       root_sort_order,
       SUM(minor / $splitBase) AS hi,
       SUM(minor - (minor / $splitBase) * $splitBase) AS lo,
       COUNT(*) AS row_count
FROM (
${_flowLegsSql(sourceProjection: '''t.local_date AS local_date,
         $_flowCase AS flow,
         t.currency_code AS currency_code,
         sa.id AS account_id,
         sa.name AS account_name,
         sa.sort_order AS account_sort_order,
         g.id AS account_group_id,
         g.name AS account_group_name,
         g.sort_order AS account_group_sort_order,
         c.id AS category_id,
         c.name AS category_name,
         c.sort_order AS category_sort_order,
         COALESCE(p.id, c.id) AS root_category_id,
         COALESCE(p.name, c.name) AS root_category_name,
         COALESCE(p.color_rgb, c.color_rgb) AS root_color_rgb,
         COALESCE(p.sort_order, c.sort_order) AS root_sort_order,
         t.amount_minor AS minor''', transferOutProjection: '''t.local_date,
         'transfer_out',
         t.currency_code,
         sa.id,
         sa.name,
         sa.sort_order,
         g.id,
         g.name,
         g.sort_order,
         NULL,
         NULL,
         0,
         NULL,
         NULL,
         NULL,
         0,
         t.amount_minor''', transferInProjection: '''t.local_date,
         'transfer_in',
         t.destination_currency_code,
         da.id,
         da.name,
         da.sort_order,
         g.id,
         g.name,
         g.sort_order,
         NULL,
         NULL,
         0,
         NULL,
         NULL,
         NULL,
         0,
         t.destination_amount_minor''', sourceFrom: '''FROM transactions t
  JOIN accounts sa ON sa.id = t.source_account_id
  LEFT JOIN account_groups g ON g.id = sa.group_id
  LEFT JOIN categories c ON c.id = t.category_id
  LEFT JOIN categories p ON p.id = c.parent_id''', transferOutFrom: '''FROM transactions t
  JOIN accounts sa ON sa.id = t.source_account_id
  LEFT JOIN account_groups g ON g.id = sa.group_id''', transferInFrom: '''FROM transactions t
  JOIN accounts da ON da.id = t.destination_account_id
  LEFT JOIN account_groups g ON g.id = da.group_id''', out: predicates.out, transferOut: predicates.transferOut, transferIn: predicates.transferIn)}
)
GROUP BY local_date,
         flow,
         currency_code,
         account_id,
         account_name,
         account_sort_order,
         account_group_id,
         account_group_name,
         account_group_sort_order,
         category_id,
         category_name,
         category_sort_order,
         root_category_id,
         root_category_name,
         root_color_rgb,
         root_sort_order
''';
    return StatisticsStatement(sql: sql, variables: variables);
  }

  /// Statement of the exact tag facts.
  ///
  /// The tag join is a left join, so a transaction without a tag still yields
  /// one row and lands in the「无标签」group instead of disappearing.
  static StatisticsStatement buildTagFactsSql({
    required StatisticsQuery query,
    required ExpandedTransactionFilter expanded,
  }) {
    final variables = <Variable<Object>>[];
    final predicates = _flowPredicates(
      query: query,
      expanded: expanded,
      variables: variables,
    );
    final sql =
        '''
SELECT local_date,
       flow,
       currency_code,
       tag_id,
       tag_name,
       tag_sort_order,
       tag_group_id,
       tag_group_name,
       tag_group_sort_order,
       SUM(minor / $splitBase) AS hi,
       SUM(minor - (minor / $splitBase) * $splitBase) AS lo,
       COUNT(*) AS row_count
FROM (
${_flowLegsSql(sourceProjection: '''t.local_date AS local_date,
         $_flowCase AS flow,
         t.currency_code AS currency_code,
         tag.id AS tag_id,
         tag.name AS tag_name,
         tag.sort_order AS tag_sort_order,
         tg.id AS tag_group_id,
         tg.name AS tag_group_name,
         tg.sort_order AS tag_group_sort_order,
         t.amount_minor AS minor''', transferOutProjection: '''t.local_date,
         'transfer_out',
         t.currency_code,
         tag.id,
         tag.name,
         tag.sort_order,
         tg.id,
         tg.name,
         tg.sort_order,
         t.amount_minor''', transferInProjection: '''t.local_date,
         'transfer_in',
         t.destination_currency_code,
         tag.id,
         tag.name,
         tag.sort_order,
         tg.id,
         tg.name,
         tg.sort_order,
         t.destination_amount_minor''', sourceFrom: '''FROM transactions t
  LEFT JOIN transaction_tags tt ON tt.transaction_id = t.id
  LEFT JOIN tags tag ON tag.id = tt.tag_id
  LEFT JOIN tag_groups tg ON tg.id = tag.group_id''', transferOutFrom: '''FROM transactions t
  LEFT JOIN transaction_tags tt ON tt.transaction_id = t.id
  LEFT JOIN tags tag ON tag.id = tt.tag_id
  LEFT JOIN tag_groups tg ON tg.id = tag.group_id''', transferInFrom: '''FROM transactions t
  LEFT JOIN transaction_tags tt ON tt.transaction_id = t.id
  LEFT JOIN tags tag ON tag.id = tt.tag_id
  LEFT JOIN tag_groups tg ON tg.id = tag.group_id''', out: predicates.out, transferOut: predicates.transferOut, transferIn: predicates.transferIn)}
)
GROUP BY local_date,
         flow,
         currency_code,
         tag_id,
         tag_name,
         tag_sort_order,
         tag_group_id,
         tag_group_name,
         tag_group_sort_order
''';
    return StatisticsStatement(sql: sql, variables: variables);
  }

  /// Statement of one amount projection per committed transaction.
  static StatisticsStatement buildAmountFactsSql({
    required StatisticsQuery query,
    required ExpandedTransactionFilter expanded,
  }) {
    final variables = <Variable<Object>>[];
    final predicates = _flowPredicates(
      query: query,
      expanded: expanded,
      variables: variables,
    );
    final sql =
        '''
SELECT flow, currency_code, local_date, amount_minor
FROM (
${_flowLegsSql(sourceProjection: '''$_flowCase AS flow,
         t.currency_code AS currency_code,
         t.local_date AS local_date,
         t.amount_minor AS amount_minor''', transferOutProjection: '''
         'transfer_out',
         t.currency_code,
         t.local_date,
         t.amount_minor''', transferInProjection: '''
         'transfer_in',
         t.destination_currency_code,
         t.local_date,
         t.destination_amount_minor''', sourceFrom: 'FROM transactions t', transferOutFrom: 'FROM transactions t', transferInFrom: 'FROM transactions t', out: predicates.out, transferOut: predicates.transferOut, transferIn: predicates.transferIn)}
)
''';
    return StatisticsStatement(sql: sql, variables: variables);
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// One leg's predicate over the statement of [query].
  static TransactionPredicate _predicate({
    required StatisticsQuery query,
    required ExpandedTransactionFilter expanded,
    required TransactionPredicateLeg leg,
  }) {
    return TransactionPredicates.build(
      filter: query.sqlFilter,
      leg: leg,
      accountIds: expanded.accountIds,
      accountSelectionActive: expanded.accountSelectionActive,
      categoryIds: expanded.categoryIds,
      categorySelectionActive: expanded.categorySelectionActive,
    );
  }

  static String _and(TransactionPredicate predicate) {
    if (predicate.isEmpty) {
      return '';
    }
    return '\n    AND ${predicate.clauses.join('\n    AND ')}';
  }

  static BigInt _combine(int hi, int lo) =>
      AccountBalanceReader.balance(hi: hi, lo: lo);
}
