import '../entities/storage_usage.dart';

abstract interface class LedgerStorageMetrics {
  Future<DatabaseStorageUsage> databaseUsage();
}
