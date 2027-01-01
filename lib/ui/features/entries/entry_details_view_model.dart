import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';

class EntryDetailsViewModel extends ChangeNotifier {
  EntryDetailsViewModel(this._repository, this.id, Ledger? book)
    : _book = book {
    _readEntry();
    _repository.addListener(_readEntry);
  }

  final MoneyRepository _repository;
  final String id;
  Ledger? _book;
  Entry? _entry;

  Journal get data => _repository.data;
  Entry? get entry => _entry;
  Ledger? get book => _book;

  void _readEntry() {
    _entry = data.entries.where((entry) => entry.id == id).firstOrNull;
    _book = data.booksById[_book?.id];
    if (_entry?.matches(_book) != true) _book = null;
    notifyListeners();
  }

  void selectBook(Ledger? book) {
    _book = _book == book ? null : book;
    notifyListeners();
  }

  @override
  void dispose() {
    _repository.removeListener(_readEntry);
    super.dispose();
  }
}
