import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';

enum HomeTab { entries, accounts, statistics }

class EntryDay {
  EntryDay(this.date, this.entries, String base, Ledger? book)
    : report = Report(entries, base, ledger: book);
  final DateTime date;
  final List<Entry> entries;
  final Report report;
}

class HomeViewModel extends ChangeNotifier {
  HomeViewModel(this._repository, {this.autoRefresh = true}) {
    _restoreGeneration = _repository.restoreGeneration;
    _repository.addListener(_onJournalChanged);
    _scheduleMidnight();
    if (autoRefresh) {
      _refreshNewCurrencies();
      _timer = Timer.periodic(
        const Duration(hours: 1),
        (_) => refreshIfNeeded(),
      );
    }
  }

  final MoneyRepository _repository;
  final bool autoRefresh;
  Timer? _timer;
  Timer? _midnight;
  Set<String> _currencyPairs = {};
  HomeTab _tab = HomeTab.entries;
  Ledger? _book;
  DateTime _today = DateTime.now();
  late DateTime _month = _today;
  late int? _focusDay = _today.day;
  List<EntryDay>? _days;
  bool _gross = false;
  int _restoreGeneration = 0;
  String? _accountFilter;
  List<Entry>? _entries;
  Report? _report;

  Journal get data => _repository.data;
  HomeTab get tab => _tab;
  DateTime get month => _month;
  DateTime get today => _today;
  int? get focusDay => _focusDay;
  Ledger? get book => _book;
  bool get gross => _gross;
  String? get accountFilter => _accountFilter;
  int get restoreGeneration => _repository.restoreGeneration;
  bool get statistics => _tab == HomeTab.statistics;
  bool get currentMonth =>
      month.year == today.year && month.month == today.month;

  List<EntryDay> get days => _days ??= _groupDays();

  List<EntryDay> _groupDays() {
    final grouped = <int, List<Entry>>{};
    if (currentMonth) grouped[today.day] = [];
    if (focusDay case final day?) grouped[day] = [];
    for (final entry in entries) {
      (grouped[entry.localTime.day] ??= []).add(entry);
    }
    final dates = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final day in dates)
        EntryDay(
          DateTime(month.year, month.month, day),
          grouped[day]!,
          data.base,
          book,
        ),
    ];
  }

  List<Entry> get entries => _entries ??= entriesBetween(
    DateTime(month.year, month.month),
    DateTime(month.year, month.month + 1),
  );

  List<Entry> entriesBetween(DateTime from, DateTime until) {
    // Entry.localTime keeps the original receipt's wall clock in UTC fields.
    final start = DateTime.utc(from.year, from.month, from.day);
    final end = DateTime.utc(until.year, until.month, until.day);
    return List.unmodifiable(
      data.entries.where((entry) {
        final date = entry.localTime;
        if (date.isBefore(start) ||
            !date.isBefore(end) ||
            !entry.matches(book)) {
          return false;
        }
        return !statistics ||
            accountFilter == null ||
            entry.movements.any((m) => m.accountId == accountFilter);
      }),
    );
  }

  Report get report => _report ??= Report(
    entries,
    data.base,
    ledger: book,
    gross: statistics && gross,
  );

  void _invalidate() {
    _entries = null;
    _days = null;
    _report = null;
    notifyListeners();
  }

  void setTab(HomeTab value) {
    _tab = value;
    _invalidate();
  }

  void setMonth(DateTime date) {
    _month = date;
    _focusDay = date.day;
    _invalidate();
  }

  void moveMonth(int delta) {
    _month = DateTime(month.year, month.month + delta);
    _focusDay = currentMonth ? today.day : null;
    _invalidate();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), updateToday);
  }

  void updateToday() {
    _scheduleMidnight();
    final now = DateTime.now();
    if (today.year == now.year &&
        today.month == now.month &&
        today.day == now.day) {
      return;
    }
    final followingToday = currentMonth && focusDay == today.day;
    _today = now;
    if (followingToday) {
      setMonth(now);
    } else {
      _invalidate();
    }
  }

  void selectBook(String? id) {
    _book = data.visibleBooks.where((b) => b.id == id).firstOrNull;
    _invalidate();
  }

  void setGross(bool value) {
    _gross = value;
    _invalidate();
  }

  void setAccountFilter(String? id) {
    _accountFilter = id;
    _invalidate();
  }

  Future<Ledger> addBook(String name) => _repository.addBook(name);

  Future<void> generateSamples() => _repository.generateSamples();

  void _onJournalChanged() {
    if (_book case final selected?) {
      _book = data.visibleBooks.where((book) => book == selected).firstOrNull;
    }
    if (_restoreGeneration != _repository.restoreGeneration) {
      _restoreGeneration = _repository.restoreGeneration;
      if (_accountFilter != null &&
          !data.accounts.containsKey(_accountFilter)) {
        _accountFilter = null;
      }
      _currencyPairs.clear();
    }
    if (autoRefresh) _refreshNewCurrencies();
    _invalidate();
  }

  void _refreshNewCurrencies() {
    final settings = data.rateSettings;
    final codes = {
      for (final code in data.foreignCodes)
        '${settings.provider.id}/${settings.autoUpdate}/${settings.cacheSeconds}/$code/${data.base}',
    };
    final changed = codes.difference(_currencyPairs).isNotEmpty;
    _currencyPairs = codes;
    if (changed) unawaited(refreshIfNeeded());
  }

  Future<void> refreshIfNeeded() async {
    if (!autoRefresh || _currencyPairs.isEmpty) return;
    try {
      await _repository.refresh();
    } on Exception {
      // A failed background refresh leaves the last cached rates available.
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _timer?.cancel();
    _repository.removeListener(_onJournalChanged);
    super.dispose();
  }
}
