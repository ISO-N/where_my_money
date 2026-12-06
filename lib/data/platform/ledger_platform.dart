import 'dart:io';

import 'package:flutter/services.dart';

import '../../domain/models/app_update.dart';

/// Platform services the ledger needs from Android.
abstract interface class LedgerPlatform {
  /// Application private directory excluded from automatic backups.
  Future<String> privateRootPath();

  /// Current system IANA time zone identifier.
  Future<String> systemTimeZoneId();
}

/// Message shown when the running build cannot check or install updates.
const String kUpdateUnsupportedMessage = '当前运行环境不支持应用内更新';

/// Thrown by a platform that cannot check, download or install updates.
///
/// Desktop runs and widget tests have no installer, so the update page turns
/// this into a plain "not supported here" state instead of a failure.
class UpdatePlatformUnavailable implements Exception {
  const UpdatePlatformUnavailable();

  @override
  String toString() => kUpdateUnsupportedMessage;
}

/// Platform services the update page needs.
///
/// Kept separate from [LedgerPlatform] on purpose: the ledger seam answers
/// "where do I store the ledger and which zone is the device in", while these
/// calls only exist so a downloaded APK can be identified, stored and handed to
/// the system installer. Sharing one channel does not require sharing one
/// interface.
abstract interface class AppUpdatePlatform {
  /// Absolute path of the app private files directory.
  ///
  /// Update downloads live here rather than in the ledger's no-backup
  /// directory because `FileProvider` cannot share the no-backup root.
  Future<String> appFilesPath();

  /// CPU ABIs of the device, most preferred first.
  Future<List<String>> supportedAbis();

  /// Package name and version of the running install.
  Future<AppInstallInfo> installInfo();

  /// Hands [apkPath] to the system installer.
  Future<AppInstallResult> installApk(String apkPath);

  /// Opens the per app "install unknown apps" settings screen.
  Future<bool> openInstallPermissionSettings();
}

/// Android implementation backed by a Kotlin `MethodChannel`.
class MethodChannelLedgerPlatform implements LedgerPlatform, AppUpdatePlatform {
  MethodChannelLedgerPlatform({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('where_my_money/platform');

  final MethodChannel _channel;

  @override
  Future<String> privateRootPath() async {
    try {
      final path = await _channel.invokeMethod<String>('getNoBackupFilesDir');
      if (path != null && path.isNotEmpty) {
        return path;
      }
    } on MissingPluginException {
      // Fall through to the desktop/test fallback below.
    } on PlatformException {
      // Fall through as well: the UI reports a storage failure if the
      // directory really is unavailable.
    }
    return _fallbackRootPath();
  }

  @override
  Future<String> systemTimeZoneId() async {
    try {
      final zone = await _channel.invokeMethod<String>('getSystemTimeZone');
      if (zone != null && zone.isNotEmpty) {
        return zone;
      }
    } on MissingPluginException {
      // Fall through.
    } on PlatformException {
      // Fall through.
    }
    return 'UTC';
  }

  @override
  Future<String> appFilesPath() async {
    try {
      final path = await _channel.invokeMethod<String>('getAppFilesDir');
      if (path != null && path.isNotEmpty) {
        return path;
      }
    } on MissingPluginException {
      // Fall through: desktop runs keep working, they only cannot install.
    } on PlatformException {
      // Fall through as well.
    }
    return _fallbackRootPath();
  }

  @override
  Future<List<String>> supportedAbis() async {
    try {
      final abis = await _channel.invokeListMethod<String>('getSupportedAbis');
      if (abis != null && abis.isNotEmpty) {
        return <String>[...abis];
      }
    } on MissingPluginException {
      throw const UpdatePlatformUnavailable();
    } on PlatformException {
      throw const UpdatePlatformUnavailable();
    }
    throw const UpdatePlatformUnavailable();
  }

  @override
  Future<AppInstallInfo> installInfo() async {
    Map<String, Object?>? info;
    try {
      info = await _channel.invokeMapMethod<String, Object?>('getPackageInfo');
    } on MissingPluginException {
      throw const UpdatePlatformUnavailable();
    } on PlatformException {
      throw const UpdatePlatformUnavailable();
    }
    final packageName = info?['packageName'];
    final versionName = info?['versionName'];
    if (packageName is! String || versionName is! String) {
      throw const UpdatePlatformUnavailable();
    }
    final versionCode = info?['versionCode'];
    return AppInstallInfo(
      packageName: packageName,
      versionName: versionName,
      versionCode: versionCode is num ? versionCode.toInt() : 0,
    );
  }

  @override
  Future<AppInstallResult> installApk(String apkPath) async {
    try {
      final raw = await _channel.invokeMethod<String>(
        'installApk',
        <String, Object>{'path': apkPath},
      );
      return _parseInstallResult(raw);
    } on MissingPluginException {
      throw const UpdatePlatformUnavailable();
    } on PlatformException {
      throw const UpdatePlatformUnavailable();
    }
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openInstallPermissionSettings',
      );
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Maps the Kotlin `started` / `needsPermission` / `failed:<reason>` reply.
  static AppInstallResult _parseInstallResult(String? raw) {
    if (raw == 'started') {
      return const AppInstallResult(AppInstallOutcome.started);
    }
    if (raw == 'needsPermission') {
      return const AppInstallResult(AppInstallOutcome.needsPermission);
    }
    final reason = raw != null && raw.startsWith('failed:')
        ? raw.substring('failed:'.length)
        : raw ?? '';
    return AppInstallResult(
      AppInstallOutcome.failed,
      reason: reason.isEmpty ? null : reason,
    );
  }

  /// Used by desktop runs and tests where the Android channel is absent.
  static String _fallbackRootPath() {
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return '$home/.where_my_money';
    }
    return '${Directory.systemTemp.path}/where_my_money';
  }
}

/// Platform used when no Android host or test root is available.
///
/// Media operations fail with a storage error instead of writing somewhere
/// unexpected; the ledger itself still opens because it only needs the time
/// zone. The update calls all report an unsupported environment.
class UnavailableLedgerPlatform implements LedgerPlatform, AppUpdatePlatform {
  const UnavailableLedgerPlatform();

  @override
  Future<String> privateRootPath() async {
    throw StateError('当前运行环境没有可用的应用私有存储目录');
  }

  @override
  Future<String> systemTimeZoneId() async => 'UTC';

  @override
  Future<String> appFilesPath() async {
    throw const UpdatePlatformUnavailable();
  }

  @override
  Future<List<String>> supportedAbis() async {
    throw const UpdatePlatformUnavailable();
  }

  @override
  Future<AppInstallInfo> installInfo() async {
    throw const UpdatePlatformUnavailable();
  }

  @override
  Future<AppInstallResult> installApk(String apkPath) async {
    throw const UpdatePlatformUnavailable();
  }

  @override
  Future<bool> openInstallPermissionSettings() async => false;
}
