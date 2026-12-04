import 'dart:io';

import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show Database, SqliteException;

import '../platform/ledger_platform.dart';
import 'app_database.dart';
import 'ledger_database_exceptions.dart';

/// Raised when a ledger file cannot be opened for a reason other than being
/// created by a newer application version.
class LedgerOpenException implements Exception {
  const LedgerOpenException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'LedgerOpenException: $message';
}

/// Opens (and migrates) the single local ledger database.
///
/// The database runs on its own isolate via `NativeDatabase.createInBackground`.
/// A failed open closes the connection; retrying calls [open] again and starts
/// from the original file, which keeps a partially migrated ledger untouched.
class LedgerDatabaseOpener {
  LedgerDatabaseOpener({required this.platform});

  final LedgerPlatform platform;

  static const String fileName = 'ledger.sqlite';

  Future<Directory> databaseDirectory() async {
    final root = await platform.privateRootPath();
    final directory = Directory(root);
    await directory.create(recursive: true);
    return directory;
  }

  Future<AppDatabase> open() async {
    final File file;
    try {
      final directory = await databaseDirectory();
      file = File(p.join(directory.path, fileName));
    } on Object catch (error) {
      throw LedgerOpenException('无法访问账本存储目录', cause: error);
    }

    final database = AppDatabase(
      NativeDatabase.createInBackground(file, setup: _configureConnection),
    );

    try {
      // Force drift to open the file and run the migration strategy.
      await database.customSelect('PRAGMA foreign_keys').getSingle();
      await _verifyConnectionSettings(database);
      return database;
    } on LedgerVersionTooNewException {
      await _closeQuietly(database);
      rethrow;
    } on Object catch (error) {
      await _closeQuietly(database);
      throw LedgerOpenException(_describeOpenFailure(error), cause: error);
    }
  }

  /// Connection level settings applied before drift runs migrations.
  ///
  /// Foreign keys are checked again in `MigrationStrategy.beforeOpen`.
  static void _configureConnection(Database database) {
    database.execute('PRAGMA foreign_keys = ON');
    database.execute('PRAGMA busy_timeout = 5000');
    database.execute('PRAGMA journal_mode = WAL');
    database.execute('PRAGMA synchronous = FULL');
  }

  static Future<void> _verifyConnectionSettings(AppDatabase database) async {
    final foreignKeys = await database
        .customSelect('PRAGMA foreign_keys')
        .getSingle();
    if (foreignKeys.data.values.firstOrNull != 1) {
      throw const LedgerOpenException('外键约束未启用');
    }
    final journalMode = await database
        .customSelect('PRAGMA journal_mode')
        .getSingle();
    final mode = journalMode.data.values.firstOrNull?.toString().toLowerCase();
    // In-memory databases report `memory`; file databases must use WAL.
    if (mode != 'wal' && mode != 'memory') {
      throw LedgerOpenException('账本日志模式异常：$mode');
    }
    final synchronous = await database
        .customSelect('PRAGMA synchronous')
        .getSingle();
    if (synchronous.data.values.firstOrNull != 2) {
      throw const LedgerOpenException('账本同步模式异常');
    }
  }

  static Future<void> _closeQuietly(AppDatabase database) async {
    try {
      await database.close();
    } on Object {
      // The open attempt already failed; closing is best effort.
    }
  }

  static String _describeOpenFailure(Object error) {
    if (error is SqliteException) {
      return '账本打开失败：${error.message}';
    }
    if (error is LedgerIntegrityException) {
      return '账本引用校验失败';
    }
    return '账本打开失败';
  }
}
