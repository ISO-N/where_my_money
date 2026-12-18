import 'package:drift/drift.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/services/balance_projection_service.dart';
import '../../domain/value_objects/ledger_validation.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';
import '../repositories/drift_report_repository.dart';
import 'backup_codec.dart';
import 'backup_manifest.dart';
import 'backup_report.dart';
import 'backup_table_specs.dart';

Future<void> importBackupDataset(
  AppDatabase database,
  BackupDataset dataset,
) async {
  for (final table in backupTableOrder) {
    final spec = backupTableSpecByName[table]!;
    final rows = [...dataset.tables[table]!];
    rows.sort((left, right) {
      if (table == 'accounts') {
        final kind = _accountImportOrder(left)
            .compareTo(_accountImportOrder(right));
        if (kind != 0) return kind;
      } else if (table == 'transaction_categories') {
        final level = _requiredInt(
          left,
          'level',
        ).compareTo(_requiredInt(right, 'level'));
        if (level != 0) return level;
      }
      return _requiredString(
        left,
        'id',
      ).compareTo(_requiredString(right, 'id'));
    });
    final tableInfo = database.allTables.singleWhere(
      (candidate) => candidate.actualTableName == table,
    );
    final columns = spec.columns.map((column) => '"${column.name}"').join(',');
    final placeholders = List.filled(spec.columns.length, '?').join(',');
    for (final row in rows) {
      await database.customInsert(
        'INSERT INTO "$table" ($columns) VALUES ($placeholders)',
        variables: [
          for (final column in spec.columns) Variable<Object>(row[column.name]),
        ],
        updates: {tableInfo},
      );
    }
  }
}

int _accountImportOrder(Map<String, Object?> row) =>
    row['kind'] == 'group' ? 0 : 1;

int _requiredInt(Map<String, Object?> row, String field) {
  final value = row[field];
  if (value is! int) throw StateError('$field is not an int.');
  return value;
}

String _requiredString(Map<String, Object?> row, String field) {
  final value = row[field];
  if (value is! String) throw StateError('$field is not a string.');
  return value;
}

final class RebuiltDatabaseVerification {
  const RebuiltDatabaseVerification(this.statisticsFingerprint);
  final String statisticsFingerprint;
}

Future<RebuiltDatabaseVerification> rebuildAndVerifyDatabase({
  required AppDatabase database,
  required BackupManifest manifest,
  required List<BalanceCheck> expectedBalances,
  required Object? expectedReport,
  required bool reportAsBackupValidationFailure,
}) async {
  Never fail(String message, [Object? cause]) {
    if (reportAsBackupValidationFailure) {
      throw BackupIncompatible(message, cause: cause);
    }
    throw IntegrityFailure(message, cause: cause);
  }

  final dao = LedgerDao(database);
  final before = auditSnapshot(await dao.auditSnapshot());
  if (!before.factsValid) {
    fail(
      'Ledger facts are invalid: ${before.issues.where((issue) => !issue.repairable).map((issue) => issue.message).join('; ')}',
    );
  }
  final expected = <String, BalanceCheck>{
    for (final account in before.accounts)
      account.accountId: BalanceCheck(
        accountId: account.accountId,
        currencyCode: account.currencyCode,
        balanceMinor: checkedBalance(account.expected),
      ),
  };
  if (expected.length != expectedBalances.length ||
      expectedBalances.any((check) {
        final actual = expected[check.accountId];
        return actual == null ||
            actual.currencyCode != check.currencyCode ||
            actual.balanceMinor != check.balanceMinor;
      })) {
    fail('Balances differ from checks/balances.jsonl.');
  }

  await database.customUpdate(
    'DELETE FROM account_balance_projections',
    updates: {database.accountBalanceProjections},
  );
  for (final id in expected.keys.toList()..sort()) {
    await database.customInsert(
      'INSERT INTO account_balance_projections (account_id, balance_minor, calculated_at) VALUES (?, ?, ?)',
      variables: [
        Variable<String>(id),
        Variable<int>(expected[id]!.balanceMinor),
        Variable<int>(manifest.snapshotAtMs),
      ],
      updates: {database.accountBalanceProjections},
    );
  }

  final after = auditSnapshot(await dao.auditSnapshot());
  if (!after.isClean) {
    fail(
      'Rebuilt database failed audit: ${after.issues.map((issue) => issue.message).join('; ')}',
    );
  }
  final foreignKeys = await database
      .customSelect('PRAGMA foreign_key_check')
      .get();
  if (foreignKeys.isNotEmpty) {
    fail('Rebuilt database contains invalid foreign keys.');
  }
  final integrity = await database.customSelect('PRAGMA integrity_check').get();
  if (integrity.any(
    (row) => row.data.values.single.toString().toLowerCase() != 'ok',
  )) {
    fail('Rebuilt database failed integrity_check.');
  }

  final reportData = await DriftReportRepository(database)
      .readInCurrentTransaction();
  final computed = await computeBackupReport(
    data: reportData,
    spec: manifest.reportSpec,
    snapshotAtMs: manifest.snapshotAtMs,
  );
  try {
    validateBackupReportDocument(
      computed,
      expectedReport,
      path: reportChecksPath,
    );
  } on AppFailure catch (error) {
    fail(error.message, error);
  }
  return RebuiltDatabaseVerification(computed.statisticsFingerprint);
}
