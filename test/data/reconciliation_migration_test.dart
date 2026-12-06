import 'dart:io';

import 'package:drift/drift.dart' show Migrator, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/database/app_database.steps.dart'
    show Schema3;
import 'package:where_my_money/data/database/ledger_database_exceptions.dart';

import '../support/test_ledger.dart';
import '../support/v1_fixture.dart';
import '../support/v2_fixture.dart';

/// Fails the fresh install after every table, the reconciliation table
/// included, has already been created in the create transaction.
class FailingCreateDatabase extends AppDatabase {
  FailingCreateDatabase(super.executor);

  @override
  Future<void> insertInitialData() async {
    throw StateError('simulated seed failure');
  }
}

/// Fails the version 2 to 3 upgrade either right after the reconciliation
/// table was created or in the foreign key check that follows it.
class FailingReconciliationUpgradeDatabase extends AppDatabase {
  FailingReconciliationUpgradeDatabase(
    super.executor, {
    this.failAfterTable = false,
    this.failIntegrity = false,
  });

  final bool failAfterTable;
  final bool failIntegrity;

  @override
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    if (failAfterTable) {
      // Create the new table inside the upgrade transaction, then fail without
      // committing anything.
      final schema = Schema3(database: this);
      await migrator.createTable(schema.accountReconciliations);
      throw StateError('simulated reconciliation migration failure');
    }
    await super.runVersionedMigrations(migrator, from: from, to: to);
  }

  @override
  Future<void> assertForeignKeyIntegrity() async {
    if (failIntegrity) {
      throw const LedgerIntegrityException(1);
    }
    return super.assertForeignKeyIntegrity();
  }
}

/// Produces a ledger created by an application newer than the current build.
class FutureVersionDatabase extends AppDatabase {
  FutureVersionDatabase(super.executor);

  @override
  int get schemaVersion => AppDatabase.currentSchemaVersion + 1;
}

/// Reads the full transaction table as plain maps for before/after comparison.
Future<List<Map<String, Object?>>> readTransactionRows(
  AppDatabase database,
) async {
  final rows = await database
      .customSelect(
        'SELECT id, kind, source_account_id, currency_code, amount_minor, '
        'destination_account_id, destination_currency_code, '
        'destination_amount_minor, category_id, occurred_at_ms, local_date, '
        'timezone_id, utc_offset_minutes, note, is_opening_balance, '
        'created_at_ms, updated_at_ms FROM transactions ORDER BY id',
      )
      .get();
  return <Map<String, Object?>>[
    for (final row in rows) Map<String, Object?>.of(row.data),
  ];
}

Future<int> reconciliationRowCount(AppDatabase database) async {
  final row = await database
      .customSelect('SELECT COUNT(*) AS c FROM account_reconciliations')
      .getSingle();
  return row.read<int>('c');
}

Future<int> ledgerVersion(AppDatabase database) async {
  final row = await database
      .customSelect('PRAGMA user_version')
      .getSingle();
  return row.data.values.first! as int;
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wmm_recon_migration');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  File databaseFile(String name) => File(p.join(tempDir.path, '$name.sqlite'));

  test('upgrades a real version 2 ledger to version 3 preserving every row',
      () async {
    final file = databaseFile('v2_upgrade');
    final ids = await createV2Ledger(file);
    expect(ids.transactions, hasLength(6));

    final rawBefore = sqlite3.open(file.path);
    expect(rawBefore.select('PRAGMA user_version').first['user_version'], 2);
    rawBefore.close();

    final ledger = await openTestLedger(executor: fileExecutor(file));
    expect(await ledgerVersion(ledger.database), AppDatabase.currentSchemaVersion);

    // Every stored transaction field survives the upgrade unchanged, so ids,
    // amounts, currency codes, dates, zones and revisions are still the ones
    // version 2 wrote.
    expect(await readTransactionRows(ledger.database), v2TransactionRows);

    // Tag links of version 2 stay attached to the same transaction identity.
    final links = await ledger.database
        .customSelect(
          'SELECT transaction_id, tag_id FROM transaction_tags '
          'ORDER BY transaction_id, tag_id',
        )
        .get();
    final linksByTransaction = <int, List<int>>{};
    for (final row in links) {
      linksByTransaction
          .putIfAbsent(row.read<int>('transaction_id'), () => <int>[])
          .add(row.read<int>('tag_id'));
    }
    expect(linksByTransaction, v2TransactionTagLinks);

    // Hidden tags and their groups are untouched.
    final hiddenTag = await ledger.database
        .customSelect(
          'SELECT t.id, t.hidden, g.name AS group_name FROM tags t '
          'JOIN tag_groups g ON g.id = t.group_id '
          'WHERE t.hidden = 1',
        )
        .getSingle();
    expect(hiddenTag.read<int>('id'), 3);
    expect(hiddenTag.read<String>('group_name'), '场景');

    // Balances are still computed from exactly the migrated rows.
    expect(
      await ledger.store.transactions.accountBalance(1),
      BigInt.from(488800),
    );
    expect(
      await ledger.store.transactions.accountBalance(2),
      BigInt.from(1400),
    );
    expect(
      await ledger.store.transactions.accountBalance(3),
      BigInt.from(5000),
    );
    expect(
      await ledger.store.transactions.accountBalance(4),
      BigInt.from(-1234),
    );
    expect(await ledger.store.transactions.accountBalance(5), BigInt.zero);

    // Hidden flags, order and account revisions are preserved.
    final accounts = await ledger.database
        .customSelect(
          'SELECT id, hidden, sort_order, group_id, ledger_revision '
          'FROM accounts ORDER BY id',
        )
        .get();
    expect(
      <List<Object?>>[
        for (final row in accounts)
          <Object?>[
            row.read<int>('id'),
            row.read<int>('hidden'),
            row.read<int>('sort_order'),
            row.readNullable<int>('group_id'),
            row.read<int>('ledger_revision'),
          ],
      ],
      <List<Object?>>[
        <Object?>[1, 0, 0, null, 2],
        <Object?>[2, 1, 2, null, 1],
        <Object?>[3, 0, 1, 1, 3],
        <Object?>[4, 0, 0, 2, 0],
        <Object?>[5, 0, 4, null, 0],
      ],
    );

    // Zero, two and three digit currencies keep their precision.
    final currencies = await ledger.database
        .customSelect(
          "SELECT code, minor_digits FROM currencies WHERE code IN "
          "('CNY', 'JPY', 'KWD') ORDER BY code",
        )
        .get();
    expect(
      <List<Object?>>[
        for (final row in currencies)
          <Object?>[
            row.read<String>('code'),
            row.read<int>('minor_digits'),
          ],
      ],
      <List<Object?>>[
        <Object?>['CNY', 2],
        <Object?>['JPY', 0],
        <Object?>['KWD', 3],
      ],
    );
    expect(
      (await ledger.store.accounts.findAccount(4))!.currency.minorDigits,
      3,
    );

    // The single settings row is untouched.
    final settings = await ledger.database
        .customSelect('SELECT credit_card_display FROM app_settings')
        .getSingle();
    expect(settings.read<String>('credit_card_display'), 'available_credit');

    // No account is assumed to have been reconciled.
    expect(await reconciliationRowCount(ledger.database), 0);
    for (final accountId in ids.accounts) {
      final row = await ledger.database
          .customSelect(
            'SELECT 1 AS present FROM account_reconciliations '
            'WHERE account_id = ?',
            variables: <Variable<int>>[Variable<int>(accountId)],
          )
          .getSingleOrNull();
      expect(row, isNull);
    }

    await ledger.close();

    // Reopening is a plain open: the version does not move and nothing runs
    // twice.
    final reopened = await openTestLedger(executor: fileExecutor(file));
    expect(await ledgerVersion(reopened.database), AppDatabase.currentSchemaVersion);
    expect(await reconciliationRowCount(reopened.database), 0);
    expect(await readTransactionRows(reopened.database), v2TransactionRows);
    await reopened.close();
  });

  test('upgrades a real version 1 ledger directly to version 3', () async {
    final file = databaseFile('v1_upgrade');
    await createV1Ledger(file);
    final before = await readV1TransactionRows(file);

    final rawBefore = sqlite3.open(file.path);
    expect(rawBefore.select('PRAGMA user_version').first['user_version'], 1);
    rawBefore.close();

    final ledger = await openTestLedger(executor: fileExecutor(file));
    expect(await ledgerVersion(ledger.database), AppDatabase.currentSchemaVersion);

    // Both steps ran in one upgrade: tags exist and stay empty for old rows,
    // reconciliation exists and starts empty, and no stored value changed.
    expect(await readTransactionRows(ledger.database), before);
    expect(await reconciliationRowCount(ledger.database), 0);
    final tagCounts = await ledger.database
        .customSelect(
          'SELECT (SELECT COUNT(*) FROM tags) AS t, '
          '(SELECT COUNT(*) FROM transaction_tags) AS l',
        )
        .getSingle();
    expect(tagCounts.read<int>('t'), 0);
    expect(tagCounts.read<int>('l'), 0);

    expect(
      await ledger.store.transactions.accountBalance(1),
      BigInt.from(488800),
    );
    expect(
      await ledger.store.transactions.accountBalance(2),
      BigInt.from(1400),
    );
    expect(
      await ledger.store.transactions.accountBalance(3),
      BigInt.from(5000),
    );
    expect(await ledger.store.transactions.accountBalance(4), BigInt.zero);

    await ledger.close();

    final reopened = await openTestLedger(executor: fileExecutor(file));
    expect(await ledgerVersion(reopened.database), AppDatabase.currentSchemaVersion);
    expect(await readTransactionRows(reopened.database), before);
    expect(await reconciliationRowCount(reopened.database), 0);
    await reopened.close();
  });

  test('a failed fresh install leaves no table and no version behind',
      () async {
    final file = databaseFile('failed_create');
    final database = FailingCreateDatabase(fileExecutor(file));
    await expectLater(
      database.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await database.close();

    final raw = sqlite3.open(file.path);
    expect(
      raw.select("SELECT name FROM sqlite_master WHERE type = 'table'"),
      isEmpty,
    );
    expect(raw.select('PRAGMA user_version').first['user_version'], 0);
    raw.close();

    // The file stays usable: the next open creates the complete version 3
    // ledger, reconciliation table included.
    final ledger = await openTestLedger(executor: fileExecutor(file));
    expect(await ledgerVersion(ledger.database), AppDatabase.currentSchemaVersion);
    final table = await ledger.database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name = 'account_reconciliations'",
        )
        .getSingleOrNull();
    expect(table, isNotNull);
    await ledger.close();
  });

  for (final failure in <String>[
    'after the reconciliation table was created',
    'in the foreign key check',
  ]) {
    test('a version 2 to 3 upgrade failing $failure rolls back fully',
        () async {
      final file = databaseFile(
        failure.startsWith('after') ? 'failed_step' : 'failed_integrity',
      );
      await createV2Ledger(file);

      final database = FailingReconciliationUpgradeDatabase(
        fileExecutor(file),
        failAfterTable: failure.startsWith('after'),
        failIntegrity: failure.startsWith('in'),
      );
      await expectLater(
        database.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await database.close();

      // Structure, data and version are the untouched version 2 ledger: the
      // reconciliation table never survived the rollback.
      final raw = sqlite3.open(file.path);
      expect(raw.select('PRAGMA user_version').first['user_version'], 2);
      expect(
        raw.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name = 'account_reconciliations'",
        ),
        isEmpty,
      );
      expect(raw.select('SELECT COUNT(*) AS c FROM transactions').first['c'], 6);
      expect(
        raw.select(
          "SELECT amount_minor FROM transactions WHERE id = 5",
        ).first['amount_minor'],
        0,
      );
      expect(
        raw.select('SELECT COUNT(*) AS c FROM transaction_tags').first['c'],
        4,
      );
      raw.close();

      // The original file reopens and retries the upgrade successfully.
      final ledger = await openTestLedger(executor: fileExecutor(file));
      expect(await ledgerVersion(ledger.database), AppDatabase.currentSchemaVersion);
      expect(await readTransactionRows(ledger.database), v2TransactionRows);
      expect(await reconciliationRowCount(ledger.database), 0);
      await ledger.close();
    });
  }

  test('a ledger from a newer application version is refused untouched',
      () async {
    final file = databaseFile('future_version');
    final future = FutureVersionDatabase(fileExecutor(file));
    await future.customSelect('SELECT 1').get();
    expect(await ledgerVersion(future), AppDatabase.currentSchemaVersion + 1);
    await future.customStatement(
      "INSERT INTO accounts (id, type_code, currency_code, name, sort_order, "
      "builtin_icon_key) VALUES (1, 'cash', 'CNY', '新版本账户', 0, 'wallet')",
    );
    await future.close();
    final beforeBytes = file.lengthSync();

    final app = AppDatabase(fileExecutor(file));
    await expectLater(
      app.customSelect('SELECT 1').get(),
      throwsA(isA<LedgerVersionTooNewException>()),
    );
    await app.close();
    expect(file.lengthSync(), beforeBytes);

    final raw = sqlite3.open(file.path);
    expect(raw.select('PRAGMA user_version').first['user_version'], AppDatabase.currentSchemaVersion + 1);
    expect(
      raw.select(
        'SELECT name FROM accounts WHERE id = 1',
      ).first['name'],
      '新版本账户',
    );
    raw.close();

    // The newer application can still read what it wrote.
    final reopened = FutureVersionDatabase(fileExecutor(file));
    final row = await reopened
        .customSelect('SELECT name FROM accounts WHERE id = 1')
        .getSingle();
    expect(row.read<String>('name'), '新版本账户');
    await reopened.close();
  });
}
