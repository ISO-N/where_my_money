import 'dart:typed_data';

import '../entities/import_models.dart';

final class ImportDecodedText {
  const ImportDecodedText({required this.encoding, required this.text});

  final ImportTextEncoding encoding;
  final String text;
}

/// Strict charset boundary. Implementations must never replace malformed bytes
/// with U+FFFD, and an UTF-8 BOM is authoritative.
abstract interface class ImportTextDecoder {
  ImportDecodedText decode(
    Uint8List bytes, {
    ImportTextEncoding? selectedEncoding,
  });
}

abstract interface class ImportSourceReader {
  Future<ImportDecodedSource> read({
    required String privateFilePath,
    required String displayName,
    ImportTextEncoding? selectedEncoding,
  });
}
