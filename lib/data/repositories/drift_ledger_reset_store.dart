import '../../core/errors/app_failure.dart';
import '../../domain/ports/ledger_data_maintenance.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';

const _clearStatements = [
  'DELETE FROM transaction_attachments',
  'DELETE FROM transaction_import_links',
  'DELETE FROM transaction_tags',
  'DELETE FROM template_tags',
  'DELETE FROM transactions',
  'DELETE FROM scheduled_occurrences',
  'DELETE FROM templates',
  'DELETE FROM account_balance_projections',
  'DELETE FROM accounts WHERE parent_id IS NOT NULL',
  'DELETE FROM accounts',
  'DELETE FROM transaction_categories WHERE level = 2',
  'DELETE FROM transaction_categories',
  'DELETE FROM exchange_rates',
  'DELETE FROM app_settings',
  'DELETE FROM tags',
  'DELETE FROM import_batches',
  'DELETE FROM import_presets',
];

final class DriftLedgerResetStore implements LedgerResetStore {
  const DriftLedgerResetStore(this.database);

  final AppDatabase database;

  @override
  Future<void> clearAllAndVerify() => database.transaction(() async {
    for (final statement in _clearStatements) {
      await database.customStatement(statement);
    }
    if ((await database.customSelect('PRAGMA foreign_key_check').get())
        .isNotEmpty) {
      throw const IntegrityFailure(
        'Cleared ledger contains invalid foreign keys.',
      );
    }
    final integrity = await database
        .customSelect('PRAGMA integrity_check')
        .get();
    if (integrity.any(
      (row) => row.data.values.single.toString().toLowerCase() != 'ok',
    )) {
      throw const IntegrityFailure('Cleared ledger failed integrity_check.');
    }
    if (!await LedgerDao(database).isEmpty()) {
      throw const IntegrityFailure(
        'Cleared ledger still contains live rows, tombstones or projections.',
      );
    }
  });
}
