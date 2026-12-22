import 'package:flutter/services.dart';

import '../../domain/entities/app_lock.dart';
import '../../domain/ports/biometric_auth.dart';

final class AndroidBiometricAuth implements BiometricAuthPort {
  AndroidBiometricAuth({
    this.channel = const MethodChannel('where_my_money/app_lock'),
  });

  final MethodChannel channel;

  @override
  Future<BiometricAvailability> availability() async {
    try {
      final value = await channel.invokeMethod<String>('biometricAvailability');
      return switch (value) {
        'available' => BiometricAvailability.available,
        'notEnrolled' => BiometricAvailability.notEnrolled,
        _ => BiometricAvailability.notSupported,
      };
    } on MissingPluginException {
      return BiometricAvailability.notSupported;
    } on PlatformException {
      return BiometricAvailability.notSupported;
    }
  }

  @override
  Future<BiometricAuthOutcome> authenticate({required String reason}) async {
    try {
      final response = await channel.invokeMapMethod<String, Object?>(
        'authenticate',
        {
          'title': '生物识别验证',
          'subtitle': reason,
          'negativeButtonText': '使用 PIN 码',
        },
      );
      return switch (response?['status']) {
        'authenticated' => BiometricAuthOutcome.authenticated,
        'cancelled' => BiometricAuthOutcome.cancelled,
        'notAvailable' => BiometricAuthOutcome.notAvailable,
        'notEnrolled' => BiometricAuthOutcome.notEnrolled,
        'lockout' => BiometricAuthOutcome.lockout,
        _ => BiometricAuthOutcome.failed,
      };
    } on MissingPluginException {
      return BiometricAuthOutcome.notAvailable;
    } on PlatformException catch (error) {
      return switch (error.code) {
        'unavailable' => BiometricAuthOutcome.notAvailable,
        'not_enrolled' => BiometricAuthOutcome.notEnrolled,
        'lockout' => BiometricAuthOutcome.lockout,
        _ => BiometricAuthOutcome.failed,
      };
    }
  }
}
