import 'package:drift/drift.dart';

import '../../domain/models/account_type.dart';
import '../resources/currencies.dart';
import 'app_database.steps.dart';
import 'ledger_database_exceptions.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The version 3 ledger database.
///
/// One instance owns a single SQLite connection (opened on a background
/// isolate by [LedgerDatabaseOpener]). Every business write goes through
/// `LedgerWriteQueue`.
@DriftDatabase(
  tables: <Type>[
    Currencies,
    AccountTypes,
    AccountGroups,
    Accounts,
    Categories,
    Transactions,
    TagGroups,
    Tags,
    TransactionTags,
    AccountReconciliations,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await transaction(() async {
        await m.createAll();
        await insertInitialData();
        // Commit the version in the same transaction as the schema and seed
        // data. A process death after the commit must not re-run onCreate.
        await customStatement('PRAGMA user_version = $schemaVersion');
        await assertForeignKeyIntegrity();
      });
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from > to) {
        throw LedgerVersionTooNewException(
          fileVersion: from,
          supportedVersion: to,
        );
      }
      await transaction(() async {
        await runVersionedMigrations(m, from: from, to: to);
        await assertForeignKeyIntegrity();
        await customStatement('PRAGMA user_version = $to');
      });
    },
    beforeOpen: (OpeningDetails details) async {
      // Enforce foreign keys for every connection, including executors built
      // by migration tests that do not configure the pragma themselves.
      await customStatement('PRAGMA foreign_keys = ON');
      final result = await customSelect('PRAGMA foreign_keys').getSingle();
      final enabled = result.data.values.firstOrNull;
      if (enabled != 1) {
        throw StateError('Foreign key enforcement is disabled');
      }
    },
  );

  /// Applies the ordered migration steps between [from] and [to].
  ///
  /// The steps are generated from the committed schema snapshots by
  /// `drift_dev make-migrations`. Version 2 adds the tag tables, their indexes
  /// and the transaction association table; existing rows are left untouched so
  /// older transactions simply have no tags. Version 3 adds the per account
  /// reconciliation table only: no confirmation is backfilled, no transaction,
  /// tag or revision value is rewritten, so every existing account starts as
  /// never reconciled.
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    // `migrationSteps()` throws when no path exists between the stored and
    // current version, which keeps an unexpected ledger untouched instead of
    // opening it partially.
    await migrator.runMigrationSteps(
      from: from,
      to: to,
      steps: migrationSteps(
        from1To2: (Migrator m, Schema2 schema) async {
          await m.createTable(schema.tagGroups);
          await m.createTable(schema.tags);
          await m.createTable(schema.transactionTags);
          await m.createIndex(schema.tagGroupsSort);
          await m.createIndex(schema.tagGroupsNameKey);
          await m.createIndex(schema.tagsGroupSort);
          await m.createIndex(schema.tagsNameKey);
          await m.createIndex(schema.transactionTagsTagTransaction);
        },
        from2To3: (Migrator m, Schema3 schema) async {
          await m.createTable(schema.accountReconciliations);
        },
      ),
    );
  }

  /// Inserts currencies, account types and the single settings row.
  ///
  /// Runs inside the create transaction; callers must not invoke it when the
  /// ledger already exists.
  Future<void> insertInitialData() async {
    await batch((Batch batch) {
      batch.insertAll(currencies, <Insertable<CurrencyRow>>[
        for (final currency in kBundledCurrencies.values)
          CurrenciesCompanion.insert(
            code: currency.code,
            minorDigits: currency.minorDigits,
          ),
      ]);
      batch.insertAll(accountTypes, <Insertable<AccountTypeRow>>[
        for (final type in AccountType.values)
          AccountTypesCompanion.insert(code: type.code, sortOrder: type.index),
      ]);
      batch.insert(
        appSettings,
        AppSettingsCompanion.insert(id: const Value<int>(1)),
      );
    });
  }

  /// Throws [LedgerIntegrityException] when SQLite reports foreign key
  /// violations.
  Future<void> assertForeignKeyIntegrity() async {
    final violations = await customSelect('PRAGMA foreign_key_check').get();
    if (violations.isNotEmpty) {
      throw LedgerIntegrityException(violations.length);
    }
  }
}
