import 'dart:async';

import 'package:material_ui/material_ui.dart'
    show ChangeNotifier, TextEditingController, TimeOfDay;

import '../../../../data/media/media_coordinator.dart';
import '../../../../data/media/media_file_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../../domain/repositories/exchange_rate_repository.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../../domain/repositories/transaction_draft_repository.dart';
import '../../../../domain/repositories/transaction_repository.dart';
import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/currency_review.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../core/async_part.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../../domain/models/transaction_draft.dart';
import 'attachment_staging.dart';
import 'draft_session.dart';

export 'attachment_staging.dart' show FormAttachment;
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/models/exchange_rate.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/exchange_rate_rules.dart';
import '../../../../domain/services/exchange_rate_sources.dart';
import '../../../../domain/services/adjustment_rules.dart';
import '../../../../domain/services/transaction_field_rules.dart';

/// Outcome of attempting to save the form.
class TransactionSaveResult {
  const TransactionSaveResult._({
    required this.succeeded,
    this.preview,
    this.needsConfirmation = false,
    this.pendingItem,
  });

  const TransactionSaveResult.success() : this._(succeeded: true);

  const TransactionSaveResult.confirmDifference(AdjustmentPreview preview)
    : this._(succeeded: false, preview: preview, needsConfirmation: true);

  /// Collect mode result: the form produced a pending snapshot, nothing was
  /// written and no committed id exists yet.
  const TransactionSaveResult.collected(BatchPendingItem item)
    : this._(succeeded: true, pendingItem: item);

  final bool succeeded;
  final AdjustmentPreview? preview;
  final bool needsConfirmation;

  /// Pending snapshot returned in collect mode.
  final BatchPendingItem? pendingItem;
}

/// What restoring a draft had to repair.
class DraftRestoreReport {
  const DraftRestoreReport({
    this.problems = const <String>[],
    this.originalMissing = false,
  });

  /// Human readable repairs, e.g. a deleted account or a missing image.
  final List<String> problems;

  /// True when the edited transaction no longer exists and the slot was
  /// dropped instead of restored.
  final bool originalMissing;

  bool get hasProblems => problems.isNotEmpty;
}

/// State and behaviour behind the transaction form.
class TransactionFormController extends ChangeNotifier {
  TransactionFormController({
    required this.transactions,
    required this.accountRepository,
    required this.categories,
    required this.tags,
    required this.drafts,
    required this.timeService,
    required this.mediaFiles,
    required this.currencies,
    required this.settings,
    required this.picker,
    required this.media,
    required this.exchangeRates,
    this.transactionId,
    TransactionKind? initialKind,
    this.initialAccountId,
    this.initialOccurredAt,
    this.pendingItem,
    this.collectOnly = false,
  }) : _kind = initialKind ?? pendingItem?.kind ?? TransactionKind.expense {
    for (final controller in <TextEditingController>[
      amountController,
      destinationAmountController,
      targetController,
      noteController,
    ]) {
      controller.addListener(_onTextChanged);
    }
    amountController.addListener(_onAmountTextChanged);
    destinationAmountController.addListener(_onAmountTextChanged);
  }

  final TransactionRepository transactions;
  final AccountRepository accountRepository;
  final CategoryRepository categories;
  final TagRepository tags;
  final TransactionDraftRepository drafts;
  final LedgerTimeService timeService;
  final MediaFileStore mediaFiles;
  final CurrencyLookup currencies;
  final SettingsRepository settings;
  final MediaPicker picker;
  final MediaCoordinator media;
  final ExchangeRateRepository exchangeRates;
  final int? transactionId;
  final int? initialAccountId;

  /// Optional date, time and zone used only when creating a new transaction.
  ///
  /// Editing a saved record and re-editing a pending batch item both keep their
  /// own stored instant, so this never overwrites history or a batch snapshot.
  final LedgerTime? initialOccurredAt;

  /// Snapshot this form was opened from when editing a pending batch item.
  ///
  /// The snapshot keeps the batch local identity and the currency/precision the
  /// user reviewed, so re-editing an item can never silently reinterpret the
  /// stored minor units.
  final BatchPendingItem? pendingItem;

  /// Collect mode validates and returns a pending snapshot instead of writing.
  ///
  /// The single transaction page keeps using the default commit mode.
  final bool collectOnly;

  final TextEditingController amountController = TextEditingController();
  final TextEditingController destinationAmountController =
      TextEditingController();
  final TextEditingController targetController = TextEditingController();
  final TextEditingController noteController = TextEditingController();

  List<Account> _accounts = const <Account>[];
  List<CategoryTree> _categoryTrees = const <CategoryTree>[];
  List<Tag> _allTags = const <Tag>[];
  Set<int> _tagIds = const <int>{};
  TransactionListItem? _existingItem;
  TransactionKind _kind;
  int? _sourceId;
  int? _destinationId;
  Category? _category;
  DateTime _date = DateTime.now();
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  String _timezoneId = 'UTC';
  AdjustmentPreview? _preview;
  bool _keepDifference = false;
  String? _initialTargetText;
  bool _disposed = false;
  AsyncPart<bool> _part = const AsyncPart<bool>.loading();
  String _initialSnapshot = '';
  bool _submitting = false;
  int _previewToken = 0;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  String? _currencyReviewMessage;
  CurrencyReview? _sourceReview;
  CurrencyReview? _destinationReview;
  bool _fillingFields = false;
  bool _prefilled = false;
  String? _templateIssueMessage;
  late final AttachmentStaging _staging = AttachmentStaging(
    mediaFiles: mediaFiles,
    media: media,
    picker: picker,
    beforePick: flushDraft,
    onChanged: _onAttachmentsChanged,
    onNotify: _notify,
    isBlocked: () => _submitting,
    canRecoverLostImages: () => !collectOnly,
  );
  final DraftSession _draft = DraftSession();
  ExchangeRatesSnapshot? _rates;
  int? _lastSuggestedDestinationMinor;
  String? _lastSuggestedCurrency;
  TransactionDraft? _recoverableDraft;

  TransactionKind get kind => _kind;

  List<Account> get accounts => _accounts;

  List<CategoryTree> get categoryTrees => _categoryTrees;

  /// Tags selected for this transaction, in management order.
  List<Tag> get selectedTags => <Tag>[
    for (final tag in _allTags)
      if (_tagIds.contains(tag.id)) tag,
  ];

  Set<int> get tagIds => <int>{..._tagIds};

  TransactionListItem? get existingItem => _existingItem;

  bool get isEditing => transactionId != null;

  bool get isEditingPendingItem => pendingItem != null;

  /// Explains why the stored currency snapshot no longer matches the account.
  String? get currencyReviewMessage => _currencyReviewMessage;

  /// Currency each amount side was reviewed with; null for a plain form.
  CurrencyReview? get sourceCurrencyReview => _sourceReview;
  CurrencyReview? get destinationCurrencyReview => _destinationReview;

  /// Whether this form already received a template copy.
  bool get isTemplatePrefilled => _prefilled;

  /// Unavailable references copied from the template, shown until repaired.
  String? get templateIssueMessage => _templateIssueMessage;

  bool get isLoading => _part.isLoading;

  /// Loading gate of the form's reference data.
  AsyncPart<bool> get part => _part;

  bool get isSubmitting => _submitting;

  /// Images of this form in display order.
  List<FormAttachment> get attachments => _staging.attachments;

  int get attachmentCount => _staging.count;

  bool get canAddAttachment => _staging.canAdd;

  /// File level reason the last image action failed, if any.
  String? get attachmentError => _staging.error;

  bool get isPickingMedia => _staging.isPicking;

  /// Draft slot of this form, or null when the batch list owns the input.
  DraftSlot? get draftSlot {
    if (collectOnly) {
      return null;
    }
    final id = transactionId;
    return id == null ? DraftSlot.newTransaction : DraftSlot.edit(id);
  }

  /// Whether the settings currently allow automatic snapshots.
  bool get autoSaveDraft => _draft.autoSave;

  /// Snapshot offered for continue/discard after [load].
  TransactionDraft? get recoverableDraft => _recoverableDraft;

  /// Whether the last snapshot attempt succeeded.
  bool get draftSaved => _draft.saved;

  /// Why the last snapshot attempt failed, if it did.
  String? get draftError => _draft.error;

  int? get sourceId => _sourceId;

  int? get destinationId => _destinationId;

  Category? get category => _category;

  DateTime get date => _date;

  TimeOfDay get time => _time;

  String get timezoneId => _timezoneId;

  AdjustmentPreview? get preview => _preview;

  bool get keepDifference => _keepDifference;

  String? get formError => _formError;

  Map<String, String> get fieldErrors => _fieldErrors;

  Account? get source =>
      _accounts.where((Account account) => account.id == _sourceId).firstOrNull;

  Account? get destination => _accounts
      .where((Account account) => account.id == _destinationId)
      .firstOrNull;

  bool get isCrossCurrency {
    final sourceAccount = source;
    final destinationAccount = destination;
    return sourceAccount != null &&
        destinationAccount != null &&
        sourceAccount.currency.code != destinationAccount.currency.code;
  }

  bool get requiresDestination => _kind == TransactionKind.transfer;

  bool get requiresCategory => _kind.requiresCategory;

  bool get isAdjustment => _kind == TransactionKind.adjustment;

  bool get hasSelectableCategories =>
      _categoryTrees.any((CategoryTree tree) => tree.isSelectable);

  LedgerTime get occurredTime => timeService.resolveLocal(
    wall: DateTime(
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
    ),
    timezoneId: _timezoneId,
  );

  Future<void> load() async {
    _part = _part.withLoading(keepValue: false);
    _notify();
    var loaded = false;
    try {
      await _loadFields();
      _part = const AsyncPart<bool>.ready(true);
      loaded = true;
    } on Object catch (error) {
      _part = _part.withFailure(error, keepValue: false);
    }
    if (!_disposed) {
      notifyListeners();
    }
    if (loaded) {
      // Enable snapshots only after this rebuild, so opening a form never
      // schedules a write of its still empty fields.
      _draft.ready = true;
    }
  }

  Future<void> _loadFields() async {
    _draft.autoSave = await settings.loadAutoSaveDraft();
    final allAccounts = await accountRepository.loadAccounts();
    _rates = await exchangeRates.loadSnapshot();
    final item = transactionId == null
        ? null
        : await transactions.findTransaction(transactionId!);
    final existing = item?.record;
    _existingItem = item;
    final pending = pendingItem;
    final now = timeService.deviceNow();

    if (pending != null) {
      _timezoneId = pending.occurredAt.timezoneId;
      // `localWall` already carries the recorded zone's wall clock components.
      final wall = pending.occurredAt.localWall;
      _date = DateTime(wall.year, wall.month, wall.day);
      _time = TimeOfDay(hour: wall.hour, minute: wall.minute);
      _kind = pending.kind;
      _sourceId = pending.sourceAccountId;
      _destinationId = pending.destinationAccountId;
      _tagIds = <int>{...pending.tagIds};
      _staging.replaceAll(
        pending.attachments.map(FormAttachment.fromSelection),
      );
      noteController.text = pending.note;
      amountController.text = pending.amountText;
      destinationAmountController.text = pending.destinationAmountText;
      targetController.text = pending.targetText;
      if (pending.categoryId != null) {
        _category = await categories.findCategory(pending.categoryId!);
      }
      _accounts = allAccounts
          .where(
            (Account account) =>
                !account.effectivelyHidden ||
                account.id == pending.sourceAccountId ||
                account.id == pending.destinationAccountId,
          )
          .toList();
      _allTags = await tags.loadTags();
      _currencyReviewMessage = _reviewCurrencySnapshot(pending, allAccounts);
      await _loadCategories();
      _initialSnapshot = _snapshot();
      _notify();
      await refreshAdjustmentPreview();
      return;
    }

    final initial = existing?.occurredAt ?? initialOccurredAt;
    _timezoneId = initial?.timezoneId ?? now.timezoneId;
    // `localWall` already carries the recorded zone's wall clock components.
    final wall = initial?.localWall ?? now.localWall;
    _date = DateTime(wall.year, wall.month, wall.day);
    _time = TimeOfDay(hour: wall.hour, minute: wall.minute);
    _kind = existing?.kind ?? _kind;
    _sourceId =
        existing?.sourceAccountId ??
        initialAccountId ??
        allAccounts
            .where((Account account) => !account.effectivelyHidden)
            .firstOrNull
            ?.id;
    _destinationId = existing?.destinationAccountId;

    // Keep hidden references available when editing, but hide them for new
    // selections.
    _accounts = allAccounts.where((Account account) {
      if (!account.effectivelyHidden) {
        return true;
      }
      return account.id == existing?.sourceAccountId ||
          account.id == existing?.destinationAccountId;
    }).toList();

    _allTags = await tags.loadTags();
    if (existing != null) {
      _tagIds = <int>{for (final tag in item!.tags) tag.id};
    }
    _staging.setSaved(item?.attachments ?? const <TransactionAttachment>[]);
    if (existing != null) {
      final currency = _currencyFor(existing.currencyCode);
      amountController.text = _plainAmount(
        BigInt.from(existing.amountMinor),
        currency,
      );
      if (existing.destinationAmountMinor != null &&
          existing.destinationCurrencyCode != null) {
        final destinationCurrency = _currencyFor(
          existing.destinationCurrencyCode!,
        );
        destinationAmountController.text = _plainAmount(
          BigInt.from(existing.destinationAmountMinor!),
          destinationCurrency,
        );
      }
      noteController.text = existing.note;
      if (existing.categoryId != null) {
        _category = await categories.findCategory(existing.categoryId!);
      }
    }
    await _loadCategories();
    if (existing != null && existing.kind == TransactionKind.adjustment) {
      await _prepareAdjustmentEdit(existing);
    }
    _initialSnapshot = _snapshot();
    _notify();
    await refreshAdjustmentPreview();
    await _readRecoverableDraft();
  }

  /// Reads the stored snapshot of this form's slot, if it can still be used.
  ///
  /// An edit slot whose transaction disappeared is deleted instead of offered,
  /// because resuming it could only create a replacement transaction.
  Future<void> _readRecoverableDraft() async {
    final slot = draftSlot;
    if (slot == null) {
      _recoverableDraft = null;
      return;
    }
    final draft = await drafts.find(slot);
    if (draft == null) {
      _recoverableDraft = null;
      return;
    }
    if (slot.kind == DraftSlotKind.edit && _existingItem == null) {
      await drafts.delete(slot);
      _recoverableDraft = null;
      return;
    }
    _recoverableDraft = draft;
  }

  /// Schedules one snapshot after the configured quiet period.
  void _scheduleDraftSave() {
    if (_disposed) {
      return;
    }
    if (draftSlot == null) {
      return;
    }
    _draft.schedule(_persistDraft);
  }

  void _onTextChanged() {
    if (_disposed || !_draft.ready) {
      return;
    }
    _scheduleDraftSave();
  }

  /// Typing an amount after the account currency changed is the re-review.
  ///
  /// The user sees the currency suffix of the current account and the amount
  /// text they now wrote; the stored review follows it, so a deliberate edit is
  /// not blocked by an old snapshot. Values written programmatically keep their
  /// own snapshot instead.
  void _onAmountTextChanged() {
    if (_disposed || _fillingFields) {
      return;
    }
    final sourceAccount = source;
    if (_sourceReview != null &&
        sourceAccount != null &&
        !_sourceReview!.matches(sourceAccount.currency)) {
      _sourceReview = CurrencyReview.of(sourceAccount.currency);
    }
    final destinationAccount = destination;
    if (_destinationReview != null &&
        destinationAccount != null &&
        !_destinationReview!.matches(destinationAccount.currency)) {
      _destinationReview = CurrencyReview.of(destinationAccount.currency);
    }
    _applyRateSuggestion();
  }

  /// Writes the latest snapshot of this slot.
  Future<void> _persistDraft() async {
    final slot = draftSlot;
    if (slot == null || _draft.committed || !_draft.autoSave) {
      return;
    }
    try {
      await drafts.save(
        slot,
        _draftPayload(),
        images: <DraftImages>[DraftImages(selections: attachmentSelections)],
      );
      _draft.markSaved();
      // The draft rows reference the published files from now on, so this edit
      // session does not have to keep protecting them.
      releaseMediaLeases();
    } on Object {
      _draft.markFailed('草稿未能保存，离开后可能无法恢复');
    }
  }

  /// Suggestion hint of the received amount, null when no suggestion is live.
  ///
  /// The hint disappears as soon as the user changes the received amount,
  /// because the form no longer shows a value that the rate produced.
  String? get rateSuggestionHint {
    if (!_isSuggestionLive) {
      return null;
    }
    return '已按汇率换算并截断到目标币种小数位 · 汇率来源：$_suggestionRateSource';
  }

  /// Where the rates behind the suggestion came from, for the hint only.
  String get _suggestionRateSource {
    final sourceAccount = source;
    final destinationAccount = destination;
    final usesOverride =
        sourceAccount != null &&
            _rates?.entryFor(sourceAccount.currency.code)?.origin ==
                ExchangeRateOrigin.manualOverride ||
        destinationAccount != null &&
            _rates?.entryFor(destinationAccount.currency.code)?.origin ==
                ExchangeRateOrigin.manualOverride;
    if (usesOverride) {
      return ExchangeRateOrigin.manualOverride.label;
    }
    final sourceId = _rates?.sourceId;
    return sourceId == null
        ? kManualExchangeRateSourceName
        : ExchangeRateSources.displayNameOf(sourceId);
  }

  /// Reference amount of the source amount in the base currency.
  ///
  /// Presentation only: it never takes part in validation, saving or the
  /// account balance, and it is absent when the currency has no rate.
  String? get baseCurrencyReference {
    final account = source;
    if (account == null || account.currency.code == kBaseCurrencyCode) {
      return null;
    }
    final base = currencies.find(kBaseCurrencyCode);
    final rate = _rates?.rateFor(account.currency.code);
    if (base == null || rate == null) {
      return null;
    }
    final amount = Money.parse(amountController.text, account.currency);
    if (!amount.isValid) {
      return null;
    }
    final converted = ExchangeRateRules.convertMinorAmount(
      amountMinor: amount.minorAmount!,
      source: account.currency,
      target: base,
      sourceRateScaled: rate,
      targetRateScaled: kExchangeRateScale,
    );
    if (converted == null || converted <= 0) {
      return null;
    }
    return '≈ ${Money.formatWithCode(BigInt.from(converted), base)}';
  }

  bool get _isSuggestionLive {
    if (_lastSuggestedDestinationMinor == null) {
      return false;
    }
    final account = destination;
    if (account == null || account.currency.code != _lastSuggestedCurrency) {
      return false;
    }
    final current = Money.parse(
      destinationAmountController.text,
      account.currency,
    );
    return current.isValid &&
        current.minorAmount == _lastSuggestedDestinationMinor;
  }

  /// Fills the received amount from the rates when, and only when, the user has
  /// not taken over that field.
  ///
  /// The stored values are untouched: the suggestion writes the same text field
  /// the user would type, so saving still uses both entered amounts and a value
  /// that departs from the rate never blocks saving. An unset rate on either
  /// side changes nothing.
  void _applyRateSuggestion() {
    if (_disposed || _part.isLoading || _fillingFields || _draft.committed) {
      return;
    }
    if (_kind != TransactionKind.transfer) {
      return;
    }
    final sourceAccount = source;
    final destinationAccount = destination;
    if (sourceAccount == null || destinationAccount == null) {
      return;
    }
    _lastSuggestedCurrency = destinationAccount.currency.code;
    final sourceAmount = Money.parse(
      amountController.text,
      sourceAccount.currency,
    );
    if (!sourceAmount.isValid) {
      return;
    }
    final converted = ExchangeRateRules.convertMinorAmount(
      amountMinor: sourceAmount.minorAmount!,
      source: sourceAccount.currency,
      target: destinationAccount.currency,
      sourceRateScaled: _rates?.rateFor(sourceAccount.currency.code),
      targetRateScaled: _rates?.rateFor(destinationAccount.currency.code),
    );
    if (converted == null || converted <= 0) {
      // A missing rate leaves the field exactly as the user left it.
      return;
    }
    final current = Money.parse(
      destinationAmountController.text,
      destinationAccount.currency,
    );
    final currentMinor = current.isValid ? current.minorAmount : null;
    final isEmpty = destinationAmountController.text.trim().isEmpty;
    final matchesLast =
        currentMinor != null && currentMinor == _lastSuggestedDestinationMinor;
    if (!isEmpty && !matchesLast) {
      return;
    }
    _lastSuggestedDestinationMinor = converted;
    _fillingFields = true;
    destinationAmountController.text = _plainAmount(
      BigInt.from(converted),
      destinationAccount.currency,
    );
    _fillingFields = false;
  }

  TransactionDraftPayload _draftPayload() {
    String two(int value) => value.toString().padLeft(2, '0');
    return TransactionDraftPayload.single(
      DraftFormPayload(
        kind: _kind,
        amountText: amountController.text,
        destinationAmountText: destinationAmountController.text,
        targetText: targetController.text,
        sourceAccountId: _sourceId,
        destinationAccountId: _destinationId,
        categoryId: _category?.id,
        tagIds: <int>{..._tagIds},
        note: noteController.text,
        dateText: formatLocalDate(_date),
        timeText: '${two(_time.hour)}:${two(_time.minute)}',
        timezoneId: _timezoneId,
        sourceCurrencyCode: _sourceReview?.code,
        sourceCurrencyMinorDigits: _sourceReview?.minorDigits,
        destinationCurrencyCode: _destinationReview?.code,
        destinationCurrencyMinorDigits: _destinationReview?.minorDigits,
      ),
    );
  }

  /// Runs a waiting snapshot now, e.g. before committing or leaving.
  Future<void> flushDraft() => _draft.flush();

  /// Deletes this slot's snapshot; its exclusive images become collectable.
  Future<void> discardDraft() async {
    final slot = draftSlot;
    if (slot == null) {
      return;
    }
    _draft.cancel();
    await drafts.delete(slot);
    _draft.reset();
    _recoverableDraft = null;
  }

  /// Copies [seed] into this brand new form.
  ///
  /// The copy carries every saved field, the reviewed currencies of both amount
  /// sides and the occurrence instant taken from the clock service at the
  /// moment of application. Images already in the form are kept and nothing is
  /// written to the ledger; a visible template that later changes or disappears
  /// cannot alter this form.
  Future<void> applyTemplateSeed(
    TemplateApplicationSeed seed, {
    required LedgerTime occurredAt,
  }) async {
    _fillingFields = true;
    try {
      _kind = seed.kind;
      _sourceId = seed.sourceAccountId;
      _destinationId = seed.destinationAccountId;
      _sourceReview = seed.sourceCurrency;
      _destinationReview = seed.destinationCurrency;
      // Hidden saved references must stay displayable; the write still refuses
      // a new transaction that keeps them without repair.
      _accounts = await accountRepository.loadAccounts();
      _allTags = await tags.loadTags();
      _category = seed.categoryId == null
          ? null
          : await categories.findCategory(seed.categoryId!);
      _tagIds = <int>{...seed.tagIds};
      noteController.text = seed.note;
      final sourceAccount = source;
      if (sourceAccount != null) {
        amountController.text = _plainAmount(
          BigInt.from(seed.amountMinor),
          sourceAccount.currency,
        );
      }
      final destinationAccount = destination;
      if (destinationAccount != null && seed.destinationAmountMinor != null) {
        destinationAmountController.text = _plainAmount(
          BigInt.from(seed.destinationAmountMinor!),
          destinationAccount.currency,
        );
      } else {
        destinationAmountController.clear();
      }
      _timezoneId = occurredAt.timezoneId;
      final wall = occurredAt.localWall;
      _date = DateTime(wall.year, wall.month, wall.day);
      _time = TimeOfDay(hour: wall.hour, minute: wall.minute);
      _fieldErrors = const <String, String>{};
      _formError = null;
      _templateIssueMessage = seed.issues.isEmpty
          ? null
          : seed.issues.map((issue) => issue.message).join('；');
      await _loadCategories();
    } finally {
      _fillingFields = false;
    }
    _prefilled = true;
    // Prefilled content is pending input: it is dirty against the blank form
    // and, with auto save on, schedules its first snapshot right away.
    _notify();
    _scheduleDraftSave();
  }

  /// Restores [draft] into this form, repairing stale references.
  ///
  /// Everything that can be kept stays; a missing account, category, tag or
  /// file is named so the user can repair it before submitting.
  Future<DraftRestoreReport> restoreDraft(TransactionDraft draft) async {
    final form = draft.payload.form;
    if (form == null) {
      return const DraftRestoreReport(problems: <String>['草稿格式不受支持']);
    }
    final problems = <String>[];
    final errors = <String, String>{};

    _fillingFields = true;
    _kind = form.kind;
    amountController.text = form.amountText;
    destinationAmountController.text = form.destinationAmountText;
    targetController.text = form.targetText;
    noteController.text = form.note;

    if (form.dateText.isNotEmpty) {
      try {
        final date = parseLocalDate(form.dateText);
        _date = DateTime(date.year, date.month, date.day);
        final parts = form.timeText.split(':');
        if (parts.length == 2) {
          final hour = int.tryParse(parts[0]);
          final minute = int.tryParse(parts[1]);
          if (hour != null && minute != null) {
            _time = TimeOfDay(hour: hour, minute: minute);
          }
        }
      } on Object {
        problems.add('草稿中的日期已损坏');
        errors['occurredAt'] = '草稿中的日期已损坏';
      }
    }
    final zone = form.timezoneId;
    if (zone != null && zone.isNotEmpty) {
      _timezoneId = zone;
    }

    final sourceId = form.sourceAccountId;
    if (sourceId != null && _accounts.every((a) => a.id != sourceId)) {
      _sourceId = null;
      problems.add('原账户已不存在，请重新选择');
      errors['sourceAccountId'] = '原账户已不存在';
    } else {
      _sourceId = sourceId;
    }
    final destinationId = form.destinationAccountId;
    if (destinationId != null &&
        _accounts.every((a) => a.id != destinationId)) {
      _destinationId = null;
      problems.add('原转入账户已不存在，请重新选择');
      errors['destinationAccountId'] = '原转入账户已不存在';
    } else {
      _destinationId = destinationId;
    }

    _category = form.categoryId == null
        ? null
        : await categories.findCategory(form.categoryId!);
    if (form.categoryId != null && _category == null) {
      problems.add('原分类已不存在，请重新选择');
      errors['categoryId'] = '原分类已不存在';
    }

    _allTags = await tags.loadTags();
    final availableTagIds = <int>{for (final tag in _allTags) tag.id};
    final missingTags = form.tagIds.difference(availableTagIds);
    _tagIds = form.tagIds.intersection(availableTagIds);
    if (missingTags.isNotEmpty) {
      problems.add('部分标签已不存在，已移除');
      errors['tagIds'] = '部分标签已不存在';
    }

    final images = <FormAttachment>[];
    for (final image in draft.imagesFor('')) {
      if (await mediaFiles.exists(image.relativePath)) {
        images.add(
          FormAttachment.fromSelection(
            AttachmentSelection.existing(
              image.mediaId,
              relativePath: image.relativePath,
              mimeType: image.mimeType,
            ),
          ),
        );
      } else {
        problems.add('有一张图片已不可用，请重新选择');
      }
    }
    if (images.length != draft.imagesFor('').length) {
      _staging.reportError('有一张图片已不可用，请重新选择');
    }
    _staging.replaceAll(images);

    // The payload carries the currency the stored amount was reviewed with.
    // Older payloads without the fields keep the previous restore behaviour.
    final sourceCode = form.sourceCurrencyCode;
    final sourceDigits = form.sourceCurrencyMinorDigits;
    _sourceReview = sourceCode == null || sourceDigits == null
        ? null
        : CurrencyReview(code: sourceCode, minorDigits: sourceDigits);
    final destinationCode = form.destinationCurrencyCode;
    final destinationDigits = form.destinationCurrencyMinorDigits;
    _destinationReview = destinationCode == null || destinationDigits == null
        ? null
        : CurrencyReview(code: destinationCode, minorDigits: destinationDigits);
    _fillingFields = false;
    _prefilled = true;

    await _loadCategories();
    _fieldErrors = errors;
    _formError = problems.isEmpty ? null : '草稿中的部分内容需要修正';
    _recoverableDraft = null;
    _draft.saved = true;
    _initialSnapshot = _snapshot();
    _notify();
    if (_kind == TransactionKind.adjustment) {
      await refreshAdjustmentPreview();
    }
    return DraftRestoreReport(problems: problems);
  }

  /// Compares the frozen currency snapshot with the account row read now.
  ///
  /// Returning a message instead of overwriting the snapshot keeps the user's
  /// original input and forces an explicit review before the item is resaved.
  String? _reviewCurrencySnapshot(
    BatchPendingItem pending,
    List<Account> accounts,
  ) {
    final source = accounts
        .where((Account account) => account.id == pending.sourceAccountId)
        .firstOrNull;
    if (source == null) {
      return '原账户已不存在，请重新选择';
    }
    if (source.currency.code != pending.sourceCurrencyCode ||
        source.currency.minorDigits != pending.sourceCurrencyMinorDigits) {
      return '账户币种已从 ${pending.sourceCurrencyCode} 变为 '
          '${source.currency.code}，请重新核对金额';
    }
    final destinationId = pending.destinationAccountId;
    final destinationCode = pending.destinationCurrencyCode;
    if (destinationId != null && destinationCode != null) {
      final destination = accounts
          .where((Account account) => account.id == destinationId)
          .firstOrNull;
      if (destination == null) {
        return '原转入账户已不存在，请重新选择';
      }
      if (destination.currency.code != destinationCode) {
        return '转入账户币种已从 $destinationCode 变为 '
            '${destination.currency.code}，请重新核对实收金额';
      }
    }
    return null;
  }

  String _snapshot() {
    final finalTagIds = _tagIds.toList();
    return <Object?>[
      _kind,
      _sourceId,
      _destinationId,
      _category?.id,
      amountController.text.trim(),
      destinationAmountController.text.trim(),
      targetController.text.trim(),
      noteController.text.trim(),
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
      _timezoneId,
      (finalTagIds..sort()).join(','),
      for (final attachment in attachments)
        '${attachment.mediaId ?? attachment.relativePath}',
    ].join('|');
  }

  Future<void> _prepareAdjustmentEdit(TransactionRecord existing) async {
    final preview = await transactions.previewAdjustment(
      accountId: existing.sourceAccountId,
      occurredAt: existing.occurredAt,
      targetBalance: BigInt.zero,
      editingTransactionId: existing.id,
    );
    final target = preview.balanceBefore + BigInt.from(existing.amountMinor);
    final sourceCurrency = source?.currency;
    if (sourceCurrency == null) {
      return;
    }
    _initialTargetText = _plainAmount(target, sourceCurrency);
    targetController.text = _initialTargetText!;
    _keepDifference = true;
  }

  Future<void> _loadCategories() async {
    _categoryTrees = await categories.loadTrees(_kind, selectableOnly: true);
  }

  Future<void> setKind(TransactionKind kind) async {
    if (_kind == kind) {
      return;
    }
    _kind = kind;
    if (!kind.requiresCategory) {
      _category = null;
    } else if (_category != null && _category!.kind != kind) {
      _category = null;
    }
    if (kind != TransactionKind.transfer) {
      _destinationId = null;
      _destinationReview = null;
      destinationAmountController.clear();
    }
    _fieldErrors = const <String, String>{};
    _formError = null;
    await _loadCategories();
    if (kind != TransactionKind.adjustment) {
      _preview = null;
    }
    _notify();
    await refreshAdjustmentPreview();
  }

  void setSource(int? id) {
    _sourceId = id;
    if (_destinationId == id) {
      _destinationId = null;
      _destinationReview = null;
    }
    // An explicit choice is the re-review of this side.
    final account = source;
    _sourceReview = account == null
        ? null
        : CurrencyReview.of(account.currency);
    _applyRateSuggestion();
    _notify();
    _refreshPreviewQuietly();
  }

  void setDestination(int? id) {
    final previousCurrency = destination?.currency.code;
    _destinationId = id;
    final account = destination;
    _destinationReview = account == null
        ? null
        : CurrencyReview.of(account.currency);
    if (account?.currency.code != previousCurrency) {
      // A value computed for another currency is not a suggestion for this one.
      _lastSuggestedDestinationMinor = null;
      _lastSuggestedCurrency = null;
    }
    _applyRateSuggestion();
    _notify();
  }

  void setCategory(Category? category) {
    _category = category;
    _notify();
  }

  /// Replaces the complete tag selection of the form.
  void setTags(Set<int> ids) {
    _tagIds = <int>{...ids};
    _notify();
  }

  /// Reloads tag metadata after the picker may have created or changed tags.
  Future<void> reloadTags() async {
    _allTags = await tags.loadTags();
    _notify();
  }

  void setDateTime(DateTime date, TimeOfDay time) {
    _date = DateTime(date.year, date.month, date.day);
    _time = time;
    _notify();
    _refreshPreviewQuietly();
  }

  void setTimezoneId(String timezoneId) {
    _timezoneId = timezoneId;
    _notify();
    _refreshPreviewQuietly();
  }

  void setTargetText(String text) {
    if (_initialTargetText != null) {
      _keepDifference = text.trim() == _initialTargetText;
    }
    _refreshPreviewQuietly();
  }

  /// Recomputes the adjustment preview; safe to call from text listeners.
  Future<void> refreshAdjustmentPreview() async {
    if (!isAdjustment) {
      _preview = null;
      _notify();
      return;
    }
    final sourceAccount = source;
    if (sourceAccount == null) {
      _preview = null;
      _notify();
      return;
    }
    final target = Money.parse(
      targetController.text,
      sourceAccount.currency,
      allowNegative: true,
      allowZero: true,
    );
    if (!target.isValid) {
      _preview = null;
      _notify();
      return;
    }
    final token = ++_previewToken;
    try {
      final preview = await transactions.previewAdjustment(
        accountId: sourceAccount.id,
        occurredAt: occurredTime,
        targetBalance: BigInt.from(target.minorAmount!),
        editingTransactionId: transactionId,
      );
      if (token != _previewToken || _disposed) {
        return;
      }
      _preview = preview;
    } on Object {
      if (token == _previewToken && !_disposed) {
        _preview = null;
      }
    }
    _notify();
  }

  void _refreshPreviewQuietly() {
    if (isAdjustment) {
      refreshAdjustmentPreview();
    }
  }

  /// Imports the bundled presets for the current kind.
  Future<void> importPresets() async {
    await categories.importPresets(_kind);
    await _loadCategories();
    if (_category == null) {
      final first = _categoryTrees.firstOrNull;
      _category = first?.selectableChildren.firstOrNull ?? first?.root;
    }
    _notify();
  }

  /// Reloads categories after a category was created from the picker.
  Future<void> reloadCategories() async {
    await _loadCategories();
    _notify();
  }

  bool get isDirty => _snapshot() != _initialSnapshot;

  /// Validates the form fields and returns the parsed values.
  ///
  /// Shared by the commit path (single transaction) and the collect path
  /// (batch entry), so both reject exactly the same input.
  _ParsedForm _parseForm() {
    final errors = <String, String>{};
    final sourceAccount = source;
    if (sourceAccount == null) {
      errors['sourceAccountId'] = '请选择账户';
    }
    if (_currencyReviewMessage != null) {
      errors['sourceAccountId'] = _currencyReviewMessage!;
    }
    if (sourceAccount != null) {
      final reviewError = TransactionFieldRules.currencyReviewError(
        reviewed: _sourceReview,
        current: sourceAccount.currency,
      );
      if (reviewError != null) {
        errors['amount'] = reviewError;
      }
    }
    if (_kind == TransactionKind.transfer) {
      final destinationAccount = destination;
      final reviewError = destinationAccount == null
          ? null
          : TransactionFieldRules.currencyReviewError(
              reviewed: _destinationReview,
              current: destinationAccount.currency,
              field: 'destinationAmount',
            );
      if (reviewError != null) {
        errors['destinationAmount'] = reviewError;
      }
    }
    if (_tagIds.length > kMaxTransactionTags) {
      errors['tagIds'] = '最多选择 $kMaxTransactionTags 个标签';
    }
    final kind = _kind;
    final message = _currencyReviewMessage;

    BigInt? targetBalance;
    if (kind == TransactionKind.adjustment) {
      if (sourceAccount != null && errors.isEmpty) {
        if (_keepDifference) {
          // The commit path keeps the stored difference; a pending snapshot
          // always carries an explicit target instead.
          targetBalance = null;
        } else {
          final target = Money.parse(
            targetController.text,
            sourceAccount.currency,
            allowNegative: true,
            allowZero: true,
          );
          if (!target.isValid) {
            errors['targetBalance'] = target.message;
          } else {
            targetBalance = BigInt.from(target.minorAmount!);
          }
        }
      }
      return _ParsedForm(
        errors: errors,
        kind: kind,
        source: sourceAccount,
        amountMinor: null,
        destinationAmountMinor: null,
        targetBalance: targetBalance,
        currencyReviewMessage: message,
      );
    }

    int? amountMinor;
    int? destinationAmountMinor;
    if (sourceAccount != null && errors.isEmpty) {
      final amount = Money.parse(amountController.text, sourceAccount.currency);
      if (!amount.isValid) {
        errors['amount'] = amount.message;
      } else {
        amountMinor = amount.minorAmount;
      }
    }

    if (kind == TransactionKind.transfer) {
      final destinationAccount = destination;
      if (destinationAccount == null) {
        errors['destinationAccountId'] = '请选择转入账户';
      } else if (destinationAccount.id == sourceAccount?.id) {
        errors['destinationAccountId'] = '转出与转入账户不能相同';
      } else if (destinationAccount.currency.code !=
          sourceAccount?.currency.code) {
        final destinationAmount = Money.parse(
          destinationAmountController.text,
          destinationAccount.currency,
        );
        if (!destinationAmount.isValid) {
          errors['destinationAmount'] = destinationAmount.message;
        } else {
          destinationAmountMinor = destinationAmount.minorAmount;
        }
      }
    }

    if (kind.requiresCategory && _category == null) {
      errors['categoryId'] = '请选择分类';
    }

    return _ParsedForm(
      errors: errors,
      kind: kind,
      source: sourceAccount,
      amountMinor: amountMinor,
      destinationAmountMinor: destinationAmountMinor,
      targetBalance: targetBalance,
      currencyReviewMessage: message,
    );
  }

  Future<void> addImages({MediaPickSource source = MediaPickSource.gallery}) =>
      _staging.addImages(source: source);

  Future<int> recoverLostImages() => _staging.recoverLostImages();

  Future<void> replaceAttachment(
    int index, {
    MediaPickSource source = MediaPickSource.gallery,
  }) => _staging.replaceAttachment(index, source: source);

  void removeAttachment(int index) => _staging.removeAttachment(index);

  void moveAttachment(int index, int delta) =>
      _staging.moveAttachment(index, delta);

  Future<void> _refreshUnsavedState() async {
    _refreshPreviewQuietly();
    await Future<void>.value();
  }

  /// Refreshes the preview and schedules a snapshot after a media change.
  Future<void> _onAttachmentsChanged() async {
    await _refreshUnsavedState();
    _scheduleDraftSave();
  }

  /// Releases every lease this form holds.
  ///
  /// Called after a successful commit (the files are then referenced) and on
  /// dispose; files of a collected batch item keep their lease because the
  /// batch list takes it over.
  void releaseMediaLeases() => _staging.releaseLeases();

  List<AttachmentSelection> get attachmentSelections => _staging.selections;

  /// Builds the pending snapshot for the batch list.
  ///
  /// Nothing is written; the returned item keeps the batch local identity, the
  /// join sequence and the currency/precision the user reviewed.
  Future<TransactionSaveResult> collect({
    required String itemKey,
    required int joinSequence,
  }) async {
    _formError = null;
    final parsed = _parseForm();
    if (parsed.errors.isNotEmpty || parsed.source == null) {
      _setErrors(parsed.errors);
      return const TransactionSaveResult._(succeeded: false);
    }
    final sourceAccount = parsed.source!;
    final destinationAccount = destination;
    final occurredAt = occurredTime;
    final item = BatchPendingItem(
      itemKey: itemKey,
      joinSequence: joinSequence,
      kind: parsed.kind,
      sourceAccountId: sourceAccount.id,
      destinationAccountId: parsed.kind == TransactionKind.transfer
          ? destinationAccount?.id
          : null,
      categoryId: parsed.kind.requiresCategory ? _category!.id : null,
      sourceCurrencyCode: sourceAccount.currency.code,
      sourceCurrencyMinorDigits: sourceAccount.currency.minorDigits,
      destinationCurrencyCode: destinationAccount?.currency.code,
      destinationCurrencyMinorDigits: destinationAccount?.currency.minorDigits,
      amountMinor: parsed.amountMinor ?? 0,
      destinationAmountMinor: parsed.kind == TransactionKind.transfer
          ? parsed.destinationAmountMinor
          : null,
      targetBalance: parsed.targetBalance,
      occurredAt: occurredAt,
      note: noteController.text,
      amountText: amountController.text,
      destinationAmountText: destinationAmountController.text,
      targetText: targetController.text,
      tagIds: <int>{..._tagIds},
      attachments: attachmentSelections,
    );
    return TransactionSaveResult.collected(item);
  }

  Future<TransactionSaveResult> save({int? confirmedDifference}) async {
    // One submission at a time: a second tap while the first is in flight must
    // not create a second transaction.
    if (_submitting) {
      return const TransactionSaveResult._(succeeded: false);
    }
    _formError = null;
    if (collectOnly) {
      return const TransactionSaveResult._(succeeded: false);
    }
    final parsed = _parseForm();
    final sourceAccount = parsed.source;
    if (parsed.kind == TransactionKind.adjustment) {
      if (sourceAccount != null && parsed.errors.isEmpty) {
        setSubmitting(true);
        try {
          // Land the last snapshot first: the commit clears the slot itself.
          await flushDraft();
          final rawTarget = _keepDifference
              ? null
              : Money.parse(
                  targetController.text,
                  sourceAccount.currency,
                  allowNegative: true,
                  allowZero: true,
                );
          final result = await transactions.saveAdjustment(
            AdjustmentDraft(
              transactionId: transactionId,
              accountId: sourceAccount.id,
              occurredAt: occurredTime,
              targetBalance: _keepDifference
                  ? null
                  : BigInt.from(rawTarget!.minorAmount!),
              fixedDifferenceMinor: _keepDifference
                  ? existingItem!.record.amountMinor
                  : null,
              confirmedDifferenceMinor: confirmedDifference,
              note: noteController.text,
              tagIds: <int>{..._tagIds},
              attachments: attachmentSelections,
            ),
            clearDraft: draftSlot,
          );
          setSubmitting(false);
          if (result.needsConfirmation) {
            return TransactionSaveResult.confirmDifference(result.preview);
          }
          _draft.markCommitted();
          releaseMediaLeases();
          return const TransactionSaveResult.success();
        } on LedgerFailure catch (failure) {
          setSubmitting(false);
          _setErrors(failure.fieldErrors, message: failure.message);
          return const TransactionSaveResult._(succeeded: false);
        } on Object {
          setSubmitting(false);
          _setErrors(<String, String>{}, message: '保存失败，请重试');
          return const TransactionSaveResult._(succeeded: false);
        }
      }
    }

    if (parsed.errors.isNotEmpty || sourceAccount == null) {
      _setErrors(parsed.errors);
      return const TransactionSaveResult._(succeeded: false);
    }

    final input = TransactionInput(
      kind: parsed.kind,
      sourceAccountId: sourceAccount.id,
      destinationAccountId: parsed.kind == TransactionKind.transfer
          ? _destinationId
          : null,
      amountMinor: parsed.amountMinor!,
      destinationAmountMinor: parsed.kind == TransactionKind.transfer
          ? parsed.destinationAmountMinor
          : null,
      categoryId: parsed.kind.requiresCategory ? _category!.id : null,
      occurredAt: occurredTime,
      note: noteController.text,
      isOpeningBalance: false,
      tagIds: <int>{..._tagIds},
      attachments: attachmentSelections,
      sourceCurrencyReview: _sourceReview,
      destinationCurrencyReview: _destinationReview,
    );
    setSubmitting(true);
    try {
      await flushDraft();
      if (transactionId == null) {
        await transactions.createTransaction(input, clearDraft: draftSlot);
      } else {
        await transactions.updateTransaction(
          transactionId!,
          input,
          clearDraft: draftSlot,
        );
      }
      _draft.markCommitted();
      releaseMediaLeases();
      setSubmitting(false);
      return const TransactionSaveResult.success();
    } on LedgerFailure catch (failure) {
      setSubmitting(false);
      _setErrors(failure.fieldErrors, message: failure.message);
      return const TransactionSaveResult._(succeeded: false);
    } on Object {
      setSubmitting(false);
      _setErrors(<String, String>{}, message: '保存失败，请重试');
      return const TransactionSaveResult._(succeeded: false);
    }
  }

  void setSubmitting(bool value) {
    _submitting = value;
    _notify();
  }

  void _setErrors(Map<String, String> errors, {String? message}) {
    _fieldErrors = errors;
    _formError = message ?? (errors.isEmpty ? null : '请检查表单');
    _notify();
  }

  String _plainAmount(BigInt minor, Currency currency) {
    final digits = currency.minorDigits;
    final negative = minor.isNegative;
    final value = minor.abs();
    final divisor = BigInt.from(10).pow(digits);
    final whole = value ~/ divisor;
    final fraction = value % divisor;
    final buffer = StringBuffer();
    if (negative) {
      buffer.write('-');
    }
    buffer.write(whole.toString());
    if (digits > 0) {
      buffer
        ..write('.')
        ..write(fraction.toString().padLeft(digits, '0'));
    }
    return buffer.toString();
  }

  Currency _currencyFor(String code) => currencies.require(code);

  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
    _scheduleDraftSave();
  }

  @override
  void dispose() {
    final hasPendingSnapshot =
        _draft.isPending &&
        _draft.autoSave &&
        !_draft.committed &&
        draftSlot != null;
    _disposed = true;
    _draft.dispose();
    if (hasPendingSnapshot) {
      // The last edits never reached the debounce window; write them once and
      // let that write release the leases after the draft references the files.
      unawaited(_persistDraft());
    } else {
      releaseMediaLeases();
    }
    amountController.dispose();
    destinationAmountController.dispose();
    targetController.dispose();
    noteController.dispose();
    super.dispose();
  }
}

/// Parsed and validated form fields.
class _ParsedForm {
  const _ParsedForm({
    required this.errors,
    required this.kind,
    required this.source,
    required this.amountMinor,
    required this.destinationAmountMinor,
    required this.targetBalance,
    required this.currencyReviewMessage,
  });

  final Map<String, String> errors;
  final TransactionKind kind;
  final Account? source;
  final int? amountMinor;
  final int? destinationAmountMinor;
  final BigInt? targetBalance;
  final String? currencyReviewMessage;
}
