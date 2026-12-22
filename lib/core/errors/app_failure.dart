/// Structured failures shared by pure Dart code and infrastructure adapters.
sealed class AppFailure implements Exception {
  const AppFailure(this.code, this.message, {this.field, this.cause});

  final String code;
  final String message;
  final String? field;
  final Object? cause;

  @override
  String toString() => '$runtimeType($code): $message';
}

// The architecture's service contracts use this domain-specific name.
typedef LedgerFailure = AppFailure;

final class ValidationFailure extends AppFailure {
  const ValidationFailure(String message, {super.field})
    : super('validation', message);
}

final class ReferenceNotFound extends AppFailure {
  const ReferenceNotFound(String message, {super.field})
    : super('reference_not_found', message);
}

final class ReferenceDeleted extends AppFailure {
  const ReferenceDeleted(String message, {super.field})
    : super('reference_deleted', message);
}

final class ReferenceInUse extends AppFailure {
  const ReferenceInUse(String message, {super.field})
    : super('reference_in_use', message);
}

final class InvalidCategory extends AppFailure {
  const InvalidCategory(String message) : super('invalid_category', message);
}

final class InvalidOpeningBoundary extends AppFailure {
  const InvalidOpeningBoundary(String message)
    : super('invalid_opening_boundary', message);
}

final class SameAccountTransfer extends AppFailure {
  const SameAccountTransfer(String message)
    : super('same_account_transfer', message);
}

final class CurrencyMismatch extends AppFailure {
  const CurrencyMismatch(String message) : super('currency_mismatch', message);
}

final class AmountOverflow extends AppFailure {
  const AmountOverflow(String message, {super.field})
    : super('amount_overflow', message);
}

final class BalanceOverflow extends AppFailure {
  const BalanceOverflow(String message) : super('balance_overflow', message);
}

final class RevisionConflict extends AppFailure {
  const RevisionConflict(String message) : super('revision_conflict', message);
}

final class TransactionEditScopeRestricted extends AppFailure {
  const TransactionEditScopeRestricted(String message, {super.field})
    : super('transaction_edit_scope_restricted', message);
}

final class IdempotencyConflict extends AppFailure {
  const IdempotencyConflict(String message)
    : super('idempotency_conflict', message);
}

final class IntegrityFailure extends AppFailure {
  const IntegrityFailure(String message, {super.cause})
    : super('integrity', message);
}

final class BackupIncompatible extends AppFailure {
  const BackupIncompatible(String message, {super.cause})
    : super('backup_incompatible', message);
}

final class RestoreTargetNotEmpty extends AppFailure {
  const RestoreTargetNotEmpty(String message)
    : super('restore_target_not_empty', message);
}

final class ImportEncodingFailure extends AppFailure {
  const ImportEncodingFailure(
    String message, {
    super.cause,
    this.canRetryWithAnotherEncoding = false,
  }) : super('import_encoding', message, field: 'encoding');

  final bool canRetryWithAnotherEncoding;
}

final class ImportEncodingSelectionRequired extends AppFailure {
  const ImportEncodingSelectionRequired(String message, {super.cause})
    : super('import_encoding_selection_required', message, field: 'encoding');
}

final class ImportLimitExceeded extends AppFailure {
  const ImportLimitExceeded(String message, {super.field})
    : super('import_limit_exceeded', message);
}

final class ImportFormatFailure extends AppFailure {
  const ImportFormatFailure(String message, {super.field, super.cause})
    : super('import_format', message);
}

final class ImportPreviewStale extends AppFailure {
  const ImportPreviewStale(String message)
    : super('import_preview_stale', message);
}

final class ImportRevertBlocked extends AppFailure {
  const ImportRevertBlocked(String message, {super.field})
    : super('import_revert_blocked', message);
}

final class StorageFailure extends AppFailure {
  const StorageFailure(String message, {super.cause})
    : super('storage', message);
}

enum AppLockFailureKind {
  invalidPinFormat,
  pinConfirmationMismatch,
  wrongPin,
  pinLocked,
  alreadyEnabled,
  notEnabled,
  biometricUnavailable,
  biometricNotEnrolled,
  biometricDisabled,
  biometricCancelled,
  biometricFailed,
  biometricLocked,
  storageUnavailable,
  storageCorrupt,
  keyInvalidated,
  screenPrivacyFailed,
  busy,
}

final class AppLockFailure extends AppFailure {
  const AppLockFailure(
    this.kind,
    String message, {
    this.failedAttempts,
    this.waitSeconds,
    super.cause,
  }) : super('app_lock', message);

  final AppLockFailureKind kind;
  final int? failedAttempts;
  final int? waitSeconds;
}
