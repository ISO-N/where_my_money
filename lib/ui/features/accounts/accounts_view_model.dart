import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';

class AccountsViewModel extends ChangeNotifier {
  AccountsViewModel(this._repository) {
    _repository.addListener(_update);
  }
  final MoneyRepository _repository;
  String? _currency;
  String? get currency => _currency;
  Journal get data => _repository.data;
  AccountSummary? _summary;
  AccountSummary get summary => _summary ??= AccountSummary(data, _currency);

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
    _currency = value;
    _update();
  }

  void _update() {
    _summary = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _repository.removeListener(_update);
    super.dispose();
  }
}

class AccountSummary {
  AccountSummary._(
    this.code,
    this.assets,
    this.liabilities,
    this.positions,
    this.groups,
    this.missing,
    this.dates,
    this.groupNet,
    this.incomplete,
  );
  final String code;
  final int assets, liabilities;
  final Map<String, Position> positions;
  final Map<String, List<String>> groups;
  final Set<String> missing, dates, incomplete;
  final Map<String, int> groupNet;

  factory AccountSummary(Journal data, String? currency) {
    final code = currency ?? data.base;
    final positions = data.positions();
    final groups = <String, List<String>>{};
    final missing = <String>{};
    final dates = <String>{};
    var assets = 0, liabilities = 0;
    final groupNet = <String, int>{};
    final incomplete = <String>{};
    for (final MapEntry(key: id, value: account) in data.accounts.entries) {
      if (currency != null && account.code != currency) continue;
      (groups[account.group] ??= []).add(id);
      var balance = positions[id]!.value;
      if (account.code != code && balance != 0) {
        final quote = data.quote(account.code);
        if (quote == null) {
          missing.add(account.code);
          incomplete.add(account.group);
          continue;
        }
        dates.add('${account.code} ${quote.day}');
        balance = quote.convert(balance);
      }
      groupNet[account.group] = (groupNet[account.group] ?? 0) + balance;
      if (account.type.isLiability) {
        liabilities -= balance;
      } else {
        assets += balance;
      }
    }
    return AccountSummary._(
      code,
      assets,
      liabilities,
      Map.unmodifiable(positions),
      Map.unmodifiable(
        groups.map(
          (group, ids) => MapEntry(group, List<String>.unmodifiable(ids)),
        ),
      ),
      Set.unmodifiable(missing),
      Set.unmodifiable(dates),
      Map.unmodifiable(groupNet),
      Set.unmodifiable(incomplete),
    );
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
