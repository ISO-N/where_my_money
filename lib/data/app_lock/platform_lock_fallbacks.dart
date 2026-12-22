import '../../domain/entities/app_lock.dart';
import '../../domain/ports/app_lock_storage.dart';
import '../../domain/ports/biometric_auth.dart';
import '../../domain/ports/screen_privacy.dart';

final class UnsupportedAppLockStorage implements AppLockStoragePort {
  const UnsupportedAppLockStorage();

  @override
  Future<AppLockConfig?> read() async => null;

  @override
  Future<void> write(AppLockConfig config) async {
    throw const AppLockStorageException(
      AppLockStorageExceptionKind.unavailable,
      'App lock secure storage is only available on Android.',
    );
  }

  @override
  Future<void> clear() async {
    throw const AppLockStorageException(
      AppLockStorageExceptionKind.unavailable,
      'App lock secure storage is only available on Android.',
    );
  }
}

final class UnsupportedBiometricAuth implements BiometricAuthPort {
  const UnsupportedBiometricAuth();

  @override
  Future<BiometricAvailability> availability() async =>
      BiometricAvailability.notSupported;

  @override
  Future<BiometricAuthOutcome> authenticate({required String reason}) async =>
      BiometricAuthOutcome.notAvailable;
}

final class NoopScreenPrivacy implements ScreenPrivacyPort {
  const NoopScreenPrivacy();

  @override
  Future<void> setSecureScreen(bool enabled) async {}
}
