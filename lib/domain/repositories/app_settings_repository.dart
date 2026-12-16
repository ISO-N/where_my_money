import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../entities/app_setting.dart';
import '../value_objects/revision.dart';

abstract interface class AppSettingsRepository {
  Future<AppSetting?> get(String key);
  Future<List<AppSetting>> list();
  Stream<List<AppSetting>> watch();

  /// null expected means create a new live key; updates require an explicit CAS.
  Future<Result<void, LedgerFailure>> set(
    String key,
    Object? value, {
    Revision? expectedRevision,
    int valueVersion = 1,
  });
  Future<Result<void, LedgerFailure>> delete(
    String key,
    Revision expectedRevision,
  );
}
