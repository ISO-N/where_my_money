import '../models/batch_transaction.dart';
import '../models/ledger_time.dart';
import '../models/transaction_attachment.dart';
import '../models/transaction_draft.dart';
import '../models/transaction_filter.dart';
import '../models/transaction_record.dart';
import '../services/adjustment_rules.dart';

/// Input for saving an adjustment.
///
/// Exactly one of [fixedDifference] and [targetBalance] is used:
/// - [fixedDifference]: editing other fields of an existing adjustment keeps
///   the stored difference (E10).
/// - [targetBalance]: a new adjustment or an explicitly changed target; the
///   difference is recomputed against the current ledger snapshot.
class AdjustmentDraft {
  const AdjustmentDraft({
    required this.transactionId,
    required this.accountId,
    required this.occurredAt,
    required this.targetBalance,
    required this.fixedDifferenceMinor,
    required this.confirmedDifferenceMinor,
    required this.note,
    required this.tagIds,
    this.attachments = const <AttachmentSelection>[],
  });

  final int? transactionId;
  final int accountId;
  final LedgerTime occurredAt;
  final BigInt? targetBalance;
  final int? fixedDifferenceMinor;

  /// Difference the user confirmed after the last preview. When it no longer
  /// matches the recalculated difference, no write happens.
  final int? confirmedDifferenceMinor;
  final String note;

  /// The complete final tag set of the saved adjustment.
  final Set<int> tagIds;

  /// The complete final image set of the saved adjustment, in display order.
  final List<AttachmentSelection> attachments;
}

/// Result of saving an adjustment.
class AdjustmentSaveResult {
  const AdjustmentSaveResult({
    required this.transactionId,
    required this.preview,
    required this.needsConfirmation,
  });

  final int? transactionId;
  final AdjustmentPreview preview;
  final bool needsConfirmation;
}

/// Transaction read and write operations.
abstract interface class TransactionRepository {
  Future<TransactionPage> loadPage({
    required TransactionFilter filter,
    TransactionCursor? cursor,
    int limit = 30,
    bool includeTotal = false,
  });

  Future<TransactionListItem?> findTransaction(int id);

  /// Creates one transaction.
  ///
  /// [clearDraft] removes that draft slot in the same SQLite transaction, so a
  /// committed transaction never leaves a resumable duplicate behind.
  Future<int> createTransaction(TransactionInput input, {DraftSlot? clearDraft});

  Future<void> updateTransaction(
    int id,
    TransactionInput input, {
    DraftSlot? clearDraft,
  });

  Future<void> deleteTransaction(int id);

  Future<AdjustmentPreview> previewAdjustment({
    required int accountId,
    required LedgerTime occurredAt,
    required BigInt targetBalance,
    int? editingTransactionId,
  });

  Future<AdjustmentSaveResult> saveAdjustment(
    AdjustmentDraft draft, {
    DraftSlot? clearDraft,
  });

  /// Signed balance of one account computed from committed transactions.
  Future<BigInt> accountBalance(int accountId);

  /// Reference descriptions that would block deleting the transaction.
  Future<int> transactionUsageCount(int accountId);

  /// Lists reference lines for an account, newest first.
  Future<List<String>> accountReferences(int accountId, {int limit = 20});

  /// Preflights a whole pending batch inside one read transaction.
  ///
  /// Returns every independently determinable problem plus the complete
  /// adjustment preview. Nothing is written, not even account revisions.
  Future<BatchInsertPreview> previewBatchInsert(BatchInsertRequest request);

  /// Commits a pending batch as one queued write transaction.
  ///
  /// The whole preflight and the balance plan run again inside the write
  /// transaction. When the batch contains adjustments and [confirmation] is
  /// missing, stale, or no longer matches the recomputed differences, nothing
  /// is written and the refreshed preview is returned instead.
  Future<BatchInsertResult> commitBatchInsert(
    BatchInsertRequest request, {
    BatchInsertConfirmation? confirmation,
    DraftSlot? clearDraft,
  });

  /// Applies one typed action to a fixed set of committed transactions.
  ///
  /// All selected ids are read with their latest stored values first; any
  /// located problem rejects the whole action without writing.
  Future<BatchHistoryResult> applyBatchHistory(BatchHistoryRequest request);
}
