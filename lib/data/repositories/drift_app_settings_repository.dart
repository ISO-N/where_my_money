import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../domain/entities/app_setting.dart' as domain;
import '../../domain/ports/id_generator.dart';
import '../../domain/ports/ledger_unit_of_work.dart';
import '../../domain/repositories/app_settings_repository.dart';
import '../../domain/services/ledger_result.dart';
import '../../domain/value_objects/ledger_validation.dart';
import '../../domain/value_objects/revision.dart';
import '../../domain/value_objects/settings_policy.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';

final class DriftAppSettingsRepository implements AppSettingsRepository {
  DriftAppSettingsRepository(
    this.database,
    this.unitOfWork, {
    required this.ids,
  }) : _dao = LedgerDao(database);
  final AppDatabase database;
  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;
  final LedgerDao _dao;
  static const _policy = SettingsPolicy();

  domain.AppSetting _validated(domain.AppSetting setting) {
    try {
      _policy.validateJson(
        setting.key,
        setting.valueJson,
        version: setting.valueVersion,
        allowIdentity: true,
      );
    } on AppFailure catch (error) {
      throw IntegrityFailure(
        'Stored setting is invalid: ${setting.key}',
        cause: error,
      );
    }
    return setting;
  }

  @override
  Future<domain.AppSetting?> get(String key) async {
    final value = await _dao.setting(key);
    return value == null ? null : _validated(value);
  }

  @override
  Future<List<domain.AppSetting>> list() async =>
      (await _dao.settings()).map(_validated).toList();
  @override
  Stream<List<domain.AppSetting>> watch() => database
      .customSelect(
        'SELECT * FROM app_settings WHERE deleted_at IS NULL ORDER BY setting_key, id',
        readsFrom: {database.appSettings},
      )
      .watch()
      .map((rows) => rows.map(readSetting).map(_validated).toList());

  @override
  Future<Result<void, LedgerFailure>> set(
    String key,
    Object? value, {
    Revision? expectedRevision,
    int valueVersion = 1,
  }) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final encoded = _policy.encode(key, value, version: valueVersion);
      final current = await tx.setting(key);
      if (expectedRevision == null) {
        if (current != null) {
          throw const RevisionConflict(
            'Setting exists; expected revision is required.',
          );
        }
        await tx.insertSetting(
          ids.generate().value,
          key,
          encoded,
          valueVersion,
          tx.prepareMutation([]),
        );
      } else {
        if (current == null) {
          throw const RevisionConflict('Setting no longer exists.');
        }
        requireRevision(current.metadata, expectedRevision);
        await tx.updateSetting(
          current,
          encoded,
          valueVersion,
          expectedRevision,
          tx.prepareMutation([current.metadata]),
        );
      }
    }),
  );

  @override
  Future<Result<void, LedgerFailure>> delete(
    String key,
    Revision expectedRevision,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      if (key == 'ledger.identity') {
        throw const ValidationFailure(
          'Ledger identity is immutable.',
          field: 'setting',
        );
      }
      final current = await tx.setting(key);
      if (current == null) {
        throw const RevisionConflict('Setting no longer exists.');
      }
      requireRevision(current.metadata, expectedRevision);
      await tx.deleteSetting(
        current,
        expectedRevision,
        tx.prepareMutation([current.metadata]),
      );
    }),
  );
}
