/// Raised when the ledger file was created by a newer application version.
class LedgerVersionTooNewException implements Exception {
  const LedgerVersionTooNewException({
    required this.fileVersion,
    required this.supportedVersion,
  });

  final int fileVersion;
  final int supportedVersion;

  @override
  String toString() =>
      'LedgerVersionTooNewException(file: $fileVersion, '
      'supported: $supportedVersion)';
}

/// Raised when a migration leaves foreign key violations behind.
class LedgerIntegrityException implements Exception {
  const LedgerIntegrityException(this.violations);

  final int violations;

  @override
  String toString() => 'LedgerIntegrityException($violations violations)';
}
