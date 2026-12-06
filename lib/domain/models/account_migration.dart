import 'transaction_kind.dart';

/// Why one row blocks an account migration.
enum MigrationConflictKind {
  /// The row would become a transfer from the target account to itself.
  selfTransfer,

  /// The row references an account that no longer exists.
  missingAccount,

  /// The row is not a valid transfer anymore (only one side present).
  invalidRow,
}

/// One row that prevents migrating the whole account.
class MigrationConflict {
  const MigrationConflict({
    required this.transactionId,
    required this.kind,
    required this.occurredAtMs,
    required this.localDate,
    required this.transactionKind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.message,
  });

  final int transactionId;
  final MigrationConflictKind kind;
  final int occurredAtMs;
  final String localDate;
  final TransactionKind transactionKind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final String message;

  /// Compact label for the conflict list.
  String get label => '#$transactionId $localDate $message';
}

/// One funding account as an endpoint of a migration.
class MigrationAccountSnapshot {
  const MigrationAccountSnapshot({
    required this.accountId,
    required this.name,
    required this.currencyCode,
    required this.currencyMinorDigits,
    required this.balanceMinor,
    required this.ledgerRevision,
    required this.hidden,
    required this.groupHidden,
  });

  final int accountId;
  final String name;
  final String currencyCode;
  final int currencyMinorDigits;
  final BigInt balanceMinor;

  /// Version of the account's transactions inside the preview snapshot.
  final int ledgerRevision;

  final bool hidden;
  final bool groupHidden;

  bool get effectivelyHidden => hidden || groupHidden;
}

/// Immutable preview of moving every transaction of one account into another.
class AccountMigrationPreview {
  AccountMigrationPreview({
    required this.source,
    required this.target,
    required List<int> transactionIds,
    required List<MigrationConflict> conflicts,
    required this.targetInvalidReason,
  }) : transactionIds = List<int>.unmodifiable(transactionIds),
       conflicts = List<MigrationConflict>.unmodifiable(conflicts),
       transactionIdSet = Set<int>.unmodifiable(transactionIds);

  final MigrationAccountSnapshot source;
  final MigrationAccountSnapshot target;

  /// Every transaction touching the source on either side, deduplicated and
  /// ordered by `(occurredAtMs, id)`.
  final List<int> transactionIds;

  /// Same ids as an unmodifiable set for O(1) lookups.
  final Set<int> transactionIdSet;

  /// All conflicts, never a truncated sample.
  final List<MigrationConflict> conflicts;

  /// Account level problem with the selected target, null when usable.
  final String? targetInvalidReason;

  int get transactionCount => transactionIds.length;

  bool get hasTransactions => transactionIds.isNotEmpty;

  bool get hasConflicts => conflicts.isNotEmpty;

  bool get currencyMatches =>
      source.currencyCode == target.currencyCode &&
      source.currencyMinorDigits == target.currencyMinorDigits;

  bool get sameAccount => source.accountId == target.accountId;

  /// Whether the user may confirm this preview right now.
  bool get canCommit =>
      targetInvalidReason == null &&
      !sameAccount &&
      currencyMatches &&
      hasTransactions &&
      !hasConflicts;

  /// Why committing is currently disabled, null when it is possible.
  String? get blockingReason {
    if (targetInvalidReason != null) {
      return targetInvalidReason;
    }
    if (sameAccount) {
      return '不能迁移到同一个账户';
    }
    if (!currencyMatches) {
      return '目标账户币种与来源账户不同';
    }
    if (!hasTransactions) {
      return '来源账户没有可迁移的流水';
    }
    if (hasConflicts) {
      return '存在 ${conflicts.length} 笔冲突流水，需先处理';
    }
    return null;
  }

  /// Confirmation token binding both endpoints, currencies and versions.
  AccountMigrationConfirmation get confirmation => AccountMigrationConfirmation(
    sourceAccountId: source.accountId,
    targetAccountId: target.accountId,
    sourceCurrencyCode: source.currencyCode,
    sourceCurrencyMinorDigits: source.currencyMinorDigits,
    targetCurrencyCode: target.currencyCode,
    targetCurrencyMinorDigits: target.currencyMinorDigits,
    sourceLedgerRevision: source.ledgerRevision,
    targetLedgerRevision: target.ledgerRevision,
    transactionIds: transactionIds,
  );
}

/// Immutable token binding one migration preview.
class AccountMigrationConfirmation {
  AccountMigrationConfirmation({
    required this.sourceAccountId,
    required this.targetAccountId,
    required this.sourceCurrencyCode,
    required this.sourceCurrencyMinorDigits,
    required this.targetCurrencyCode,
    required this.targetCurrencyMinorDigits,
    required this.sourceLedgerRevision,
    required this.targetLedgerRevision,
    required List<int> transactionIds,
  }) : transactionIds = List<int>.unmodifiable(transactionIds),
       transactionIdSet = Set<int>.unmodifiable(transactionIds);

  final int sourceAccountId;
  final int targetAccountId;
  final String sourceCurrencyCode;
  final int sourceCurrencyMinorDigits;
  final String targetCurrencyCode;
  final int targetCurrencyMinorDigits;
  final int sourceLedgerRevision;
  final int targetLedgerRevision;

  /// Exact row set the user saw.
  final List<int> transactionIds;
  final Set<int> transactionIdSet;
}

/// Outcome of one migration attempt.
enum AccountMigrationStatus {
  /// The whole migration committed.
  committed,

  /// Nothing was written; the refreshed preview must be confirmed again.
  stale,

  /// Nothing was written; the request is no longer possible.
  rejected,
}

/// Result of committing a migration.
class AccountMigrationResult {
  AccountMigrationResult({
    required this.status,
    required this.preview,
    required this.migratedCount,
    required this.message,
  });

  final AccountMigrationStatus status;

  /// Fresh preview when the run did not commit, the confirmed preview when it
  /// did. Null when the accounts themselves are gone.
  final AccountMigrationPreview? preview;

  final int migratedCount;
  final String message;

  bool get committed => status == AccountMigrationStatus.committed;
}
