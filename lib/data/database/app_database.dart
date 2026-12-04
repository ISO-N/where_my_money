import 'package:drift/drift.dart';

import '../../domain/models/account_type.dart';
import '../resources/currencies.dart';
import 'app_database.steps.dart';
import 'ledger_database_exceptions.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The version 1 ledger database.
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
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;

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
      final result = await customSelect('PRAGMA foreign_keys').getSingle();
      final enabled = result.data.values.firstOrNull;
      if (enabled != 1) {
        throw StateError('Foreign key enforcement is disabled');
      }
    },
  );

  /// Applies the ordered migration steps between [from] and [to].
  ///
  /// Version 1 has no upgrade steps. New versions provide steps through the
  /// generated `stepByStep` helper from `drift_dev make-migrations`.
  Future<void> runVersionedMigrations(
    Migrator migrator, {
    required int from,
    required int to,
  }) async {
    // `stepByStep()` is generated from the committed schema snapshots. It
    // throws when no path exists between the stored and current version, which
    // keeps an unexpected ledger untouched instead of opening it partially.
    await migrator.runMigrationSteps(
      from: from,
      to: to,
      steps: migrationSteps(),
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
