import '../entities/storage_usage.dart';

abstract interface class PrivateTempStorage {
  Future<TempStorageUsage> usage();
  Future<TempStorageUsage> clear();
}
