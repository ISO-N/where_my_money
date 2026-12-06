import 'dart:io';

import 'package:flutter/services.dart';

/// Platform services the ledger needs from Android.
abstract interface class LedgerPlatform {
  /// Application private directory excluded from automatic backups.
  Future<String> privateRootPath();

  /// Current system IANA time zone identifier.
  Future<String> systemTimeZoneId();
}

/// Android implementation backed by a Kotlin `MethodChannel`.
class MethodChannelLedgerPlatform implements LedgerPlatform {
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
/// zone.
class UnavailableLedgerPlatform implements LedgerPlatform {
  const UnavailableLedgerPlatform();

  @override
  Future<String> privateRootPath() async {
    throw StateError('当前运行环境没有可用的应用私有存储目录');
  }

  @override
  Future<String> systemTimeZoneId() async => 'UTC';
}
