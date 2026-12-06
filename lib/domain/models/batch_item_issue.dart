/// Why one item of a batch could not be applied.
///
/// The kind is stable and lets the UI pick the right presentation without
/// parsing [message]; field errors reuse the single transaction form keys so a
/// pending item can show them inline.
enum BatchIssueKind {
  /// One field of the pending item or action parameter is invalid.
  validation,

  /// A referenced row disappeared or was never committed.
  notFound,

  /// A selected reference exists but is hidden, so it cannot be used as a new
  /// reference.
  unavailableReference,

  /// The action does not apply to this transaction kind.
  unsupportedKind,

  /// The action parameter is currency incompatible with the saved row.
  currencyMismatch,

  /// An earlier item in the same batch must be fixed before this adjustment
  /// difference can be computed.
  blockedByEarlierItem,
}

/// One locatable problem inside a batch.
///
/// Exactly one of [itemKey] (pending insert item) and [transactionId] (history
/// action) identifies the target; a batch wide failure leaves both null and the
/// UI shows the message against the whole batch.
class BatchItemIssue {
  const BatchItemIssue({
    required this.kind,
    required this.message,
    this.itemKey,
    this.transactionId,
    this.fieldErrors = const <String, String>{},
  });

  factory BatchItemIssue.validation({
    required String message,
    String? itemKey,
    int? transactionId,
    Map<String, String> fieldErrors = const <String, String>{},
  }) => BatchItemIssue(
    kind: BatchIssueKind.validation,
    message: message,
    itemKey: itemKey,
    transactionId: transactionId,
    fieldErrors: fieldErrors,
  );

  factory BatchItemIssue.notFound({
    required String message,
    String? itemKey,
    int? transactionId,
    Map<String, String> fieldErrors = const <String, String>{},
  }) => BatchItemIssue(
    kind: BatchIssueKind.notFound,
    message: message,
    itemKey: itemKey,
    transactionId: transactionId,
    fieldErrors: fieldErrors,
  );

  final BatchIssueKind kind;
  final String message;

  /// Stable identity of the pending item, unchanged by list reordering.
  final String? itemKey;

  /// Committed transaction id for history batch actions.
  final int? transactionId;

  final Map<String, String> fieldErrors;

  bool get belongsToPendingItem => itemKey != null;

  bool get belongsToTransaction => transactionId != null;
}
