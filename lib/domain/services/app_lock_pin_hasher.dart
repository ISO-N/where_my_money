import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../core/errors/app_failure.dart';
import '../entities/app_lock.dart';
import '../value_objects/app_lock_policy.dart';

final class AppLockPinHasher {
  AppLockPinHasher({Random? secureRandom})
    : _random = secureRandom ?? Random.secure();

  final Random _random;

  AppLockPinCredential createCredential(String pin) {
    if (!AppLockSecurityPolicy.isValidPin(pin)) {
      throw const AppLockFailure(
        AppLockFailureKind.invalidPinFormat,
        'PIN must contain exactly six ASCII digits.',
      );
    }
    final salt = List<int>.generate(
      AppLockSecurityPolicy.saltLengthBytes,
      (_) => _random.nextInt(256),
      growable: false,
    );
    final derivedKey = deriveKey(
      pin: pin,
      salt: salt,
      iterations: AppLockSecurityPolicy.minPbkdf2Iterations,
    );
    return AppLockPinCredential(
      salt: salt,
      derivedKey: derivedKey,
      iterations: AppLockSecurityPolicy.minPbkdf2Iterations,
    );
  }

  bool verifyPin(String pin, AppLockPinCredential credential) {
    if (!AppLockSecurityPolicy.isValidPin(pin)) return false;
    final derived = deriveKey(
      pin: pin,
      salt: credential.salt,
      iterations: credential.iterations,
    );
    return constantTimeBytesEqual(derived, credential.derivedKey);
  }

  static Uint8List deriveKey({
    required String pin,
    required List<int> salt,
    required int iterations,
  }) {
    if (!AppLockSecurityPolicy.isValidPin(pin)) {
      throw const FormatException('PIN must contain six ASCII digits.');
    }
    if (iterations < AppLockSecurityPolicy.minPbkdf2Iterations) {
      throw const FormatException('PBKDF2 iteration count is below policy.');
    }
    if (salt.length != AppLockSecurityPolicy.saltLengthBytes) {
      throw const FormatException('PBKDF2 salt must be 16 bytes.');
    }
    final password = utf8.encode(pin);
    final hmac = Hmac(sha256, password);
    final blockInput = Uint8List(salt.length + 4)
      ..setRange(0, salt.length, salt)
      ..[salt.length + 3] = 1;
    var block = hmac.convert(blockInput).bytes;
    final result = Uint8List.fromList(block);
    for (var iteration = 1; iteration < iterations; iteration++) {
      block = hmac.convert(block).bytes;
      for (var index = 0; index < result.length; index++) {
        result[index] ^= block[index];
      }
    }
    return result;
  }

  static bool constantTimeBytesEqual(List<int> left, List<int> right) {
    var difference = left.length ^ right.length;
    final length = left.length > right.length ? left.length : right.length;
    for (var index = 0; index < length; index++) {
      final a = index < left.length ? left[index] : 0;
      final b = index < right.length ? right[index] : 0;
      difference |= a ^ b;
    }
    return difference == 0;
  }
}
