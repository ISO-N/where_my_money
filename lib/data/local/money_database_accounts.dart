part of 'money_database.dart';

extension MoneyDatabaseAccounts on MoneyDatabase {
  Future<Journal> updateAccount(String id, Account account) => _write((
    db,
  ) async {
    final current = (await _read(db)).accounts[id];
    if (current == null || current.version != account.version) throw _conflict;
    if (current.code != account.code ||
        current.typeId != account.typeId ||
        current.opening != account.opening) {
      throw const FormatException('账户类型、币种和期初余额需要通过独立的账务调整处理');
    }
    if (account.name.trim().isEmpty || account.position != current.position) {
      throw const FormatException('请核对账户名称，排序请通过账户管理调整');
    }
    final row = _accountRow(
      id,
      account.copyWith(name: account.name.trim(), group: account.group.trim()),
    )..remove('id');
    final count = await db.update(
      'accounts',
      row,
      where: 'id=? AND version=?',
      whereArgs: [id, account.version],
    );
    if (count != 1) throw _conflict;
    await _mark(db, 'account', id);
  });

  Future<Journal> reorderAccounts(List<String> ids) => _write((db) async {
    final current = await db.query('accounts', columns: ['id']);
    if (ids.length != current.length ||
        ids.toSet().length != ids.length ||
        !ids.toSet().containsAll(current.map((r) => r['id'] as String))) {
      throw const FormatException('账户列表已变化，请重新打开后排序');
    }
    for (final (position, id) in ids.indexed) {
      await db.rawUpdate(
        'UPDATE accounts SET position=?, version=version+1 WHERE id=?',
        [position, id],
      );
      await _mark(db, 'account', id);
    }
  });

  Future<Journal> deleteAccount(String id, int version) => _write((db) async {
    final journal = await _read(db);
    final account = journal.accounts[id];
    if (account == null || account.version != version) throw _conflict;
    final references = journal.accountReferences(id);
    if (references.isNotEmpty) {
      throw FormatException(
        '账户仍被${references.entries.map((e) => '${e.key} ${e.value} 项').join('、')}引用，可改为停用',
      );
    }
    await db.delete(
      'accounts',
      where: 'id=? AND version=?',
      whereArgs: [id, version],
    );
    await _mark(db, 'account', id, deleted: true);
  });
}

Future<void> _checkEntryAccounts(Transaction db, Entry entry) async {
  for (final movement in entry.movements) {
    final rows = await db.query(
      'accounts',
      columns: ['hidden'],
      where: 'id=?',
      whereArgs: [movement.accountId],
    );
    if (rows.isEmpty) throw const FormatException('账户已删除，请重新选择账户');
    if (rows.single['hidden'] != 1) continue;
    final retained = entry.version == 0
        ? const []
        : await db.query(
            'account_movement',
            columns: ['id'],
            where: 'tx=? AND account=?',
            whereArgs: [entry.id, movement.accountId],
            limit: 1,
          );
    if (retained.isEmpty) throw const FormatException('账户已停用，请重新选择可用账户');
  }
}
