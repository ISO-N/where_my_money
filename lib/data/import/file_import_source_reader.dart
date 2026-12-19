import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/entities/import_models.dart';
import '../../domain/ports/import_text_decoder.dart';

final class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

final class FileImportSourceReader implements ImportSourceReader {
  FileImportSourceReader(this.decoder, {this.limits = const ImportLimits()});

  final ImportTextDecoder decoder;
  final ImportLimits limits;

  @override
  Future<ImportDecodedSource> read({
    required String privateFilePath,
    required String displayName,
    ImportTextEncoding? selectedEncoding,
  }) async {
    final file = File(privateFilePath);
    if (!await file.exists() || !await FileSystemEntity.isFile(file.path)) {
      throw const StorageFailure('所选导入文件不存在或无法读取。');
    }
    final declaredLength = await file.length();
    if (declaredLength <= 0) {
      throw const ImportFormatFailure('导入文件为空。', field: 'file');
    }
    if (declaredLength > limits.maxFileBytes) {
      throw ImportLimitExceeded(
        '导入文件超过 64 MiB 上限（实际 $declaredLength 字节）。',
        field: 'file',
      );
    }
    final lowerName = displayName.trim().toLowerCase();
    if (lowerName.endsWith('.pdf')) {
      throw const ImportFormatFailure(
        '不支持 PDF 账单文件；请导出官方未加密 CSV 后再导入。',
        field: 'file',
      );
    }
    if (lowerName.endsWith('.xlsx') || lowerName.endsWith('.xls')) {
      throw const ImportFormatFailure(
        '不支持 XLSX/XLS 账单文件；请导出官方未加密 CSV 后再导入。',
        field: 'file',
      );
    }
    if (lowerName.endsWith('.zip') ||
        lowerName.endsWith('.rar') ||
        lowerName.endsWith('.7z')) {
      throw const ImportFormatFailure(
        '不支持直接导入压缩或加密账单包；请先解压并使用未加密官方 CSV。',
        field: 'file',
      );
    }

    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    final builder = BytesBuilder(copy: false);
    var total = 0;
    try {
      await for (final chunk in file.openRead()) {
        total += chunk.length;
        if (total > limits.maxFileBytes) {
          throw const ImportLimitExceeded(
            '导入文件读取过程中超过 64 MiB 上限。',
            field: 'file',
          );
        }
        hashSink.add(chunk);
        builder.add(chunk);
      }
      hashSink.close();
    } on AppFailure {
      rethrow;
    } on FileSystemException catch (error) {
      throw StorageFailure('读取导入文件失败，请重新选择文件。', cause: error);
    }
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) {
      throw const ImportFormatFailure('导入文件为空。', field: 'file');
    }
    final decoded = decoder.decode(bytes, selectedEncoding: selectedEncoding);
    final digest = digestSink.value;
    if (digest == null) {
      throw const StorageFailure('无法计算导入文件 SHA-256。');
    }
    final normalizedName = _displayName(displayName);
    return ImportDecodedSource(
      displayName: normalizedName.isEmpty ? '未命名文件' : normalizedName,
      byteLength: bytes.length,
      sha256: digest.toString(),
      encoding: decoded.encoding,
      text: decoded.text,
    );
  }
}

String _displayName(String value) {
  final normalized = value.replaceAll('\\', '/').trim();
  final separator = normalized.lastIndexOf('/');
  return (separator < 0 ? normalized : normalized.substring(separator + 1))
      .trim();
}
