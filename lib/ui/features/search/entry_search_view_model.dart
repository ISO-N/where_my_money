import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/entry_search.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';

/// Local-only state for [EntrySearchView].
///
/// The repository is the single source of truth. Every repository change,
/// including a restore, is normalized and recomputed without network access.
class EntrySearchViewModel extends ChangeNotifier {
  EntrySearchViewModel(this._repository, {Ledger? initialBook})
    : _initialBookId = initialBook?.id {
    _query = _normalize(EntrySearchQuery(bookId: _initialBookId));
    _restoreGeneration = _repository.restoreGeneration;
    _repository.addListener(_repositoryChanged);
    _recompute();
  }

  final MoneyRepository _repository;
  final String? _initialBookId;
  late EntrySearchQuery _query;
  List<EntrySearchHit> _results = const [];
  EntrySearchValidation _validation = const EntrySearchValidation();
  String? _error;
  bool _loading = false;
  late int _restoreGeneration;
  bool _disposed = false;
  bool _retryQueued = false;

  Journal get data => _repository.data;
  EntrySearchQuery get query => _query;
  List<EntrySearchHit> get results => _results;
  EntrySearchValidation get validation => _validation;
  String? get amountError => _validation.amountError;
  String? get dateError => _validation.dateError;
  String? get error => _error;
  bool get loading => _loading;
  List<Category> get categories {
    final values = <String, Category>{
      for (final category in data.categories.categories) category.id: category,
      for (final category in data.entryCategories) category.id: category,
    };
    return List.unmodifiable(values.values);
  }

  Ledger? get book => _query.bookId == null
      ? null
      : data.books.where((row) => row.id == _query.bookId).firstOrNull;
  String? get initialBookId => _initialBookId;

  bool get hasActiveQuery => !_query.isEmpty;

  bool get hasActiveFilters => _query.hasFilters;

  EntrySearchQuery _normalize(EntrySearchQuery query) {
    final data = _repository.data;
    var next = query;
    if (next.bookId != null && !data.books.any((b) => b.id == next.bookId)) {
      next = next.copyWith(bookId: null);
    }
    if (next.accountId != null && !data.accounts.containsKey(next.accountId)) {
      next = next.copyWith(accountId: null);
    }
    if (next.categoryId != null &&
        !data.entryCategories.any((c) => c.id == next.categoryId)) {
      next = next.copyWith(categoryId: null);
    }
    if (next.currency != null && !currencies.containsKey(next.currency)) {
      next = next.copyWith(currency: null, minAmount: '', maxAmount: '');
    }
    return next;
  }

  void _repositoryChanged() {
    if (_disposed) return;
    final generation = _repository.restoreGeneration;
    if (generation != _restoreGeneration) {
      _restoreGeneration = generation;
      _query = _normalize(
        EntrySearchQuery(
          from: _query.from,
          to: _query.to,
          bookId: _initialBookId,
          amountTarget: _query.amountTarget,
          minAmount: _query.minAmount,
          maxAmount: _query.maxAmount,
        ),
      );
      _recompute();
      notifyListeners();
      return;
    }
    _query = _normalize(_query);
    _recompute();
    notifyListeners();
  }

  void _recompute() {
    _validation = validateEntrySearchQuery(_query);
    _error = null;
    if (!_validation.valid) {
      _results = const [];
      return;
    }
    try {
      _results = EntrySearch.run(data, _query);
    } on FormatException catch (error) {
      _validation = EntrySearchValidation(
        amountError: error.message,
        dateError: _validation.dateError,
      );
      _results = const [];
    } catch (_) {
      _results = const [];
      _error = '搜索暂时不可用，请重试';
    }
  }

  void _set(EntrySearchQuery query) {
    _query = _normalize(query);
    _recompute();
    notifyListeners();
  }

  void setText(String value) {
    if (_query.text == value) return;
    _set(_query.copyWith(text: value));
  }

  void clearText() {
    if (_query.text.isEmpty) return;
    _set(_query.copyWith(text: ''));
  }

  void setDateRange(DateTime? from, DateTime? to) {
    _set(
      _query.copyWith(
        from: from == null
            ? null
            : DateTime.utc(from.year, from.month, from.day),
        to: to == null ? null : DateTime.utc(to.year, to.month, to.day),
      ),
    );
  }

  void clearDate() {
    if (_query.from == null && _query.to == null) return;
    _set(_query.copyWith(from: null, to: null));
  }

  void setBook(String? id) => _set(_query.copyWith(bookId: id));
  void clearBook() => _set(_query.copyWith(bookId: null));

  void setAccount(String? id) => _set(_query.copyWith(accountId: id));
  void clearAccount() => _set(_query.copyWith(accountId: null));

  void setCategory(String? id) => _set(_query.copyWith(categoryId: id));
  void clearCategory() => _set(_query.copyWith(categoryId: null));

  void setType(CategoryType? value) => _set(_query.copyWith(type: value));
  void clearType() => _set(_query.copyWith(type: null));

  void setCurrency(String? code) => _set(_query.copyWith(currency: code));
  void clearCurrency() => _set(_query.copyWith(currency: null));

  void setAmountTarget(EntryAmountTarget value) =>
      _set(_query.copyWith(amountTarget: value));

  void setMinAmount(String value) => _set(_query.copyWith(minAmount: value));
  void setMaxAmount(String value) => _set(_query.copyWith(maxAmount: value));

  void clearAmountRange() =>
      _set(_query.copyWith(minAmount: '', maxAmount: ''));

  /// Clear structured filters while preserving the search keyword.
  void clearFilters() {
    _set(
      EntrySearchQuery(text: _query.text, amountTarget: _query.amountTarget),
    );
  }

  /// Restore the usable starting state (current book, no keyword/filters).
  void reset() {
    _set(EntrySearchQuery(bookId: _initialBookId));
  }

  /// Explicitly show all books with no keyword or filters.
  void clearAll() {
    _set(const EntrySearchQuery());
  }

  /// Retry the local computation. There is no network work in search.
  Future<void> retry() async {
    if (_disposed) return;
    if (_loading) {
      _retryQueued = true;
      return;
    }
    _loading = true;
    notifyListeners();
    await Future<void>.delayed(Duration.zero);
    if (_disposed) return;
    _recompute();
    _loading = false;
    notifyListeners();
    if (_retryQueued && !_disposed) {
      _retryQueued = false;
      await retry();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(_repositoryChanged);
    super.dispose();
  }
}
