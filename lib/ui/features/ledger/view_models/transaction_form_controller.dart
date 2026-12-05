import 'package:material_ui/material_ui.dart'
    show ChangeNotifier, TextEditingController, TimeOfDay;

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/repositories/transaction_repository.dart';
import '../../../../domain/services/adjustment_rules.dart';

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

/// State and behaviour behind the transaction form.
class TransactionFormController extends ChangeNotifier {
  TransactionFormController({
    required this.store,
    this.transactionId,
    TransactionKind? initialKind,
    this.initialAccountId,
    this.initialOccurredAt,
    this.pendingItem,
    this.collectOnly = false,
  }) : _kind = initialKind ?? pendingItem?.kind ?? TransactionKind.expense;

  final LedgerStore store;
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
  bool _loading = true;
  String _initialSnapshot = '';
  bool _submitting = false;
  int _previewToken = 0;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  String? _currencyReviewMessage;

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

  bool get isLoading => _loading;

  bool get isSubmitting => _submitting;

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

  LedgerTime get occurredTime => store.timeService.resolveLocal(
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
    final allAccounts = await store.accounts.loadAccounts();
    final item = transactionId == null
        ? null
        : await store.transactions.findTransaction(transactionId!);
    final existing = item?.record;
    _existingItem = item;
    final pending = pendingItem;
    final now = store.timeService.deviceNow();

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
      noteController.text = pending.note;
      amountController.text = pending.amountText;
      destinationAmountController.text = pending.destinationAmountText;
      targetController.text = pending.targetText;
      if (pending.categoryId != null) {
        _category = await store.categories.findCategory(pending.categoryId!);
      }
      _accounts = allAccounts
          .where(
            (Account account) =>
                !account.effectivelyHidden ||
                account.id == pending.sourceAccountId ||
                account.id == pending.destinationAccountId,
          )
          .toList();
      _allTags = await store.tags.loadTags();
      _currencyReviewMessage = _reviewCurrencySnapshot(pending, allAccounts);
      await _loadCategories();
      _loading = false;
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

    _allTags = await store.tags.loadTags();
    if (existing != null) {
      _tagIds = <int>{for (final tag in item!.tags) tag.id};
    }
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
        _category = await store.categories.findCategory(existing.categoryId!);
      }
    }
    await _loadCategories();
    if (existing != null && existing.kind == TransactionKind.adjustment) {
      await _prepareAdjustmentEdit(existing);
    }
    _loading = false;
    _initialSnapshot = _snapshot();
    _notify();
    await refreshAdjustmentPreview();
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
    ].join('|');
  }

  Future<void> _prepareAdjustmentEdit(TransactionRecord existing) async {
    final preview = await store.transactions.previewAdjustment(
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
    _categoryTrees = await store.categories.loadTrees(
      _kind,
      selectableOnly: true,
    );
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
    }
    _notify();
    _refreshPreviewQuietly();
  }

  void setDestination(int? id) {
    _destinationId = id;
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
    _allTags = await store.tags.loadTags();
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
      final preview = await store.transactions.previewAdjustment(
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
    await store.categories.importPresets(_kind);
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
    );
    return TransactionSaveResult.collected(item);
  }

  Future<TransactionSaveResult> save({int? confirmedDifference}) async {
    _formError = null;
    if (collectOnly) {
      return const TransactionSaveResult._(
        succeeded: false,
      );
    }
    final parsed = _parseForm();
    final sourceAccount = parsed.source;
    if (parsed.kind == TransactionKind.adjustment) {
      if (sourceAccount != null && parsed.errors.isEmpty) {
        setSubmitting(true);
        try {
          final rawTarget = _keepDifference
              ? null
              : Money.parse(
                  targetController.text,
                  sourceAccount.currency,
                  allowNegative: true,
                  allowZero: true,
                );
          final result = await store.transactions.saveAdjustment(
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
            ),
          );
          setSubmitting(false);
          if (result.needsConfirmation) {
            return TransactionSaveResult.confirmDifference(result.preview);
          }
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
    );
    setSubmitting(true);
    try {
      if (transactionId == null) {
        await store.transactions.createTransaction(input);
      } else {
        await store.transactions.updateTransaction(transactionId!, input);
      }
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

  Currency _currencyFor(String code) => store.currencies.require(code);

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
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
