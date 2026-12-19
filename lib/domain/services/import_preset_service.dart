import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/import_config.dart';
import '../entities/import_models.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import 'ledger_result.dart';

final class ImportPresetService {
  ImportPresetService(this.unitOfWork, {required this.ids});

  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;

  Future<Result<List<ImportPreset>, LedgerFailure>> list() =>
      ledgerResult(() => unitOfWork.run((tx) => tx.importPresets()));

  Future<Result<ImportPreset?, LedgerFailure>> get(String id) => ledgerResult(
    () => unitOfWork.run((tx) async {
      UuidV7.parse(id);
      return tx.importPreset(id);
    }),
  );

  Future<Result<ImportPreset, LedgerFailure>> create({
    required String name,
    required ImportSourceFormat sourceFormat,
    required Map<String, Object?> config,
    int configVersion = 1,
  }) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final validatedName = _validatePresetName(name);
      final key = nameKey(validatedName);
      final json = _validateConfig(config, sourceFormat, configVersion);
      await _ensureUniqueName(tx, key);
      final stamp = tx.prepareMutation(const []);
      final preset = ImportPreset(
        metadata: RowMetadata(
          id: ids.generate().value,
          createdAt: stamp.timeMs,
          updatedAt: stamp.timeMs,
          revision: 1,
        ),
        name: validatedName,
        nameKey: key,
        sourceFormat: sourceFormat.wireName,
        configVersion: configVersion,
        configJson: json,
      );
      await tx.insertImportPreset(preset, stamp);
      return preset;
    }),
  );

  Future<Result<ImportPreset, LedgerFailure>> update({
    required String id,
    required int expectedRevision,
    required String name,
    required ImportSourceFormat sourceFormat,
    required Map<String, Object?> config,
    int configVersion = 1,
  }) => ledgerResult(
    () => unitOfWork.run((tx) async {
      UuidV7.parse(id);
      final old = await tx.importPreset(id);
      if (old == null) {
        throw const ReferenceNotFound('导入预设不存在。', field: 'preset');
      }
      if (old.metadata.isDeleted) {
        throw const ReferenceDeleted('导入预设已删除。', field: 'preset');
      }
      requireRevision(old.metadata, Revision(expectedRevision));
      final validatedName = _validatePresetName(name);
      final key = nameKey(validatedName);
      final json = _validateConfig(config, sourceFormat, configVersion);
      await _ensureUniqueName(tx, key, except: old.id);
      final stamp = tx.prepareMutation([old.metadata]);
      await tx.updateImportPreset(
        old,
        validatedName,
        key,
        sourceFormat.wireName,
        configVersion,
        json,
        Revision(expectedRevision),
        stamp,
      );
      return (await tx.importPreset(id))!;
    }),
  );

  Future<Result<void, LedgerFailure>> delete({
    required String id,
    required int expectedRevision,
  }) => ledgerResult(
    () => unitOfWork.run((tx) async {
      UuidV7.parse(id);
      final old = await tx.importPreset(id);
      if (old == null) {
        throw const ReferenceNotFound('导入预设不存在。', field: 'preset');
      }
      if (old.metadata.isDeleted) return;
      requireRevision(old.metadata, Revision(expectedRevision));
      await tx.deleteImportPreset(
        old,
        Revision(expectedRevision),
        tx.prepareMutation([old.metadata]),
      );
    }),
  );
}

String _validatePresetName(String name) {
  try {
    return validateName(name);
  } on AppFailure {
    throw const ValidationFailure('预设名称必须为 1～64 个字符且不能包含空字符。', field: 'name');
  }
}

Future<void> _ensureUniqueName(
  LedgerTx tx,
  String key, {
  String? except,
}) async {
  if ((await tx.importPresets()).any(
    (preset) => preset.id != except && preset.nameKey == key,
  )) {
    throw const ValidationFailure('已有同名导入预设，请更换名称。', field: 'name');
  }
}

String _validateConfig(
  Map<String, Object?> config,
  ImportSourceFormat sourceFormat,
  int configVersion,
) {
  if (configVersion < 1) {
    throw const ValidationFailure('导入预设配置版本必须 >= 1。', field: 'configVersion');
  }
  final String encoded;
  try {
    encoded = jsonEncode(config);
  } on JsonUnsupportedObjectError catch (error) {
    throw ValidationFailure('导入预设配置不是可序列化的声明式 JSON：$error。', field: 'config');
  }
  if (encoded.runes.length < 2 || encoded.runes.length > 65536) {
    throw const ValidationFailure(
      '导入预设配置 JSON 必须在 2～65536 个字符之间。',
      field: 'config',
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(encoded);
  } on FormatException catch (error) {
    throw ValidationFailure(
      '导入预设配置不是有效 JSON：${error.message}。',
      field: 'config',
    );
  }
  final payload = ImportPresetPayload.fromJson(decoded);
  if (payload.sourceFormat != sourceFormat) {
    throw ValidationFailure(
      '预设配置的来源格式为 ${payload.sourceFormat.label}，与所选 ${sourceFormat.label} 不一致。',
      field: 'config',
    );
  }
  return encoded;
}
