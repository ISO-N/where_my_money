import '../entities/app_lock.dart';

abstract interface class BiometricAuthPort {
  Future<BiometricAvailability> availability();

  Future<BiometricAuthOutcome> authenticate({required String reason});
}
