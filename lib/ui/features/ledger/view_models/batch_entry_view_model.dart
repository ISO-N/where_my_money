import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/batch_item_issue.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/money/money.dart';

/// Outcome of one save attempt from the batch list.
enum BatchSaveStatus {
  /// Nothing to do (empty batch or a commit already running).
  idle,

  /// Whole batch rejected; [BatchEntryViewModel.issues] locates every problem.
  failed,

  /// Adjustments were computed; the caller must show the concentrated
  /// confirmation before anything is written.
  needsConfirmation,

  /// The batch was written in one transaction.
  saved,
}

/// Result of [BatchEntryViewModel.save] or [BatchEntryViewModel.confirmSave].
class BatchSaveResult {
  const BatchSaveResult(
    this.status, {
    this.message,
    this.transactionIdsByItemKey = const <String, int>{},
  });

  final BatchSaveStatus status;
  final String? message;
  final Map<String, int> transactionIdsByItemKey;
}

/// One adjustment line prepared for the concentrated confirmation page.
class BatchAdjustmentLine {
  const BatchAdjustmentLine({
    required this.itemKey,
    required this.accountName,
    required this.currencyCode,
    required this.occurredLabel,
    required this.balanceBeforeLabel,
    required this.targetLabel,
    required this.differenceLabel,
    required this.differenceIsNegative,
    required this.isStorable,
  });

  final String itemKey;
  final String accountName;
  final String currencyCode;
  final String occurredLabel;
  final String balanceBeforeLabel;
  final String targetLabel;
  final String differenceLabel;
  final bool differenceIsNegative;
  final bool isStorable;
}

/// State of one in-memory batch entry session.
///
/// The batch never touches committed transactions until [save] succeeds: adding,
/// editing or removing an item only bumps the input version, which also
/// invalidates any adjustment confirmation the user already gave.
class BatchEntryViewModel extends ChangeNotifier {
  BatchEntryViewModel({required this.store});

  final LedgerStore store;

  final List<BatchPendingItem> _items = <BatchPendingItem>[];
  final BatchItemKeyGenerator _keys = BatchItemKeyGenerator();
  Map<int, String> _accountNames = const <int, String>{};
  int _inputVersion = 0;
  bool _submitting = false;
  bool _initialized = false;
  bool _saved = false;
  String? _formError;
  Map<String, BatchItemIssue> _issues = const <String, BatchItemIssue>{};
  BatchInsertPreview? _preview;
  bool _disposed = false;

  List<BatchPendingItem> get items =>
      List<BatchPendingItem>.unmodifiable(_items);

  bool get isEmpty => _items.isEmpty;

  bool get isNotEmpty => _items.isNotEmpty;

  int get itemCount => _items.length;

  int get inputVersion => _inputVersion;

  bool get isSubmitting => _submitting;

  bool get isSaved => _saved;

  String? get formError => _formError;

  Map<String, BatchItemIssue> get issues =>
      Map<String, BatchItemIssue>.unmodifiable(_issues);

  /// Last preview computed from the submitted snapshot.
  BatchInsertPreview? get preview => _preview;

  /// Whether the current snapshot contains an adjustment.
  bool get hasAdjustments => _items.any((item) => item.isAdjustment);

  /// Button label for the current item count.
  String get saveLabel => '保存 $itemCount 笔';

  bool get canSave => _items.isNotEmpty && !_submitting;

  BatchPendingItem? itemFor(String itemKey) {
    for (final item in _items) {
      if (item.itemKey == itemKey) {
        return item;
      }
    }
    return null;
  }

  BatchItemIssue? issueFor(String itemKey) => _issues[itemKey];

  /// Display name of an account referenced by a pending item.
  String accountNameFor(int accountId) =>
      _accountNames[accountId] ?? '账户 #$accountId';

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    _accountNames = <int, String>{
      for (final account in await store.accounts.loadAccounts())
        account.id: account.name,
    };
    _notify();
  }

  /// Reserves the stable identity and join sequence of a new item.
  ({String itemKey, int joinSequence}) nextIdentity() => (
    itemKey: _keys.nextKey(),
    joinSequence: _keys.nextSequence,
  );

  /// Restores items into this session, e.g. a draft handed in by the caller.
  ///
  /// Restored items keep their own keys and join sequences; the generator keeps
  /// handing out fresh identities so restored and new items never collide.
  void seed(Iterable<BatchPendingItem> items) {
    for (final item in items) {
      if (_items.any((existing) => existing.itemKey == item.itemKey)) {
        continue;
      }
      _items.add(item);
    }
    _items.sort((a, b) => a.joinSequence.compareTo(b.joinSequence));
    _touch();
  }

  /// Adds a new item or replaces one by its stable key.
  void upsert(BatchPendingItem item) {
    final index = _items.indexWhere(
      (existing) => existing.itemKey == item.itemKey,
    );
    if (index >= 0) {
      _items[index] = item;
    } else {
      _items.add(item);
    }
    _items.sort(
      (a, b) => a.joinSequence.compareTo(b.joinSequence),
    );
    _touch();
  }

  void remove(String itemKey) {
    final before = _items.length;
    _items.removeWhere((item) => item.itemKey == itemKey);
    if (_items.length == before) {
      return;
    }
    _touch();
  }

  /// Invalidates the confirmation after any input change.
  void _touch() {
    _inputVersion++;
    _preview = null;
    _issues = const <String, BatchItemIssue>{};
    _formError = null;
    _notify();
  }

  /// Runs the whole batch preflight without writing.
  Future<BatchSaveResult> verify() async {
    if (_items.isEmpty || _submitting) {
      return const BatchSaveResult(BatchSaveStatus.idle);
    }
    _submitting = true;
    _formError = null;
    _notify();
    try {
      final preview = await store.batch.previewInsert(_request());
      _preview = preview;
      if (preview.hasIssues) {
        _setIssues(preview.issues);
        return const BatchSaveResult(
          BatchSaveStatus.failed,
          message: '整批未保存，请修正标出的项目',
        );
      }
      return BatchSaveResult(
        preview.hasAdjustments
            ? BatchSaveStatus.needsConfirmation
            : BatchSaveStatus.saved,
      );
    } on LedgerFailure catch (failure) {
      _formError = failure.message;
      _setIssues(failure.batchIssues);
      return BatchSaveResult(BatchSaveStatus.failed, message: failure.message);
    } on Object {
      _formError = '保存失败，请重试';
      return const BatchSaveResult(
        BatchSaveStatus.failed,
        message: '保存失败，请重试',
      );
    } finally {
      _submitting = false;
      _notify();
    }
  }

  /// Saves the batch with one repository call.
  ///
  /// The write transaction re-runs the whole preflight itself: located issues
  /// mean nothing was written, and an adjustment batch without a matching
  /// confirmation returns the refreshed preview instead of committing.
  Future<BatchSaveResult> save() =>
      _commit(confirmation: null);

  /// Commits after the user confirmed the concentrated adjustment preview.
  Future<BatchSaveResult> confirmSave() async {
    final preview = _preview;
    if (preview == null || preview.hasIssues) {
      return save();
    }
    return _commit(confirmation: BatchInsertConfirmation.of(preview));
  }

  Future<BatchSaveResult> _commit({
    required BatchInsertConfirmation? confirmation,
  }) async {
    if (_items.isEmpty || _submitting) {
      return const BatchSaveResult(BatchSaveStatus.idle);
    }
    _submitting = true;
    _formError = null;
    _notify();
    try {
      final result = await store.batch.commitInsert(
        _request(),
        confirmation: confirmation,
      );
      _preview = result.preview;
      if (result.committed) {
        _saved = true;
        _items.clear();
        _issues = const <String, BatchItemIssue>{};
        return BatchSaveResult(
          BatchSaveStatus.saved,
          transactionIdsByItemKey: result.transactionIdsByItemKey,
        );
      }
      if (result.preview.hasIssues) {
        _setIssues(result.preview.issues);
        return const BatchSaveResult(
          BatchSaveStatus.failed,
          message: '整批未保存，请修正标出的项目',
        );
      }
      // The refreshed difference no longer matches the confirmed one.
      return const BatchSaveResult(
        BatchSaveStatus.needsConfirmation,
        message: '差额已变化，请重新确认',
      );
    } on LedgerFailure catch (failure) {
      _formError = failure.message;
      _setIssues(failure.batchIssues);
      return BatchSaveResult(BatchSaveStatus.failed, message: failure.message);
    } on Object {
      _formError = '提交中断，请重新打开账本核对是否已保存';
      return const BatchSaveResult(
        BatchSaveStatus.failed,
        message: '提交中断，请重新打开账本核对是否已保存',
      );
    } finally {
      _submitting = false;
      _notify();
    }
  }

  /// Adjustment lines for the concentrated confirmation page.
  List<BatchAdjustmentLine> get adjustmentLines {
    final preview = _preview;
    if (preview == null) {
      return const <BatchAdjustmentLine>[];
    }
    return <BatchAdjustmentLine>[
      for (final plan in preview.adjustments) _lineFor(plan),
    ];
  }

  BatchAdjustmentLine _lineFor(BatchAdjustmentPlan plan) {
    final currency = store.currencies.find(plan.currencyCode);
    String format(BigInt minor) => currency == null
        ? '${minor.toString()} ${plan.currencyCode}'
        : Money.formatWithSymbol(minor, currency);
    return BatchAdjustmentLine(
      itemKey: plan.itemKey,
      accountName: _accountNames[plan.accountId] ?? '账户 #${plan.accountId}',
      currencyCode: plan.currencyCode,
      occurredLabel: plan.occurredAt.localDateTimeLabel,
      balanceBeforeLabel: format(plan.balanceBefore),
      targetLabel: format(plan.targetBalance),
      differenceLabel: format(plan.difference),
      differenceIsNegative: plan.difference.isNegative,
      isStorable: plan.isStorable,
    );
  }

  void _setIssues(List<BatchItemIssue> issues) {
    final byKey = <String, BatchItemIssue>{};
    for (final issue in issues) {
      final key = issue.itemKey;
      if (key != null) {
        byKey[key] = issue;
      } else {
        _formError ??= issue.message;
      }
    }
    _issues = byKey;
  }

  BatchInsertRequest _request() =>
      BatchInsertRequest(inputVersion: _inputVersion, items: _items);

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Exposed for pages that need the display name of an account.
String accountDisplayName(Account account) =>
    account.groupName == null ? account.name : '${account.groupName} / ${account.name}';
