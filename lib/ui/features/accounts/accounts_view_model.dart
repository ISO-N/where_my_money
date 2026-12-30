import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/balance.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';
import '../home/home_view_model.dart';

class AccountsViewModel extends ChangeNotifier {
  AccountsViewModel(this._repository, [HomeViewModel? session])
    : session = session {
    _restoreGeneration =
        session?.restoreGeneration ?? _repository.restoreGeneration;
    if (session == null) {
      _repository.addListener(_onRepositoryChanged);
    } else {
      session.addListener(_onSessionChanged);
    }
  }
  final MoneyRepository _repository;
  final HomeViewModel? session;
  String? _currency;
  String? get currency => _currency;
  Journal get data => _repository.data;
  AccountSummary? _summary;
  AccountSummary get summary => _summary ??= AccountSummary(data, _currency);
  late int _restoreGeneration;

  List<Valuation> valuationsFor(String accountId) => List.unmodifiable(
    data.valuations.where((point) => point.accountId == accountId),
  );

  Iterable<(Entry, Movement)> movementsFor(String accountId) sync* {
    for (final entry in data.entries) {
      for (final movement in entry.movements) {
        if (movement.accountId == accountId) yield (entry, movement);
      }
    }
  }

  void selectCurrency(String? value) {
    if (value != null &&
        !data.accounts.values.any((account) => account.code == value)) {
      value = null;
    }
    _currency = value;
    _update();
  }

  void _normalizeCurrency() {
    if (_currency != null &&
        !data.accounts.values.any((account) => account.code == _currency)) {
      _currency = null;
    }
  }

  void _onSessionChanged() {
    final generation = session!.restoreGeneration;
    if (_restoreGeneration != generation) {
      _restoreGeneration = generation;
      _resetDataFilters();
    }
    _update();
  }

  void _onRepositoryChanged() {
    final generation = _repository.restoreGeneration;
    if (_restoreGeneration != generation) {
      _restoreGeneration = generation;
      _resetDataFilters();
    }
    _update();
  }

  void _resetDataFilters() => _normalizeCurrency();

  void _update() {
    _normalizeCurrency();
    _summary = null;
    notifyListeners();
  }

  @override
  void dispose() {
    if (session == null) {
      _repository.removeListener(_onRepositoryChanged);
    } else {
      session!.removeListener(_onSessionChanged);
    }
    super.dispose();
  }
}

class ValuationViewModel extends ChangeNotifier {
  ValuationViewModel(this._repository, this.accountId, this.original)
    : code = _repository.data.accounts[accountId]!.code,
      _value = original?.value,
      _time = original?.time ?? DateTime.now(),
      note = original?.note ?? '' {
    _offset = original?.offset ?? _time.timeZoneOffset.inMinutes;
  }

  final MoneyRepository _repository;
  final String accountId;
  final String code;
  final Valuation? original;
  DateTime _time;
  late int _offset;
  int? _value;
  String note;

  DateTime get localTime => _time.toUtc().add(Duration(minutes: _offset));
  int? get value => _value;

  void setValue(String text) {
    _value = parseAmount(text, code);
    notifyListeners();
  }

  void setTime(DateTime time) {
    _time = time;
    _offset = time.timeZoneOffset.inMinutes;
    notifyListeners();
  }

  Future<void> save() => _repository.saveValue(
    Valuation(
      original?.id ?? newId(),
      accountId,
      _time,
      _value!,
      version: original?.version ?? 0,
      offset: _offset,
      note: note.trim(),
    ),
  );

  Future<void> delete() => _repository.deleteValue(original!);
}
