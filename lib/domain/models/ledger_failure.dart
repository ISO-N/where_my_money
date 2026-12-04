/// Stable failure codes surfaced to the UI.
enum LedgerFailureKind {
  /// User input violated a rule; [LedgerFailure.fieldErrors] may be populated.
  validation,

  /// A referenced row disappeared or was never committed.
  notFound,

  /// Deleting would leave dangling references.
  referenceInUse,

  /// The ledger file was created by a newer application version.
  versionTooNew,

  /// The storage layer failed (I/O, SQLite, migration).
  storage,

  /// The ledger could not be opened at all.
  unavailable,
}

/// Domain level failure shared by repositories and view models.
class LedgerFailure implements Exception {
  LedgerFailure(
    this.kind,
    this.message, {
    this.fieldErrors = const <String, String>{},
    this.blockingItems = const <String>[],
    this.cause,
  });

  factory LedgerFailure.validation(
    String message, {
    Map<String, String> fieldErrors = const <String, String>{},
  }) => LedgerFailure(
    LedgerFailureKind.validation,
    message,
    fieldErrors: fieldErrors,
  );

  factory LedgerFailure.notFound(String message) =>
      LedgerFailure(LedgerFailureKind.notFound, message);

  factory LedgerFailure.referenceInUse(
    String message, {
    List<String> blockingItems = const <String>[],
  }) => LedgerFailure(
    LedgerFailureKind.referenceInUse,
    message,
    blockingItems: blockingItems,
  );

  factory LedgerFailure.storage(String message, {Object? cause}) =>
      LedgerFailure(LedgerFailureKind.storage, message, cause: cause);

  final LedgerFailureKind kind;
  final String message;
  final Map<String, String> fieldErrors;
  final List<String> blockingItems;
  final Object? cause;

  @override
  String toString() => 'LedgerFailure($kind): $message';
}
