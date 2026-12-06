import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/platform/media_picker.dart';

/// Temporary private root for media and database file tests.
class TempLedgerPlatform implements LedgerPlatform {
  TempLedgerPlatform([Directory? root])
    : root = root ?? Directory.systemTemp.createTempSync('wmm_media_');

  final Directory root;

  @override
  Future<String> privateRootPath() async => root.path;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';

  void dispose() {
    if (root.existsSync()) {
      root.deleteSync(recursive: true);
    }
  }
}

/// Minimal PNG header that passes content format detection.
Uint8List pngBytes({int padding = 16}) {
  return Uint8List.fromList(<int>[
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
    ...List<int>.filled(padding, 0x00),
  ]);
}

/// Minimal JPEG header that passes content format detection.
Uint8List jpegBytes({int padding = 16}) {
  return Uint8List.fromList(<int>[
    0xFF,
    0xD8,
    0xFF,
    0xE0,
    ...List<int>.filled(padding, 0x00),
  ]);
}

/// Minimal WebP (RIFF) header that passes content format detection.
Uint8List webpBytes({int padding = 16}) {
  final bytes = <int>[
    ...'RIFF'.codeUnits,
    0x10,
    0x00,
    0x00,
    0x00,
    ...'WEBPVP8 '.codeUnits,
    ...List<int>.filled(padding, 0x00),
  ];
  return Uint8List.fromList(bytes);
}

/// UTF-8 encoded SVG content.
Uint8List svgBytes(String content) =>
    Uint8List.fromList(content.codeUnits);

/// A self contained SVG icon.
const String validSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<path d="M3 3h18v18H3z"/></svg>';


/// Writes [bytes] into the temporary source directory a picker would use.
PickedMediaFile pickedMedia(
  TempLedgerPlatform platform,
  String name,
  Uint8List bytes,
) {
  final directory = Directory(p.join(platform.root.path, 'picked'))
    ..createSync(recursive: true);
  final file = File(p.join(directory.path, name));
  file.writeAsBytesSync(bytes);
  return PickedMediaFile(
    path: file.path,
    name: name,
    byteSize: bytes.length,
  );
}

/// File names directly below one media sub directory.
Set<String> mediaFilesIn(TempLedgerPlatform platform, String subdirectory) {
  final directory = Directory(
    p.join(platform.root.path, 'media', subdirectory),
  );
  if (!directory.existsSync()) {
    return <String>{};
  }
  return <String>{
    for (final entity in directory.listSync())
      if (entity is File) p.basename(entity.path),
  };
}

/// Picker double that returns the files a test prepared.
class FakeMediaPicker implements MediaPicker {
  FakeMediaPicker({List<PickedMediaFile>? selection})
    : selection = selection ?? <PickedMediaFile>[];

  /// Files the next picker request returns, as if the user selected them.
  List<PickedMediaFile> selection;

  /// Files reported after an Android activity restart.
  List<PickedMediaFile> recovered = <PickedMediaFile>[];

  /// When set, every picker request fails with this message.
  String? failureMessage;

  int pickImagesCalls = 0;
  int pickFileCalls = 0;
  int recoverCalls = 0;

  @override
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages}) async {
    pickImagesCalls++;
    if (failureMessage != null) {
      return MediaPickResult(error: failureMessage);
    }
    return MediaPickResult(files: selection.take(limit).toList());
  }

  @override
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  }) async {
    pickFileCalls++;
    if (failureMessage != null) {
      return MediaPickResult(error: failureMessage);
    }
    return MediaPickResult(files: selection.take(1).toList());
  }

  @override
  Future<List<PickedMediaFile>> recoverLostImages() async {
    recoverCalls++;
    return recovered;
  }
}
