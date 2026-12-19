import 'dart:convert';
import 'dart:typed_data';

import 'package:chinese_codec/chinese_codec.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/entities/import_models.dart';
import '../../domain/ports/import_text_decoder.dart';

/// Wraps chinese_codec behind the project's strict encoding port.
final class ChineseCodecTextDecoder implements ImportTextDecoder {
  const ChineseCodecTextDecoder();

  static const _utf8Bom = [0xef, 0xbb, 0xbf];

  @override
  ImportDecodedText decode(
    Uint8List bytes, {
    ImportTextEncoding? selectedEncoding,
  }) {
    _rejectUnsupportedContainer(bytes);
    final hasUtf8Bom =
        bytes.length >= 3 &&
        bytes[0] == _utf8Bom[0] &&
        bytes[1] == _utf8Bom[1] &&
        bytes[2] == _utf8Bom[2];
    if (hasUtf8Bom) {
      if (selectedEncoding != null &&
          selectedEncoding != ImportTextEncoding.utf8) {
        throw const ImportEncodingFailure(
          '文件带有 UTF-8 BOM，编码已确定为 UTF-8，不能按 GBK 或 GB18030 解读。',
        );
      }
      final payload = Uint8List.sublistView(bytes, 3);
      return ImportDecodedText(
        encoding: ImportTextEncoding.utf8,
        text: _decodeUtf8(payload, alternativeEncodingAllowed: false),
      );
    }

    if (selectedEncoding == null) {
      try {
        return ImportDecodedText(
          encoding: ImportTextEncoding.utf8,
          text: utf8.decode(bytes, allowMalformed: false),
        );
      } on FormatException catch (error) {
        throw ImportEncodingSelectionRequired(
          '文件不是严格 UTF-8，且没有可权威识别的 BOM。请显式选择 GBK 或 GB18030 后重试。',
          cause: error,
        );
      }
    }

    return switch (selectedEncoding) {
      ImportTextEncoding.utf8 => ImportDecodedText(
        encoding: ImportTextEncoding.utf8,
        text: _decodeUtf8(bytes, alternativeEncodingAllowed: true),
      ),
      ImportTextEncoding.gbk => ImportDecodedText(
        encoding: ImportTextEncoding.gbk,
        text: _decodeChinese(bytes, gbk, ImportTextEncoding.gbk),
      ),
      ImportTextEncoding.gb18030 => ImportDecodedText(
        encoding: ImportTextEncoding.gb18030,
        text: _decodeChinese(bytes, gb18030, ImportTextEncoding.gb18030),
      ),
    };
  }

  void _rejectUnsupportedContainer(Uint8List bytes) {
    if (_startsWithAscii(bytes, '%PDF-')) {
      throw const ImportFormatFailure(
        '不支持 PDF 账单文件；请从微信支付或支付宝导出未加密官方 CSV 后再导入。',
        field: 'file',
      );
    }
    if (_startsWith(bytes, const [
      0xd0,
      0xcf,
      0x11,
      0xe0,
      0xa1,
      0xb1,
      0x1a,
      0xe1,
    ])) {
      throw const ImportFormatFailure(
        '不支持旧版 XLS（OLE）账单文件；请导出官方未加密 CSV。',
        field: 'file',
      );
    }
    if (_startsWith(bytes, const [0x50, 0x4b, 0x03, 0x04]) ||
        _startsWith(bytes, const [0x50, 0x4b, 0x05, 0x06]) ||
        _startsWith(bytes, const [0x50, 0x4b, 0x07, 0x08])) {
      throw const ImportFormatFailure(
        '检测到 ZIP/XLSX 或加密压缩账单容器；请先解开未加密官方 CSV，系统不会绕过密码或猜测内容。',
        field: 'file',
      );
    }
    if (_startsWithAscii(bytes, 'Rar!\x1a\x07') ||
        _startsWith(bytes, const [0x37, 0x7a, 0xbc, 0xaf, 0x27, 0x1c])) {
      throw const ImportFormatFailure(
        '检测到压缩或加密账单容器；请导入解压后的官方明文 CSV。',
        field: 'file',
      );
    }
    if (_startsWithAscii(bytes, '-----BEGIN PGP MESSAGE-----') ||
        _startsWithAscii(bytes, 'age-encryption.org')) {
      throw const ImportFormatFailure(
        '检测到加密账单文本；系统不支持密码、PGP 或 age 解密，也不会猜测内容。',
        field: 'file',
      );
    }
  }

  bool _startsWith(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (bytes[index] != prefix[index]) return false;
    }
    return true;
  }

  bool _startsWithAscii(Uint8List bytes, String prefix) {
    if (bytes.length < prefix.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (bytes[index] != prefix.codeUnitAt(index)) return false;
    }
    return true;
  }

  String _decodeUtf8(
    Uint8List bytes, {
    required bool alternativeEncodingAllowed,
  }) {
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException catch (error) {
      throw ImportEncodingFailure(
        '文件包含非法 UTF-8 字节序列，已拒绝读取。',
        cause: error,
        canRetryWithAnotherEncoding: alternativeEncodingAllowed,
      );
    }
  }

  String _decodeChinese(
    Uint8List bytes,
    Encoding codec,
    ImportTextEncoding encoding,
  ) {
    try {
      return codec.decode(bytes);
    } on FormatException catch (error) {
      throw ImportEncodingFailure(
        '文件包含非法 ${encoding.label} 字节序列，已拒绝读取且不会使用替换字符容错。',
        cause: error,
        canRetryWithAnotherEncoding: true,
      );
    }
  }
}
