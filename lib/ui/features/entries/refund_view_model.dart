import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/rates.dart';
import '../../../domain/receipt.dart';
import '../../../domain/refund.dart';
import '../../../domain/transaction_draft.dart';
import 'transaction_draft_model.dart';

class RefundLineDraft {
  const RefundLineDraft({
    required this.quantity,
    required this.amount,
    this.adjustment = false,
    this.manualAmount = false,
  });
  final String quantity, amount;
  final bool adjustment, manualAmount;
}

class RefundViewModel extends TransactionDraftModel {
  RefundViewModel(super.repository, this.originalId, {this.editing}) {
    _sourceVersion = original?.version;
    _time = editing?.time ?? DateTime.now();
    _offset = editing?.offset ?? _time.timeZoneOffset.inMinutes;
    _account =
        editing?.movements.single.accountId ??
        (original?.movements.length == 1
            ? original!.movements.single.accountId
            : null);
    _actual = editing == null || _account == null
        ? ''
        : formatAmount(
            editing!.movements.single.amount,
            data.accounts[_account]!.code,
          );
    _note = editing?.note ?? '';
    _rate = editing == null
        ? data.quote(code, on: localTime)
        : editing!.fx[data.base];
    for (final item in editing?.items ?? <Item>[]) {
      _lines[item.originalItemId!] = RefundLineDraft(
        quantity: units(item.returnedQuantity!),
        amount: formatAmount(item.price, code),
        adjustment: item.returnedQuantity == 0,
        manualAmount: true,
      );
    }
    repository.addListener(_changed);
    beginDraft();
  }

  final String originalId;
  final Entry? editing;
  late final String _id = editing?.id ?? newId();
  late final int? _sourceVersion;
  final _lines = <String, RefundLineDraft>{};
  late DateTime _time;
  late int _offset;
  String? _account;
  String _actual = '';
  String _note = '';
  Quote? _rate;

  Journal get data => repository.data;
  Entry? get original => data.entryById(originalId);
  String get code => original?.code ?? editing?.code ?? data.base;
  String? get accountId => _account;
  String get actual => _actual;
  Quote? get rate => _rate;
  bool get foreignAccount =>
      data.accounts[_account] != null && data.accounts[_account]!.code != code;
  String get note => _note;
  set note(String value) => setNote(value);
  DateTime get localTime => _time.toUtc().add(Duration(minutes: _offset));
  RefundSummary? get summary => original == null
      ? null
      : data.refundsFor(original!, excluding: editing?.id);
  RefundLineDraft? line(String id) => _lines[id];

  @override
  String get draftTitle =>
      '${editing == null ? '退款' : '编辑退款'} · ${original?.label ?? '原小票'}';

  @override
  Map<String, Object?> get fields => {
    'kind': 'refund',
    'original': editing?.id,
    'version': editing?.version,
    'source': originalId,
    'sourceVersion': _sourceVersion,
    'time': _time.microsecondsSinceEpoch,
    'offset': _offset,
    'account': _account,
    'actual': _actual,
    'note': _note,
    'rate': draftQuote(_rate),
    'lines': {
      for (final row in _lines.entries)
        row.key: {
          'quantity': row.value.quantity,
          'amount': row.value.amount,
          'adjustment': row.value.adjustment,
          'manual': row.value.manualAmount,
        },
    },
  };

  factory RefundViewModel.resume(
    MoneyRepository repository,
    DraftRecord saved,
  ) {
    final raw = readDraft(saved);
    final sourceId = raw['source'] as String;
    final source = repository.data.entryById(sourceId);
    if (source == null || source.version != raw['sourceVersion']) {
      throw const FormatException('原支出小票已更改或删除，请核对原小票，退款草稿已保留');
    }
    final model = RefundViewModel(
      repository,
      sourceId,
      editing: draftOriginal(repository.data, raw),
    );
    try {
      model._time = DateTime.fromMicrosecondsSinceEpoch(
        raw['time'] as int,
        isUtc: true,
      );
      model._offset = raw['offset'] as int;
      model._account = raw['account'] as String?;
      model._actual = raw['actual'] as String;
      model._note = raw['note'] as String;
      final rate = readDraftQuote(raw['rate']);
      model._rate = rate?.to == repository.data.base
          ? rate
          : model.editing?.fx[repository.data.base];
      model._lines.clear();
      for (final line in (raw['lines'] as Map<String, dynamic>).entries) {
        if (model.summary?.item(line.key) == null) {
          throw const FormatException('原商品已更改或删除，请核对原小票');
        }
        final row = line.value;
        model._lines[line.key] = RefundLineDraft(
          quantity: row['quantity'] as String,
          amount: row['amount'] as String,
          adjustment: row['adjustment'] as bool,
          manualAmount: row['manual'] as bool,
        );
      }
      model.resumeDraft(saved);
      return model;
    } catch (_) {
      model.dispose();
      rethrow;
    }
  }

  int? get total {
    if (_lines.isEmpty) return null;
    var result = BigInt.zero;
    for (final row in _lines.values) {
      final amount = parseAmount(row.amount, code);
      if (amount == null || amount <= 0) return null;
      result += BigInt.from(amount);
    }
    return result.isValidInt ? result.toInt() : null;
  }

  int? quantity(String id) {
    final row = _lines[id];
    if (row == null) return null;
    return row.adjustment ? 0 : parseUnits(row.quantity, decimals: 3);
  }

  String? quantityError(String id) {
    final row = _lines[id];
    if (row == null || row.adjustment) return null;
    final count = quantity(id);
    if (count == null || count <= 0) return '请输入正数，最多三位小数';
    final remaining = summary?.item(id)?.remainingQuantity ?? 0;
    if (remaining == 0) return '没有剩余可退数量，可选择仅退差价';
    return count > remaining ? '最多可退 ${units(remaining)}' : null;
  }

  String? amountNotice(String id) {
    final source = summary?.item(id);
    final amount = parseAmount(_lines[id]?.amount ?? '', code);
    return source != null && amount != null && amount > source.remainingAmount
        ? '累计退款超过该商品原实付，请核对实际到账金额'
        : null;
  }

  String? amountError(String id) {
    final row = _lines[id];
    if (row == null) return null;
    final amount = parseAmount(row.amount, code);
    return amount == null || amount <= 0
        ? '请输入正数，最多 ${precision(code)} 位小数'
        : null;
  }

  String? get sourceError {
    final source = original;
    if (source == null ||
        source.isRefund ||
        source.type != CategoryType.expense) {
      return '原支出小票已删除或不可退款，请返回明细核对';
    }
    if (source.version != _sourceVersion) return '原小票已更改，请重新打开退款页面';
    if (editing != null &&
        data.entryById(editing!.id)?.version != editing!.version) {
      return '这笔退款已更改或删除，请重新打开后再试';
    }
    return null;
  }

  String? get validation {
    if (sourceError case final error?) return error;
    if (_lines.isEmpty) return '请选择需要退款的商品';
    for (final id in _lines.keys) {
      if (quantityError(id) case final error?) return error;
      if (amountError(id) case final error?) return error;
    }
    if (total == null) return '退款合计过大，请核对金额';
    if (_account == null) return '请选择实际到账账户';
    if (!data.accounts.containsKey(_account)) return '到账账户已删除，请重新选择';
    if (foreignAccount &&
        (parseAmount(_actual, data.accounts[_account]!.code) ?? 0) <= 0) {
      return '请填写到账账户原币的实际金额';
    }
    try {
      data.validateEntryAccounts(_draft());
      data.validateEntrySave(_draft());
    } on FormatException catch (error) {
      return error.message;
    }
    return null;
  }

  bool get canSave => !busy && validation == null;

  void select(String id, bool selected) {
    if (busy) return;
    final source = summary?.item(id);
    if (source == null) return;
    if (selected) {
      final count = source.remainingQuantity;
      final amount = source.suggestedAmount(count);
      _lines[id] = RefundLineDraft(
        quantity: units(count),
        amount: amount > 0 ? formatAmount(amount, code) : '',
        adjustment: count == 0,
      );
    } else {
      _lines.remove(id);
    }
    _edit();
  }

  void setQuantity(String id, String text) {
    final row = _lines[id]!;
    final count = parseUnits(text, decimals: 3);
    final suggested = summary?.item(id)?.suggestedAmount(count ?? 0) ?? 0;
    _lines[id] = RefundLineDraft(
      quantity: text,
      amount: row.manualAmount
          ? row.amount
          : (suggested > 0 ? formatAmount(suggested, code) : ''),
      manualAmount: row.manualAmount,
    );
    _edit();
  }

  void setAmount(String id, String text) {
    final row = _lines[id]!;
    _lines[id] = RefundLineDraft(
      quantity: row.quantity,
      amount: text,
      adjustment: row.adjustment,
      manualAmount: true,
    );
    _edit();
  }

  void setAdjustment(String id, bool value) {
    final row = _lines[id]!;
    final source = summary!.item(id)!;
    final count = value ? 0 : source.remainingQuantity;
    final suggested = source.suggestedAmount(count);
    _lines[id] = RefundLineDraft(
      quantity: units(count),
      amount: row.manualAmount
          ? row.amount
          : (suggested > 0 ? formatAmount(suggested, code) : ''),
      adjustment: value,
      manualAmount: row.manualAmount,
    );
    _edit();
  }

  void setAccount(String id) {
    if (!data.accounts.containsKey(id)) return;
    _account = id;
    _actual = '';
    _edit();
  }

  void setActual(String value) {
    _actual = value;
    _edit();
  }

  void setNote(String value) {
    _note = value;
    _edit();
  }

  void changeTime(DateTime value) {
    _time = value;
    _offset = value.timeZoneOffset.inMinutes;
    _rate = data.quote(code, on: localTime);
    _edit();
  }

  Entry _draft() => Entry(
    id: _id,
    version: editing?.version ?? 0,
    type: CategoryType.expense,
    refundOf: originalId,
    time: _time,
    offset: _offset,
    code: code,
    total: total!,
    title: '${original!.label}退款',
    note: note.trim(),
    fx: {...?editing?.fx, data.base: ?_rate},
    photos: editing?.photos ?? const [],
    movements: [
      Movement(
        _account!,
        foreignAccount
            ? parseAmount(_actual, data.accounts[_account]!.code)!
            : total!,
        total!,
        id: editing?.movements.single.id,
      ),
    ],
    items: [
      for (final source in summary!.items)
        if (_lines[source.item.id] case final row?)
          Item(
            source.item.name,
            parseAmount(row.amount, code)!,
            1000,
            source.item.ledger,
            source.item.category,
            id: editing?.items
                .where((i) => i.originalItemId == source.item.id)
                .firstOrNull
                ?.id,
            originalItemId: source.item.id,
            returnedQuantity: quantity(source.item.id!)!,
          ),
    ],
  );

  Future<void> save() async {
    if (busy) throw const FormatException('正在保存退款');
    if (validation case final error?) throw FormatException(error);
    final entry = _draft();
    await submit(
      () => repository.save(
        entry,
        draft: savedDraft,
        refundSourceVersion: _sourceVersion,
      ),
    );
  }

  Future<void> delete() async {
    if (busy || editing == null) return;
    await submit(() => repository.delete(editing!, draft: savedDraft));
  }

  void _edit() {
    draftChanged();
  }

  void _changed() => notifyListeners();

  @override
  void dispose() {
    repository.removeListener(_changed);
    super.dispose();
  }
}
