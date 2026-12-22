import '../value_objects/app_lock_policy.dart';

enum AppLockTimeout {
  immediate(0, 'immediate', '立即锁定'),
  oneMinute(60000, '1m', '1 分钟'),
  fiveMinutes(300000, '5m', '5 分钟'),
  fifteenMinutes(900000, '15m', '15 分钟');

  const AppLockTimeout(this.milliseconds, this.wireName, this.label);

  final int milliseconds;
  final String wireName;
  final String label;

  static AppLockTimeout fromWireName(String value) {
    for (final timeout in values) {
      if (timeout.wireName == value) return timeout;
    }
    throw FormatException('Unknown app lock timeout: $value');
  }
}

enum BiometricAvailability { available, notEnrolled, notSupported }

enum BiometricAuthOutcome {
  authenticated,
  cancelled,
  notAvailable,
  notEnrolled,
  lockout,
  failed,
}

final class AppLockPinCredential {
  AppLockPinCredential({
    required List<int> salt,
    required List<int> derivedKey,
    required this.iterations,
    this.algorithm = AppLockSecurityPolicy.credentialAlgorithm,
  }) : salt = List<int>.unmodifiable(salt),
       derivedKey = List<int>.unmodifiable(derivedKey) {
    if (algorithm != AppLockSecurityPolicy.credentialAlgorithm) {
      throw const FormatException('Unsupported PIN derivation algorithm.');
    }
    if (iterations < AppLockSecurityPolicy.minPbkdf2Iterations) {
      throw const FormatException('PIN derivation iterations are too low.');
    }
    if (this.salt.length != AppLockSecurityPolicy.saltLengthBytes) {
      throw const FormatException('PIN salt must be 16 bytes.');
    }
    if (this.derivedKey.length != AppLockSecurityPolicy.derivedKeyLengthBytes) {
      throw const FormatException('PIN derived key must be 32 bytes.');
    }
  }

  final String algorithm;
  final int iterations;
  final List<int> salt;
  final List<int> derivedKey;

  @override
  bool operator ==(Object other) =>
      other is AppLockPinCredential &&
      algorithm == other.algorithm &&
      iterations == other.iterations &&
      _bytesEqual(salt, other.salt) &&
      _bytesEqual(derivedKey, other.derivedKey);

  @override
  int get hashCode => Object.hash(
    algorithm,
    iterations,
    Object.hashAll(salt),
    Object.hashAll(derivedKey),
  );

  @override
  String toString() =>
      'AppLockPinCredential(algorithm: $algorithm, iterations: $iterations, '
      'saltLength: ${salt.length}, derivedKeyLength: ${derivedKey.length})';
}

const Object _notSupplied = Object();

final class AppLockConfig {
  AppLockConfig({
    required this.enabled,
    required this.credential,
    required this.biometricEnabled,
    required this.autoLockTimeout,
    required this.privacyScreenEnabled,
    required this.keystoreAlias,
    this.failedAttempts = 0,
    this.lockoutUntilMs,
    this.lastObservedAtMs,
  }) {
    _validate();
  }

  factory AppLockConfig.initial() => AppLockConfig(
    enabled: false,
    credential: null,
    biometricEnabled: false,
    autoLockTimeout: AppLockTimeout.immediate,
    privacyScreenEnabled: false,
    keystoreAlias: AppLockSecurityPolicy.defaultKeystoreAlias,
  );

  final bool enabled;
  final AppLockPinCredential? credential;
  final bool biometricEnabled;
  final AppLockTimeout autoLockTimeout;
  final bool privacyScreenEnabled;
  final String keystoreAlias;
  final int failedAttempts;
  final int? lockoutUntilMs;
  final int? lastObservedAtMs;

  AppLockConfig copyWith({
    bool? enabled,
    Object? credential = _notSupplied,
    bool? biometricEnabled,
    AppLockTimeout? autoLockTimeout,
    bool? privacyScreenEnabled,
    String? keystoreAlias,
    int? failedAttempts,
    Object? lockoutUntilMs = _notSupplied,
    Object? lastObservedAtMs = _notSupplied,
  }) => AppLockConfig(
    enabled: enabled ?? this.enabled,
    credential: identical(credential, _notSupplied)
        ? this.credential
        : credential as AppLockPinCredential?,
    biometricEnabled: biometricEnabled ?? this.biometricEnabled,
    autoLockTimeout: autoLockTimeout ?? this.autoLockTimeout,
    privacyScreenEnabled: privacyScreenEnabled ?? this.privacyScreenEnabled,
    keystoreAlias: keystoreAlias ?? this.keystoreAlias,
    failedAttempts: failedAttempts ?? this.failedAttempts,
    lockoutUntilMs: identical(lockoutUntilMs, _notSupplied)
        ? this.lockoutUntilMs
        : lockoutUntilMs as int?,
    lastObservedAtMs: identical(lastObservedAtMs, _notSupplied)
        ? this.lastObservedAtMs
        : lastObservedAtMs as int?,
  );

  void _validate() {
    if (!AppLockSecurityPolicy.isValidKeystoreAlias(keystoreAlias)) {
      throw const FormatException('Invalid app lock keystore alias.');
    }
    if (enabled && credential == null) {
      throw const FormatException('Enabled app lock requires a credential.');
    }
    if (!enabled && credential != null) {
      throw const FormatException(
        'Disabled app lock cannot keep a credential.',
      );
    }
    if (biometricEnabled && !enabled) {
      throw const FormatException(
        'Biometric unlock requires app lock to be enabled.',
      );
    }
    if (failedAttempts < 0) {
      throw const FormatException('Failed PIN attempts cannot be negative.');
    }
    if (lastObservedAtMs != null && lastObservedAtMs! < 0) {
      throw const FormatException('Observed clock watermark is invalid.');
    }
    if (!enabled &&
        (biometricEnabled ||
            failedAttempts != 0 ||
            lockoutUntilMs != null ||
            lastObservedAtMs != null)) {
      throw const FormatException(
        'Disabled app lock cannot retain credential or failure state.',
      );
    }
    if (lockoutUntilMs != null) {
      if (failedAttempts < 5 || lockoutUntilMs! <= 0) {
        throw const FormatException('Invalid PIN lockout state.');
      }
      if (lastObservedAtMs != null && lockoutUntilMs! <= lastObservedAtMs!) {
        throw const FormatException('PIN lockout must end after its start.');
      }
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AppLockConfig &&
      enabled == other.enabled &&
      credential == other.credential &&
      biometricEnabled == other.biometricEnabled &&
      autoLockTimeout == other.autoLockTimeout &&
      privacyScreenEnabled == other.privacyScreenEnabled &&
      keystoreAlias == other.keystoreAlias &&
      failedAttempts == other.failedAttempts &&
      lockoutUntilMs == other.lockoutUntilMs &&
      lastObservedAtMs == other.lastObservedAtMs;

  @override
  int get hashCode => Object.hash(
    enabled,
    credential,
    biometricEnabled,
    autoLockTimeout,
    privacyScreenEnabled,
    keystoreAlias,
    failedAttempts,
    lockoutUntilMs,
    lastObservedAtMs,
  );

  @override
  String toString() =>
      'AppLockConfig(enabled: $enabled, biometricEnabled: $biometricEnabled, '
      'timeout: ${autoLockTimeout.wireName}, '
      'privacyScreenEnabled: $privacyScreenEnabled, '
      'failedAttempts: $failedAttempts, lockoutUntilMs: $lockoutUntilMs, '
      'lastObservedAtMs: $lastObservedAtMs)';
}

bool _bytesEqual(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
