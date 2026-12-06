import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/batch_item_issue.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../../domain/models/transaction_draft.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/debouncer.dart';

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

  /// Published image paths this session leases, per pending item key.
  ///
  /// The form that collected an item releases its own leases when it is
  /// disposed, so the pending list has to hold the files from the moment an
  /// item arrives until the batch commits or the list is abandoned. Otherwise
  /// garbage collection could delete images the user already picked.
  final Map<String, Set<String>> _leasesByItem = <String, Set<String>>{};

  Map<int, String> _accountNames = const <int, String>{};
  int _inputVersion = 0;
  bool _submitting = false;
  bool _initialized = false;
  bool _saved = false;
  String? _formError;
  Map<String, BatchItemIssue> _issues = const <String, BatchItemIssue>{};
  BatchInsertPreview? _preview;
  bool _disposed = false;
  final Debouncer _draftDebouncer = Debouncer(window: kDraftAutoSaveDelay);
  bool _autoSaveDraft = true;
  bool _draftReady = false;
  bool _draftSaved = false;
  bool _committed = false;
  String? _draftError;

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

  /// Whether the settings currently allow automatic snapshots.
  bool get autoSaveDraft => _autoSaveDraft;

  /// Whether the last snapshot attempt succeeded.
  bool get draftSaved => _draftSaved;

  /// Why the last snapshot attempt failed, if it did.
  String? get draftError => _draftError;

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
    _autoSaveDraft = await store.settings.loadAutoSaveDraft();
    _accountNames = <int, String>{
      for (final account in await store.accounts.loadAccounts())
        account.id: account.name,
    };
    _draftReady = true;
    _notify();
  }

  /// Stores the current pending list as the batch draft.
  Future<void> flushDraft() async {
    await _draftDebouncer.flush();
  }

  /// Deletes the batch draft; its exclusive images become collectable.
  Future<void> discardDraft() async {
    _draftDebouncer.cancel();
    await store.drafts.delete(DraftSlot.batch);
    _draftSaved = false;
    _draftError = null;
  }

  /// The stored batch draft, or null.
  Future<TransactionDraft?> findDraft() => store.drafts.find(DraftSlot.batch);

  /// Rebuilds the pending list from [draft].
  ///
  /// Item keys and join sequences are kept so validation errors still point at
  /// the original item, and removed identities are never handed to new items.
  Future<List<String>> restoreDraft(TransactionDraft draft) async {
    final problems = <String>[];
    final restored = <BatchPendingItem>[];
    for (final item in draft.payload.items) {
      final form = item.form;
      final images = <AttachmentSelection>[];
      for (final image in draft.imagesFor(item.itemKey)) {
        if (await store.mediaFiles.exists(image.relativePath)) {
          images.add(
            AttachmentSelection.existing(
              image.mediaId,
              relativePath: image.relativePath,
              mimeType: image.mimeType,
            ),
          );
        } else {
          problems.add('有一张图片已不可用，请重新选择');
        }
      }
      // The amount and target are stored as typed text: reinterpret them with
      // the frozen currency snapshot, never with the account's current one.
      final currency = Currency(
        code: form.sourceCurrencyCode ?? 'CNY',
        minorDigits: form.sourceCurrencyMinorDigits ?? 2,
        name: '',
        symbol: '',
      );
      final amount = Money.parse(form.amountText, currency);
      final destinationCurrency = form.destinationCurrencyCode == null
          ? null
          : Currency(
              code: form.destinationCurrencyCode!,
              minorDigits: form.destinationCurrencyMinorDigits ?? 2,
              name: '',
              symbol: '',
            );
      final destinationAmount = destinationCurrency == null
          ? null
          : Money.parse(form.destinationAmountText, destinationCurrency);
      final target = form.kind == TransactionKind.adjustment
          ? Money.parse(
              form.targetText,
              currency,
              allowNegative: true,
              allowZero: true,
            )
          : null;
      final timeText = form.timeText.split(':');
      final date = form.dateText.isEmpty
          ? store.timeService.deviceNow()
          : store.timeService.resolveLocal(
              wall: parseLocalDate(form.dateText).add(
                Duration(
                  hours: int.tryParse(
                        timeText.isNotEmpty ? timeText.first : '',
                      ) ??
                      0,
                  minutes: timeText.length > 1
                      ? int.tryParse(timeText[1]) ?? 0
                      : 0,
                ),
              ),
              timezoneId: form.timezoneId ?? store.timeSource.deviceTimeZoneId(),
            );
      restored.add(
        BatchPendingItem(
          itemKey: item.itemKey,
          joinSequence: item.joinSequence,
          kind: form.kind,
          sourceAccountId: form.sourceAccountId ?? 0,
          destinationAccountId: form.destinationAccountId,
          categoryId: form.categoryId,
          sourceCurrencyCode: form.sourceCurrencyCode ?? '',
          sourceCurrencyMinorDigits: form.sourceCurrencyMinorDigits ?? 0,
          destinationCurrencyCode: form.destinationCurrencyCode,
          destinationCurrencyMinorDigits: form.destinationCurrencyMinorDigits,
          amountMinor: amount.isValid ? amount.minorAmount! : 0,
          destinationAmountMinor:
              destinationAmount != null && destinationAmount.isValid
              ? destinationAmount.minorAmount
              : null,
          targetBalance:
              target != null && target.isValid
              ? BigInt.from(target.minorAmount!)
              : null,
          occurredAt: date,
          note: form.note,
          amountText: form.amountText,
          destinationAmountText: form.destinationAmountText,
          targetText: form.targetText,
          tagIds: form.tagIds,
          attachments: images,
        ),
      );
    }
    if (restored.isEmpty) {
      return problems;
    }
    for (final item in restored) {
      _items.add(item);
      _holdItemImages(item.itemKey, item.attachments);
    }
    _items.sort((a, b) => a.joinSequence.compareTo(b.joinSequence));
    // A restored list keeps its identities; the key generator of this new
    // session only hands out fresh keys, so no removed identity is reused.
    _draftSaved = true;
    _touch();
    return problems;
  }

  /// Writes the latest snapshot of the pending list.
  Future<void> _persistDraft() async {
    if (_committed || !_autoSaveDraft || _items.isEmpty) {
      return;
    }
    try {
      await store.drafts.save(
        DraftSlot.batch,
        TransactionDraftPayload.batch(<DraftBatchItemPayload>[
          for (final item in _items)
            DraftBatchItemPayload(
              itemKey: item.itemKey,
              joinSequence: item.joinSequence,
              form: _formPayloadOf(item),
            ),
        ]),
        images: <DraftImages>[
          for (final item in _items)
            DraftImages(
              itemKey: item.itemKey,
              selections: item.attachments,
            ),
        ],
      );
      _draftSaved = true;
      _draftError = null;
      // Draft rows protect the files from now on; the pending list does not
      // need to keep holding them.
      _releaseAllImages();
    } on Object {
      _draftSaved = false;
      _draftError = '草稿未能保存，离开后可能无法恢复';
    }
  }

  DraftFormPayload _formPayloadOf(BatchPendingItem item) {
    String two(int value) => value.toString().padLeft(2, '0');
    return DraftFormPayload(
      kind: item.kind,
      amountText: item.amountText,
      destinationAmountText: item.destinationAmountText,
      targetText: item.targetText,
      sourceAccountId: item.sourceAccountId,
      destinationAccountId: item.destinationAccountId,
      categoryId: item.categoryId,
      tagIds: item.tagIds,
      note: item.note,
      dateText: item.occurredAt.localDate,
      timeText:
          '${two(item.occurredAt.localWall.hour)}:'
          '${two(item.occurredAt.localWall.minute)}',
      timezoneId: item.occurredAt.timezoneId,
      sourceCurrencyCode: item.sourceCurrencyCode,
      sourceCurrencyMinorDigits: item.sourceCurrencyMinorDigits,
      destinationCurrencyCode: item.destinationCurrencyCode,
      destinationCurrencyMinorDigits: item.destinationCurrencyMinorDigits,
    );
  }

  void _scheduleDraftSave() {
    if (!_draftReady || _committed || _disposed || !_autoSaveDraft) {
      return;
    }
    _draftDebouncer.schedule(_persistDraft);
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
      _holdItemImages(item.itemKey, item.attachments);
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
    // Re-editing an item may add, replace or drop images, so the leases follow
    // the new set exactly instead of leaking the old ones.
    _holdItemImages(item.itemKey, item.attachments);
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
    _releaseItemImages(itemKey);
    _touch();
  }

  /// Leases every not yet committed image of [itemKey] and drops the rest.
  void _holdItemImages(String itemKey, List<AttachmentSelection> selections) {
    final key = itemKey;
    final wanted = <String>{
      for (final selection in selections)
        if (selection.published != null) selection.published!.relativePath,
    };
    final held = _leasesByItem[key] ?? const <String>{};
    for (final path in wanted.difference(held)) {
      store.media.leases.hold(path);
    }
    for (final path in held.difference(wanted)) {
      store.media.leases.release(path);
    }
    _leasesByItem[key] = wanted;
  }

  /// Releases every lease held for one pending item.
  void _releaseItemImages(String itemKey) {
    final held = _leasesByItem.remove(itemKey);
    if (held == null) {
      return;
    }
    for (final path in held) {
      store.media.leases.release(path);
    }
  }

  /// Releases every lease of this session.
  void _releaseAllImages() {
    for (final itemKey in _leasesByItem.keys.toList()) {
      _releaseItemImages(itemKey);
    }
  }

  /// Invalidates the confirmation after any input change.
  void _touch() {
    _inputVersion++;
    _preview = null;
    _issues = const <String, BatchItemIssue>{};
    _formError = null;
    _notify();
    _scheduleDraftSave();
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
      // Land the last snapshot first: a committed batch clears the slot.
      await flushDraft();
      final result = await store.batch.commitInsert(
        _request(),
        confirmation: confirmation,
        clearDraft: DraftSlot.batch,
      );
      _preview = result.preview;
      if (result.committed) {
        _saved = true;
        _committed = true;
        _draftDebouncer.cancel();
        _draftSaved = false;
        _items.clear();
        // Every committed item now owns its images through SQLite, so the
        // session leases are no longer needed.
        _releaseAllImages();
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
    _draftDebouncer.cancel();
    // Leaving the list abandons the pending items: their uncommitted images
    // stop being protected and the next cleanup pass may collect them. The
    // page deletes the draft itself when the user confirms discarding.
    _releaseAllImages();
    super.dispose();
  }
}

/// Exposed for pages that need the display name of an account.
String accountDisplayName(Account account) =>
    account.groupName == null ? account.name : '${account.groupName} / ${account.name}';
