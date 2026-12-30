import '../../../data/repositories/money_repository.dart';
import '../../../domain/amount_calculation.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/rates.dart';
import '../../../domain/receipt.dart';
import '../../../domain/recurring.dart';
import '../../core/draft_lifecycle.dart';

class PaymentDraft {
  const PaymentDraft(
    this.account, {
    this.id,
    this.settled = '',
    this.actual = '',
  });
  final String? id;
  final String account;
  final String settled;
  final String actual;
  int? amount(String code) => parseAmount(settled, code);
}

class EntryViewModel extends DraftLifecycle {
  EntryViewModel(
    this._repository, {
    this.original,
    Ledger? initialBook,
    String? initialAccount,
    this.template,
    this.editingTemplate = false,
    this.recurringTask,
    Entry? templateSource,
    CategoryType initialType = CategoryType.expense,
  }) : assert(templateSource == null || editingTemplate),
       assert(original == null || template == null && !editingTemplate) {
    final old = original ?? templateSource;
    final preset = template;
    _templateName = preset?.name ?? templateSource?.label ?? '';
    _book =
        old?.items.first.ledger ??
        preset?.book ??
        initialBook ??
        data.books.first;
    _followBook =
        old == null &&
        initialAccount == null &&
        (preset == null || preset.payments.isEmpty);
    final first = initialAccount ?? data.defaultPaymentAccount(book);
    _type = old?.type ?? preset?.type ?? CategoryType.expense;
    _code = old?.code ?? preset?.code ?? data.accounts[first]!.code;
    _time =
        original?.time ??
        recurringTask?.occurrence.plannedTime ??
        DateTime.now();
    _offset =
        original?.offset ??
        recurringTask?.rule.utcOffsetMinutes ??
        _time.timeZoneOffset.inMinutes;
    final value = old?.total ?? preset?.total;
    _amount = value == null ? '' : formatAmount(value, code);
    final initial = old?.items.first.category ?? preset?.category;
    _category = initial == null
        ? _suggestedCategory
        : (data.categories.category(initial.id) ?? initial);
    _pickedCategory = preset != null || templateSource != null;
    _snapshots = original?.fx ?? const {};
    _rate =
        _snapshots[data.base] ??
        (original == null ? data.quote(code, on: local) : null);
    if (preset != null) {
      _title = preset.title;
      _note = preset.note;
      _useCurrentBook = editingTemplate && preset.book == null;
      _useDefaultPayment = editingTemplate && preset.payments.isEmpty;
      _afterEquals = preset.total != null;
      _items.addAll(preset.items);
      if (!missingItems) _confirmed = sumOf(_items);
      if (preset.payments.isEmpty) _payments.add(PaymentDraft(first));
      for (final payment in preset.payments) {
        final currency = data.accounts[payment.account]!.code;
        _payments.add(
          PaymentDraft(
            payment.account,
            settled: payment.settled == null
                ? ''
                : formatAmount(payment.settled!, code),
            actual: payment.actual == null
                ? ''
                : formatAmount(payment.actual!, currency),
          ),
        );
      }
      _checkTemplateAvailability();
      beginDraft();
      return;
    }
    if (old == null) {
      _payments.add(PaymentDraft(first));
      if (initialType != type) changeType(initialType);
      beginDraft();
      return;
    }
    _title = old.title;
    _note = old.note;
    _photos = original?.photos ?? const [];
    final item = old.items.first;
    if (!transfer &&
        (old.items.length > 1 ||
            item.quantity != 1000 ||
            item.fixedDiscount != null ||
            item.amount != old.total ||
            item.name != item.category.label)) {
      _items.addAll(old.items);
    }
    _confirmed = sumOf(old.items);
    if (old.items.isNotEmpty) {
      _category =
          data.categories.category(old.items.first.category.id) ??
          old.items.first.category;
    }
    for (final m in old.movements) {
      _payments.add(
        PaymentDraft(
          m.accountId,
          id: m.id,
          settled: formatAmount(m.settled, code),
          actual: formatAmount(
            m.amount.abs(),
            data.accounts[m.accountId]!.code,
          ),
        ),
      );
    }
    beginDraft();
  }

  final MoneyRepository _repository;
  final Entry? original;
  final EntryTemplate? template;
  final bool editingTemplate;
  final RecurringTask? recurringTask;
  bool _useCurrentBook = false, _useDefaultPayment = false;
  bool get useCurrentBook => _useCurrentBook && _items.isEmpty;
  bool get useDefaultPayment =>
      _useDefaultPayment && !transfer && _payments.length == 1;
  bool get missingItems => _items.any((item) => item.needsInput);
  Journal get data => _repository.data;
  late String _code, _amount;
  String? _expression, _calculationError;
  bool _afterEquals = false;
  late DateTime _time;
  late int _offset;
  late Ledger _book;
  late Category _category;
  late CategoryType _type;
  late bool _followBook;
  bool _pickedCategory = false;
  List<Category>? _frequent;
  String? _templateUnavailable;
  late Map<String, Quote> _snapshots;
  Quote? _rate;
  late String _templateName;
  String _title = '', _note = '';
  List<String> _photos = const [];
  final _items = <Item>[];
  final _payments = <PaymentDraft>[];
  int? _confirmed;

  String get code => _code;
  String get amount => _amount;
  String? get expression => _expression;
  String? get calculationError => _calculationError;
  int? get total => parseAmount(_amount, code);
  DateTime get local => _time.toUtc().add(Duration(minutes: _offset));
  Ledger get book => _book;
  Category get category => _category;
  List<Category> get frequent =>
      _frequent ??= data.frequentCategories(book, type, options);
  Category? get _firstOption => frequent.firstOrNull ?? options.firstOrNull;
  Category get _suggestedCategory => _firstOption ?? Category.dairy;
  bool get hasSelectableCategory => _firstOption != null;
  bool _canUseCategory(Category category, Ledger ledger) =>
      data.categories.visible(category.id, ledger.id) ||
      original?.items.any(
            (item) => item.category.id == category.id && item.ledger == ledger,
          ) ==
          true;
  bool get categoryUnavailable => !_canUseCategory(category, book);
  bool get _categoriesAvailable => _items.isEmpty
      ? !categoryUnavailable
      : _items.every((item) => _canUseCategory(item.category, item.ledger));
  String? get templateCategoryNotice => _templateUnavailable;
  String? get categoryNotice =>
      templateCategoryNotice ??
      (_categoriesAvailable ? null : '有分类已隐藏或不在当前账本可选范围，请重新选择分类后再保存');
  void clearTemplateCategoryNotice() {
    if (_templateUnavailable == null) return;
    _templateUnavailable = null;
    draftChanged();
  }

  CategoryType get type => _type;
  Quote? get rate => _rate;
  bool get transfer => type == CategoryType.transfer;
  bool get income => type == CategoryType.income;
  List<String> get photos => _photos;
  List<Item> get items => List.unmodifiable(_items);
  List<PaymentDraft> get payments => List.unmodifiable(_payments);

  String get templateName => _templateName;
  set templateName(String value) => setTemplateName(value);

  String get title => _title;
  set title(String value) => setTitle(value);

  String get note => _note;
  set note(String value) => setNote(value);

  void setTemplateName(String value) {
    if (_templateName == value) return;
    _templateName = value;
    draftChanged();
  }

  void setTitle(String value) {
    if (_title == value) return;
    _title = value;
    draftChanged();
  }

  void setNote(String value) {
    if (_note == value) return;
    _note = value;
    draftChanged();
  }

  int get remaining =>
      (total ?? 0) -
      _payments.fold<int>(0, (sum, r) => sum + (r.amount(code) ?? 0));
  ReceiptTotals? get totals => _items.isEmpty
      ? null
      : ReceiptTotals(_items, total, confirmedSubtotal: _confirmed ?? -1);

  static List<Object?>? _quoteState(Quote? quote) => quote == null
      ? null
      : [
          quote.from,
          quote.to,
          quote.day,
          quote.rate,
          quote.manual,
          quote.providerId,
          quote.numerator,
          quote.denominator,
          quote.fetched,
        ];

  static List<Object?> _itemState(Item item) => [
    item.id,
    item.originalItemId,
    item.returnedQuantity,
    item.name,
    item.price,
    item.quantity,
    item.ledger.id,
    item.category.id,
    item.fixedDiscount,
  ];

  static List<Object?> _paymentState(PaymentDraft payment) => [
    payment.id,
    payment.account,
    payment.settled,
    payment.actual,
  ];

  @override
  Object? draftState() {
    final fxKeys = _snapshots.keys.toList()..sort();
    return [
      _title,
      _note,
      _templateName,
      _templateUnavailable,
      _photos,
      _code,
      _amount,
      _expression,
      _time.microsecondsSinceEpoch,
      _offset,
      _book.id,
      _category.id,
      _type.name,
      useCurrentBook,
      useDefaultPayment,
      _followBook,
      _items.isEmpty ? null : _confirmed,
      _quoteState(_rate),
      [
        for (final key in fxKeys) [key, _quoteState(_snapshots[key])],
      ],
      [for (final item in _items) _itemState(item)],
      [for (final payment in _payments) _paymentState(payment)],
    ];
  }

  bool get canSave =>
      !editingTemplate &&
      !busy &&
      !missingItems &&
      _categoriesAvailable &&
      (totals?.valid ?? true) &&
      _movements() != null;

  // The keypad edits one amount. Item prices, splits and a separate received
  // amount must stay visible in the form until the transaction is complete.
  bool get canUseKeypad =>
      original == null &&
      _items.isEmpty &&
      (_payments.length == 1 || transfer && _payments.last.actual.isEmpty) &&
      data.accounts[_payments.first.account]!.code == code;

  String? get foreignTransferCode {
    if (!transfer || _payments.length != 2) return null;
    final target = data.accounts[_payments.last.account]!.code;
    return target == code ? null : target;
  }

  String? get foreignPaymentCode {
    final target = data.accounts[_payments.first.account]!.code;
    return transfer || target == code ? null : target;
  }

  Iterable<Category> get itemCategories => data.entryCategories;

  Iterable<Category> newEntryCategories(Ledger ledger, CategoryType type) =>
      data.categories.newEntryOptions(type, ledger);

  String paymentLabel(int index) {
    if (transfer) return index == 0 ? '转出' : '转入';
    return income ? '到账' : '付款';
  }

  Iterable<Category> get options =>
      (useCurrentBook
              ? data.categories.selectableEverywhere(type, data.books)
              : data.categories.newEntryOptions(type, book))
          .where((category) => category.kind == type.primaryKind);

  void setAmount(String text) {
    _afterEquals = false;
    _expression = null;
    _calculationError = null;
    _amount = text;
    _confirmed = sumOf(_items);
    draftChanged();
  }

  void appendAmount(String key) {
    final fresh = _afterEquals && !amountOperator.hasMatch(key);
    final input = fresh ? '' : expression ?? amount;
    final next = appendAmountKey(input, key, code);
    if (input != next) _updateKeypad(next);
  }

  void backspace() {
    final input = expression ?? amount;
    if (input.isNotEmpty) _updateKeypad(input.substring(0, input.length - 1));
  }

  void _updateKeypad(String input) {
    if (!input.contains(amountOperator)) return setAmount(input);
    _afterEquals = false;
    _expression = input;
    _calculate();
    draftChanged();
  }

  void _calculate() {
    final input = expression!;
    _amount = '';
    _calculationError = null;
    if (amountOperator.hasMatch(input[input.length - 1])) return;
    try {
      _amount = formatAmount(calculateAmount(input, code), code);
    } on FormatException catch (error) {
      _calculationError = error.message;
    }
  }

  void finishCalculation() {
    if (expression == null || total == null) return;
    _expression = null;
    _afterEquals = true;
    draftChanged();
  }

  void setBook(Ledger book) {
    if (_book == book && !_useCurrentBook) return;
    _useCurrentBook = false;
    _book = book;
    _frequent = null;
    if (hasSelectableCategory &&
        original == null &&
        template == null &&
        !_pickedCategory) {
      _category = _firstOption!;
    }
    _applyBookAccount();
    _checkTemplateAvailability();
    draftChanged();
  }

  void followCurrentBook() {
    _useCurrentBook = true;
    _frequent = null;
    if (hasSelectableCategory &&
        template == null &&
        !_pickedCategory &&
        !options.contains(category)) {
      _category = _firstOption!;
    }
    _checkTemplateAvailability();
    draftChanged();
  }

  void followDefaultPayment() {
    _useDefaultPayment = editingTemplate && !transfer;
    _payments[0] = PaymentDraft(data.defaultPaymentAccount(book));
    draftChanged();
  }

  void setCategory(Category value) {
    _category = value;
    _pickedCategory = true;
    _checkTemplateAvailability();
    draftChanged();
  }

  bool get canSetDefaultAccount =>
      !editingTemplate &&
      original == null &&
      type == CategoryType.expense &&
      _payments.length == 1 &&
      _items.isEmpty;

  void _applyBookAccount() {
    if (!_followBook || !canSetDefaultAccount) return;
    final account = data.defaultPaymentAccount(book);
    if (_payments.first.account == account) return;
    _payments[0] = PaymentDraft(account);
    if (template == null) _resetCurrency(data.accounts[account]!.code);
  }

  Future<void> setDefaultAccount(String? account) async {
    if (!canSetDefaultAccount) return;
    await _write(completesDraft: false, () async {
      await _repository.setDefaultAccount(book, account);
      _followBook = true;
      _applyBookAccount();
    });
  }

  void setPhotos(List<String> photos) {
    _photos = List.unmodifiable(photos);
    draftChanged();
  }

  void changeTime(DateTime value, {int? offset}) {
    final changed = dayKey(local) != dayKey(value);
    _time = value;
    _offset = offset ?? value.timeZoneOffset.inMinutes;
    if (changed && original == null) _rate = data.quote(code, on: local);
    draftChanged();
  }

  void setRate(Quote quote) {
    _rate = quote;
    draftChanged();
  }

  void _resetCurrency(String next) {
    if (next == code) return;
    _code = next;
    if (expression != null) _calculate();
    _snapshots = const {};
    _rate = data.quote(code, on: local);
    for (final (i, row) in _payments.indexed) {
      _payments[i] = PaymentDraft(row.account, id: row.id);
    }
  }

  void changeCurrency(String next) {
    if (transfer || _items.isNotEmpty || next == code) return;
    _followBook = false;
    _resetCurrency(next);
    draftChanged();
  }

  void changeType(CategoryType next) {
    if (type == next || original != null || _items.isNotEmpty) return;
    final wasTransfer = transfer;
    _type = next;
    _frequent = null;
    _pickedCategory = false;
    if (hasSelectableCategory) _category = _firstOption!;
    if (transfer) {
      _useDefaultPayment = false;
      _resetCurrency(data.accounts[_payments.first.account]!.code);
      if (_payments.length > 2) _payments.removeRange(2, _payments.length);
      if (_payments.length == 1) {
        final second = data.accounts.keys
            .where((id) => id != _payments.first.account)
            .firstOrNull;
        if (second != null) _payments.add(PaymentDraft(second));
      }
    } else if (wasTransfer && _payments.length > 1) {
      _payments.removeLast();
    }
    _applyBookAccount();
    _checkTemplateAvailability();
    draftChanged();
  }

  void setItemCategory(int index, Category value) {
    final item = _items[index];
    _items[index] = Item(
      item.name,
      item.price,
      item.quantity,
      item.ledger,
      value,
      fixedDiscount: item.fixedDiscount,
      id: item.id,
      originalItemId: item.originalItemId,
      returnedQuantity: item.returnedQuantity,
    );
    _checkTemplateAvailability();
    draftChanged();
  }

  void setItem(Item item, {int? index}) {
    _useCurrentBook = false;
    if (index == null) {
      _items.add(item);
    } else {
      _items[index] = item;
    }
    if (total == sumOf(_items)) _confirmed = total;
    _checkTemplateAvailability();
    draftChanged();
  }

  void removeItem(int index) {
    _items.removeAt(index);
    if (_items.isEmpty &&
        (original != null || !options.contains(_category)) &&
        hasSelectableCategory) {
      _category = _firstOption!;
    }
    _checkTemplateAvailability();
    draftChanged();
  }

  void _checkTemplateAvailability() {
    if (template == null) return;
    final restricted = _items.isEmpty
        ? !data.categories.visible(category.id, book.id)
        : _items.any(
            (item) =>
                !data.categories.visible(item.category.id, item.ledger.id),
          );
    _templateUnavailable = restricted
        ? '模板中的分类已隐藏或不在当前账本可选范围，请重新选择分类后再保存'
        : null;
  }

  void confirmDiscount([List<Item>? adjusted]) {
    if (adjusted != null) {
      _items
        ..clear()
        ..addAll(adjusted);
    }
    _confirmed = sumOf(_items);
    draftChanged();
  }

  void selectPayment(int index, String id, {bool useAccountCurrency = false}) {
    if (!data.accounts.containsKey(id)) return;
    if (_payments.any((row) => row.account == id) &&
        !(index == 0 && useDefaultPayment)) {
      return;
    }
    _useDefaultPayment = false;
    if (index == 0) _followBook = false;
    if (index == _payments.length) {
      if (transfer && index >= 2) return;
      if (!transfer && index == 1) {
        final first = _payments.first;
        _payments[0] = PaymentDraft(
          first.account,
          id: first.id,
          actual: first.actual,
        );
      }
      _payments.add(PaymentDraft(id));
    } else {
      final row = _payments[index];
      _payments[index] = PaymentDraft(id, id: row.id, settled: row.settled);
    }
    if (transfer || useAccountCurrency) {
      _resetCurrency(data.accounts[_payments.first.account]!.code);
    }
    draftChanged();
  }

  void swapTransferAccounts() {
    if (!transfer || _payments.length != 2 || !canUseKeypad) return;
    _followBook = false;
    _payments.insert(0, _payments.removeLast());
    _resetCurrency(data.accounts[_payments.first.account]!.code);
    draftChanged();
  }

  void updatePayment(int index, {String? settled, String? actual}) {
    final row = _payments[index];
    _payments[index] = PaymentDraft(
      row.account,
      id: row.id,
      settled: settled ?? row.settled,
      actual: actual ?? row.actual,
    );
    draftChanged();
  }

  void removePayment(int index) {
    if (transfer || _payments.length == 1) return;
    if (index == 0) _followBook = false;
    _payments.removeAt(index);
    draftChanged();
  }

  List<Movement>? _movements() {
    final sum = total;
    if (sum == null || sum <= 0 || transfer && _payments.length != 2) {
      return null;
    }
    final result = <Movement>[];
    for (final (index, row) in _payments.indexed) {
      final account = data.accounts[row.account]!;
      final part = _payments.length == 1 || transfer ? sum : row.amount(code);
      final actual = code == account.code
          ? part
          : parseAmount(row.actual, account.code);
      if (part == null || actual == null || part <= 0 || actual <= 0) {
        return null;
      }
      final sign = income || transfer && index == 1 ? 1 : -1;
      result.add(Movement(row.account, sign * actual, part, id: row.id));
    }
    if (!transfer && result.fold<int>(0, (sum, m) => sum + m.settled) != sum) {
      return null;
    }
    return result;
  }

  String get suggestedName {
    if (title.trim().isNotEmpty) return title.trim();
    if (_items.isEmpty) return category.label;
    return _items.length == 1
        ? _items.first.name
        : '${_items.first.name}等 ${_items.length} 项';
  }

  EntryTemplate _templateDraft(String name, {bool blankAmount = false}) {
    int? optionalAmount(String input, String currency) {
      if (input.trim().isEmpty) return null;
      final value = parseAmount(input, currency);
      if (value == null || value <= 0) {
        throw FormatException('请填写有效的 $currency 金额或留空');
      }
      return value;
    }

    final previous = editingTemplate ? template : null;
    final split = !transfer && _payments.length > 1;
    final payments = <TemplatePayment>[];
    if (!useDefaultPayment) {
      for (final row in _payments) {
        final currency = data.accounts[row.account]!.code;
        payments.add(
          TemplatePayment(
            row.account,
            settled: split ? optionalAmount(row.settled, code) : null,
            actual: currency == code || blankAmount
                ? null
                : optionalAmount(row.actual, currency),
          ),
        );
      }
    }
    if (!missingItems && totals?.needsReview == true) {
      throw const FormatException('请核对整单优惠或将实付金额留空');
    }
    return EntryTemplate(
      id: previous?.id ?? newId(),
      version: previous?.version ?? 0,
      name: name,
      type: type,
      code: code,
      total: blankAmount ? null : optionalAmount(amount, code),
      title: title.trim(),
      note: note.trim(),
      book: useCurrentBook ? null : _items.firstOrNull?.ledger ?? book,
      category: _items.firstOrNull?.category ?? category,
      items: _items,
      payments: payments,
    );
  }

  EntryTemplate prepareTemplate() {
    final draft = _templateDraft(templateName);
    data.categories.resolvedTemplate(draft).validate(data.accounts, data.books);
    return draft;
  }

  Future<void> saveTemplate(String name) async {
    setTemplateName(name);
    final template = _templateDraft(name);
    final unavailable = template.items.isEmpty
        ? !data.categories.visible(template.category.id, book.id)
        : template.items.any(
            (item) =>
                !data.categories.visible(item.category.id, item.ledger.id),
          );
    if (unavailable) {
      throw const FormatException('请重新选择已隐藏或当前账本不可用的分类');
    }
    await _write(() => _repository.saveTemplate(template));
  }

  Future<void> deleteTemplate() =>
      _write(() => _repository.deleteTemplate(template!));

  Future<void> save({String? templateName, bool blankAmount = false}) async {
    if (!canSave) throw const FormatException('请先核对明细和收付合计');
    if ((_items.isEmpty || transfer) && categoryUnavailable) {
      throw const FormatException('请选择当前账本可用的分类');
    }
    final entry = Entry(
      id: original?.id ?? recurringTask?.key ?? newId(),
      version: original?.version ?? 0,
      type: type,
      time: _time,
      offset: _offset,
      title: title.trim(),
      note: note.trim(),
      photos: photos,
      code: code,
      total: total!,
      movements: _movements()!,
      fx: {..._snapshots, data.base: ?rate},
      items: _items.isNotEmpty
          ? _items
          : [
              Item(
                category.label,
                total!,
                1000,
                book,
                category,
                id: original?.items.first.id,
              ),
            ],
    );
    final draft = templateName == null
        ? null
        : _templateDraft(templateName, blankAmount: blankAmount);
    await _write(
      () => _repository.save(
        entry,
        template: draft,
        recurringKey: recurringTask?.key,
      ),
    );
  }

  Future<void> delete() => _write(() => _repository.delete(original!));

  Future<void> _write(
    Future<void> Function() action, {
    bool completesDraft = true,
  }) => submit(action, completesDraft: completesDraft);
}
