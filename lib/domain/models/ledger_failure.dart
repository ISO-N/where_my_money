import 'batch_item_issue.dart';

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
    this.batchIssues = const <BatchItemIssue>[],
    this.cause,
  });

  factory LedgerFailure.validation(
    String message, {
    Map<String, String> fieldErrors = const <String, String>{},
    List<BatchItemIssue> batchIssues = const <BatchItemIssue>[],
  }) => LedgerFailure(
    LedgerFailureKind.validation,
    message,
    fieldErrors: fieldErrors,
    batchIssues: batchIssues,
  );

  /// A whole batch (insert or history action) failed preflight.
  ///
  /// [issues] locate every problem independently so the UI can mark each
  /// pending item or selected row instead of showing one opaque message.
  factory LedgerFailure.batch(
    String message, {
    List<BatchItemIssue> issues = const <BatchItemIssue>[],
  }) => LedgerFailure(
    LedgerFailureKind.validation,
    message,
    batchIssues: issues,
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

  /// Per item problems of a rejected batch, empty for single transaction
  /// failures.
  final List<BatchItemIssue> batchIssues;
  final Object? cause;

  @override
  String toString() => 'LedgerFailure($kind): $message';
}
