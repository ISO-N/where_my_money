import 'dart:convert';

import '../entities/app_lock.dart';
import 'app_lock_policy.dart';

abstract final class AppLockConfigCodec {
  static const int schemaVersion = 1;

  static const _configKeys = {
    'schemaVersion',
    'enabled',
    'credential',
    'biometricEnabled',
    'autoLockTimeout',
    'privacyScreenEnabled',
    'keystoreAlias',
    'failedAttempts',
    'lockoutUntilMs',
    'lastObservedAtMs',
  };

  static const _credentialKeys = {
    'algorithm',
    'iterations',
    'saltBase64',
    'derivedKeyBase64',
  };

  static String encode(AppLockConfig config) => jsonEncode({
    'schemaVersion': schemaVersion,
    'enabled': config.enabled,
    'credential': config.credential == null
        ? null
        : {
            'algorithm': config.credential!.algorithm,
            'iterations': config.credential!.iterations,
            'saltBase64': base64Encode(config.credential!.salt),
            'derivedKeyBase64': base64Encode(config.credential!.derivedKey),
          },
    'biometricEnabled': config.biometricEnabled,
    'autoLockTimeout': config.autoLockTimeout.wireName,
    'privacyScreenEnabled': config.privacyScreenEnabled,
    'keystoreAlias': config.keystoreAlias,
    'failedAttempts': config.failedAttempts,
    'lockoutUntilMs': config.lockoutUntilMs,
    'lastObservedAtMs': config.lastObservedAtMs,
  });

  static AppLockConfig decodeJson(String text) => decode(jsonDecode(text));

  static AppLockConfig decode(Object? value) {
    final object = _object(value, _configKeys);
    if (object['schemaVersion'] != schemaVersion ||
        object['schemaVersion'] is! int) {
      throw const FormatException('Unsupported app lock schema version.');
    }
    final enabled = _bool(object, 'enabled');
    final credentialValue = object['credential'];
    final credential = credentialValue == null
        ? null
        : _credential(credentialValue);
    final biometricEnabled = _bool(object, 'biometricEnabled');
    final timeout = object['autoLockTimeout'];
    if (timeout is! String) {
      throw const FormatException('Invalid app lock timeout.');
    }
    final privacyScreenEnabled = _bool(object, 'privacyScreenEnabled');
    final alias = object['keystoreAlias'];
    if (alias is! String ||
        alias != AppLockSecurityPolicy.defaultKeystoreAlias) {
      throw const FormatException('Unsupported app lock keystore alias.');
    }
    final failedAttempts = _int(object, 'failedAttempts');
    final lockoutUntilMs = _nullableInt(object, 'lockoutUntilMs');
    final lastObservedAtMs = _nullableInt(object, 'lastObservedAtMs');
    if (!enabled &&
        !_isInitialDisabledState(
          credential: credential,
          biometricEnabled: biometricEnabled,
          failedAttempts: failedAttempts,
          lockoutUntilMs: lockoutUntilMs,
          lastObservedAtMs: lastObservedAtMs,
        )) {
      throw const FormatException(
        'Disabled app lock cannot retain credential or failure state.',
      );
    }
    return AppLockConfig(
      enabled: enabled,
      credential: credential,
      biometricEnabled: biometricEnabled,
      autoLockTimeout: AppLockTimeout.fromWireName(timeout),
      privacyScreenEnabled: privacyScreenEnabled,
      keystoreAlias: alias,
      failedAttempts: failedAttempts,
      lockoutUntilMs: lockoutUntilMs,
      lastObservedAtMs: lastObservedAtMs,
    );
  }

  static bool _isInitialDisabledState({
    required AppLockPinCredential? credential,
    required bool biometricEnabled,
    required int failedAttempts,
    required int? lockoutUntilMs,
    required int? lastObservedAtMs,
  }) =>
      credential == null &&
      !biometricEnabled &&
      failedAttempts == 0 &&
      lockoutUntilMs == null &&
      lastObservedAtMs == null;

  static AppLockPinCredential _credential(Object? value) {
    final object = _object(value, _credentialKeys);
    final algorithm = object['algorithm'];
    if (algorithm is! String) {
      throw const FormatException('Invalid PIN derivation algorithm.');
    }
    final iterations = _int(object, 'iterations');
    final salt = _base64(object, 'saltBase64');
    final derivedKey = _base64(object, 'derivedKeyBase64');
    return AppLockPinCredential(
      algorithm: algorithm,
      iterations: iterations,
      salt: salt,
      derivedKey: derivedKey,
    );
  }

  static Map<String, Object?> _object(Object? value, Set<String> expectedKeys) {
    if (value is! Map) {
      throw const FormatException('App lock config must be a JSON object.');
    }
    final keys = value.keys.whereType<String>().toSet();
    if (keys.length != value.length ||
        keys.length != expectedKeys.length ||
        !keys.containsAll(expectedKeys)) {
      throw const FormatException('App lock config has unexpected fields.');
    }
    return {for (final key in expectedKeys) key: value[key]};
  }

  static bool _bool(Map<String, Object?> object, String key) {
    final value = object[key];
    if (value is! bool) {
      throw FormatException('App lock field $key must be a boolean.');
    }
    return value;
  }

  static int _int(Map<String, Object?> object, String key) {
    final value = object[key];
    if (value is! int) {
      throw FormatException('App lock field $key must be an integer.');
    }
    return value;
  }

  static int? _nullableInt(Map<String, Object?> object, String key) {
    final value = object[key];
    if (value == null) return null;
    if (value is! int) {
      throw FormatException('App lock field $key must be an integer or null.');
    }
    return value;
  }

  static List<int> _base64(Map<String, Object?> object, String key) {
    final value = object[key];
    if (value is! String) {
      throw FormatException('App lock field $key must be base64 text.');
    }
    try {
      final bytes = base64Decode(value);
      if (base64Encode(bytes) != value) {
        throw const FormatException('Non-canonical base64 app lock field.');
      }
      return bytes;
    } on FormatException {
      rethrow;
    }
  }
}
