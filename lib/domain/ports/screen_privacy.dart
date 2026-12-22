final class ScreenPrivacyException implements Exception {
  const ScreenPrivacyException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'ScreenPrivacyException: $message';
}

abstract interface class ScreenPrivacyPort {
  Future<void> setSecureScreen(bool enabled);
}
