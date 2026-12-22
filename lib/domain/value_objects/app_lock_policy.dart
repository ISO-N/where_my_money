/// Security constants and deterministic thresholds for the local app lock.
abstract final class AppLockSecurityPolicy {
  static const int pinLength = 6;
  static const int minPbkdf2Iterations = 100000;
  static const int saltLengthBytes = 16;
  static const int derivedKeyLengthBytes = 32;
  static const String credentialAlgorithm =
      'PBKDF2-'
      'HMAC-SHA256';
  static const String defaultKeystoreAlias = 'where_my_money_app_lock_v1';
  static const int externalPickerGraceMs = 5 * 60 * 1000;

  static bool isValidPin(String value) {
    if (value.length != pinLength) return false;
    for (final codeUnit in value.codeUnits) {
      if (codeUnit < 0x30 || codeUnit > 0x39) return false;
    }
    return true;
  }

  static int? cooldownSecondsForFailures(int failedAttempts) {
    if (failedAttempts >= 10) return 300;
    if (failedAttempts >= 8) return 120;
    if (failedAttempts >= 5) return 30;
    return null;
  }

  static bool isValidKeystoreAlias(String alias) {
    if (alias.isEmpty || alias.length > 128) return false;
    return RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(alias);
  }
}
