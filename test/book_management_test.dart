import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/backup_snapshot.dart';
import 'package:where_my_money/data/local/money_database.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/domain/entry_search.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';
import 'package:where_my_money/ui/features/home/home_view_model.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late String path, bank;
  late MoneyRepository repo;

  Future<MoneyRepository> open() =>
      MoneyRepository.open(factory: databaseFactoryFfi, path: path);
  Future<void> reopen() async {
    await repo.close();
    repo = await open();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-books-');
    path = '${dir.path}/books.db';
    repo = await open();
    bank = await repo.addAccount(receiptAccounts['bank']!);
  });
  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });

  Ledger current(Ledger book) => repo.data.booksById[book.id]!;
  EntryTemplate template(Ledger? book, {List<Item> items = const []}) =>
      EntryTemplate(
        id: 'breakfast',
        name: '早餐',
        type: CategoryType.expense,
        code: 'CNY',
        total: 1000,
        book: book,
        category: Category.dairy,
        payments: [TemplatePayment(bank)],
        items: items,
      );

  RecurringRule rule(EntryTemplate value) => RecurringRule(
    id: 'rule',
    name: '每天早餐',
    template: value,
    mode: RecurringMode.automatic,
    startDate: DateTime.utc(2025),
    endDate: DateTime.utc(2025),
    frequency: const RecurringDaily(),
    atMinutes: 0,
    utcOffsetMinutes: 0,
  );

  test('v9 migration retains row order, default accounts, category scopes and local drafts', () async {
    await repo.close();
    path = '${dir.path}/old.db';
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 9, onCreate: createSchema),
    );
    await db.insert('accounts', {
      'id': bank,
      'name': '旧卡',
      'type': 'ebk:8',
      'group_name': '',
      'currency': 'CNY',
      'opening': 10000,
      'color': 0,
    });
    await db.insert('ledgers', {
      'id': 'legacy',
      'label': '原账本',
      'default_account': bank,
      'rowid': 8,
    });
    await db.insert('category_ledger_visibility', {
      'ledger': 'legacy',
      'category': Category.dairy.id,
    });
    final owner = (await db.query('profile')).single['id'];
    await db.insert('entry_draft', {
      'id': 'draft',
      'owner': owner,
      'version': 1,
      'updated': 1,
      'title': '旧草稿',
      'payload': jsonEncode({'book': 'legacy'}),
    });
    await db.close();
    repo = await open();
    expect(repo.data.books.map((b) => b.position), [0, 1, 2, 7]);
    expect(repo.data.visibleBooks, repo.data.books);
    final legacy = repo.data.books.last;
    expect(legacy.version, 1);
    expect(repo.data.fixedAccounts[legacy], bank);
    expect(repo.data.categories.visible(Category.dairy.id, legacy.id), isFalse);
    await expectLater(repo.deleteBook(legacy), throwsFormatException);
    expect((await repo.addBook('后来')).position, 8);
  });

  test('rename and reorder follow stable IDs in history, home, defaults, categories and drafts', () async {
    final cash = await repo.addAccount(receiptAccounts['cash']!);
    await repo.setDefaultAccount(Ledger.trip, cash);
    await repo.setCategoryVisibleIn(Category.dairy, Ledger.trip, false);
    await repo.save(purchase(bank));
    final before = repo.data.entries.single;
    final draft = EntryViewModel(repo, initialBook: Ledger.trip)
      ..setAmount('1.20');
    await draft.flushDraft();
    draft.dispose();
    final home = HomeViewModel(repo, autoRefresh: false)..selectBook('trip');
    await repo.renameBook(current(Ledger.trip), '  夏日旅行  ');
    expect(home.book!.label, '夏日旅行');
    expect(home.report.expenses, 4800);
    await repo.reorderBooks([current(Ledger.trip), Ledger.daily, Ledger.work]);
    expect(home.book!.id, 'trip');
    home.dispose();
    await reopen();
    final trip = repo.data.books.first;
    expect((trip.label, trip.position, trip.id), ('夏日旅行', 0, 'trip'));
    expect(repo.data.entries.single.items[2].ledger.label, '夏日旅行');
    expect(
      EntrySearch.run(
        repo.data,
        const EntrySearchQuery(text: '夏日 洗漱包'),
      ).single.matchedAmount,
      4800,
    );
    expect(
      EntrySearch.run(repo.data, const EntrySearchQuery(text: '夏日 牛奶')),
      isEmpty,
    );
    expect(
      repo.data.entries.single.items.map((i) => i.id),
      before.items.map((i) => i.id),
    );
    expect(repo.data.entries.single.version, before.version);
    expect(repo.data.positions()[bank]!.balance, 88000);
    expect(repo.data.categories.visible(Category.dairy.id, trip.id), isFalse);
    final fresh = EntryViewModel(repo);
    addTearDown(fresh.dispose);
    expect(fresh.book, trip);
    expect(fresh.payments.single.account, cash);
    final resumed = EntryViewModel.resume(
      repo,
      repo.drafts.value.records.single,
    );
    addTearDown(resumed.dispose);
    expect(resumed.book.label, '夏日旅行');
    expect(resumed.amount, '1.20');
  });

  test('empty, duplicate, stale writes and incomplete orders leave the published journal intact', () async {
    await expectLater(repo.addBook('   '), throwsFormatException);
    await expectLater(
      repo.renameBook(Ledger.daily, '  '),
      throwsFormatException,
    );
    await repo.setBookHidden(Ledger.trip, true);
    await expectLater(repo.addBook(' 旅行 '), throwsFormatException);
    await expectLater(
      repo.renameBook(Ledger.daily, '旅行'),
      throwsFormatException,
    );
    final stale = repo.data.books;
    final first = repo.renameBook(Ledger.daily, '家庭');
    final rejected = expectLater(
      repo.renameBook(Ledger.daily, '过期'),
      throwsFormatException,
    );
    await first;
    await rejected;
    final same = repo.data;
    await expectLater(repo.deleteBook(Ledger.daily), throwsFormatException);
    await expectLater(
      repo.setBookHidden(Ledger.daily, true),
      throwsFormatException,
    );
    await expectLater(
      repo.reorderBooks(stale.reversed.toList()),
      throwsFormatException,
    );
    await expectLater(
      repo.reorderBooks(same.books.skip(1).toList()),
      throwsFormatException,
    );
    await expectLater(
      repo.reorderBooks([Ledger.work, Ledger.work, Ledger.work]),
      throwsFormatException,
    );
    expect(repo.data, same);
    await reopen();
    expect(repo.data.books.map((b) => b.label), ['家庭', '旅行', '工作']);
  });

  test('hiding the active book preserves search, splits, historical edits and refunds', () async {
    await repo.save(purchase(bank));
    final home = HomeViewModel(repo, autoRefresh: false)..selectBook('trip');
    addTearDown(home.dispose);
    await repo.setBookHidden(Ledger.trip, true);
    expect(home.book, isNull);
    expect(home.report.expenses, 12000);
    expect(repo.data.visibleBooks, [Ledger.daily, Ledger.work]);
    final hits = EntrySearch.run(
      repo.data,
      const EntrySearchQuery(bookId: 'trip'),
    );
    expect(hits.single.matchedAmount, 4800);
    final entry = repo.data.entries.single;
    final copy = EntryViewModel(repo, duplicateSource: entry);
    addTearDown(copy.dispose);
    expect(copy.canSave, isFalse);
    expect(copy.bookError, contains('旅行'));
    await expectLater(copy.save(), throwsFormatException);
    final edit = EntryViewModel(repo, original: entry)..note = '已核对';
    addTearDown(edit.dispose);
    expect(edit.canSave, isTrue);
    await edit.save();
    final itemId = entry.items[2].id!;
    final refund = RefundViewModel(repo, entry.id)
      ..select(itemId, true)
      ..setQuantity(itemId, '1');
    addTearDown(refund.dispose);
    await refund.save();
    expect(home.report.expenses, 7200);
    expect(Report(repo.data.entries, 'CNY', ledger: Ledger.trip).expenses, 0);
    expect(repo.data.positions()[bank]!.balance, 92800);
    await expectLater(
      repo.deleteBook(current(Ledger.trip)),
      throwsFormatException,
    );
    await repo.setBookHidden(current(Ledger.trip), false);
    expect(copy.canSave, isTrue);
  });

  test('hidden books are enforced in the database even with obsolete input and retained after readback', () async {
    final local = await MoneyDatabase.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/other.db',
    );
    addTearDown(local.close);
    await local.addAccount(bank, receiptAccounts['bank']!);
    await local.setBookHidden(Ledger.trip, true);
    await expectLater(local.save(purchase(bank)), throwsFormatException);
    await expectLater(
      local.saveTemplate(template(Ledger.trip)),
      throwsFormatException,
    );
    expect((await local.load()).entries, isEmpty);
  });

  test('last visible book is protected with a transactional rollback of pending changes', () async {
    await repo.setBookHidden(Ledger.trip, true);
    await repo.deleteBook(Ledger.work);
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);
    final pending = await db.query('pending_changes');
    final visibility = await db.query('category_ledger_visibility');
    await expectLater(
      repo.setBookHidden(Ledger.daily, true),
      throwsFormatException,
    );
    await expectLater(repo.deleteBook(Ledger.daily), throwsFormatException);
    expect(await db.query('pending_changes'), pending);
    expect(await db.query('category_ledger_visibility'), visibility);
    await reopen();
    expect(repo.data.visibleBooks, [Ledger.daily]);
    await repo.generateSamples();
    expect(repo.data.entries, isNotEmpty);
    expect(
      repo.data.entries
          .expand((e) => e.items)
          .every((i) => i.ledger == Ledger.daily),
      isTrue,
    );
  });

  test('template lines, rules and historical occurrences protect deletion and can retry once', () async {
    final book = await repo.addBook('早餐本');
    final detail = template(
      Ledger.daily,
      items: [
        const Item('牛奶', 500, 1000, Ledger.daily, Category.dairy),
        Item('面包', 500, 1000, book, Category.bakery),
      ],
    );
    await repo.saveTemplate(detail);
    await expectLater(repo.deleteBook(book), throwsFormatException);
    await repo.saveRecurringRule(rule(detail));
    await repo.renameBook(book, '通勤餐');
    await repo.setBookHidden(current(book), true);
    final editor = EntryViewModel(repo, template: repo.data.templates.single);
    expect(editor.canSave, isFalse);
    expect(editor.bookError, contains('通勤餐'));
    editor.dispose();
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
    final task = repo.data.recurringTasks.single;
    expect(task.state.status, RecurringOccurrenceStatus.failed);
    expect(task.state.error, contains('隐藏'));
    expect(repo.data.bookReferences(book, []), {'模板': 1, '周期规则': 1, '周期事项': 1});
    await repo.deleteTemplate(repo.data.templates.single);
    await expectLater(repo.deleteBook(current(book)), throwsFormatException);
    await expectLater(repo.retryRecurring(task.key), throwsFormatException);
    await reopen();
    expect(
      repo.data.recurringTasks.single.rule.template.items.last.ledger.label,
      '通勤餐',
    );
    await repo.setBookHidden(current(book), false);
    await repo.retryRecurring(task.key);
    await expectLater(repo.retryRecurring(task.key), throwsFormatException);
    expect(repo.data.entries.single.amountFor(book), 500);
    expect(repo.data.positions()[bank]!.balance, 99000);
    await repo.delete(repo.data.entries.single);
    await repo.saveRecurringRule(
      repo.data.recurringRules.single.copyWith(
        template: template(Ledger.daily),
      ),
    );
    expect(repo.data.bookReferences(book, []), {'周期事项': 1});
    await expectLater(repo.deleteBook(current(book)), throwsFormatException);
  });

  test('draft header, lines and unfinished item protect deletion until moved or discarded', () async {
    final book = await repo.addBook('新项目');
    final model = EntryViewModel(repo, initialBook: book)..setAmount('18');
    addTearDown(model.dispose);
    await model.flushDraft();
    await expectLater(repo.deleteBook(book), throwsFormatException);
    await repo.setBookHidden(book, true);
    final resumed = EntryViewModel.resume(
      repo,
      repo.drafts.value.records.single,
    );
    addTearDown(resumed.dispose);
    expect(resumed.canSave, isFalse);
    expect(resumed.bookError, contains('隐藏'));
    resumed.setBook(Ledger.daily);
    expect(resumed.canSave, isTrue);
    resumed.editItemInput((
      index: null,
      name: '商品',
      price: '18',
      quantity: '1',
      book: book,
      kind: LineKind.product,
      category: Category.dairy,
    ));
    await resumed.flushDraft();
    await expectLater(repo.deleteBook(current(book)), throwsFormatException);
    resumed.editItemInput(null);
    resumed.setItem(Item('商品', 1800, 1000, book, Category.dairy));
    await resumed.flushDraft();
    await expectLater(repo.deleteBook(current(book)), throwsFormatException);
    await resumed.discardDraft();
    await repo.saveDraft(title: '同名备注', payload: jsonEncode({'note': book.id}));
    await repo.deleteBook(current(book));
    expect(repo.data.books, isNot(contains(book)));
  });

  test('replacing with an older backup lets local drafts recover a missing ledger by reselection', () async {
    final archive = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(archive.dispose);
    final later = await repo.addBook('后来添加');
    final model = EntryViewModel(repo, initialBook: later)..setAmount('16.00');
    await model.flushDraft();
    model.dispose();
    final plan = await repo.previewRestore(archive);
    addTearDown(plan.dispose);
    await repo.restoreBackup(plan);
    final resumed = EntryViewModel.resume(
      repo,
      repo.drafts.value.records.single,
    );
    addTearDown(resumed.dispose);
    expect(resumed.book.id, later.id);
    expect(resumed.bookError, contains('账本已删除'));
    await expectLater(resumed.save(), throwsFormatException);
    expect(repo.drafts.value.records, hasLength(1));
    resumed.setBook(Ledger.daily);
    await resumed.save();
    expect(repo.data.entries.single.amountFor(Ledger.daily), 1600);
    expect(repo.drafts.value.records, isEmpty);
  });

  test('delete clears only the ledger settings and records a tombstone, including after merge', () async {
    final book = await repo.addBook('误建');
    final group = repo.data.categories.groups.first;
    await repo.setDefaultAccount(book, bank);
    await repo.setCategoryVisibleIn(Category.dairy, book, false);
    await repo.setCategoryGroupVisibleIn(group, book, false);
    final before = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(before.dispose);
    await repo.deleteBook(current(book));
    final removed = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(removed.dispose);
    expect(
      removed.snapshot
          .rows('pending_changes')
          .singleWhere((r) => r['record_id'] == book.id)['deleted'],
      1,
    );
    final replace = await repo.previewRestore(before);
    addTearDown(replace.dispose);
    await repo.restoreBackup(replace);
    expect(repo.data.books, contains(book));
    final merge = await repo.previewRestore(
      removed,
      mode: RestoreMode.merge,
      choices: {'ledger:${book.id}': RestoreChoice.backup},
    );
    addTearDown(merge.dispose);
    expect(merge.error, isNull);
    await repo.restoreBackup(merge);
    expect(repo.data.books, isNot(contains(book)));
    expect(repo.data.fixedAccounts.containsKey(book), isFalse);
    expect(repo.data.categories.ledgerVisibility.containsKey(book.id), isFalse);
    expect(
      repo.data.categories.groupLedgerVisibility.containsKey(book.id),
      isFalse,
    );
    expect(repo.data.positions()[bank]!.balance, 100000);
  });

  test('backup schema 8 migrates and current replace and merge keep visibility, order and defaults', () async {
    await repo.setDefaultAccount(Ledger.trip, bank);
    await repo.renameBook(current(Ledger.trip), '秋游');
    await repo.reorderBooks([current(Ledger.trip), Ledger.daily, Ledger.work]);
    await repo.setBookHidden(Ledger.work, true);
    final backup = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(backup.dispose);
    final json = jsonDecode(
      jsonEncode(backup.snapshot.toJson()),
    ) as Map<String, dynamic>;
    json['schema'] = 8;
    for (final row in json['tables']['ledgers'] as List) {
      for (final field in ['hidden', 'position', 'version']) {
        (row as Map).remove(field);
      }
    }
    final legacy = BackupSnapshot.fromJson(json);
    expect(legacy.schema, backupSchema);
    expect(legacy.rows('ledgers').map((r) => r['position']), [0, 1, 2]);
    expect(
      legacy
          .rows('ledgers')
          .every((r) => r['version'] == 1 && r['hidden'] == 0),
      isTrue,
    );
    expect(legacy.rows('ledgers')[1]['default_account'], bank);
    await repo.setBookHidden(current(Ledger.work), false);
    await repo.reorderBooks(Ledger.values.map(current).toList());
    await repo.setDefaultAccount(Ledger.trip, null);
    final old = current(Ledger.trip);
    final plan = await repo.previewRestore(
      backup,
      mode: RestoreMode.merge,
      choices: {
        for (final book in repo.data.books)
          'ledger:${book.id}': RestoreChoice.backup,
      },
    );
    addTearDown(plan.dispose);
    expect(plan.error, isNull);
    await repo.restoreBackup(plan);
    expect(current(Ledger.trip).version, old.version + 1);
    expect(repo.data.visibleBooks.map((b) => b.label), ['秋游', '日常生活']);
    expect(repo.data.fixedAccounts[Ledger.trip], bank);
    await repo.setBookHidden(current(Ledger.trip), true);
    final replace = await repo.previewRestore(backup);
    addTearDown(replace.dispose);
    await repo.restoreBackup(replace);
    await reopen();
    expect(repo.data.visibleBooks.map((b) => b.label), ['秋游', '日常生活']);
    expect(repo.data.fixedAccounts[Ledger.trip], bank);
  });
}
