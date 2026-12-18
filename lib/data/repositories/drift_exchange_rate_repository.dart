import 'package:drift/drift.dart' show Variable, Selectable, QueryRow;

import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../domain/entities/exchange_rate.dart';
import '../../domain/repositories/exchange_rate_repository.dart';
import '../local/app_database.dart' show AppDatabase;
import '../local/dao/ledger_dao.dart';

final class DriftExchangeRateRepository implements ExchangeRateRepository {
  const DriftExchangeRateRepository(this.database);
  final AppDatabase database;
  static const _order = ' ORDER BY quoted_at DESC, updated_at DESC, id DESC';
  @override
  Future<ExchangeRate?> get(String id) async {
    UuidV7.parse(id);
    final rows = await database
        .customSelect(
          'SELECT * FROM exchange_rates WHERE id = ?',
          variables: [Variable(id)],
        )
        .get();
    return rows.isEmpty ? null : readExchangeRate(rows.single);
  }

  @override
  Future<List<ExchangeRate>> list({bool includeDeleted = false}) async =>
      (await _query(includeDeleted).get()).map(readExchangeRate).toList();
  @override
  Stream<List<ExchangeRate>> watch({bool includeDeleted = false}) =>
      _query(includeDeleted)
          .watch()
          .map((rows) => rows.map(readExchangeRate).toList());
  Selectable<QueryRow> _query(bool includeDeleted) => database.customSelect(
    'SELECT * FROM exchange_rates ${includeDeleted ? '' : 'WHERE deleted_at IS NULL'}$_order',
    readsFrom: {database.exchangeRates},
  );
  @override
  Future<List<ExchangeRate>> quotesAsOf(int valuationAsOf) async {
    if (valuationAsOf < 0) {
      throw const ValidationFailure(
        'Invalid valuation time.',
        field: 'valuationAsOf',
      );
    }
    return (await database
            .customSelect(
              'SELECT * FROM exchange_rates WHERE deleted_at IS NULL AND quoted_at <= ?$_order',
              variables: [Variable(valuationAsOf)],
            )
            .get())
        .map(readExchangeRate)
        .toList();
  }
}
