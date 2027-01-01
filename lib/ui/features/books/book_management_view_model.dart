import 'package:flutter/foundation.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/receipt.dart';

class BookManagementViewModel extends ChangeNotifier {
  BookManagementViewModel(this._store) {
    _store.addListener(notifyListeners);
  }

  final MoneyRepository _store;
  Journal get data => _store.data;
  bool busy = false;
  bool _disposed = false;

  bool isLastVisible(Ledger book) =>
      !book.hidden && data.visibleBooks.length == 1;

  Map<String, int> references(Ledger book) =>
      data.bookReferences(book, _store.drafts.value.records);

  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    busy = true;
    notifyListeners();
    try {
      await action();
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> saveName(Ledger? book, String name) => _run(() async {
    if (book == null) {
      await _store.addBook(name);
    } else {
      await _store.renameBook(book, name);
    }
  });

  Future<void> setDefault(Ledger book, String? account) =>
      _run(() => _store.setDefaultAccount(book, account));

  Future<void> setHidden(Ledger book, bool hidden) =>
      _run(() => _store.setBookHidden(book, hidden));

  Future<void> delete(Ledger book) => _run(() => _store.deleteBook(book));

  Future<void> move(Ledger book, int offset) => _run(() async {
    final books = data.books.toList();
    final index = books.indexOf(book);
    final target = index + offset;
    if (index < 0 || target < 0 || target >= books.length) return;
    books.insert(target, books.removeAt(index));
    await _store.reorderBooks(books);
  });

  @override
  void dispose() {
    _disposed = true;
    _store.removeListener(notifyListeners);
    super.dispose();
  }
}
