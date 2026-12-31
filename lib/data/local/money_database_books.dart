part of 'money_database.dart';

extension MoneyDatabaseBooks on MoneyDatabase {
  Future<Journal> addBook(Ledger book) => _write((db) async {
    final next = await db.rawQuery(
      'SELECT COALESCE(MAX(position),-1)+1 AS position FROM ledgers',
    );
    await db.insert('ledgers', {
      'id': book.id,
      'label': book.label.trim(),
      'position': next.single['position'],
    });
    await _mark(db, 'ledger', book.id);
  });

  Future<void> _updateBook(
    Transaction db,
    Ledger book,
    Map<String, Object?> changes,
  ) async {
    final count = await db.update(
      'ledgers',
      {...changes, 'version': book.version + 1},
      where: 'id=? AND version=?',
      whereArgs: [book.id, book.version],
    );
    if (count != 1) throw _conflict;
    await _mark(db, 'ledger', book.id);
  }

  Future<Journal> renameBook(Ledger book, String label) =>
      _write((db) => _updateBook(db, book, {'label': label.trim()}));

  Future<Journal> setBookHidden(Ledger book, bool hidden) =>
      _write((db) => _updateBook(db, book, {'hidden': hidden ? 1 : 0}));

  Future<Journal> setDefaultAccount(Ledger book, String? account) =>
      _write((db) async {
        if (account != null) {
          final rows = await db.query(
            'accounts',
            columns: ['hidden'],
            where: 'id=?',
            whereArgs: [account],
          );
          if (rows.isEmpty || rows.single['hidden'] == 1) {
            throw const FormatException('请选择启用的默认账户');
          }
        }
        await _updateBook(db, book, {'default_account': account});
      });

  Future<Journal> reorderBooks(List<Ledger> books) => _write((db) async {
    final rows = await db.query(
      'ledgers',
      columns: ['id', 'version', 'position'],
    );
    final current = {for (final row in rows) row['id']: row};
    if (books.length != rows.length ||
        books.map((book) => book.id).toSet().length != books.length ||
        books.any((book) => current[book.id]?['version'] != book.version)) {
      throw const FormatException('账本列表已变化，请重新打开后排序');
    }
    for (final (position, book) in books.indexed) {
      if (current[book.id]!['position'] != position) {
        await _updateBook(db, book, {'position': position});
      }
    }
  });

  Future<Journal> deleteBook(Ledger book) => _write((db) async {
    final journal = await _read(db);
    if (journal.booksById[book.id]?.version != book.version) throw _conflict;
    final references = journal.bookReferences(book, await _records(db));
    if (references.isNotEmpty) {
      throw const FormatException('账本仍被引用，请先处理关联记录或隐藏账本');
    }
    final count = await db.delete(
      'ledgers',
      where: 'id=? AND version=?',
      whereArgs: [book.id, book.version],
    );
    if (count != 1) throw _conflict;
    await _mark(db, 'ledger', book.id, deleted: true);
  });

  Future<void> _checkEntryBooks(Transaction db, Entry entry) async {
    if (entry.isRefund) return;
    final available = await db.query(
      'ledgers',
      columns: ['id'],
      where: 'hidden=0',
    );
    final ids = available.map((row) => row['id']).toSet();
    if (entry.items.any((item) => !ids.contains(item.ledger.id))) {
      // Only an edit that keeps the same historical line may retain a hidden book.
      (await _read(db)).validateEntryBooks(entry);
    }
  }
}
