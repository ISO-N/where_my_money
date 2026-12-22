import 'dart:io';

import 'package:where_my_money/domain/entities/app_lock.dart';
import 'package:where_my_money/domain/ports/app_lock_storage.dart';
import 'package:where_my_money/domain/ports/biometric_auth.dart';
import 'package:where_my_money/domain/ports/screen_privacy.dart';
import 'package:where_my_money/domain/value_objects/app_lock_codec.dart';

final class MemoryAppLockStorage implements AppLockStoragePort {
  String? rawPayload;
  AppLockStorageException? readFailure;
  AppLockStorageException? writeFailure;
  AppLockStorageException? clearFailure;
  int writeCount = 0;

  @override
  Future<AppLockConfig?> read() async {
    final failure = readFailure;
    if (failure != null) throw failure;
    final payload = rawPayload;
    if (payload == null) return null;
    try {
      return AppLockConfigCodec.decodeJson(payload);
    } on FormatException catch (error) {
      throw AppLockStorageException(
        AppLockStorageExceptionKind.corrupt,
        'Corrupt test payload.',
        cause: error,
      );
    }
  }

  @override
  Future<void> write(AppLockConfig config) async {
    final failure = writeFailure;
    if (failure != null) throw failure;
    rawPayload = AppLockConfigCodec.encode(config);
    writeCount += 1;
  }

  @override
  Future<void> clear() async {
    final failure = clearFailure;
    if (failure != null) throw failure;
    rawPayload = null;
  }
}

/// Desktop-only plaintext test persistence used to verify restart behavior.
/// Production Android uses Keystore AES-256-GCM through the native channel.
final class FileAppLockStorage implements AppLockStoragePort {
  FileAppLockStorage(this.file);

  final File file;
  AppLockStorageException? readFailure;
  AppLockStorageException? writeFailure;

  @override
  Future<AppLockConfig?> read() async {
    final failure = readFailure;
    if (failure != null) throw failure;
    if (!await file.exists()) return null;
    final payload = await file.readAsString();
    try {
      return AppLockConfigCodec.decodeJson(payload);
    } on FormatException catch (error) {
      throw AppLockStorageException(
        AppLockStorageExceptionKind.corrupt,
        'Corrupt test file payload.',
        cause: error,
      );
    }
  }

  @override
  Future<void> write(AppLockConfig config) async {
    final failure = writeFailure;
    if (failure != null) throw failure;
    await file.parent.create(recursive: true);
    await file.writeAsString(AppLockConfigCodec.encode(config), flush: true);
  }

  @override
  Future<void> clear() async {
    if (await file.exists()) await file.delete();
  }
}

final class FakeBiometricAuth implements BiometricAuthPort {
  BiometricAvailability availabilityValue = BiometricAvailability.available;
  Object? availabilityFailure;
  final List<BiometricAuthOutcome> outcomes = [];
  BiometricAuthOutcome defaultOutcome = BiometricAuthOutcome.authenticated;
  final List<String> reasons = [];
  int availabilityCalls = 0;
  int authenticateCalls = 0;

  @override
  Future<BiometricAvailability> availability() async {
    availabilityCalls += 1;
    final failure = availabilityFailure;
    if (failure != null) throw failure;
    return availabilityValue;
  }

  @override
  Future<BiometricAuthOutcome> authenticate({required String reason}) async {
    authenticateCalls += 1;
    reasons.add(reason);
    if (outcomes.isNotEmpty) return outcomes.removeAt(0);
    return defaultOutcome;
  }
}

final class RecordingScreenPrivacy implements ScreenPrivacyPort {
  final List<bool> calls = [];
  Object? failure;

  @override
  Future<void> setSecureScreen(bool enabled) async {
    final error = failure;
    if (error != null) throw error;
    calls.add(enabled);
  }
}
