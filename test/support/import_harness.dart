import 'dart:convert';
import 'dart:io';

import 'package:chinese_codec/chinese_codec.dart' as chinese_codec;
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/import/chinese_codec_text_decoder.dart';
import 'package:where_my_money/data/import/file_import_source_reader.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/import_config.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/services/import_preset_service.dart';
import 'package:where_my_money/domain/services/import_service.dart';

import 'ledger_harness.dart';

final class ImportHarness {
  ImportHarness() : ledger = LedgerHarness() {
    ledger.clock.nowMs = DateTime.utc(2026, 12, 18, 4).millisecondsSinceEpoch;
  }

  final LedgerHarness ledger;
  late final Directory workspace;
  late final ImportService importer;
  late final ImportPresetService presets;
  var _fileIndex = 0;

  Future<void> initialize() async {
    workspace = await Directory.systemTemp.createTemp('wmm_import_test_');
    const decoder = ChineseCodecTextDecoder();
    importer = ImportService(
      ledger.uow,
      ids: ledger.ids,
      sourceReader: FileImportSourceReader(decoder),
    );
    presets = ImportPresetService(ledger.uow, ids: ledger.ids);
    success(await ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
  }

  Future<void> dispose() async {
    await ledger.close();
    if (await workspace.exists()) {
      await workspace.delete(recursive: true);
    }
  }

  Future<String> createCategoryPath(
    String parent,
    String child, {
    CategoryKind kind = CategoryKind.expense,
  }) async {
    final parentId = await ledger.createCategory(parent, kind: kind);
    return ledger.createCategory(child, kind: kind, parent: parentId);
  }

  Future<String> writeText(
    String name,
    String text, {
    bool bom = false,
    bool gbk = false,
    bool gb18030 = false,
  }) async {
    final file = File(p.join(workspace.path, '${_fileIndex++}-$name'));
    final bytes = gb18030
        ? chinese_codec.gb18030.encode(text)
        : gbk
        ? chinese_codec.gbk.encode(text)
        : utf8.encode(text);
    await file.writeAsBytes([
      if (bom) ...[0xef, 0xbb, 0xbf],
      ...bytes,
    ], flush: true);
    return file.path;
  }

  Future<ImportParsedDocument> parseText(
    String name,
    String text, {
    ImportTextEncoding? encoding,
    ImportSourceFormat? format,
    ImportCustomCsvConfig? customConfig,
    bool bom = false,
    bool gbk = false,
    bool gb18030 = false,
  }) async {
    final path = await writeText(
      name,
      text,
      bom: bom,
      gbk: gbk,
      gb18030: gb18030,
    );
    return success(
      await importer.parseFile(
        privateFilePath: path,
        displayName: name,
        encoding: encoding,
        format: format,
        customConfig: customConfig,
      ),
    );
  }
}

List<int> encodeGbk(String text) {
  return chinese_codec.gbk.encode(text);
}
