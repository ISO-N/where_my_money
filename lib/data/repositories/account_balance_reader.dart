import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Exact account balance aggregation in SQLite.
///
/// A balance is the sum of every committed transaction delta touching the
/// account, which can exceed the signed 64 bit range if a ledger grows enough
/// (each row is bounded by `kMaxMinorAmount`, so a plain `SUM` only survives
/// about 9,223 maximal rows per account). SQLite aggregates in 64 bit integers,
/// so the delta is split into two 31 bit halves before summing:
///
/// * `hi = delta / 2^31` (truncating toward zero, like SQLite's `/`),
/// * `lo = delta - hi * 2^31`, which always fits in 31 bits.
///
/// With one million rows per account, `SUM(lo)` stays below `2^31 * 10^6`
/// (about `2.1e15`) and `SUM(hi)` below `4.7e11`, both far inside the signed
/// 64 bit range. [balance] recombines them as `BigInt` without loss.
///
/// The sign mapping must stay identical to `BalanceRules`; the property suite
/// compares both implementations over generated ledgers.
class AccountBalanceReader {
  AccountBalanceReader(this.database);

  final AppDatabase database;

  /// Split base, `2^31`.
  static const int splitBase = 2147483648;

  static final BigInt _bigSplitBase = BigInt.from(splitBase);

  static const String _sourceDelta =
      'CASE kind '
      "WHEN 'expense' THEN -amount_minor "
      "WHEN 'transfer' THEN -amount_minor "
      'ELSE amount_minor END';

  /// Balance of every account that has at least one transaction.
  ///
  /// Accounts without a row are absent; callers default them to zero.
  Future<Map<int, BigInt>> balancesByAccount() async {
    final rows = await database.customSelect('''
SELECT account_id,
       SUM(delta / $splitBase) AS hi,
       SUM(delta - (delta / $splitBase) * $splitBase) AS lo
FROM (
  SELECT source_account_id AS account_id, $_sourceDelta AS delta
  FROM transactions
  UNION ALL
  SELECT destination_account_id AS account_id,
         destination_amount_minor AS delta
  FROM transactions
  WHERE destination_account_id IS NOT NULL
)
GROUP BY account_id
''').get();
    return <int, BigInt>{
      for (final row in rows)
        row.read<int>('account_id'): _combine(
          row.read<int>('hi'),
          row.read<int>('lo'),
        ),
    };
  }

  /// Exact balance of one account, zero when it has no transaction.
  ///
  /// Only this account's rows are scanned: both sides are filtered before the
  /// aggregate, so the source and destination time indexes apply.
  Future<BigInt> balanceOf(int accountId) async {
    final row = await database
        .customSelect(
          '''
SELECT SUM(delta / $splitBase) AS hi,
       SUM(delta - (delta / $splitBase) * $splitBase) AS lo
FROM (
  SELECT $_sourceDelta AS delta
  FROM transactions
  WHERE source_account_id = ?
  UNION ALL
  SELECT destination_amount_minor AS delta
  FROM transactions
  WHERE destination_account_id = ?
)
''',
          variables: <Variable<Object>>[
            Variable<int>(accountId),
            Variable<int>(accountId),
          ],
        )
        .getSingle();
    final hi = row.readNullable<int>('hi') ?? 0;
    final lo = row.readNullable<int>('lo') ?? 0;
    return _combine(hi, lo);
  }

  /// Rebuilds the exact balance from the two 31 bit partial sums.
  static BigInt balance({required int hi, required int lo}) => _combine(hi, lo);

  static BigInt _combine(int hi, int lo) =>
      BigInt.from(hi) * _bigSplitBase + BigInt.from(lo);
}
