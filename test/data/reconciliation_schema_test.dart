import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';

import '../support/test_ledger.dart';

/// Structure, constraints and cascade behaviour of `account_reconciliations`.
///
/// These checks cover a fresh install only; the version 2 upgrade path lives in
/// `database_test.dart` and `test/drift/app_database/migration_test.dart`.
void main() {
  setUpAll(ensureTimeZonesInitialized);

  Future<int> createAccount(TestLedger ledger, {String name = '现金'}) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
  }

  test('new ledger exposes the version 4 reconciliation table', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);

    final version = await ledger.database
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data.values.first, ledger.database.schemaVersion);

    final columns = await ledger.database
        .customSelect("PRAGMA table_info('account_reconciliations')")
        .get();
    final byName = <String, _ColumnInfo>{
      for (final row in columns)
        row.read<String>('name'): _ColumnInfo(
          type: row.read<String>('type'),
          notNull: row.read<int>('notnull') == 1,
          primaryKey: row.read<int>('pk') > 0,
        ),
    };
    expect(
      byName.keys,
      containsAll(<String>[
        'account_id',
        'confirmed_local_date',
        'timezone_id',
        'cutoff_at_ms',
        'confirmed_at_ms',
        'review_from_ms',
        'state_revision',
      ]),
    );
    expect(byName['account_id']!.type, 'INTEGER');
    expect(byName['account_id']!.primaryKey, isTrue);
    expect(byName['confirmed_local_date']!.type, 'TEXT');
    expect(byName['confirmed_local_date']!.notNull, isTrue);
    expect(byName['timezone_id']!.type, 'TEXT');
    expect(byName['cutoff_at_ms']!.type, 'INTEGER');
    expect(byName['review_from_ms']!.notNull, isFalse);

    final foreignKeys = await ledger.database
        .customSelect("PRAGMA foreign_key_list('account_reconciliations')")
        .get();
    expect(foreignKeys, hasLength(1));
    expect(foreignKeys.single.read<String>('table'), 'accounts');
    expect(foreignKeys.single.read<String>('from'), 'account_id');
    expect(foreignKeys.single.read<String>('on_delete'), 'CASCADE');
  });

  test('one row per account and the account foreign key are enforced', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final accountId = await createAccount(ledger);

    await ledger.database.customStatement(
      'INSERT INTO account_reconciliations (account_id, confirmed_local_date, '
      'timezone_id, cutoff_at_ms, confirmed_at_ms, review_from_ms, '
      'state_revision) '
      "VALUES (?, '2026-06-30', 'Asia/Shanghai', 2000, 2100, NULL, 1)",
      <Object?>[accountId],
    );

    await expectLater(
      ledger.database.customStatement(
        'INSERT INTO account_reconciliations (account_id, '
        'confirmed_local_date, timezone_id, cutoff_at_ms, confirmed_at_ms, '
        'review_from_ms, state_revision) '
        "VALUES (?, '2026-07-31', 'Asia/Shanghai', 3000, 3100, NULL, 1)",
        <Object?>[accountId],
      ),
      throwsA(anything),
    );

    await expectLater(
      ledger.database.customStatement(
        'INSERT INTO account_reconciliations (account_id, '
        'confirmed_local_date, timezone_id, cutoff_at_ms, confirmed_at_ms, '
        'review_from_ms, state_revision) '
        "VALUES (999, '2026-06-30', 'Asia/Shanghai', 2000, 2100, NULL, 1)",
        const <Object?>[],
      ),
      throwsA(anything),
    );
  });

  test('state revision, review boundary and date format are constrained', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final accountId = await createAccount(ledger);

    Future<void> expectRejected({
      String date = '2026-06-30',
      String zone = 'Asia/Shanghai',
      int cutoff = 2000,
      int review = -1,
      int stateRevision = 1,
    }) {
      final reviewValue = review < 0 ? 'NULL' : '$review';
      return expectLater(
        ledger.database.customStatement(
          'INSERT INTO account_reconciliations (account_id, '
          'confirmed_local_date, timezone_id, cutoff_at_ms, confirmed_at_ms, '
          'review_from_ms, state_revision) '
          'VALUES (?, ?, ?, ?, ?, $reviewValue, ?)',
          <Object?>[accountId, date, zone, cutoff, 2100, stateRevision],
        ),
        throwsA(anything),
      );
    }

    // First confirmations start at version 1 and never go below it.
    await expectRejected(stateRevision: 0);
    await expectRejected(stateRevision: -1);
    // The review start must be strictly before the exclusive cutoff.
    await expectRejected(review: 2000);
    await expectRejected(review: 2001);
    // Date, zone and cutoff must be storable values.
    await expectRejected(date: '2026-6-1');
    await expectRejected(date: '');
    await expectRejected(zone: '');
    await expectRejected(cutoff: -1);

    // A valid review marker one millisecond before the cutoff is accepted.
    await ledger.database.customStatement(
      'INSERT INTO account_reconciliations (account_id, confirmed_local_date, '
      'timezone_id, cutoff_at_ms, confirmed_at_ms, review_from_ms, '
      'state_revision) '
      "VALUES (?, '2026-06-30', 'Asia/Shanghai', 2000, 2100, 1999, 2)",
      <Object?>[accountId],
    );
  });

  test('deleting the account cascades its reconciliation row', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final accountId = await createAccount(ledger);

    await ledger.database.customStatement(
      'INSERT INTO account_reconciliations (account_id, confirmed_local_date, '
      'timezone_id, cutoff_at_ms, confirmed_at_ms, review_from_ms, '
      'state_revision) '
      "VALUES (?, '2026-06-30', 'Asia/Shanghai', 2000, 2100, NULL, 1)",
      <Object?>[accountId],
    );

    await ledger.store.accounts.deleteAccount(accountId);

    final remaining = await ledger.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM account_reconciliations '
          'WHERE account_id = ?',
          variables: <Variable<int>>[Variable<int>(accountId)],
        )
        .getSingle();
    expect(remaining.read<int>('c'), 0);
  });

  test('versioned schema snapshots and generated helpers cover 1 to 3', () async {
    final directory = Directory('drift_schemas/app_database');
    expect(directory.existsSync(), isTrue);
    final snapshots = directory
        .listSync()
        .whereType<File>()
        .map((file) => p.basename(file.path))
        .toSet();
    expect(
      snapshots,
      containsAll(<String>[
        'drift_schema_v1.json',
        'drift_schema_v2.json',
        'drift_schema_v3.json',
      ]),
    );

    final generated = Directory('test/drift/app_database/generated');
    expect(
      generated
          .listSync()
          .whereType<File>()
          .map((file) => p.basename(file.path))
          .toSet(),
      containsAll(<String>[
        'schema.dart',
        'schema_v1.dart',
        'schema_v2.dart',
        'schema_v3.dart',
      ]),
    );
  });
}

class _ColumnInfo {
  const _ColumnInfo({
    required this.type,
    required this.notNull,
    required this.primaryKey,
  });

  final String type;
  final bool notNull;
  final bool primaryKey;
}
