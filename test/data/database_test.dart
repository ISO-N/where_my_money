import 'dart:io';

import 'package:drift/drift.dart' show Migrator, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/database/app_database.steps.dart'
    show Schema2;
import 'package:where_my_money/data/database/ledger_database_exceptions.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/services/account_rules.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/test_ledger.dart';
import '../support/v1_fixture.dart';

/// Stands in for an application newer than the current build: it carries the
/// current schema plus one column, stamped one version ahead.
class FutureVersionDatabase extends AppDatabase {
  FutureVersionDatabase(super.executor);

  @override
  int get schemaVersion => AppDatabase.currentSchemaVersion + 1;

  @override
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    if (from < AppDatabase.currentSchemaVersion) {
      await super.runVersionedMigrations(
        migrator,
        from: from,
        to: AppDatabase.currentSchemaVersion,
      );
    }
    await customStatement(
      'ALTER TABLE accounts ADD COLUMN migration_note TEXT',
    );
    await customStatement("UPDATE accounts SET migration_note = 'backfilled'");
  }
}

/// The current version plus one without a migration step: the generated helper
/// must reject the unknown jump instead of silently opening a partially
/// migrated ledger.
class UnimplementedFutureDatabase extends AppDatabase {
  UnimplementedFutureDatabase(super.executor);

  @override
  int get schemaVersion => AppDatabase.currentSchemaVersion + 1;
}

/// Injects failures into the real version 1 to version 2 migration.
class FailingMigrationDatabase extends AppDatabase {
  FailingMigrationDatabase(
    super.executor, {
    this.failStep = false,
    this.failIntegrity = false,
  });

  final bool failStep;
  final bool failIntegrity;

  @override
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    if (failStep) {
      // Fail after the first new tables exist, without committing anything.
      final schema = Schema2(database: this);
      await migrator.createTable(schema.tagGroups);
      await migrator.createTable(schema.tags);
      throw StateError('simulated migration failure');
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

/// Version 1 database whose seed data fails on purpose.
class FailingSeedDatabase extends AppDatabase {
  FailingSeedDatabase(super.executor);

  @override
  Future<void> insertInitialData() async {
    await into(currencies)
        .insert(CurrenciesCompanion.insert(code: 'XXX', minorDigits: 2));
    throw StateError('simulated seed failure');
  }
}

/// Reads every stored transaction column for before/after comparisons.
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

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wmm_db_test');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  File databaseFile(String name) => File(p.join(tempDir.path, '$name.sqlite'));

  test(
    'first open creates the version 3 schema, seed data and settings',
    () async {
      final ledger = await openTestLedger();
      final tables = await ledger.database
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
          )
          .get();
      final names = tables.map((row) => row.read<String>('name')).toSet();
      expect(
        names,
        containsAll(<String>[
          'currencies',
          'account_types',
          'account_groups',
          'accounts',
          'categories',
          'transactions',
          'tag_groups',
          'tags',
          'transaction_tags',
          'account_reconciliations',
          'app_settings',
        ]),
      );

      final counts = await ledger.database
          .customSelect(
            'SELECT (SELECT COUNT(*) FROM currencies) AS c, '
            '(SELECT COUNT(*) FROM account_types) AS t, '
            '(SELECT COUNT(*) FROM app_settings) AS s',
          )
          .getSingle();
      expect(counts.read<int>('c'), greaterThan(100));
      expect(counts.read<int>('t'), AccountType.values.length);
      expect(counts.read<int>('s'), 1);

      final tagCounts = await ledger.database
          .customSelect(
            'SELECT (SELECT COUNT(*) FROM tag_groups) AS g, '
            '(SELECT COUNT(*) FROM tags) AS t, '
            '(SELECT COUNT(*) FROM transaction_tags) AS l, '
            '(SELECT COUNT(*) FROM account_reconciliations) AS r',
          )
          .getSingle();
      expect(tagCounts.read<int>('g'), 0);
      expect(tagCounts.read<int>('t'), 0);
      expect(tagCounts.read<int>('l'), 0);
      expect(tagCounts.read<int>('r'), 0);

      final version = await ledger.database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, AppDatabase.currentSchemaVersion);

      final foreignKeys = await ledger.database
          .customSelect('PRAGMA foreign_keys')
          .getSingle();
      expect(foreignKeys.data.values.first, 1);

      final indexes = await ledger.database
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' ORDER BY name",
          )
          .get();
      final indexNames = indexes.map((row) => row.read<String>('name')).toSet();
      expect(
        indexNames,
        containsAll(<String>[
          'transactions_time_id',
          'transactions_local_date',
          'transactions_source_time',
          'transactions_destination_time',
          'transactions_category_time',
          'accounts_group_sort',
          'categories_root_name_key',
          'categories_child_name_key',
          'tag_groups_sort',
          'tag_groups_name_key',
          'tags_group_sort',
          'tags_name_key',
          'transaction_tags_tag_transaction',
        ]),
      );

      await ledger.close();
    },
  );

  test('create transaction rolls back schema, seed data and version', () async {
    final file = databaseFile('atomic_create');
    final database = FailingSeedDatabase(fileExecutor(file));
    await expectLater(
      database.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await database.close();

    final raw = sqlite3.open(file.path);
    final tables = raw.select(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    expect(tables, isEmpty);
    expect(raw.select('PRAGMA user_version').first['user_version'], 0);
    raw.close();

    // The file is still usable: the next open creates a complete ledger.
    final ledger = await openTestLedger(executor: fileExecutor(file));
    final counts = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM currencies')
        .getSingle();
    expect(counts.read<int>('c'), greaterThan(100));
    await ledger.close();
  });

  test('reopening a saved ledger preserves rows and the version', () async {
    final file = databaseFile('reopen');
    final first = await openTestLedger(executor: fileExecutor(file));
    final opening = first.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final accountId = await first.store.accounts.createAccount(
      AccountDraft(
        name: '钱包',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 12000,
        openingBalanceTime: opening,
      ),
    );
    expect(accountId, greaterThan(0));
    await first.close();

    final second = await openTestLedger(executor: fileExecutor(file));
    final account = await second.store.accounts.findAccount(accountId);
    expect(account, isNotNull);
    expect(account!.name, '钱包');
    expect(account.balanceMinor, BigInt.from(12000));
    await second.close();
  });

  test('credit card display preference survives a restart', () async {
    final file = databaseFile('settings');
    final first = await openTestLedger(executor: fileExecutor(file));
    expect(
      await first.store.settings.loadCreditCardDisplay(),
      CreditCardDisplay.debt,
    );
    await first.store.settings.saveCreditCardDisplay(
      CreditCardDisplay.availableCredit,
    );
    await first.close();

    final second = await openTestLedger(executor: fileExecutor(file));
    expect(
      await second.store.settings.loadCreditCardDisplay(),
      CreditCardDisplay.availableCredit,
    );
    await second.close();
  });

  test(
    'upgrades a real version 1 ledger to version 3 without rewriting history',
    () async {
      final file = databaseFile('upgrade_tags');
      await createV1Ledger(file);
      final before = await readV1TransactionRows(file);

      final rawBefore = sqlite3.open(file.path);
      expect(rawBefore.select('PRAGMA user_version').first['user_version'], 1);
      rawBefore.close();

      final ledger = await openTestLedger(executor: fileExecutor(file));
      final version = await ledger.database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, AppDatabase.currentSchemaVersion);

      final tables = await ledger.database
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name IN ('tag_groups', 'tags', 'transaction_tags', "
            "'account_reconciliations') ORDER BY name",
          )
          .get();
      expect(tables.map((row) => row.read<String>('name')), <String>[
        'account_reconciliations',
        'tag_groups',
        'tags',
        'transaction_tags',
      ]);

      // Every stored transaction field survives the migration unchanged.
      final after = await readTransactionRows(ledger.database);
      expect(after, before);

      // Existing transactions have no tag associations after the upgrade.
      final links = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transaction_tags')
          .getSingle();
      expect(links.read<int>('c'), 0);
      final tags = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM tags')
          .getSingle();
      expect(tags.read<int>('c'), 0);

      // Balances are computed from the same rows as before.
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
      expect(await ledger.store.transactions.accountBalance(5), BigInt.zero);

      // Hidden state, ordering, settings and currency precision are kept.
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
          <Object?>[2, 1, 2, null, 0],
          <Object?>[3, 0, 1, 1, 0],
          <Object?>[4, 0, 0, 2, 0],
          <Object?>[5, 0, 4, null, 0],
        ],
      );
      final groups = await ledger.database
          .customSelect(
            'SELECT id, hidden, sort_order FROM account_groups '
            'ORDER BY id',
          )
          .get();
      expect(
        <List<Object?>>[
          for (final row in groups)
            <Object?>[
              row.read<int>('id'),
              row.read<int>('hidden'),
              row.read<int>('sort_order'),
            ],
        ],
        <List<Object?>>[
          <Object?>[1, 0, 0],
          <Object?>[2, 1, 7],
        ],
      );
      final hiddenCategories = await ledger.database
          .customSelect(
            'SELECT id, hidden, sort_order FROM categories WHERE hidden = 1',
          )
          .get();
      expect(hiddenCategories, hasLength(1));
      expect(hiddenCategories.single.read<int>('id'), 5);
      final settings = await ledger.database
          .customSelect('SELECT credit_card_display FROM app_settings')
          .getSingle();
      expect(settings.read<String>('credit_card_display'), 'available_credit');
      final currencies = await ledger.database
          .customSelect(
            "SELECT code, minor_digits FROM currencies WHERE code IN "
            "('CNY', 'JPY', 'KWD') ORDER BY code",
          )
          .get();
      expect(
        <List<Object?>>[
          for (final row in currencies)
            <Object?>[row.read<String>('code'), row.read<int>('minor_digits')],
        ],
        <List<Object?>>[
          <Object?>['CNY', 2],
          <Object?>['JPY', 0],
          <Object?>['KWD', 3],
        ],
      );
      await ledger.close();

      // Reopening an already migrated ledger keeps working and stays v2.
      final reopened = await openTestLedger(executor: fileExecutor(file));
      expect(await readTransactionRows(reopened.database), before);
      expect(
        await reopened.store.transactions.accountBalance(1),
        BigInt.from(488800),
      );
      final reopenedVersion = await reopened.database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(reopenedVersion.data.values.first, AppDatabase.currentSchemaVersion);
      await reopened.close();
    },
  );

  test(
    'the generated migration helper rejects an unknown version jump',
    () async {
      final file = databaseFile('unknown_step');
      final first = await openTestLedger(executor: fileExecutor(file));
      final accountId = await first.store.accounts.createAccount(
        const AccountDraft(
          name: '现金',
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
      await first.close();

      final failing = UnimplementedFutureDatabase(fileExecutor(file));
      await expectLater(
        failing.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await failing.close();

      final raw = sqlite3.open(file.path);
      expect(raw.select('PRAGMA user_version').first['user_version'], AppDatabase.currentSchemaVersion);
      expect(raw.select('SELECT COUNT(*) AS c FROM accounts').first['c'], 1);
      raw.close();

      final reopened = await openTestLedger(executor: fileExecutor(file));
      expect(await reopened.store.accounts.findAccount(accountId), isNotNull);
      await reopened.close();
    },
  );

  test(
    'a failing migration step rolls back schema, data and version',
    () async {
      final file = databaseFile('step_failure');
      await createV1Ledger(file);
      final before = await readV1TransactionRows(file);

      final failing = FailingMigrationDatabase(
        fileExecutor(file),
        failStep: true,
      );
      await expectLater(
        failing.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await failing.close();

      final raw = sqlite3.open(file.path);
      final tableNames = raw
          .select(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name IN ('tag_groups', 'tags', 'transaction_tags')",
          )
          .map((row) => row['name'])
          .toSet();
      expect(tableNames, isEmpty);
      expect(raw.select('PRAGMA user_version').first['user_version'], 1);
      expect(
        raw.select('SELECT COUNT(*) AS c FROM transactions').first['c'],
        4,
      );
      expect(
        raw.select('SELECT note FROM transactions WHERE id = 2').first['note'],
        '旧分类支出',
      );
      raw.close();

      // The original file can be reopened and migrated again successfully.
      final reopened = await openTestLedger(executor: fileExecutor(file));
      final version = await reopened.database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, AppDatabase.currentSchemaVersion);
      expect(await readTransactionRows(reopened.database), before);
      final tagTables = await reopened.database
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name IN ('tag_groups', 'tags', 'transaction_tags')",
          )
          .get();
      expect(tagTables, hasLength(3));
      await reopened.close();
    },
  );

  test('a foreign key check failure rolls the migration back', () async {
    final file = databaseFile('fk_failure');
    await createV1Ledger(file);
    final before = await readV1TransactionRows(file);

    final failing = FailingMigrationDatabase(
      fileExecutor(file),
      failIntegrity: true,
    );
    await expectLater(
      failing.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await failing.close();

    final raw = sqlite3.open(file.path);
    final tableNames = raw
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name IN ('tag_groups', 'tags', 'transaction_tags')",
        )
        .map((row) => row['name'])
        .toSet();
    expect(tableNames, isEmpty);
    expect(raw.select('PRAGMA user_version').first['user_version'], 1);
    expect(
      raw.select('SELECT note FROM transactions WHERE id = 3').first['note'],
      '换汇',
    );
    raw.close();

    final reopened = await openTestLedger(executor: fileExecutor(file));
    expect(await readTransactionRows(reopened.database), before);
    await reopened.close();
  });

  test(
    'a newer ledger is rejected without being modified and can be reopened',
    () async {
      final file = databaseFile('too_new');
      final newer = FutureVersionDatabase(fileExecutor(file));
      // Seed one account while the file is at v4.
      await newer.customSelect('SELECT 1').get();
      await newer.customStatement(
        "INSERT INTO accounts (type_code, currency_code, name, sort_order, "
        "builtin_icon_key) "
        "SELECT code, 'CNY', '现金', 0, 'wallet' FROM account_types LIMIT 1",
      );
      final accountId = await newer
          .customSelect('SELECT id FROM accounts LIMIT 1')
          .getSingle()
          .then((row) => row.read<int>('id'));
      await newer.close();

      final beforeBytes = file.lengthSync();
      final oldApp = AppDatabase(fileExecutor(file));
      await expectLater(
        oldApp.customSelect('SELECT 1').get(),
        throwsA(isA<LedgerVersionTooNewException>()),
      );
      await oldApp.close();
      expect(file.lengthSync(), beforeBytes);

      // The newer application can still open and read the ledger.
      final upgraded = FutureVersionDatabase(fileExecutor(file));
      final row = await upgraded
          .customSelect(
            'SELECT name FROM accounts WHERE id = ?',
            variables: <Variable<int>>[Variable<int>(accountId)],
          )
          .getSingle();
      expect(row.read<String>('name'), '现金');
      await upgraded.close();
    },
  );

  test('schema constraints reject invalid rows', () async {
    final ledger = await openTestLedger();
    final accounts = ledger.store.accounts;
    final accountId = await accounts.createAccount(
      const AccountDraft(
        name: '现金',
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
    final categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );

    Future<void> expectRejected(String sql, List<Object?> variables) async {
      await expectLater(
        ledger.database.customStatement(sql, variables),
        throwsA(anything),
      );
    }

    // Negative ordinary amount.
    await expectRejected(
      "INSERT INTO transactions (kind, source_account_id, currency_code, "
      "amount_minor, category_id, occurred_at_ms, local_date, timezone_id, "
      "utc_offset_minutes, note, is_opening_balance, created_at_ms, updated_at_ms) "
      "VALUES ('expense', ?, 'CNY', -100, ?, 1000, '2026-06-01', 'Asia/Shanghai', 480, '', 0, 1, 1)",
      <Object?>[accountId, categoryId],
    );

    // Transfer pointing at the same account.
    await expectRejected(
      "INSERT INTO transactions (kind, source_account_id, currency_code, "
      "amount_minor, destination_account_id, destination_currency_code, "
      "destination_amount_minor, category_id, occurred_at_ms, local_date, "
      "timezone_id, utc_offset_minutes, note, is_opening_balance, created_at_ms, updated_at_ms) "
      "VALUES ('transfer', ?, 'CNY', 100, ?, 'CNY', 100, ?, 1000, '2026-06-01', 'Asia/Shanghai', 480, '', 0, 1, 1)",
      <Object?>[accountId, accountId, categoryId],
    );

    // Credit fields on a non credit card.
    await expectRejected(
      "UPDATE accounts SET credit_limit_minor = 100 WHERE id = ?",
      <Object?>[accountId],
    );

    // Duplicate root category name for the same kind.
    await expectRejected(
      "INSERT INTO categories (parent_id, kind, name, name_key, color_rgb, sort_order, hidden) "
      "VALUES (NULL, 'expense', '餐饮', '餐饮', 0, 1, 0)",
      const <Object?>[],
    );

    // A tag must reference an existing group and names are unique ledger wide.
    await expectRejected(
      "INSERT INTO tags (group_id, name, name_key, sort_order) "
      "VALUES (999, '出差', '出差', 0)",
      const <Object?>[],
    );
    await ledger.database.customStatement(
      "INSERT INTO tag_groups (name, name_key, sort_order) VALUES ('工作', '工作', 0)",
    );
    await ledger.database.customStatement(
      "INSERT INTO tag_groups (name, name_key, sort_order) VALUES ('场景', '场景', 1)",
    );
    await ledger.database.customStatement(
      "INSERT INTO tags (group_id, name, name_key, sort_order) "
      "VALUES (1, '出差', '出差', 0)",
    );
    await expectRejected(
      "INSERT INTO tags (group_id, name, name_key, sort_order) "
      "VALUES (2, '出差', '出差', 0)",
      const <Object?>[],
    );
    // Group and tag names are independent naming scopes.
    await ledger.database.customStatement(
      "INSERT INTO tags (group_id, name, name_key, sort_order) "
      "VALUES (1, '工作', '工作', 1)",
    );
    await expectRejected(
      "INSERT INTO tag_groups (name, name_key, sort_order) VALUES ('工作', '工作', 2)",
      const <Object?>[],
    );

    // A non empty group cannot be deleted, a referenced tag cannot be deleted
    // and deleting the transaction clears only its own associations.
    await expectRejected(
      'DELETE FROM tag_groups WHERE id = 1',
      const <Object?>[],
    );
    await ledger.database.customStatement(
      "INSERT INTO transactions (kind, source_account_id, currency_code, "
      "amount_minor, category_id, occurred_at_ms, local_date, timezone_id, "
      "utc_offset_minutes, note, is_opening_balance, created_at_ms, updated_at_ms) "
      "VALUES ('expense', ?, 'CNY', 100, ?, 1000, '2026-06-01', 'Asia/Shanghai', 480, '', 0, 1, 1)",
      <Object?>[accountId, categoryId],
    );
    final transactionId =
        (await ledger.database
                .customSelect('SELECT MAX(id) AS id FROM transactions')
                .getSingle())
            .read<int>('id');
    await ledger.database.customStatement(
      'INSERT INTO transaction_tags (transaction_id, tag_id) VALUES (?, 1)',
      <Object?>[transactionId],
    );
    await expectRejected(
      'INSERT INTO transaction_tags (transaction_id, tag_id) VALUES (?, 1)',
      <Object?>[transactionId],
    );
    await expectRejected('DELETE FROM tags WHERE id = 1', const <Object?>[]);
    await ledger.database.customStatement(
      'DELETE FROM transactions WHERE id = ?',
      <Object?>[transactionId],
    );
    final links = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_tags')
        .getSingle();
    expect(links.read<int>('c'), 0);
    final keptTags = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM tags')
        .getSingle();
    expect(keptTags.read<int>('c'), 2);

    await ledger.close();
  });

  test(
    'a nonzero opening balance is written atomically with its account',
    () async {
      final ledger = await openTestLedger();
      final opening = ledger.store.timeService.startOfDay(
        date: DateTime.utc(2026, 6, 1),
        timezoneId: 'Asia/Shanghai',
      );
      final accountId = await ledger.store.accounts.createAccount(
        AccountDraft(
          name: '储蓄',
          type: AccountType.savings,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 50000,
          openingBalanceTime: opening,
        ),
      );
      final rows = await ledger.database
          .customSelect(
            'SELECT kind, amount_minor, is_opening_balance, local_date, '
            'timezone_id, category_id FROM transactions WHERE source_account_id = ?',
            variables: <Variable<int>>[Variable<int>(accountId)],
          )
          .get();
      expect(rows, hasLength(1));
      expect(rows.single.read<String>('kind'), 'adjustment');
      expect(rows.single.read<int>('amount_minor'), 50000);
      expect(rows.single.read<int>('is_opening_balance'), 1);
      expect(rows.single.read<String>('local_date'), '2026-06-01');
      expect(rows.single.read<String>('timezone_id'), 'Asia/Shanghai');
      expect(rows.single.readNullable<int>('category_id'), isNull);
      await ledger.close();
    },
  );

  test('an invalid opening balance leaves no account behind', () async {
    final ledger = await openTestLedger();
    final before = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM accounts')
        .getSingle();
    await expectLater(
      ledger.store.accounts.createAccount(
        const AccountDraft(
          name: '坏账户',
          type: AccountType.cash,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: 100,
          statementDay: 10,
          initialBalanceMinor: 100,
          openingBalanceTime: null,
        ),
      ),
      throwsA(anything),
    );
    final after = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM accounts')
        .getSingle();
    expect(after.read<int>('c'), before.read<int>('c'));
    await ledger.close();
  });

  test('currency and account deletion rules are enforced', () async {
    final ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    final sourceId = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: 'A',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    final destinationId = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: 'B',
        type: AccountType.savings,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    final categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0,
        builtinIconKey: null,
      ),
    );
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: sourceId,
        destinationAccountId: destinationId,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: opening,
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );

    expect(await ledger.store.accounts.isCurrencyLocked(destinationId), isTrue);
    await expectLater(
      ledger.store.accounts.updateAccount(
        destinationId,
        const AccountDraft(
          name: 'B',
          type: AccountType.savings,
          currencyCode: 'USD',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      ),
      throwsA(anything),
    );

    final blockers = await ledger.store.accounts.accountDeleteBlockers(
      destinationId,
    );
    expect(blockers, isNotEmpty);
    await expectLater(
      ledger.store.accounts.deleteAccount(destinationId),
      throwsA(anything),
    );
    expect(await ledger.store.accounts.findAccount(destinationId), isNotNull);
    await ledger.close();
  });
}
