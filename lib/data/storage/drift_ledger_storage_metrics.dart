import 'dart:io';

import '../../core/errors/app_failure.dart';
import '../../domain/entities/storage_usage.dart';
import '../../domain/ports/ledger_storage_metrics.dart';
import '../local/app_database.dart';

final class DriftLedgerStorageMetrics implements LedgerStorageMetrics {
  const DriftLedgerStorageMetrics(this.database);

  final AppDatabase database;

  @override
  Future<DatabaseStorageUsage> databaseUsage() async {
    try {
      final rows = await database.customSelect('PRAGMA database_list').get();
      final main = rows
          .where((row) => row.read<String>('name') == 'main')
          .firstOrNull;
      final path = main?.read<String>('file') ?? '';
      if (path.isEmpty) return const DatabaseStorageUsage.zero();
      final absolute = File(path).absolute.path;
      Future<int> size(String candidate) async {
        final file = File(candidate);
        try {
          if (!await file.exists()) return 0;
          return await file.length();
        } on FileSystemException catch (error) {
          throw StorageFailure('无法读取账本数据库文件大小。', cause: error);
        }
      }

      return DatabaseStorageUsage(
        mainBytes: await size(absolute),
        walBytes: await size('$absolute-wal'),
        shmBytes: await size('$absolute-shm'),
      );
    } on AppFailure {
      rethrow;
    } on Object catch (error) {
      throw StorageFailure('无法读取账本数据库占用。', cause: error);
    }
  }
}
