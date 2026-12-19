import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/services/balance_projection_service.dart';
import 'dao/ledger_dao.dart';
import 'migrations/schema_v2_ddl.dart';

part 'app_database.g.dart';

@DriftDatabase(include: {'schema/ledger.drift'})
class AppDatabase extends _$AppDatabase {
  /// The app owns one instance. Tests may inject a real SQLite executor here.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  factory AppDatabase.inMemory() => AppDatabase(NativeDatabase.memory());

  /// Uses the same background connection and initialization as the app.
  factory AppDatabase.file(File file) =>
      AppDatabase(NativeDatabase.createInBackground(file));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      // Configure outside the schema transaction, then verify after creation.
      await _configureConnection();
      await transaction(migrator.createAll);
      await _verifyForeignKeys();
    },
    onUpgrade: (migrator, from, to) async {
      if (from != 1 || to != 2) {
        throw StorageFailure(
          'Unsupported database schema migration: $from → $to.',
        );
      }
      // Connection PRAGMAs are set outside the migration transaction.
      await _configureConnection();
      await _verifyMigrationBase();
      await transaction(() async {
        for (final statement in v2SchemaStatements) {
          await customStatement(statement);
        }
        await _verifyMigrationBase();
        await _verifyConnectionBaseline();
        await customStatement('PRAGMA user_version = 2');
      });
    },
    beforeOpen: (details) async {
      await _configureConnection();
      if (details.hadUpgrade) await _verifyForeignKeys();
    },
  );

  Future<void> _configureConnection() async {
    final version = (await customSelect(
      'SELECT sqlite_version() AS version',
    ).getSingle()).read<String>('version').split('.').map(int.parse).toList();
    if (version[0] < 3 || (version[0] == 3 && version[1] < 37)) {
      throw const StorageFailure(
        'SQLite 3.37.0 or newer is required for STRICT tables.',
      );
    }

    await customStatement('PRAGMA foreign_keys = ON');
    await customSelect('PRAGMA journal_mode = WAL').getSingle();
    await customStatement('PRAGMA synchronous = FULL');
    await customStatement('PRAGMA busy_timeout = 5000');
    await _verifyConnectionBaseline();
  }

  Future<void> _verifyConnectionBaseline() async {
    final journal = (await customSelect(
      'PRAGMA journal_mode',
    ).getSingle()).read<String>('journal_mode');
    final foreignKeys = (await customSelect(
      'PRAGMA foreign_keys',
    ).getSingle()).read<int>('foreign_keys');
    final synchronous = (await customSelect(
      'PRAGMA synchronous',
    ).getSingle()).read<int>('synchronous');
    final timeout = (await customSelect(
      'PRAGMA busy_timeout',
    ).getSingle()).read<int>('timeout');
    final databases = await customSelect('PRAGMA database_list').get();
    final mainPath = databases
        .singleWhere((row) => row.read<String>('name') == 'main')
        .read<String>('file');
    // SQLite memory databases use MEMORY journaling and cannot enter WAL mode.
    final expectedJournal = mainPath.isEmpty ? 'memory' : 'wal';
    if (foreignKeys != 1 ||
        synchronous != 2 ||
        timeout != 5000 ||
        journal.toLowerCase() != expectedJournal) {
      throw const StorageFailure(
        'SQLite connection pragmas do not meet the ledger baseline.',
      );
    }
  }

  Future<void> _verifyForeignKeys() async {
    if ((await customSelect('PRAGMA foreign_key_check').get()).isNotEmpty) {
      throw const IntegrityFailure('Database contains invalid foreign keys.');
    }
  }

  Future<void> _verifyMigrationBase() async {
    await _verifyForeignKeys();
    final integrity = await customSelect('PRAGMA integrity_check').get();
    if (integrity.any(
      (row) => row.data.values.single.toString().toLowerCase() != 'ok',
    )) {
      throw const IntegrityFailure(
        'Database failed integrity_check before or after migration.',
      );
    }
    final audit = auditSnapshot(await LedgerDao(this).auditSnapshot());
    if (!audit.isClean) {
      throw IntegrityFailure(
        'Database facts or projections failed migration audit: '
        '${audit.issues.map((issue) => issue.message).join('; ')}',
      );
    }
  }
}

QueryExecutor _openConnection() => LazyDatabase(() async {
  final directory = await getApplicationSupportDirectory();
  await directory.create(recursive: true);
  return NativeDatabase.createInBackground(
    File(p.join(directory.path, 'ledger.sqlite')),
  );
});
