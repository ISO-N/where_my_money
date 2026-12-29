import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/presets.dart';
import '../../../domain/rates.dart';
import '../../../domain/receipt.dart';

class RatesViewModel extends ChangeNotifier {
  RatesViewModel(this._repository) : _currency = _repository.data.base {
    _repository.addListener(_changed);
  }
  final MoneyRepository _repository;
  String _currency, _amount = '1', _search = '';
  bool _loading = false, _disposed = false;
  int _generation = 0;
  String? _error, _notice;
  String get base => _repository.data.base;
  String get currency => _currency;
  String get amount => _amount;
  String get search => _search;
  bool get loading => _loading;
  String? get error => _error;
  String? get notice => _notice;
  RateSettings get settings => _repository.data.rateSettings;
  bool get canRefresh => settings.provider.online;
  int? get parsedAmount {
    final text = _amount.trim();
    final negative = text.startsWith('-');
    final value = parseAmount(negative ? text.substring(1) : text, currency);
    return value == null ? null : (negative ? -value : value);
  }

  String? get amountError =>
      parsedAmount == null ? '请填写有效金额，最多 ${precision(currency)} 位小数' : null;
  List<Quote> get history =>
      _repository.data.quotes.where((q) => q.manual).toList();
  Iterable<Quote> get _active => _repository.data.activeQuotes();
  Set<String> get available => {
    base,
    for (final q in _active) ...[q.from, q.to],
  };
  List<String> get currenciesShown {
    final query = _search.trim().toLowerCase();
    final codes = {
      ...available,
      ..._repository.data.foreignCodes,
      currency,
    }.toList()..sort();
    if (codes.remove(base)) codes.insert(0, base);
    return codes
        .where(
          (c) =>
              query.isEmpty ||
              c.toLowerCase().contains(query) ||
              currencies[c]!.label.toLowerCase().contains(query),
        )
        .toList();
  }

  Map<String, Quote?> get current => Map.unmodifiable({
    for (final code in available.where((c) => c != base))
      code: _repository.data.quote(code),
  });
  Quote? quote(String code) => _repository.data.quote(currency, to: code);
  int? converted(String code) {
    final value = parsedAmount;
    if (value == null) return null;
    if (value == 0 || code == currency) return value;
    try {
      return quote(code)?.convert(value);
    } on FormatException {
      return null;
    }
  }

  String? conversionError(String code) {
    if (amountError != null) return amountError;
    if (code != currency && parsedAmount != 0 && quote(code) == null) {
      return '暂无可用汇率';
    }
    return converted(code) == null ? '金额过大，请减小换算金额' : null;
  }

  DateTime? get lastChecked => _repository.data.rateChecks
      .where((c) => c.provider == settings.provider.id)
      .firstOrNull
      ?.checked;
  String? get publishedDay {
    final days =
        _active
            .where((q) => q.manual == !settings.provider.online)
            .map((q) => q.day)
            .toList()
          ..sort();
    return days.lastOrNull;
  }

  int get cacheCount => _repository.data.quotes.where((q) => !q.manual).length;
  int get cacheBytes => utf8
      .encode(
        _repository.data.quotes
            .where((q) => !q.manual)
            .map(
              (q) => [
                q.from,
                q.to,
                q.day,
                q.rate,
                q.provider,
                q.numerator,
                q.denominator,
                q.fetched,
              ].join('|'),
            )
            .join('\n'),
      )
      .length;

  void setAmount(String text) {
    _amount = text;
    notifyListeners();
  }

  void setSearch(String text) {
    _search = text;
    notifyListeners();
  }

  void selectCurrency(String code) {
    if (!currencies.containsKey(code)) return;
    final old = parsedAmount;
    final oldPrecision = precision(currency);
    _currency = code;
    _amount = old == null
        ? '1'
        : formatAmount(
            RateRatio(
              BigInt.one,
              BigInt.one,
            ).convert(old, oldPrecision, precision(code)),
            code,
          );
    notifyListeners();
  }

  bool setAsBaseline(String code) {
    final value = converted(code);
    if (value == null) return false;
    _currency = code;
    _amount = formatAmount(value, code);
    notifyListeners();
    return true;
  }

  Future<void> changeBase(String code) => _repository.changeBase(code);
  Future<void> changeSettings(RateSettings next) async {
    await _repository.setRateSettings(next);
    _generation++;
    _loading = false;
    _error = null;
    _notice = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> clearCache() async {
    await _repository.clearRateCache();
    _generation++;
    _loading = false;
    _notice = '联网缓存已清除，手工报价与交易汇率已保留';
    if (!_disposed) notifyListeners();
  }

  Future<void> deleteQuote(Quote quote) => _repository.deleteQuote(quote);
  Future<void> deleteCurrency(String code) =>
      _repository.deleteCustomCurrency(code);

  Future<void> load() => _refresh(force: false);
  Future<void> refresh() => _refresh(force: true);
  Future<void> _refresh({required bool force}) async {
    if (!canRefresh || _disposed) return;
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _notice = null;
    notifyListeners();
    try {
      final result = await _repository.refreshRates(force: force);
      if (!_disposed && generation == _generation) {
        _notice = switch (result.status) {
          RateRefreshStatus.updated => '已更新 ${result.count} 个币种',
          RateRefreshStatus.unchanged => '汇率数据已是最新',
          RateRefreshStatus.cached => '正在使用本地报价',
          RateRefreshStatus.superseded => null,
        };
      }
    } on Exception {
      if (!_disposed && generation == _generation) {
        _error = '暂时无法获取报价，已保留本地数据，可重试或手工填写';
      }
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  void _changed() {
    if (!available.contains(_currency)) {
      _currency = base;
      _amount = '1';
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(_changed);
    super.dispose();
  }
}

class CustomRateViewModel extends ChangeNotifier {
  CustomRateViewModel(this._repository, {String? currency})
    : base = _repository.data.base,
      currency = currency ?? (_repository.data.base == 'USD' ? 'EUR' : 'USD') {
    final quote = findQuote(
      _repository.data.quotes.where((q) => q.manual),
      base,
      this.currency,
      dayKey(DateTime.now()),
    );
    initialQuote = quote;
    if (quote != null &&
        quote.ratio.numerator.toString().length <= 13 &&
        quote.ratio.denominator.toString().length <= 13) {
      final places =
          quote.ratio.numerator.toString().length > 9 ||
              quote.ratio.denominator.toString().length > 9
          ? 4
          : 0;
      String amount(BigInt value) {
        if (places == 0) return value.toString();
        final text = value.toString().padLeft(places + 1, '0');
        return '${text.substring(0, text.length - places)}.${text.substring(text.length - places)}';
      }

      baseAmount = amount(quote.ratio.denominator);
      targetAmount = amount(quote.ratio.numerator);
    } else if (quote != null) {
      // A legacy high-precision quote may not fit the two-amount input.
      // Keep it visible and require new amounts instead of suggesting 1:1.
      baseAmount = targetAmount = '';
    }
    _initial = (this.currency, baseAmount, targetAmount);
  }
  final MoneyRepository _repository;
  final String base;
  late final Quote? initialQuote;
  String currency, baseAmount = '1', targetAmount = '1';
  late final (String, String, String) _initial;
  bool get dirty => _initial != (currency, baseAmount, targetAmount);
  bool busy = false, _disposed = false;
  String? get validation {
    if (_repository.data.base != base) return '报表本位币已更改，请重新打开编辑';
    for (final text in [baseAmount, targetAmount]) {
      if (!RegExp(r'^\d{1,9}(?:\.\d{1,4})?$').hasMatch(text) ||
          BigInt.parse(text.replaceAll('.', '')) == BigInt.zero) {
        return '两边金额须大于 0，最多 9 位整数和 4 位小数';
      }
    }
    return null;
  }

  bool get canSave => !busy && validation == null;
  void setBaseAmount(String text) {
    baseAmount = text;
    notifyListeners();
  }

  void setTargetAmount(String text) {
    targetAmount = text;
    notifyListeners();
  }

  void setCurrency(String code) {
    currency = code;
    notifyListeners();
  }

  Future<void> save() async {
    if (busy) throw const FormatException('正在保存汇率');
    if (validation case final error?) throw FormatException(error);
    busy = true;
    notifyListeners();
    try {
      await _repository.saveCustomRate(
        currency,
        baseAmount,
        targetAmount,
        expectedBase: base,
      );
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class RateEditorViewModel extends ChangeNotifier {
  RateEditorViewModel(
    this._repository,
    this.from,
    DateTime day, {
    this.existing,
    required this.transaction,
  }) : base = existing?.to ?? _repository.data.base,
       _day = day,
       _quote = existing ?? _repository.data.quote(from, on: day);

  final MoneyRepository _repository;
  final String from;
  final String base;
  final Quote? existing;
  final bool transaction;
  DateTime _day;
  Quote? _quote;
  String _manualRate = '';
  bool _loading = false;
  bool _alsoSave = false;
  bool _failed = false;
  bool _disposed = false;

  DateTime get day => _day;
  Quote? get quote => _quote;
  Quote get chosen => _quote ?? Quote(from, base, dayKey(day), _manualRate);
  bool get loading => _loading;
  bool get canFetch => _repository.data.rateSettings.provider.online;
  bool get alsoSave => _alsoSave;
  bool get failed => _failed;
  bool get usingOriginalDay =>
      existing != null && existing == quote && dayKey(day) != existing!.day;

  void enterRate(String value) {
    _manualRate = value.trim();
    _quote = null;
    _failed = false;
    notifyListeners();
  }

  void changeDay(DateTime day) {
    if (transaction || _loading || _disposed) return;
    _manualRate = chosen.rate;
    _day = day;
    _quote = null;
    _failed = false;
    notifyListeners();
  }

  void setAlsoSave(bool value) {
    _alsoSave = value;
    notifyListeners();
  }

  Future<Quote?> fetch() async {
    if (_loading || !canFetch) return null;
    _loading = true;
    _failed = false;
    notifyListeners();
    try {
      _quote = await _repository.fetchHistoricalQuote(from, base, dayKey(day));
      return _quote;
    } on Exception {
      _failed = true;
      return null;
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> save() async {
    if (_loading) throw const FormatException('正在处理汇率，请稍候');
    if (!chosen.valid || chosen.day.compareTo(dayKey(day)) > 0) {
      throw const FormatException('请核对汇率和日期');
    }
    if (transaction && (!alsoSave || quote != null)) return;
    _loading = true;
    notifyListeners();
    try {
      await _repository.saveQuotes([chosen]);
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
