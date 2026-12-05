// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/media/media_file_store.dart';
import 'package:where_my_money/data/database/app_database.steps.dart'
    show Schema4, Schema5;
import 'package:where_my_money/data/database/ledger_database_exceptions.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_ledger.dart';
import '../../support/v1_fixture.dart';
import '../../support/v2_fixture.dart';
import '../../support/media_fixtures.dart';
import '../../support/v3_fixture.dart';
import '../../support/v4_fixture.dart';
import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;


/// Temporary ledger file for a real file based migration test.
File tempLedgerFile(String name) {
  final directory = Directory.systemTemp.createTempSync('wmm_$name');
  addTearDown(() {
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  });
  return File(p.join(directory.path, 'ledger.sqlite'));
}

/// Every stored transaction column, for before/after comparisons.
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

/// Reads one column of a table as `id -> value` for icon assertions.
Future<Map<String, String?>> readIconKeys(
  AppDatabase database,
  String table,
) async {
  final rows = await database
      .customSelect('SELECT id, builtin_icon_key FROM $table ORDER BY id')
      .get();
  return <String, String?>{
    for (final row in rows)
      row.read<int>('id').toString(): row.readNullable<String>(
        'builtin_icon_key',
      ),
  };
}

/// Number of rows in [table].
Future<int> rowCount(AppDatabase database, String table) async {
  final row = await database
      .customSelect('SELECT COUNT(*) AS c FROM $table')
      .getSingle();
  return row.read<int>('c');
}


/// Injects failures into the version 3 to 4 upgrade at the points that can be
/// interrupted in production: after the new tables exist and after a rebuilt
/// table already replaced an old one.
class FailingV4UpgradeDatabase extends AppDatabase {
  FailingV4UpgradeDatabase(
    super.executor, {
    this.failAfterTables = false,
    this.failAfterRebuild = false,
    this.failIntegrity = false,
  });

  final bool failAfterTables;
  final bool failAfterRebuild;
  final bool failIntegrity;

  @override
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    if (from <= 3 && to >= 4 && (failAfterTables || failAfterRebuild)) {
      if (from < 3) {
        await super.runVersionedMigrations(migrator, from: from, to: 3);
      }
      final schema = Schema4(database: this);
      await migrator.createTable(schema.mediaFiles);
      await migrator.createTable(schema.customIcons);
      if (failAfterTables) {
        throw StateError('simulated failure after new tables');
      }
      // A rebuilt table that already replaced the old one must disappear again.
      await customStatement(
        'ALTER TABLE accounts ADD COLUMN custom_icon_id INTEGER',
      );
      await customStatement("UPDATE accounts SET builtin_icon_key = 'wallet'");
      throw StateError('simulated failure after rebuild');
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

/// Fails a version 4 to 5 upgrade at one of the template stages.
class FailingV5UpgradeDatabase extends AppDatabase {
  FailingV5UpgradeDatabase(
    super.executor, {
    this.failAfterTemplateTable = false,
    this.failAfterTemplateLinks = false,
    this.failIntegrity = false,
  });

  final bool failAfterTemplateTable;
  final bool failAfterTemplateLinks;
  final bool failIntegrity;

  @override
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    if (from <= 4 && to >= 5 && (failAfterTemplateTable || failAfterTemplateLinks)) {
      if (from < 4) {
        await super.runVersionedMigrations(migrator, from: from, to: 4);
      }
      final schema = Schema5(database: this);
      await migrator.createTable(schema.transactionTemplates);
      if (failAfterTemplateTable) {
        throw StateError('simulated failure after the template table');
      }
      await migrator.createTable(schema.templateTags);
      await migrator.createIndex(schema.transactionTemplatesSort);
      await migrator.createIndex(schema.templateTagsTagTemplate);
      throw StateError('simulated failure after the template links');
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

/// Opens a file backed ledger and waits for drift to run its migration.
Future<AppDatabase> openLedgerFile(File file) async {
  final database = AppDatabase(fileExecutor(file));
  await database.customSelect('SELECT 1').get();
  return database;
}

/// Reads the stored icon keys of a v3 file without migrating it.
Set<String?> rawIconKeys(File file) {
  final raw = sqlite3.open(file.path);
  try {
    return <String?>{
      for (final row in raw.select(
        'SELECT builtin_icon_key FROM accounts ORDER BY id',
      ))
        row['builtin_icon_key'] as String?,
    };
  } finally {
    raw.close();
  }
}


void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // Verifies that the version 1 to 2 step keeps existing rows and only adds
  // the tag tables. The tag tables themselves start empty for old data.
  test(
    'migration from v1 to v2 keeps existing rows and adds empty tags',
    () async {
      final oldCurrenciesData = <v1.CurrenciesData>[
        const v1.CurrenciesData(code: 'CNY', minorDigits: 2),
        const v1.CurrenciesData(code: 'JPY', minorDigits: 0),
      ];
      final oldAccountTypesData = <v1.AccountTypesData>[
        const v1.AccountTypesData(code: 'cash', sortOrder: 0),
      ];
      final oldAccountGroupsData = <v1.AccountGroupsData>[
        const v1.AccountGroupsData(id: 1, name: '现金组', sortOrder: 0, hidden: 0),
      ];
      final oldAccountsData = <v1.AccountsData>[
        const v1.AccountsData(
          id: 1,
          groupId: 1,
          typeCode: 'cash',
          currencyCode: 'CNY',
          name: '现金',
          sortOrder: 0,
          hidden: 0,
          ledgerRevision: 2,
        ),
      ];
      final oldCategoriesData = <v1.CategoriesData>[
        const v1.CategoriesData(
          id: 1,
          kind: 'expense',
          name: '餐饮',
          nameKey: '餐饮',
          colorRgb: 0xFF6B22,
          sortOrder: 0,
          hidden: 0,
        ),
      ];
      final oldTransactionsData = <v1.TransactionsData>[
        const v1.TransactionsData(
          id: 1,
          kind: 'expense',
          sourceAccountId: 1,
          currencyCode: 'CNY',
          amountMinor: 1200,
          categoryId: 1,
          occurredAtMs: 1780100000000,
          localDate: '2026-05-16',
          timezoneId: 'Asia/Shanghai',
          utcOffsetMinutes: 480,
          note: '午餐',
          isOpeningBalance: 0,
          createdAtMs: 1780100000000,
          updatedAtMs: 1780100000000,
        ),
      ];
      final oldAppSettingsData = <v1.AppSettingsData>[
        const v1.AppSettingsData(id: 1, creditCardDisplay: 'available_credit'),
      ];

      await verifier.testWithDataIntegrity(
        oldVersion: 1,
        newVersion: 2,
        createOld: v1.DatabaseAtV1.new,
        createNew: v2.DatabaseAtV2.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insertAll(oldDb.currencies, oldCurrenciesData);
          batch.insertAll(oldDb.accountTypes, oldAccountTypesData);
          batch.insertAll(oldDb.accountGroups, oldAccountGroupsData);
          batch.insertAll(oldDb.accounts, oldAccountsData);
          batch.insertAll(oldDb.categories, oldCategoriesData);
          batch.insertAll(oldDb.transactions, oldTransactionsData);
          batch.insertAll(oldDb.appSettings, oldAppSettingsData);
        },
        validateItems: (newDb) async {
          expect(await newDb.select(newDb.accounts).get(), hasLength(1));
          expect((await newDb.select(newDb.accounts).getSingle()).name, '现金');
          expect((await newDb.select(newDb.categories).getSingle()).name, '餐饮');
          final transaction = await newDb
              .select(newDb.transactions)
              .getSingle();
          expect(transaction.amountMinor, 1200);
          expect(transaction.note, '午餐');
          expect(await newDb.select(newDb.tagGroups).get(), isEmpty);
          expect(await newDb.select(newDb.tags).get(), isEmpty);
          expect(await newDb.select(newDb.transactionTags).get(), isEmpty);
          expect(
            (await newDb.select(newDb.appSettings).getSingle())
                .creditCardDisplay,
            'available_credit',
          );
        },
      );
    },
  );

  // Verifies that the version 3 to 4 step builds the media, draft and icon
  // tables, keeps every stored row and converts missing icon keys into the
  // bundled fallback the views already render. Data integrity checks run for
  // both the copied tables and the new constraints.
  test('migration from v3 to v4 keeps rows and backfills icon keys', () async {
    final oldCurrenciesData = <v3.CurrenciesData>[
      const v3.CurrenciesData(code: 'CNY', minorDigits: 2),
    ];
    final oldAccountTypesData = <v3.AccountTypesData>[
      for (final type in AccountType.values)
        v3.AccountTypesData(code: type.code, sortOrder: type.index),
    ];
    final oldAccountGroupsData = <v3.AccountGroupsData>[
      const v3.AccountGroupsData(id: 1, name: '现金组', sortOrder: 0, hidden: 0),
    ];
    final oldAccountsData = <v3.AccountsData>[
      const v3.AccountsData(
        id: 1,
        groupId: 1,
        typeCode: 'cash',
        currencyCode: 'CNY',
        name: '现金',
        sortOrder: 0,
        hidden: 0,
        ledgerRevision: 3,
      ),
      const v3.AccountsData(
        id: 2,
        typeCode: 'credit_card',
        currencyCode: 'CNY',
        name: '信用卡',
        sortOrder: 1,
        hidden: 0,
        builtinIconKey: 'savings',
        creditLimitMinor: 100000,
        statementDay: 9,
        ledgerRevision: 0,
      ),
    ];
    final oldCategoriesData = <v3.CategoriesData>[
      const v3.CategoriesData(
        id: 1,
        kind: 'expense',
        name: '餐饮',
        nameKey: '餐饮',
        colorRgb: 0xFF6B22,
        sortOrder: 0,
        hidden: 0,
        builtinIconKey: 'food',
      ),
      const v3.CategoriesData(
        id: 2,
        kind: 'expense',
        name: '午餐',
        nameKey: '午餐',
        colorRgb: 0xFF6B22,
        sortOrder: 1,
        hidden: 0,
      ),
    ];
    final oldTransactionsData = <v3.TransactionsData>[
      const v3.TransactionsData(
        id: 1,
        kind: 'expense',
        sourceAccountId: 1,
        currencyCode: 'CNY',
        amountMinor: 1200,
        categoryId: 1,
        occurredAtMs: 1780100000000,
        localDate: '2026-05-16',
        timezoneId: 'Asia/Shanghai',
        utcOffsetMinutes: 480,
        note: '午餐',
        isOpeningBalance: 0,
        createdAtMs: 1780100000000,
        updatedAtMs: 1780100000000,
      ),
    ];
    final oldAppSettingsData = <v3.AppSettingsData>[
      const v3.AppSettingsData(id: 1, creditCardDisplay: 'available_credit'),
    ];
    final oldReconciliationsData = <v3.AccountReconciliationsData>[
      const v3.AccountReconciliationsData(
        accountId: 1,
        confirmedLocalDate: '2026-05-15',
        timezoneId: 'Asia/Shanghai',
        cutoffAtMs: 1780500000000,
        confirmedAtMs: 1780600000000,
        stateRevision: 2,
      ),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: AppDatabase.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.currencies, oldCurrenciesData);
        batch.insertAll(oldDb.accountTypes, oldAccountTypesData);
        batch.insertAll(oldDb.accountGroups, oldAccountGroupsData);
        batch.insertAll(oldDb.accounts, oldAccountsData);
        batch.insertAll(oldDb.categories, oldCategoriesData);
        batch.insertAll(oldDb.transactions, oldTransactionsData);
        batch.insertAll(oldDb.accountReconciliations, oldReconciliationsData);
        batch.insertAll(oldDb.appSettings, oldAppSettingsData);
      },
      validateItems: (newDb) async {
        expect(await readIconKeys(newDb, 'account_groups'), <String, String?>{
          '1': 'folder',
        });
        expect(await readIconKeys(newDb, 'accounts'), <String, String?>{
          '1': 'wallet',
          '2': 'savings',
        });
        expect(await readIconKeys(newDb, 'categories'), <String, String?>{
          '1': 'food',
          '2': 'label',
        });
        final transaction = await newDb
            .select(newDb.transactions)
            .getSingle();
        expect(transaction.amountMinor, 1200);
        expect(transaction.note, '午餐');
        final settings = await newDb.select(newDb.appSettings).getSingle();
        expect(settings.creditCardDisplay, 'available_credit');
        expect(settings.autoSaveDraft, isTrue);
        final reconciliation = await newDb
            .select(newDb.accountReconciliations)
            .getSingle();
        expect(reconciliation.stateRevision, 2);
        for (final table in <String>[
          'media_files',
          'transaction_attachments',
          'transaction_drafts',
          'draft_attachments',
          'custom_icons',
        ]) {
          expect(await rowCount(newDb, table), 0, reason: table);
        }
        // The exactly-one icon constraint is part of the migrated schema.
        await expectLater(
          newDb.customStatement(
            "INSERT INTO categories (kind, name, name_key, color_rgb, "
            "sort_order, hidden) VALUES ('expense', '无图标', '无图标', 0, 9, 0)",
          ),
          throwsA(anything),
        );
      },
    );
  });

  // A real version 3 file must survive the upgrade with byte-identical
  // transactions, tag links and reconciliation state, and gain only the new
  // empty structures plus the icon backfill.
  test('upgrades a real v3 ledger to v4 without rewriting history', () async {
    final file = tempLedgerFile('v3_upgrade');
    final ids = await createV3Ledger(file);

    final database = AppDatabase(fileExecutor(file));
    addTearDown(database.close);

    final version = await database
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.read<int>('user_version'), 5);
    expect(await readTransactionRows(database), v2TransactionRows);
    expect(await readIconKeys(database, 'accounts'), v3ExpectedAccountIconKeys);
    expect(
      await readIconKeys(database, 'account_groups'),
      v3ExpectedGroupIconKeys,
    );
    expect(
      await readIconKeys(database, 'categories'),
      v3ExpectedCategoryIconKeys,
    );

    final links = await database
        .customSelect(
          'SELECT transaction_id, tag_id FROM transaction_tags '
          'ORDER BY transaction_id, tag_id',
        )
        .get();
    expect(<String>[
      for (final row in links)
        '${row.read<int>('transaction_id')}:${row.read<int>('tag_id')}',
    ], <String>['1:1', '1:2', '2:3', '3:2']);

    final reconciliation = await database
        .select(database.accountReconciliations)
        .getSingle();
    expect(reconciliation.accountId, ids.reconciledAccountId);
    expect(reconciliation.confirmedLocalDate, '2026-05-15');
    expect(reconciliation.reviewFromMs, 1780300000000);
    expect(reconciliation.stateRevision, 4);

    final settings = await database.select(database.appSettings).getSingle();
    expect(settings.creditCardDisplay, 'available_credit');
    expect(settings.autoSaveDraft, isTrue);

    for (final table in <String>[
      'media_files',
      'transaction_attachments',
      'transaction_drafts',
      'draft_attachments',
      'custom_icons',
    ]) {
      expect(await rowCount(database, table), 0, reason: table);
    }

    // Balances are still computed from the original rows.
    final store = await LedgerStore.fromDatabase(
      database,
      timeSource: FixedTimeSource(),
    );
    expect(await store.transactions.accountBalance(1), BigInt.from(488800));
    expect(await store.transactions.accountBalance(2), BigInt.from(1400));
    expect(await store.transactions.accountBalance(3), BigInt.from(5000));
    expect(await store.transactions.accountBalance(4), BigInt.from(-1234));
  });

  // The cross version path runs every step in one upgrade transaction.
  test('upgrades a real v1 ledger directly to v4 with icon fallbacks',
      () async {
    final file = tempLedgerFile('v1_to_v4');
    await createV1Ledger(file);

    final database = AppDatabase(fileExecutor(file));
    addTearDown(database.close);

    final version = await database
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.read<int>('user_version'), 5);
    expect(await rowCount(database, 'transactions'), 4);
    expect(await rowCount(database, 'tag_groups'), 0);
    expect(await rowCount(database, 'account_reconciliations'), 0);
    expect(await readIconKeys(database, 'accounts'), <String, String?>{
      '1': 'wallet',
      '2': 'bank',
      '3': 'wallet',
      '4': 'savings',
      '5': 'credit_card',
    });
    expect(await readIconKeys(database, 'account_groups'), <String, String?>{
      '1': 'folder',
      '2': 'folder',
    });
    expect(await readIconKeys(database, 'categories'), <String, String?>{
      '1': 'food',
      '2': 'label',
      '3': 'label',
      '4': 'label',
      '5': 'label',
    });
    final settings = await database.select(database.appSettings).getSingle();
    expect(settings.creditCardDisplay, 'available_credit');
    expect(settings.autoSaveDraft, isTrue);
  });

  for (final failure in <String>[
    'after the new tables were created',
    'after a rebuilt table replaced the old one',
    'in the foreign key check',
  ]) {
    test('a version 3 to 4 upgrade failing $failure rolls back fully',
        () async {
      final file = tempLedgerFile(
        failure.startsWith('after the new') ? 'v4_tables_failed' : (
          failure.startsWith('after a rebuilt')
              ? 'v4_rebuild_failed'
              : 'v4_integrity_failed'
        ),
      );
      await createV3Ledger(file);
      final beforeIcons = rawIconKeys(file);
      expect(beforeIcons, contains(null));

      final database = FailingV4UpgradeDatabase(
        fileExecutor(file),
        failAfterTables: failure.startsWith('after the new'),
        failAfterRebuild: failure.startsWith('after a rebuilt'),
        failIntegrity: failure.startsWith('in the'),
      );
      // A failed open reports through the first query. Drift caches the failed
      // open attempt, so the instance is closed without querying it again.
      await expectLater(
        database.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await database.close();

      // Structure, data, icon keys and version are the untouched v3 ledger.
      final raw = sqlite3.open(file.path);
      try {
        expect(raw.select('PRAGMA user_version').first['user_version'], 3);
        final tables = raw
            .select(
              "SELECT name FROM sqlite_master WHERE type = 'table' "
              "AND name IN ('media_files', 'transaction_attachments', "
              "'transaction_drafts', 'draft_attachments', 'custom_icons')",
            )
            .map((row) => row['name'])
            .toSet();
        expect(tables, isEmpty);
        final accountColumns = raw
            .select("PRAGMA table_info('accounts')")
            .map((row) => row['name'])
            .toSet();
        expect(accountColumns, isNot(contains('custom_icon_id')));
        expect(
          raw.select('SELECT COUNT(*) AS c FROM transactions').first['c'],
          6,
        );
        expect(
          raw.select('SELECT COUNT(*) AS c FROM transaction_tags').first['c'],
          4,
        );
        expect(
          raw.select('PRAGMA foreign_key_check'),
          isEmpty,
        );
      } finally {
        raw.close();
      }
      expect(rawIconKeys(file), beforeIcons);

      // The original file reopens and retries the upgrade successfully.
      final ledger = await openLedgerFile(file);
      addTearDown(ledger.close);
      final version = await ledger
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 5);
      expect(await readTransactionRows(ledger), v2TransactionRows);
      expect(await readIconKeys(ledger, 'accounts'), v3ExpectedAccountIconKeys);
    });
  }

  test('a v1 ledger failing the v4 step keeps every earlier upgrade too',
      () async {
    final file = tempLedgerFile('v1_to_v4_failed');
    await createV1Ledger(file);

    final database = FailingV4UpgradeDatabase(
      fileExecutor(file),
      failAfterRebuild: true,
    );
    await expectLater(
      database.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await database.close();

    final raw = sqlite3.open(file.path);
    try {
      expect(raw.select('PRAGMA user_version').first['user_version'], 1);
      final tables = raw
          .select(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN "
            "('tag_groups', 'tags', 'transaction_tags', "
            "'account_reconciliations', 'media_files', 'custom_icons')",
          )
          .map((row) => row['name'])
          .toSet();
      expect(tables, isEmpty);
      expect(raw.select('SELECT COUNT(*) AS c FROM transactions').first['c'], 4);
    } finally {
      raw.close();
    }

    final ledger = await openLedgerFile(file);
    addTearDown(ledger.close);
    final version = await ledger.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 5);
    expect(await readIconKeys(ledger, 'accounts'), <String, String?>{
      '1': 'wallet',
      '2': 'bank',
      '3': 'wallet',
      '4': 'savings',
      '5': 'credit_card',
    });
  });

  test('the v4 constraints are enforced after a fresh create', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);

    await expectLater(
      ledger.database.customStatement(
        "INSERT INTO accounts (type_code, currency_code, name, sort_order) "
        "VALUES ('cash', 'CNY', '无图标', 0)",
      ),
      throwsA(anything),
    );
    await expectLater(
      ledger.database.customStatement(
        "INSERT INTO accounts (type_code, currency_code, name, sort_order, "
        "builtin_icon_key, custom_icon_id) "
        "VALUES ('cash', 'CNY', '双图标', 0, 'wallet', 1)",
      ),
      throwsA(anything),
    );
    await expectLater(
      ledger.database.customStatement(
        "INSERT INTO media_files (relative_path, mime_type, byte_size, "
        "created_at_ms) VALUES ('receipt/a.gif', 'image/gif', 1, 0)",
      ),
      throwsA(anything),
    );
    await expectLater(
      ledger.database.customStatement(
        "INSERT INTO media_files (relative_path, mime_type, byte_size, "
        "created_at_ms) VALUES ('/receipt/a.png', 'image/png', 1, 0)",
      ),
      throwsA(anything),
    );
    // Two attachments of one transaction cannot point at the same file twice.
    await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    await ledger.database.customStatement(
      "INSERT INTO media_files (relative_path, mime_type, byte_size, "
      "created_at_ms) VALUES ('receipt/a.png', 'image/png', 1, 0)",
    );
    final mediaId = (await ledger.database
            .customSelect('SELECT id FROM media_files')
            .getSingle())
        .read<int>('id');
    await ledger.database.customStatement(
      'INSERT INTO transactions (id, kind, source_account_id, currency_code, '
      'amount_minor, category_id, occurred_at_ms, local_date, timezone_id, '
      'utc_offset_minutes, created_at_ms, updated_at_ms) '
      "VALUES (1, 'adjustment', 1, 'CNY', 100, NULL, 0, '2026-05-16', 'UTC', "
      '0, 0, 0)',
    );
    await ledger.database.customStatement(
      'INSERT INTO transaction_attachments (transaction_id, media_file_id, '
      'sort_order) VALUES (1, $mediaId, 0)',
    );
    await expectLater(
      ledger.database.customStatement(
        'INSERT INTO transaction_attachments (transaction_id, media_file_id, '
        'sort_order) VALUES (1, $mediaId, 1)',
      ),
      throwsA(anything),
    );
  });
  test('the v5 template tables, indexes and constraints exist after create',
      () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    expect(ledger.database.schemaVersion, 5);

    final indexes = await ledger.database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND tbl_name IN ('transaction_templates', 'template_tags')",
        )
        .get();
    expect(
      <String>[for (final row in indexes) row.read<String>('name')],
      containsAll(<String>[
        'transaction_templates_sort',
        'transaction_templates_source',
        'transaction_templates_destination',
        'transaction_templates_category',
        'template_tags_tag_template',
      ]),
    );

    Future<void> exec(String sql) => ledger.database.customStatement(sql);

    await exec(
      'INSERT INTO accounts (id, type_code, currency_code, name, sort_order, '
      "builtin_icon_key, ledger_revision) "
      "VALUES (1, 'cash', 'CNY', '现金', 0, 'wallet', 0)",
    );
    await exec(
      'INSERT INTO accounts (id, type_code, currency_code, name, sort_order, '
      "builtin_icon_key, ledger_revision) "
      "VALUES (2, 'checking', 'USD', '美元卡', 1, 'bank', 0)",
    );
    await exec(
      'INSERT INTO categories (id, kind, name, name_key, color_rgb, sort_order, '
      "hidden, builtin_icon_key) "
      "VALUES (1, 'expense', '餐饮', '餐饮', 0, 0, 0, 'food')",
    );
    await exec(
      "INSERT INTO tag_groups (id, name, name_key, sort_order) "
      "VALUES (1, '场景', '场景', 0)",
    );
    await exec(
      'INSERT INTO tags (id, group_id, name, name_key, sort_order, hidden) '
      "VALUES (1, 1, '工作日', '工作日', 0, 0)",
    );

    // Every column level constraint rejects an invalid row.
    final columns =
        'INSERT INTO transaction_templates (name, kind, source_account_id, '
        'amount_minor, destination_account_id, destination_amount_minor, '
        'category_id, hidden, sort_order) VALUES ';
    for (final invalid in <String>[
      "('   ', 'expense', 1, 100, NULL, NULL, 1, 0, 0)",
      "('早餐', 'adjustment', 1, 100, NULL, NULL, 1, 0, 0)",
      "('早餐', 'expense', 1, 0, NULL, NULL, 1, 0, 0)",
      "('早餐', 'expense', 1, 100, NULL, NULL, NULL, 0, 0)",
      "('早餐', 'transfer', 1, 100, NULL, NULL, 1, 0, 0)",
      "('早餐', 'expense', 1, 100, 2, 100, 1, 0, 0)",
      "('早餐', 'transfer', 1, 100, 2, NULL, 1, 0, 0)",
      "('早餐', 'transfer', 1, 100, 1, 100, 1, 0, 0)",
      "('早餐', 'expense', 1, 100, NULL, NULL, 1, 2, 0)",
      "('早餐', 'expense', 1, 100, NULL, NULL, 1, 0, -1)",
      "('早餐', 'expense', 1, 1000000000000000, NULL, NULL, 1, 0, 0)",
      "('早餐', 'transfer', 1, 100, 2, 0, 1, 0, 0)",
    ]) {
      await expectLater(exec('$columns$invalid'), throwsA(anything));
    }

    await exec('$columns(\'早餐\', \'expense\', 1, 1500, NULL, NULL, 1, 0, 0)');
    await exec('INSERT INTO template_tags (template_id, tag_id) VALUES (1, 1)');
    // A tag can link to one template once, and referenced rows cannot vanish.
    await expectLater(
      exec('INSERT INTO template_tags (template_id, tag_id) VALUES (1, 1)'),
      throwsA(anything),
    );
    await expectLater(exec('DELETE FROM tags WHERE id = 1'), throwsA(anything));
    await expectLater(
      exec('DELETE FROM accounts WHERE id = 1'),
      throwsA(anything),
    );
    await expectLater(
      exec('DELETE FROM categories WHERE id = 1'),
      throwsA(anything),
    );

    // Deleting the template only clears its own tag links.
    await exec('DELETE FROM transaction_templates WHERE id = 1');
    expect(await rowCount(ledger.database, 'template_tags'), 0);
    await exec('DELETE FROM tags WHERE id = 1');
    expect(await rowCount(ledger.database, 'tags'), 0);
  });

  test(
    'upgrades a real v4 ledger to v5 without touching media, drafts or history',
    () async {
      final platform = TempLedgerPlatform();
      addTearDown(platform.dispose);
      final file = tempLedgerFile('v4_to_v5');
      final ids = await createV4Ledger(file, platform: platform);

      final database = AppDatabase(fileExecutor(file));
      addTearDown(database.close);
      await database.customSelect('SELECT 1').get();

      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 5);

      // Every existing identity, amount, zone and association is unchanged.
      final transactions = await database
          .customSelect(
            'SELECT id, kind, source_account_id, currency_code, amount_minor, '
            'destination_account_id, destination_currency_code, '
            'destination_amount_minor, category_id, occurred_at_ms, local_date, '
            'timezone_id, utc_offset_minutes, note, created_at_ms, updated_at_ms '
            'FROM transactions ORDER BY id',
          )
          .get();
      expect(<String>[
        for (final row in transactions) <Object?>[
          row.read<int>('id'),
          row.read<String>('kind'),
          row.read<int>('source_account_id'),
          row.read<String>('currency_code'),
          row.read<int>('amount_minor'),
          row.readNullable<int>('destination_account_id'),
          row.readNullable<int>('destination_amount_minor'),
          row.readNullable<int>('category_id'),
          row.read<int>('occurred_at_ms'),
          row.read<String>('local_date'),
          row.read<String>('timezone_id'),
          row.read<int>('utc_offset_minutes'),
        ].join('|'),
      ], <String>[
        '1|expense|1|CNY|1200|null|null|1|1780300000000|2026-06-01|Asia/Shanghai|480',
        '2|income|2|USD|10000|null|null|2|1780400000000|2026-06-02|Asia/Shanghai|480',
        '3|transfer|1|CNY|7000|2|1000|3|1780500000000|2026-06-03|Asia/Shanghai|480',
        '4|adjustment|1|CNY|-500|null|null|null|1780600000000|2026-06-04|Asia/Shanghai|480',
      ]);
      expect(transactions.first.read<String>('note'), '早餐');
      expect(transactions.first.read<int>('created_at_ms'), 1780300000500);

      final accounts = await database
          .customSelect(
            'SELECT id, currency_code, ledger_revision, custom_icon_id, '
            'builtin_icon_key FROM accounts ORDER BY id',
          )
          .get();
      expect(<String>[
        for (final row in accounts)
          '${row.read<int>('id')}:${row.read<String>('currency_code')}:'
              '${row.read<int>('ledger_revision')}:'
              '${row.readNullable<int>('custom_icon_id')}:'
              '${row.readNullable<String>('builtin_icon_key')}',
      ], <String>['1:CNY:3:1:null', '2:USD:2:null:bank']);

      final links = await database
          .customSelect('SELECT transaction_id, tag_id FROM transaction_tags')
          .get();
      expect(<String>[
        for (final row in links)
          '${row.read<int>('transaction_id')}:${row.read<int>('tag_id')}',
      ], <String>['1:1']);

      final reconciliation = await database
          .select(database.accountReconciliations)
          .getSingle();
      expect(reconciliation.confirmedLocalDate, '2026-05-15');
      expect(reconciliation.reviewFromMs, 1780050000000);
      expect(reconciliation.stateRevision, 4);

      final settings = await database.select(database.appSettings).getSingle();
      expect(settings.creditCardDisplay, 'available_credit');
      expect(settings.autoSaveDraft, isFalse);

      expect(await rowCount(database, 'media_files'), 2);
      expect(await rowCount(database, 'custom_icons'), 1);
      expect(await rowCount(database, 'transaction_attachments'), 1);
      expect(await rowCount(database, 'draft_attachments'), 1);

      final draft = await database.select(database.transactionDrafts).getSingle();
      expect(draft.id, ids.draftId);
      expect(draft.slotKey, 'new');
      expect(draft.payloadVersion, 1);
      expect(draft.payloadJson, contains('"amountText":"23.50"'));
      expect(draft.updatedAtMs, 1780700000000);

      // The referenced media files are still readable after the upgrade.
      final mediaFiles = MediaFileStore(platform: platform);
      expect(await mediaFiles.exists('icon/star.png'), isTrue);
      expect(await mediaFiles.exists('receipt/a.png'), isTrue);
      expect(
        (await mediaFiles.fileFor('receipt/a.png')).readAsBytesSync().length,
        greaterThan(0),
      );

      // A template collection is created empty, never inferred from history.
      expect(await rowCount(database, 'transaction_templates'), 0);
      expect(await rowCount(database, 'template_tags'), 0);

      final store = await LedgerStore.fromDatabase(
        database,
        timeSource: FixedTimeSource(),
      );
      expect(await store.transactions.accountBalance(1), BigInt.from(-8700));
      expect(await store.transactions.accountBalance(2), BigInt.from(11000));
    },
  );

  for (final from in <int>[1, 2, 3]) {
    test('a v$from ledger upgrades to v5 with an empty template collection',
        () async {
      final file = tempLedgerFile('v${from}_to_v5');
      switch (from) {
        case 1:
          await createV1Ledger(file);
        case 2:
          await createV2Ledger(file);
        case 3:
          await createV3Ledger(file);
      }

      final database = AppDatabase(fileExecutor(file));
      addTearDown(database.close);
      await database.customSelect('SELECT 1').get();

      final version = await database
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 5);
      expect(await rowCount(database, 'transaction_templates'), 0);
      expect(await rowCount(database, 'template_tags'), 0);
      expect(
        await rowCount(database, 'transactions'),
        greaterThanOrEqualTo(1),
      );
      expect(await rowCount(database, 'accounts'), greaterThanOrEqualTo(1));
    });
  }

  for (final failure in <String>[
    'after the template table',
    'after the template links',
    'in the foreign key check',
  ]) {
    test('a v4 to v5 upgrade failing $failure rolls back fully', () async {
      final platform = TempLedgerPlatform();
      addTearDown(platform.dispose);
      final file = tempLedgerFile(
        failure.startsWith('after the template table')
            ? 'v5_table_failed'
            : (failure.startsWith('after the template links')
                  ? 'v5_links_failed'
                  : 'v5_integrity_failed'),
      );
      await createV4Ledger(file, platform: platform);

      final database = FailingV5UpgradeDatabase(
        fileExecutor(file),
        failAfterTemplateTable: failure.startsWith('after the template table'),
        failAfterTemplateLinks: failure.startsWith('after the template links'),
        failIntegrity: failure.startsWith('in the'),
      );
      await expectLater(
        database.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await database.close();

      // Structure, data and version are the untouched v4 ledger.
      final raw = sqlite3.open(file.path);
      try {
        expect(raw.select('PRAGMA user_version').first['user_version'], 4);
        final tables = raw
            .select(
              "SELECT name FROM sqlite_master WHERE type = 'table' "
              "AND name IN ('transaction_templates', 'template_tags')",
            )
            .map((row) => row['name'])
            .toSet();
        expect(tables, isEmpty);
        expect(
          raw.select('SELECT COUNT(*) AS c FROM transactions').first['c'],
          4,
        );
        expect(
          raw.select('SELECT COUNT(*) AS c FROM transaction_tags').first['c'],
          1,
        );
        expect(
          raw.select('SELECT COUNT(*) AS c FROM media_files').first['c'],
          2,
        );
        expect(raw.select('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        raw.close();
      }

      // The original file reopens, enforces foreign keys and retries the
      // upgrade successfully.
      final ledger = await openLedgerFile(file);
      addTearDown(ledger.close);
      final version = await ledger
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 5);
      final enforced = await ledger
          .customSelect('PRAGMA foreign_keys')
          .getSingle();
      expect(enforced.data.values.firstOrNull, 1);
      expect(await rowCount(ledger, 'transactions'), 4);
      expect(await rowCount(ledger, 'transaction_templates'), 0);
    });
  }

  test('a ledger newer than v5 is still rejected without being written',
      () async {
    final platform = TempLedgerPlatform();
    addTearDown(platform.dispose);
    final file = tempLedgerFile('v6_rejected');
    await createV4Ledger(file, platform: platform);

    final raw = sqlite3.open(file.path);
    try {
      raw.execute('PRAGMA user_version = 6');
    } finally {
      raw.close();
    }
    final beforeBytes = file.lengthSync();

    final database = AppDatabase(fileExecutor(file));
    await expectLater(
      database.customSelect('SELECT 1').get(),
      throwsA(isA<LedgerVersionTooNewException>()),
    );
    await database.close();
    expect(file.lengthSync(), beforeBytes);

    final reopened = sqlite3.open(file.path);
    try {
      expect(reopened.select('PRAGMA user_version').first['user_version'], 6);
    } finally {
      reopened.close();
    }
  });

}
