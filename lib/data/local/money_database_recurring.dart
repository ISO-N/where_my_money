part of 'money_database.dart';

extension MoneyDatabaseRecurring on MoneyDatabase {
  Future<Journal> saveRecurringRule(RecurringRule rule) => _write((db) async {
    final journal = await _read(db);
    if (rule.enabled) {
      rule.validate(journal.accounts, journal.books);
    } else {
      rule.validateSyntax();
    }
    final snapshot = encodeRecurringRule(rule);
    if (rule.version == 0) {
      await db.insert('recurring_rule', {
        'id': rule.id,
        'version': 1,
        'snapshot': snapshot,
      });
    } else {
      final count = await db.update(
        'recurring_rule',
        {'version': rule.version + 1, 'snapshot': snapshot},
        where: 'id=? AND version=?',
        whereArgs: [rule.id, rule.version],
      );
      if (count != 1) throw const FormatException('周期规则已更改，请重新打开后再试');
    }
    await _mark(db, 'recurring', rule.id);
  });

  Future<Journal> processRecurring(DateTime now) => _write((db) async {
    final journal = await _read(db);
    for (final row in await db.query('recurring_rule')) {
      final rule = journal.recurringRules.firstWhere(
        (rule) => rule.id == row['id'],
      );
      if (!rule.enabled) continue;
      DateTime? after = row['checked_through'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              row['checked_through'] as int,
              isUtc: true,
            );
      while (true) {
        final page = RecurringSchedule(rule).dueThrough(now, after: after);
        for (final occurrence in page.occurrences) {
          final exists = await db.query(
            'recurring_occurrence',
            columns: ['id'],
            where: 'id=?',
            whereArgs: [occurrence.key],
            limit: 1,
          );
          if (exists.isNotEmpty) continue;
          String status = 'pending';
          String? entryId, error;
          if (rule.mode == RecurringMode.automatic) {
            try {
              _validateRecurringCategories(journal, rule.template);
              final entry = occurrence.buildEntry(
                accounts: journal.accounts,
                books: journal.books,
                fx: _recurringFx(journal, occurrence),
              );
              journal.validateEntrySave(entry);
              await _insertRecurringEntry(db, entry);
              status = 'posted';
              entryId = entry.id;
            } on FormatException catch (failure) {
              status = 'failed';
              error = failure.message;
            }
          }
          await db.insert('recurring_occurrence', {
            'id': occurrence.key,
            'rule_id': rule.id,
            'planned': occurrence.plannedTime.millisecondsSinceEpoch,
            'snapshot': encodeRecurringRule(rule),
            'status': status,
            'entry_id': entryId,
            'error': error,
          });
        }
        if (page.nextAfter != null) {
          after = page.nextAfter;
          await db.update(
            'recurring_rule',
            {'checked_through': after!.millisecondsSinceEpoch},
            where: 'id=?',
            whereArgs: [rule.id],
          );
          await _mark(db, 'recurring', rule.id);
        }
        if (page.complete) break;
      }
    }
  });

  Future<Journal> skipRecurring(String key) => _write((db) async {
    final changed = await db.update(
      'recurring_occurrence',
      {'status': 'skipped', 'error': null},
      where: "id=? AND status IN ('pending','failed')",
      whereArgs: [key],
    );
    if (changed != 1) throw const FormatException('该期事项已处理，请刷新后重试');
    await _markRecurringTask(db, key);
  });

  Future<Journal> retryRecurring(String key) => _write((db) async {
    final journal = await _read(db);
    final task = journal.recurringTasks
        .where((task) => task.key == key)
        .firstOrNull;
    if (task == null || task.state.status != RecurringOccurrenceStatus.failed) {
      throw const FormatException('该期事项已处理，请刷新后重试');
    }
    _validateRecurringCategories(journal, task.rule.template);
    final entry = task.occurrence.buildEntry(
      accounts: journal.accounts,
      books: journal.books,
      fx: _recurringFx(journal, task.occurrence),
    );
    journal.validateEntrySave(entry);
    await _completeRecurring(db, key, entry.id);
    await _insertRecurringEntry(db, entry);
  });
}

void _validateRecurringCategories(Journal journal, EntryTemplate template) {
  final items = template.items;
  if (items.isEmpty) {
    if (template.book == null ||
        !journal.categories.visible(template.category.id, template.book!.id)) {
      throw const FormatException('周期交易的分类已隐藏或不在账本显示范围，请重新选择分类');
    }
  } else if (items.any(
    (item) => !journal.categories.visible(item.category.id, item.ledger.id),
  )) {
    throw const FormatException('周期交易的明细分类已隐藏或不在账本显示范围，请重新选择分类');
  }
}

Map<String, Quote> _recurringFx(
  Journal journal,
  RecurringOccurrence occurrence,
) {
  final quote = journal.quote(
    occurrence.rule.template.code,
    on: occurrence.localDate,
  );
  return {journal.base: ?quote};
}

Future<void> _insertRecurringEntry(Transaction db, Entry entry) async {
  await db.insert('transactions', {'id': entry.id, ..._entryRow(entry)});
  final batch = db.batch();
  _insertDetails(batch, entry);
  await batch.commit(noResult: true);
  await _mark(db, 'transaction', entry.id);
}

Future<void> _completeRecurring(
  Transaction db,
  String key,
  String entryId,
) async {
  final count = await db.update(
    'recurring_occurrence',
    {'status': 'posted', 'entry_id': entryId, 'error': null},
    where: "id=? AND status IN ('pending','failed')",
    whereArgs: [key],
  );
  if (count != 1) throw const FormatException('该期事项已处理，请刷新后重试');
  await _markRecurringTask(db, key);
}

Future<void> _markRecurringTask(Transaction db, String key) async {
  final row = (await db.query(
    'recurring_occurrence',
    columns: ['rule_id'],
    where: 'id=?',
    whereArgs: [key],
  )).single;
  await _mark(db, 'recurring', row['rule_id'] as String);
}
