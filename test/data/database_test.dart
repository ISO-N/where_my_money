import 'dart:io';

import 'package:drift/drift.dart' show Migrator, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/database/ledger_database_exceptions.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/services/account_rules.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/test_ledger.dart';

/// Test only second schema version: adds a column and backfills it.
class V2Database extends AppDatabase {
  V2Database(
    super.executor, {
    this.failStep = false,
    this.failIntegrity = false,
  });

  final bool failStep;
  final bool failIntegrity;

  @override
  int get schemaVersion => 2;

  @override
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    await customStatement(
      'ALTER TABLE accounts ADD COLUMN migration_note TEXT',
    );
    await customStatement("UPDATE accounts SET migration_note = 'backfilled'");
    if (failStep) {
      throw StateError('simulated later step failure');
    }
  }

  @override
  Future<void> assertForeignKeyIntegrity() async {
    if (failIntegrity) {
      throw const LedgerIntegrityException(1);
    }
    return super.assertForeignKeyIntegrity();
  }
}

/// Version 2 without a migration step: the generated helper must reject the
/// unknown jump instead of silently opening a partially migrated ledger.
class UnimplementedV2Database extends AppDatabase {
  UnimplementedV2Database(super.executor);

  @override
  int get schemaVersion => 2;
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
    'first open creates the version 1 schema, seed data and settings',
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

      final version = await ledger.database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 1);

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
    'upgrades an old ledger through the versioned migration and keeps data',
    () async {
      final file = databaseFile('upgrade');
      final first = await openTestLedger(executor: fileExecutor(file));
      final opening = first.store.timeService.startOfDay(
        date: DateTime.utc(2026, 6, 1),
        timezoneId: 'Asia/Shanghai',
      );
      final accountId = await first.store.accounts.createAccount(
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
      await first.close();

      final upgraded = V2Database(fileExecutor(file));
      final version = await upgraded
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 2);
      final columns = await upgraded
          .customSelect('PRAGMA table_info(accounts)')
          .get();
      expect(
        columns.map((row) => row.read<String>('name')),
        contains('migration_note'),
      );
      final account = await upgraded
          .customSelect(
            'SELECT name, migration_note FROM accounts WHERE id = ?',
            variables: <Variable<int>>[Variable<int>(accountId)],
          )
          .getSingle();
      expect(account.read<String>('name'), '储蓄');
      expect(account.read<String>('migration_note'), 'backfilled');
      await upgraded.close();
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

      final failing = UnimplementedV2Database(fileExecutor(file));
      await expectLater(
        failing.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await failing.close();

      final raw = sqlite3.open(file.path);
      expect(raw.select('PRAGMA user_version').first['user_version'], 1);
      expect(raw.select('SELECT COUNT(*) AS c FROM accounts').first['c'], 1);
      raw.close();

      final reopened = await openTestLedger(executor: fileExecutor(file));
      expect(await reopened.store.accounts.findAccount(accountId), isNotNull);
      await reopened.close();
    },
  );

  test('a failing later step rolls back schema, data and version', () async {
    final file = databaseFile('step_failure');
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

    final failing = V2Database(fileExecutor(file), failStep: true);
    await expectLater(
      failing.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await failing.close();

    final raw = sqlite3.open(file.path);
    final columns = raw.select('PRAGMA table_info(accounts)');
    expect(
      columns.map((row) => row['name']),
      isNot(contains('migration_note')),
    );
    expect(raw.select('PRAGMA user_version').first['user_version'], 1);
    expect(raw.select('SELECT COUNT(*) AS c FROM accounts').first['c'], 1);
    final name = raw.select('SELECT name FROM accounts WHERE id = ?', <Object>[
      accountId,
    ]).first['name'];
    expect(name, '现金');
    raw.close();

    final reopened = await openTestLedger(executor: fileExecutor(file));
    expect(await reopened.store.accounts.findAccount(accountId), isNotNull);
    await reopened.close();
  });

  test('a foreign key check failure rolls the migration back', () async {
    final file = databaseFile('fk_failure');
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

    final failing = V2Database(fileExecutor(file), failIntegrity: true);
    await expectLater(
      failing.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await failing.close();

    final raw = sqlite3.open(file.path);
    expect(
      raw.select('PRAGMA table_info(accounts)').map((row) => row['name']),
      isNot(contains('migration_note')),
    );
    expect(raw.select('PRAGMA user_version').first['user_version'], 1);
    expect(
      raw.select('SELECT name FROM accounts WHERE id = ?', <Object>[
        accountId,
      ]).first['name'],
      '现金',
    );
    raw.close();

    final reopened = await openTestLedger(executor: fileExecutor(file));
    expect(await reopened.store.accounts.findAccount(accountId), isNotNull);
    await reopened.close();
  });

  test(
    'a newer ledger is rejected without being modified and can be reopened',
    () async {
      final file = databaseFile('too_new');
      final first = await openTestLedger(executor: fileExecutor(file));
      final opening = first.store.timeService.startOfDay(
        date: DateTime.utc(2026, 6, 1),
        timezoneId: 'Asia/Shanghai',
      );
      final accountId = await first.store.accounts.createAccount(
        AccountDraft(
          name: '现金',
          type: AccountType.cash,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 100,
          openingBalanceTime: opening,
        ),
      );
      await first.close();

      final raw = sqlite3.open(file.path);
      raw.execute('PRAGMA user_version = 2');
      raw.close();
      final beforeBytes = file.lengthSync();

      final oldApp = AppDatabase(fileExecutor(file));
      await expectLater(
        oldApp.customSelect('SELECT 1').get(),
        throwsA(isA<LedgerVersionTooNewException>()),
      );
      await oldApp.close();
      expect(file.lengthSync(), beforeBytes);

      // The newer application can still migrate and read the data.
      final upgraded = V2Database(fileExecutor(file));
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
