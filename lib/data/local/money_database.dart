import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/account.dart';
import '../../domain/category_catalog.dart';
import '../../domain/entry_template.dart';
import '../../domain/journal.dart';
import '../../domain/presets.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';
import '../../domain/refund.dart';
import '../../domain/recurring.dart';
import '../../domain/transaction_draft.dart';
import '../debug/sample_data.dart';
import 'backup_snapshot.dart';
import 'category_store.dart';
import 'journal_reader.dart';
import 'schema.dart';
import 'recurring_codec.dart';
import 'template_store.dart';

part 'money_database_backup.dart';
part 'money_database_accounts.dart';
part 'money_database_books.dart';
part 'money_database_drafts.dart';
part 'money_database_recurring.dart';

String _newId() => const Uuid().v4();

Map<String, Object?> _accountRow(String id, Account account) => {
  'id': id,
  'type': account.typeId,
  'name': account.name.trim(),
  'group_name': account.group.trim(),
  'opening': account.opening,
  'currency': account.code,
  'icon': account.customIcon,
  'color': account.color,
  'hidden': account.hidden ? 1 : 0,
  'include_in_assets': account.includeInAssets ? 1 : 0,
  'position': account.position,
  'version': account.version + 1,
};

Map<String, Object?> _entryRow(Entry entry) => {
  'version': entry.version + 1,
  'type': entry.type.name,
  'occurred': entry.time.millisecondsSinceEpoch,
  'offset_minutes': entry.offset,
  'currency': entry.code,
  'total': entry.total,
  'title': entry.title,
  'note': entry.note,
  'refund_of': entry.refundOf,
};

Map<String, Object?> _valuationRow(Valuation point) => {
  'account': point.accountId,
  'value': point.value,
  'note': point.note,
  'version': point.version + 1,
  'occurred': point.time.millisecondsSinceEpoch,
  'offset_minutes': point.offset ?? point.time.timeZoneOffset.inMinutes,
};

void _insertDetails(Batch batch, Entry entry) {
  for (final (index, m) in entry.movements.indexed) {
    batch.insert('account_movement', {
      'tx': entry.id,
      'id': m.id ?? _newId(),
      'position': index,
      'account': m.accountId,
      'amount': m.amount,
      'settled': m.settled,
    });
  }
  for (final (index, line) in entry.totals.lines.indexed) {
    final item = line.item;
    batch.insert('line_item', {
      'tx': entry.id,
      'id': item.id ?? _newId(),
      'position': index,
      'ledger': item.ledger.id,
      'category': item.category.id,
      'name': item.name,
      'price': item.price,
      'quantity': item.quantity,
      'fixed_discount': item.fixedDiscount,
      'actual': line.amount,
      'original_item': item.originalItemId,
      'returned_quantity': item.returnedQuantity,
    });
  }
  for (final rate in entry.fx.values) {
    batch.insert('transaction_fx', {'tx': entry.id, ..._quoteRow(rate)});
  }
}

Map<String, Object?> _quoteRow(Quote q) => {
  'source': q.from,
  'target': q.to,
  'rate': q.rate,
  'day': q.day,
  'manual': q.manual ? 1 : 0,
  'provider': q.provider,
  'numerator': q.numerator,
  'denominator': q.denominator,
};

Future<void> _mark(
  Transaction db,
  String entity,
  String id, {
  bool deleted = false,
}) async {
  await db.insert('pending_changes', {
    'entity': entity,
    'record_id': id,
    'operation_id': _newId(),
    'deleted': deleted ? 1 : 0,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}

const _conflict = FormatException('这条记录已更改，请重新打开后再试');

class MoneyDatabase {
  MoneyDatabase._(Database database, this._photos, this._factory)
    : _db = database,
      path = database.path;
  Database _db;
  final Directory _photos;
  final DatabaseFactory _factory;
  final String path;

  static Future<MoneyDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final driver = factory ?? databaseFactory;
    final actualPath =
        path ?? '${await driver.getDatabasesPath()}/where_my_money.db';
    await recoverMoneyRestore(actualPath);
    final database = await driver.openDatabase(
      actualPath,
      options: OpenDatabaseOptions(
        version: moneyDatabaseVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
        onCreate: createSchema,
        onUpgrade: upgradeSchema,
      ),
    );
    final photos = Directory('${database.path}.photos');
    return MoneyDatabase._(database, photos, driver);
  }

  Future<Journal> load() async {
    await _photos.create(recursive: true);
    await _cleanDraftPhotos();
    final snapshot = await _db.transaction(_read);
    final used = {for (final entry in snapshot.entries) ...entry.photos};
    await for (final file in _photos.list()) {
      if (file is File && !used.contains(file.path)) await _removeFile(file);
    }
    return snapshot;
  }

  Future<Journal> _read(Transaction db) => readJournal(db, _photos.path);
  Future<void> close() => _db.close();

  // Read back inside the transaction so mapping failures roll back the entire change.
  Future<Journal> _write(Future<void> Function(Transaction) action) async {
    try {
      return await _db.transaction((db) async {
        await action(db);
        return _read(db);
      });
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw const FormatException('该记录已存在，请检查名称、账户或时间');
      }
      rethrow;
    }
  }

  Future<Journal> addAccount(String id, Account account) => _write((db) async {
    final next =
        (await db.rawQuery(
              'SELECT COALESCE(MAX(position),-1)+1 AS value FROM accounts',
            )).single['value']
            as int;
    await db.insert(
      'accounts',
      _accountRow(id, account.copyWith(position: next)),
    );
    await _mark(db, 'account', id);
  });

  Future<Journal> saveCategory(Category category, {bool group = false}) =>
      _write((db) async {
        if (group) {
          final current = (await readCategoryCatalog(db)).group(category.id);
          if (current == null) {
            await addCategoryGroup(
              db,
              CategoryGroup(
                id: category.id,
                kind: category.kind,
                label: category.label,
                iconId: category.parentIconId ?? category.iconId,
                color: category.color,
                position: category.position,
                hidden: category.hidden,
              ),
            );
          } else {
            await updateCategoryGroup(
              db,
              current.copyWith(
                label: category.label,
                iconId: category.parentIconId ?? category.iconId,
                color: category.color,
                position: category.position,
                hidden: category.hidden,
              ),
            );
          }
          await _mark(db, 'category_group', category.id);
        } else {
          final exists =
              (await readCategoryCatalog(db)).category(category.id) != null;
          if (exists) {
            await updateCategory(db, category);
          } else {
            await addCategory(db, category);
          }
          await _mark(db, 'category', category.id);
        }
      });

  Future<Journal> deleteCategoryItem(Category category, {bool group = false}) =>
      _write((db) async {
        if (group) {
          await deleteCategoryGroup(db, category.id);
        } else {
          await deleteCategory(db, category.id);
        }
        await _mark(
          db,
          group ? 'category_group' : 'category',
          category.id,
          deleted: true,
        );
      });

  Future<Journal> setCategoryVisibility(
    String id,
    String ledger,
    bool visible, {
    bool group = false,
  }) => _write((db) async {
    if (group) {
      await setGroupLedgerVisibility(db, id, ledger, visible);
    } else {
      await setCategoryLedgerVisibility(db, id, ledger, visible);
    }
    await _mark(db, group ? 'category_group' : 'category', id);
  });

  Future<Journal> reorderCategoryGroups(
    CategoryType type,
    List<String> orderedIds,
  ) => _write((db) async {
    for (final (position, id) in orderedIds.indexed) {
      final count = await db.update(
        'category_groups',
        {'position': position},
        where: 'id=?',
        whereArgs: [id],
      );
      if (count != 1) throw const FormatException('一级分类已更改，请重新打开后再试');
      await _mark(db, 'category_group', id);
    }
  });

  Future<Journal> reorderCategories(String groupId, List<String> orderedIds) =>
      _write((db) async {
        for (final (position, id) in orderedIds.indexed) {
          final count = await db.update(
            'categories',
            {'position': position},
            where: 'id=? AND group_id=?',
            whereArgs: [id, groupId],
          );
          if (count != 1) throw const FormatException('分类已更改，请重新打开后再试');
          await _mark(db, 'category', id);
        }
      });

  Future<Journal> setCategoryHidden(String id, bool hidden) =>
      _write((db) async {
        final count = await db.update(
          'categories',
          {'hidden': hidden ? 1 : 0},
          where: 'id=?',
          whereArgs: [id],
        );
        if (count != 1) throw const FormatException('分类不存在或已删除');
        await _mark(db, 'category', id);
      });

  Future<Journal> setCategoryGroupHidden(String id, bool hidden) =>
      _write((db) async {
        final count = await db.update(
          'category_groups',
          {'hidden': hidden ? 1 : 0},
          where: 'id=?',
          whereArgs: [id],
        );
        if (count != 1) throw const FormatException('分类组不存在或已删除');
        await _mark(db, 'category_group', id);
      });

  Future<CategoryReferenceCounts> categoryReferences(String id) =>
      _db.transaction((db) => readCategoryReferences(db, id));

  Future<Journal> changeBase(String code) => _write((db) async {
    await db.update('profile', {'base': code});
    await _mark(db, 'profile', 'base');
  });

  static Future<void> _removeFile(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // The next cold start retries cleanup of unreferenced files.
    }
  }

  Future<void> _saveTemplate(Transaction db, EntryTemplate template) async {
    final journal = await _read(db);
    template.validate(journal.accounts, journal.books);
    await writeTemplate(db, template);
    await _mark(db, 'template', template.id);
  }

  Future<Journal> saveTemplate(EntryTemplate template) =>
      _write((db) => _saveTemplate(db, template));

  Future<Journal> setTemplateHidden(EntryTemplate template, bool hidden) =>
      _write((db) async {
        await updateTemplateRow(db, template, {'hidden': hidden ? 1 : 0});
        await _mark(db, 'template', template.id);
      });

  Future<Journal> reorderTemplates(List<EntryTemplate> templates) => _write((
    db,
  ) async {
    final rows = await db.query(
      'entry_template',
      columns: ['id', 'version', 'position'],
          orderBy: 'position,rowid',
    );
    final current = {for (final row in rows) row['id']: row};
    if (templates.length != rows.length ||
        templates.map((t) => t.id).toSet().length != templates.length ||
        templates.any((t) => current[t.id]?['version'] != t.version)) {
      throw const FormatException('模板列表已变化，请重新打开后排序');
    }
    // Reuse gaps left by deletion. A partial backup merge can tie two slots.
    var position = -1;
    for (final (index, template) in templates.reversed.indexed) {
      final slot = rows[index]['position'] as int;
      position = slot > position ? slot : position + 1;
      if (current[template.id]!['position'] == position) continue;
      await updateTemplateRow(db, template, {'position': position});
      await _mark(db, 'template', template.id);
    }
  });

  Future<Journal> deleteTemplate(EntryTemplate template) =>
      _delete('entry_template', 'template', template.id, template.version);

  Future<Journal> save(
    Entry entry, {
    EntryTemplate? template,
    String? recurringKey,
    DraftRecord? draft,
    int? refundSourceVersion,
  }) async {
    final Journal snapshot;
    final copied = <File>[];
    final removed = <File>[];
    try {
      snapshot = await _write((db) async {
        if (draft != null) await _consumeDraft(db, draft);
        if (refundSourceVersion != null) {
          final source = await db.query(
            'transactions',
            columns: ['version'],
            where: 'id=?',
            whereArgs: [entry.refundOf],
          );
          if (source.firstOrNull?['version'] != refundSourceVersion) {
            throw const FormatException('原小票已更改，请重新打开退款页面');
          }
        }
        await _checkEntryAccounts(db, entry);
        await _checkEntryBooks(db, entry);
        if (recurringKey != null) {
          await _completeRecurring(db, recurringKey, entry.id);
        }
        final linked = await db.query(
          'transactions',
          columns: ['id'],
          where: 'refund_of=?',
          whereArgs: [entry.id],
          limit: 1,
        );
        final previous = entry.version == 0
            ? <Map<String, Object?>>[]
            : await db.query(
                'transactions',
                columns: ['refund_of'],
                where: 'id=?',
                whereArgs: [entry.id],
                limit: 1,
              );
        final keepDetails = linked.isNotEmpty;
        // Recheck quantities under the write lock without rereading ordinary receipts twice.
        if (entry.isRefund ||
            keepDetails ||
            previous.firstOrNull?['refund_of'] != null) {
          (await _read(db)).validateEntrySave(entry);
        }
        final row = _entryRow(entry);
        if (entry.version == 0) {
          await db.insert('transactions', {'id': entry.id, ...row});
        } else {
          final count = await db.update(
            'transactions',
            row,
            where: 'id=? AND version=?',
            whereArgs: [entry.id, entry.version],
          );
          if (count != 1) throw _conflict;
        }
        final existing = await db.query(
          'attachments',
          where: 'tx=?',
          whereArgs: [entry.id],
        );
        final oldPaths = {
          for (final r in existing) '${_photos.path}/${r['file']}',
        };
        for (final path in oldPaths.difference(entry.photos.toSet())) {
          removed.add(File(path));
        }
        final files = <String>[];
        for (final path in entry.photos) {
          if (oldPaths.contains(path)) {
            files.add(File(path).uri.pathSegments.last);
          } else {
            final name = _newId();
            final destination = File('${_photos.path}/$name');
            copied.add(destination);
            await File(path).copy(destination.path);
            files.add(name);
          }
        }
        final batch = db.batch();
        if (entry.version > 0) {
          for (final table in [
            if (!keepDetails) ...[
              'account_movement',
              'line_item',
              'transaction_fx',
            ],
            'attachments',
          ]) {
            batch.delete(table, where: 'tx=?', whereArgs: [entry.id]);
          }
        }
        if (!keepDetails) _insertDetails(batch, entry);
        for (final name in files) {
          batch.insert('attachments', {'tx': entry.id, 'file': name});
        }
        await batch.commit(noResult: true);
        await _mark(db, 'transaction', entry.id);
        if (template != null) await _saveTemplate(db, template);
      });
    } catch (_) {
      for (final file in copied) {
        await _removeFile(file);
      }
      rethrow;
    }
    for (final file in removed) {
      await _removeFile(file);
    }
    if (draft != null) await _removeDraftFiles(draft.photos);
    return snapshot;
  }

  Future<Journal> _delete(
    String table,
    String entity,
    String id,
    int version, {
    DraftRecord? draft,
  }) => _write((db) async {
    if (draft != null) await _consumeDraft(db, draft);
    if (table == 'transactions') {
      final current = await _read(db);
      final entry = current.entryById(id);
      if (entry == null) throw _conflict;
      current.validateEntryDelete(entry);
    }
    final count = await db.delete(
      table,
      where: 'id=? AND version=?',
      whereArgs: [id, version],
    );
    if (count != 1) throw _conflict;
    await _mark(db, entity, id, deleted: true);
  });

  Future<Journal> delete(Entry entry, {DraftRecord? draft}) async {
    final snapshot = await _delete(
      'transactions',
      'transaction',
      entry.id,
      entry.version,
      draft: draft,
    );
    if (draft != null) await _removeDraftFiles(draft.photos);
    for (final path in entry.photos) {
      await _removeFile(File(path));
    }
    return snapshot;
  }

  Future<Journal> saveValue(Valuation point) => _write((db) async {
    final row = _valuationRow(point);
    final duplicate = await db.query(
      'asset_valuation',
      columns: ['id'],
      where: 'account=? AND occurred=? AND id<>?',
      whereArgs: [point.accountId, point.time.millisecondsSinceEpoch, point.id],
    );
    if (duplicate.isNotEmpty) throw const FormatException('该时间已有估值，请修改原记录');
    if (point.version == 0) {
      await db.insert('asset_valuation', {'id': point.id, ...row});
    } else {
      final count = await db.update(
        'asset_valuation',
        row,
        where: 'id=? AND account=? AND version=?',
        whereArgs: [point.id, point.accountId, point.version],
      );
      if (count != 1) throw _conflict;
    }
    await _mark(db, 'valuation', point.id);
  });

  Future<Journal> deleteValue(Valuation point) =>
      _delete('asset_valuation', 'valuation', point.id, point.version);

  // Seed in one transaction and read the journal once. Respect local deletions on retries.
  Future<Journal> addSamples(SampleData samples) => _write((db) async {
    final deletions = await db.query(
      'pending_changes',
      columns: ['record_id'],
      where: 'deleted=1',
    );
    final deleted = deletions.map((r) => r['record_id']).toSet();
    final batch = db.batch();
    for (final account in samples.accounts.entries) {
      batch.insert('accounts', _accountRow(account.key, account.value));
    }
    for (final entry in samples.entries) {
      if (deleted.contains(entry.id)) continue;
      batch.insert('transactions', {'id': entry.id, ..._entryRow(entry)});
      _insertDetails(batch, entry);
    }
    for (final point in samples.valuations) {
      if (deleted.contains(point.id)) continue;
      batch.insert('asset_valuation', {
        'id': point.id,
        ..._valuationRow(point),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    if (samples.quote case final quote?) {
      batch.insert('exchange_rate', {
        ..._quoteRow(quote),
        'fetched': DateTime.now().millisecondsSinceEpoch,
      });
    }
    await batch.commit(noResult: true);
  });

  Future<Journal> saveQuotes(List<Quote> quotes, {RateCheck? check}) =>
      _write((db) async {
        for (final q in quotes) {
          await db.insert('exchange_rate', {
            ..._quoteRow(q),
            'fetched': q.fetched ?? DateTime.now().millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          if (q.manual) await _mark(db, 'rate', '${q.from}/${q.to}/${q.day}');
        }
        if (check != null) {
          await db.insert('rate_refresh', {
            'provider': check.provider,
            'checked': check.checked.millisecondsSinceEpoch,
            'day': check.day,
            'complete': check.complete ? 1 : 0,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });

  Future<Journal> setRateSettings(
    RateSettings settings, {
    List<Quote> session = const [],
  }) => _write((db) async {
    await db.update('profile', {
      'rate_provider': settings.provider.id,
      'rate_auto_update': settings.autoUpdate ? 1 : 0,
      'rate_cache_seconds': settings.cacheSeconds,
    });
    if (settings.cacheSeconds >= 0) {
      for (final quote in session) {
        await db.insert('exchange_rate', {
          ..._quoteRow(quote),
          'fetched': quote.fetched ?? DateTime.now().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
    if (settings.cacheSeconds < 0) {
      await db.delete('exchange_rate', where: 'manual=0');
      await db.delete('rate_refresh');
    } else if (settings.cacheSeconds > 0) {
      await db.delete(
        'exchange_rate',
        where: 'manual=0 AND fetched<=?',
        whereArgs: [
          DateTime.now().millisecondsSinceEpoch - settings.cacheSeconds * 1000,
        ],
      );
    }
    await _mark(db, 'profile', 'rates');
  });

  Future<Journal> clearRateCache() => _write((db) async {
    await db.delete('exchange_rate', where: 'manual=0');
    await db.delete('rate_refresh');
  });

  Future<Journal> deleteQuote(Quote quote) => _write((db) async {
    if (!quote.manual) throw const FormatException('联网报价请使用清除缓存');
    final count = await db.delete(
      'exchange_rate',
      where:
          'source=? AND target=? AND day=? AND provider=? AND rate=? AND '
          '${quote.numerator == null ? 'numerator IS NULL' : 'numerator=?'} AND '
          '${quote.denominator == null ? 'denominator IS NULL' : 'denominator=?'}',
      whereArgs: [
        quote.from,
        quote.to,
        quote.day,
        quote.provider,
        quote.rate,
        if (quote.numerator != null) quote.numerator,
        if (quote.denominator != null) quote.denominator,
      ],
    );
    if (count != 1) throw _conflict;
    await _mark(
      db,
      'rate',
      '${quote.from}/${quote.to}/${quote.day}',
      deleted: true,
    );
  });

  Future<Journal> deleteCustomCurrency(String code) => _write((db) async {
    final profile = (await db.query('profile')).single;
    if (profile['base'] == code) throw const FormatException('不能删除本位币汇率');
    final rows = await db.query(
      'exchange_rate',
      where: 'manual=1 AND (source=? OR target=?)',
      whereArgs: [code, code],
    );
    if (rows.isEmpty) throw _conflict;
    await db.delete(
      'exchange_rate',
      where: 'manual=1 AND (source=? OR target=?)',
      whereArgs: [code, code],
    );
    for (final row in rows) {
      await _mark(
        db,
        'rate',
        '${row['source']}/${row['target']}/${row['day']}',
        deleted: true,
      );
    }
  });

  Future<Set<String>> recentQuotes(
    String base,
    int since,
    String earliestDay,
  ) async {
    final fresh = await _db.query(
      'exchange_rate',
      columns: ['source'],
      where: 'target=? AND manual=0 AND fetched>? AND day>=?',
      whereArgs: [base, since, earliestDay],
    );
    return {for (final r in fresh) r['source'] as String};
  }
}
