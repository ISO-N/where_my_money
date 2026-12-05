import '../models/batch_item_issue.dart';
import '../models/batch_transaction.dart';
import '../models/ledger_failure.dart';
import '../models/transaction_draft.dart';
import '../repositories/transaction_repository.dart';

/// Domain entry point for batch entry and history batch actions.
///
/// The use case owns the input snapshot rules that do not need the database:
/// empty batches, duplicate pending identities, action parameter presence and
/// history id deduplication. Storage rules run inside the repository
/// transaction. Nothing here loops over the single transaction write methods,
/// because those enqueue themselves and would commit one item at a time.
class BatchTransactionUseCase {
  BatchTransactionUseCase({required this.transactions});

  final TransactionRepository transactions;

  /// Preflights a pending batch without writing anything.
  Future<BatchInsertPreview> previewInsert(BatchInsertRequest request) async {
    _requireValidInsert(request);
    return transactions.previewBatchInsert(request);
  }

  /// Commits a pending batch, or returns the refreshed preview when the
  /// adjustment confirmation no longer matches.
  Future<BatchInsertResult> commitInsert(
    BatchInsertRequest request, {
    BatchInsertConfirmation? confirmation,
    DraftSlot? clearDraft,
  }) async {
    _requireValidInsert(request);
    return transactions.commitBatchInsert(
      request,
      confirmation: confirmation,
      clearDraft: clearDraft,
    );
  }

  /// Applies one typed action to the deduplicated selection.
  Future<BatchHistoryResult> applyHistory(
    BatchHistoryRequest request,
  ) async {
    if (request.transactionIds.isEmpty) {
      throw LedgerFailure.validation('请选择要处理的流水');
    }
    final action = request.action;
    switch (action) {
      case BatchChangeCategory(:final categoryId):
        if (categoryId <= 0) {
          throw LedgerFailure.validation('请选择目标分类');
        }
      case BatchChangeSourceAccount(:final accountId):
        if (accountId <= 0) {
          throw LedgerFailure.validation('请选择目标账户');
        }
      case BatchChangeTags(:final mode, :final tagIds):
        if (mode != BatchTagSelectionMode.clear && tagIds.isEmpty) {
          throw LedgerFailure.validation('请选择要处理的标签');
        }
      case BatchDeleteTransactions():
        break;
    }
    return transactions.applyBatchHistory(request);
  }

  void _requireValidInsert(BatchInsertRequest request) {
    if (request.items.isEmpty) {
      throw LedgerFailure.validation('待提交列表为空');
    }
    final keys = <String>{};
    final sequences = <int>{};
    final issues = <BatchItemIssue>[];
    for (final item in request.items) {
      if (!keys.add(item.itemKey)) {
        throw LedgerFailure.validation('待提交项标识重复：${item.itemKey}');
      }
      if (!sequences.add(item.joinSequence)) {
        throw LedgerFailure.validation('待提交项加入序号重复：${item.joinSequence}');
      }
      final errors = item.structuralErrors();
      if (errors.isNotEmpty) {
        issues.add(
          BatchItemIssue(
            kind: BatchIssueKind.validation,
            message: errors.values.first,
            itemKey: item.itemKey,
            fieldErrors: errors,
          ),
        );
      }
    }
    if (issues.isNotEmpty) {
      throw LedgerFailure.batch('待提交列表存在未完成的项目', issues: issues);
    }
  }
}
