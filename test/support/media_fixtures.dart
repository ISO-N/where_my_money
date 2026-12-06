import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/models/app_update.dart';

/// Temporary private root for media and database file tests.
///
/// Also plays the update platform, so a test can hand the update repository a
/// temporary download directory and a fake installer without a device.
class TempLedgerPlatform implements LedgerPlatform, AppUpdatePlatform {
  TempLedgerPlatform([Directory? root])
    : root = root ?? Directory.systemTemp.createTempSync('wmm_media_');

  final Directory root;

  /// Package identity [installInfo] reports.
  String packageName = 'top.kariscode.wmm';
  String versionName = '1.0.0';
  int versionCode = 1;

  /// ABIs [supportedAbis] reports, most preferred first.
  List<String> abis = const <String>['arm64-v8a'];

  /// What [installApk] answers for an existing file.
  AppInstallResult installResult = const AppInstallResult(
    AppInstallOutcome.started,
  );

  /// Absolute paths [installApk] was asked to install, in call order.
  final List<String> installRequests = <String>[];

  /// Whether [openInstallPermissionSettings] was called.
  bool permissionSettingsOpened = false;

  @override
  Future<String> privateRootPath() async => root.path;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';

  @override
  Future<String> appFilesPath() async => p.join(root.path, 'files');

  @override
  Future<List<String>> supportedAbis() async => List<String>.of(abis);

  @override
  Future<AppInstallInfo> installInfo() async => AppInstallInfo(
    packageName: packageName,
    versionName: versionName,
    versionCode: versionCode,
  );

  @override
  Future<AppInstallResult> installApk(String apkPath) async {
    installRequests.add(apkPath);
    if (!File(apkPath).existsSync()) {
      return const AppInstallResult(
        AppInstallOutcome.failed,
        reason: '安装包已不存在',
      );
    }
    return installResult;
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    permissionSettingsOpened = true;
    return true;
  }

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
