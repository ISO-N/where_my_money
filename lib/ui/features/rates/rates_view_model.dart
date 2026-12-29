import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/rates.dart';

class RatesViewModel extends ChangeNotifier {
  RatesViewModel(this._repository) {
    _repository.addListener(notifyListeners);
  }

  final MoneyRepository _repository;
  String get base => _repository.data.base;
  bool get canRefresh => _repository.data.foreignCodes.isNotEmpty;
  Iterable<Quote> get history =>
      _repository.data.quotes.where((q) => q.to == base);
  Map<String, Quote?> get current {
    final data = _repository.data;
    final codes = {
      ...data.foreignCodes,
      for (final quote in history) quote.from,
    };
    return Map.unmodifiable({for (final code in codes) code: data.quote(code)});
  }

  Future<void> changeBase(String code) => _repository.changeBase(code);
  Future<int> refresh() => _repository.refresh(force: true);

  @override
  void dispose() {
    _repository.removeListener(notifyListeners);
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
  }) : base = _repository.data.base,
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
    if (_loading) return null;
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
