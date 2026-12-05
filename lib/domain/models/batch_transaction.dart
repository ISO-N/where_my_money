import 'batch_item_issue.dart';
import 'ledger_time.dart';
import 'transaction_attachment.dart';
import 'transaction_kind.dart';
import '../money/money.dart';

/// One item waiting to be committed as part of a batch.
///
/// The item is a pure input snapshot: it never references a committed
/// transaction and joining the list changes neither balances nor the history.
/// Every amount side keeps the currency code and precision the user reviewed so
/// a later account currency change cannot silently reinterpret the stored minor
/// units.
class BatchPendingItem {
  BatchPendingItem({
    required this.itemKey,
    required this.joinSequence,
    required this.kind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.categoryId,
    required this.sourceCurrencyCode,
    required this.sourceCurrencyMinorDigits,
    required this.destinationCurrencyCode,
    required this.destinationCurrencyMinorDigits,
    required this.amountMinor,
    required this.destinationAmountMinor,
    required this.targetBalance,
    required this.occurredAt,
    required this.note,
    required this.amountText,
    required this.destinationAmountText,
    required this.targetText,
    required Set<int> tagIds,
    List<AttachmentSelection> attachments = const <AttachmentSelection>[],
  }) : tagIds = Set<int>.unmodifiable(tagIds),
       attachments = List<AttachmentSelection>.unmodifiable(attachments);

  /// Batch local identity, stable across edits, removals and list reordering.
  final String itemKey;

  /// Monotonic join order; a removed item never hands its sequence to a new
  /// one. Ordering inside the batch uses `(occurredAtMs, joinSequence)`.
  final int joinSequence;

  final TransactionKind kind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int? categoryId;

  /// Currency snapshot of the source side taken when the user reviewed it.
  final String sourceCurrencyCode;
  final int sourceCurrencyMinorDigits;

  /// Currency snapshot of the destination side for cross currency transfers.
  final String? destinationCurrencyCode;
  final int? destinationCurrencyMinorDigits;

  final int amountMinor;
  final int? destinationAmountMinor;

  /// Target balance of an adjustment; the difference is always recomputed from
  /// the batch snapshot instead of being frozen on join.
  final BigInt? targetBalance;

  final LedgerTime occurredAt;
  final String note;

  /// Raw field text, kept so a rejected item can be reopened unchanged.
  final String amountText;
  final String destinationAmountText;
  final String targetText;

  /// Complete final tag set of this pending item.
  final Set<int> tagIds;

  /// Complete final image set of this pending item, in display order.
  ///
  /// A published selection keeps the file this batch session leased, so the
  /// whole batch can attach it when the batch commits.
  final List<AttachmentSelection> attachments;

  bool get isAdjustment => kind == TransactionKind.adjustment;

  bool get isTransfer => kind == TransactionKind.transfer;

  /// A pending item never claims the opening balance marker.
  bool get isOpeningBalance => false;

  /// Every account this item would touch, source first.
  Iterable<int> get accountIds => <int>[
    sourceAccountId,
    ?destinationAccountId,
  ];

  /// Structural checks that need no database access.
  ///
  /// Field names match the single transaction form so the batch list and the
  /// sub form can show the same messages.
  Map<String, String> structuralErrors() {
    final errors = <String, String>{};
    if (itemKey.trim().isEmpty) {
      errors['itemKey'] = '待提交项缺少稳定标识';
    }
    if (joinSequence < 0) {
      errors['joinSequence'] = '待提交项加入序号无效';
    }
    if (sourceAccountId <= 0) {
      errors['sourceAccountId'] = '请选择账户';
    }
    if (sourceCurrencyCode.trim().isEmpty) {
      errors['sourceAccountId'] = '请选择账户';
    }
    if (isAdjustment) {
      if (targetBalance == null) {
        errors['targetBalance'] = '请填写目标余额';
      }
    } else {
      if (amountMinor <= 0) {
        errors['amount'] = '金额必须大于零';
      }
    }
    if (isTransfer) {
      if (destinationAccountId == null || destinationAccountId! <= 0) {
        errors['destinationAccountId'] = '请选择转入账户';
      }
      if (destinationAccountId == sourceAccountId) {
        errors['destinationAccountId'] = '转出与转入账户不能相同';
      }
    } else if (destinationAccountId != null) {
      errors['destinationAccountId'] = '只有转账需要转入账户';
    }
    if (kind.requiresCategory) {
      if (categoryId == null || categoryId! <= 0) {
        errors['categoryId'] = '请选择分类';
      }
    } else if (categoryId != null) {
      errors['categoryId'] = '余额调整不选择分类';
    }
    return errors;
  }

  BatchPendingItem copyWith({
    String? itemKey,
    int? joinSequence,
    TransactionKind? kind,
    int? sourceAccountId,
    int? destinationAccountId,
    int? categoryId,
    String? sourceCurrencyCode,
    int? sourceCurrencyMinorDigits,
    String? destinationCurrencyCode,
    int? destinationCurrencyMinorDigits,
    int? amountMinor,
    int? destinationAmountMinor,
    BigInt? targetBalance,
    LedgerTime? occurredAt,
    String? note,
    String? amountText,
    String? destinationAmountText,
    String? targetText,
    Set<int>? tagIds,
    List<AttachmentSelection>? attachments,
    bool clearDestination = false,
    bool clearCategory = false,
    bool clearTarget = false,
    bool clearDestinationCurrency = false,
  }) {
    return BatchPendingItem(
      itemKey: itemKey ?? this.itemKey,
      joinSequence: joinSequence ?? this.joinSequence,
      kind: kind ?? this.kind,
      sourceAccountId: sourceAccountId ?? this.sourceAccountId,
      destinationAccountId: clearDestination
          ? null
          : (destinationAccountId ?? this.destinationAccountId),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      sourceCurrencyCode: sourceCurrencyCode ?? this.sourceCurrencyCode,
      sourceCurrencyMinorDigits:
          sourceCurrencyMinorDigits ?? this.sourceCurrencyMinorDigits,
      destinationCurrencyCode: clearDestinationCurrency
          ? null
          : (destinationCurrencyCode ?? this.destinationCurrencyCode),
      destinationCurrencyMinorDigits: clearDestinationCurrency
          ? null
          : (destinationCurrencyMinorDigits ??
                this.destinationCurrencyMinorDigits),
      amountMinor: amountMinor ?? this.amountMinor,
      destinationAmountMinor: clearDestination
          ? null
          : (destinationAmountMinor ?? this.destinationAmountMinor),
      targetBalance: clearTarget
          ? null
          : (targetBalance ?? this.targetBalance),
      occurredAt: occurredAt ?? this.occurredAt,
      note: note ?? this.note,
      amountText: amountText ?? this.amountText,
      destinationAmountText:
          destinationAmountText ?? this.destinationAmountText,
      targetText: targetText ?? this.targetText,
      tagIds: tagIds ?? this.tagIds,
      attachments: attachments ?? this.attachments,
    );
  }
}

/// Generates batch local item keys and join sequence numbers.
///
/// The session prefix distinguishes keys created by one in-memory batch state
/// from keys of a later state, so a stale reference can never collide with a
/// freshly created item.
class BatchItemKeyGenerator {
  BatchItemKeyGenerator({String? sessionId, int startSequence = 0})
    : _sessionId =
          sessionId ??
          'b${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      _nextSequence = startSequence;

  final String _sessionId;
  int _nextSequence;

  String get sessionId => _sessionId;

  /// Next join sequence, without consuming it.
  int get nextSequence => _nextSequence;

  String nextKey() => '$_sessionId-${_nextSequence++}';

  String keyFor(int sequence) => '$_sessionId-$sequence';
}

/// Previewed difference of one adjustment inside a batch.
class BatchAdjustmentPlan {
  const BatchAdjustmentPlan({
    required this.itemKey,
    required this.accountId,
    required this.currencyCode,
    required this.currencyMinorDigits,
    required this.occurredAt,
    required this.balanceBefore,
    required this.targetBalance,
  });

  final String itemKey;
  final int accountId;
  final String currencyCode;
  final int currencyMinorDigits;
  final LedgerTime occurredAt;
  final BigInt balanceBefore;
  final BigInt targetBalance;

  BigInt get difference => targetBalance - balanceBefore;

  /// Whether the difference fits the single amount storage limit.
  bool get isStorable => difference.abs() <= BigInt.from(kMaxMinorAmount);

  /// Comparison key covering the item identity, account, currency, instant,
  /// target and difference. A confirmation only stays valid while every stored
  /// signature still matches.
  String get signature =>
      '$itemKey|$accountId|$currencyCode|${occurredAt.occurredAtMs}'
      '|${targetBalance.toString()}|${difference.toString()}';
}

/// Result of previewing a whole batch insert.
class BatchInsertPreview {
  BatchInsertPreview({
    required this.inputVersion,
    required Iterable<BatchAdjustmentPlan> adjustments,
    required Iterable<BatchItemIssue> issues,
  }) : adjustments = List<BatchAdjustmentPlan>.unmodifiable(adjustments),
       issues = List<BatchItemIssue>.unmodifiable(issues);

  /// Version of the input snapshot this preview belongs to.
  final int inputVersion;

  /// One plan per adjustment item, in batch execution order.
  final List<BatchAdjustmentPlan> adjustments;

  final List<BatchItemIssue> issues;

  bool get hasIssues => issues.isNotEmpty;

  bool get hasAdjustments => adjustments.isNotEmpty;

  Set<String> get signatures =>
      <String>{for (final plan in adjustments) plan.signature};

  BatchAdjustmentPlan? planFor(String itemKey) {
    for (final plan in adjustments) {
      if (plan.itemKey == itemKey) {
        return plan;
      }
    }
    return null;
  }

  BatchItemIssue? issueFor(String itemKey) {
    for (final issue in issues) {
      if (issue.itemKey == itemKey) {
        return issue;
      }
    }
    return null;
  }
}

/// The preview the user explicitly confirmed.
///
/// Holding the input version as well as every adjustment signature makes any
/// later batch edit or ledger change invalidate the confirmation.
class BatchInsertConfirmation {
  BatchInsertConfirmation({
    required this.inputVersion,
    required Set<String> signatures,
  }) : signatures = Set<String>.unmodifiable(signatures);

  factory BatchInsertConfirmation.of(BatchInsertPreview preview) =>
      BatchInsertConfirmation(
        inputVersion: preview.inputVersion,
        signatures: preview.signatures,
      );

  final int inputVersion;
  final Set<String> signatures;
}

/// Input snapshot for one batch insert.
class BatchInsertRequest {
  BatchInsertRequest({
    required this.inputVersion,
    required List<BatchPendingItem> items,
  }) : items = List<BatchPendingItem>.unmodifiable(items);

  final int inputVersion;
  final List<BatchPendingItem> items;

  bool get isEmpty => items.isEmpty;

  Iterable<String> get itemKeys => items.map((item) => item.itemKey);

  /// Every account referenced by any item, without duplicates.
  Set<int> get accountIds => <int>{
    for (final item in items) ...item.accountIds,
  };

  Set<int> get categoryIds => <int>{
    for (final item in items)
      if (item.categoryId != null) item.categoryId!,
  };

  Set<int> get tagIds => <int>{for (final item in items) ...item.tagIds};
}

/// Outcome of a batch insert attempt.
class BatchInsertResult {
  BatchInsertResult({
    required this.committed,
    required this.preview,
    Map<String, int> transactionIdsByItemKey = const <String, int>{},
  }) : transactionIdsByItemKey = Map<String, int>.unmodifiable(
         transactionIdsByItemKey,
       );

  /// Whether every item was written in one transaction.
  final bool committed;

  /// Preview of the current ledger snapshot, carrying all located issues.
  final BatchInsertPreview preview;

  /// Assigned ids, keyed by the stable pending item identity.
  final Map<String, int> transactionIdsByItemKey;

  List<BatchItemIssue> get issues => preview.issues;

  /// Whether the caller has to confirm the (possibly updated) adjustment
  /// preview before retrying.
  bool get needsConfirmation => !committed && !preview.hasIssues;
}

/// Merge rule alternatives for the "remove tags" history action.
enum BatchTagSelectionMode {
  /// Add the selected tags to every transaction.
  add,

  /// Subtract the selected tags from every transaction.
  remove,

  /// Remove every tag from every transaction.
  clear,
}

/// One mutually exclusive history batch action.
///
/// Using a sealed hierarchy keeps "change account and clear tags in the same
/// call" unrepresentable.
sealed class BatchHistoryAction {
  const BatchHistoryAction();

  String get label;
}

/// Replace the category of the selected transactions.
class BatchChangeCategory extends BatchHistoryAction {
  const BatchChangeCategory({required this.categoryId});

  final int categoryId;

  @override
  String get label => '改分类';
}

/// Replace the source account of the selected transactions.
class BatchChangeSourceAccount extends BatchHistoryAction {
  const BatchChangeSourceAccount({required this.accountId});

  final int accountId;

  @override
  String get label => '改来源账户';
}

/// Add, remove or clear tags on the selected transactions.
class BatchChangeTags extends BatchHistoryAction {
  BatchChangeTags({required this.mode, required Set<int> tagIds})
    : tagIds = Set<int>.unmodifiable(tagIds);

  final BatchTagSelectionMode mode;
  final Set<int> tagIds;

  @override
  String get label => switch (mode) {
    BatchTagSelectionMode.add => '添加标签',
    BatchTagSelectionMode.remove => '移除标签',
    BatchTagSelectionMode.clear => '清空标签',
  };
}

/// Delete the selected transactions and their tag links.
class BatchDeleteTransactions extends BatchHistoryAction {
  const BatchDeleteTransactions();

  @override
  String get label => '删除';
}

/// Input snapshot for one history batch action.
class BatchHistoryRequest {
  BatchHistoryRequest({
    required Iterable<int> transactionIds,
    required this.action,
  }) : transactionIds = Set<int>.unmodifiable(<int>{...transactionIds});

  /// Deduplicated identity of every selected transaction.
  final Set<int> transactionIds;
  final BatchHistoryAction action;

  bool get isEmpty => transactionIds.isEmpty;

  /// Commit order: ascending id keeps error messages and ids stable.
  List<int> get orderedIds {
    final ids = transactionIds.toList()..sort();
    return ids;
  }
}

/// Outcome of a history batch action.
class BatchHistoryResult {
  BatchHistoryResult({
    required this.committed,
    required this.processedCount,
    required this.changedCount,
    required Iterable<BatchItemIssue> issues,
    Iterable<int> affectedAccountIds = const <int>[],
  }) : issues = List<BatchItemIssue>.unmodifiable(issues),
       affectedAccountIds = Set<int>.unmodifiable(affectedAccountIds);

  /// Whether the whole action reached the database.
  final bool committed;

  /// Number of selected transactions that were inspected.
  final int processedCount;

  /// Number of transactions whose stored fields actually changed.
  final int changedCount;

  final List<BatchItemIssue> issues;

  /// Accounts whose `ledger_revision` was bumped once by this action.
  final Set<int> affectedAccountIds;

  bool get hasIssues => issues.isNotEmpty;
}
