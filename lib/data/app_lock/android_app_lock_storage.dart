import 'package:flutter/services.dart';

import '../../domain/entities/app_lock.dart';
import '../../domain/ports/app_lock_storage.dart';
import '../../domain/value_objects/app_lock_codec.dart';

final class AndroidAppLockStorage implements AppLockStoragePort {
  AndroidAppLockStorage({
    this.channel = const MethodChannel('where_my_money/app_lock'),
  });

  static const int _maxPayloadLength = 64 * 1024;

  final MethodChannel channel;

  @override
  Future<AppLockConfig?> read() async {
    final raw = await _readRaw();
    if (raw == null) return null;
    if (raw.length > _maxPayloadLength) {
      throw const AppLockStorageException(
        AppLockStorageExceptionKind.corrupt,
        'Encrypted app lock payload is unexpectedly large.',
      );
    }
    try {
      return AppLockConfigCodec.decodeJson(raw);
    } on FormatException catch (error) {
      throw AppLockStorageException(
        AppLockStorageExceptionKind.corrupt,
        'Decrypted app lock config is invalid.',
        cause: error,
      );
    }
  }

  @override
  Future<void> write(AppLockConfig config) async {
    final payload = AppLockConfigCodec.encode(config);
    if (payload.length > _maxPayloadLength) {
      throw const AppLockStorageException(
        AppLockStorageExceptionKind.io,
        'App lock config exceeds the secure payload limit.',
      );
    }
    try {
      await channel.invokeMethod<void>('writeConfig', {'payload': payload});
    } on MissingPluginException catch (error) {
      throw AppLockStorageException(
        AppLockStorageExceptionKind.unavailable,
        'Android app lock channel is unavailable.',
        cause: error,
      );
    } on PlatformException catch (error) {
      throw _mapPlatformFailure(error);
    }
  }

  @override
  Future<void> clear() async {
    try {
      await channel.invokeMethod<void>('deleteConfig');
    } on MissingPluginException catch (error) {
      throw AppLockStorageException(
        AppLockStorageExceptionKind.unavailable,
        'Android app lock channel is unavailable.',
        cause: error,
      );
    } on PlatformException catch (error) {
      throw _mapPlatformFailure(error);
    }
  }

  Future<String?> _readRaw() async {
    try {
      return await channel.invokeMethod<String>('readConfig');
    } on MissingPluginException catch (error) {
      throw AppLockStorageException(
        AppLockStorageExceptionKind.unavailable,
        'Android app lock channel is unavailable.',
        cause: error,
      );
    } on PlatformException catch (error) {
      throw _mapPlatformFailure(error);
    }
  }

  AppLockStorageException _mapPlatformFailure(PlatformException error) =>
      switch (error.code) {
        'keystore_key_invalidated' => AppLockStorageException(
          AppLockStorageExceptionKind.keyInvalidated,
          error.message ?? 'Android Keystore key was invalidated.',
          cause: error,
        ),
        'keystore_corrupt' => AppLockStorageException(
          AppLockStorageExceptionKind.corrupt,
          error.message ?? 'Encrypted app lock storage is corrupt.',
          cause: error,
        ),
        'keystore_unavailable' || 'unavailable' => AppLockStorageException(
          AppLockStorageExceptionKind.unavailable,
          error.message ?? 'Android Keystore is unavailable.',
          cause: error,
        ),
        _ => AppLockStorageException(
          AppLockStorageExceptionKind.io,
          error.message ?? 'Android app lock storage failed.',
          cause: error,
        ),
      };
}
