import '../entities/app_lock.dart';

enum AppLockStorageExceptionKind { unavailable, io, corrupt, keyInvalidated }

final class AppLockStorageException implements Exception {
  const AppLockStorageException(this.kind, this.message, {this.cause});

  final AppLockStorageExceptionKind kind;
  final String message;
  final Object? cause;

  @override
  String toString() => 'AppLockStorageException($kind): $message';
}

/// Device-local secure storage boundary. Implementations must never expose
/// lock state to SQLite or `.wmmbackup`.
abstract interface class AppLockStoragePort {
  Future<AppLockConfig?> read();
  Future<void> write(AppLockConfig config);
  Future<void> clear();
}
