import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';

import 'fixtures/receipts.dart' show purchaseItems;

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;
  final date = DateTime(2025, 1, 1, 12);
  Future<MoneyRepository> open() => MoneyRepository.open(
    factory: databaseFactoryFfi,
    path: '${dir.path}/test.db',
  );
  Future<void> reopen() async {
    await store.close();
    store = await open();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('money-test');
    store = await open();
    bank = await store.addAccount(const Account('银行卡', 'ebk:8', 100000));
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test('a v1 ledger retains its transactions and can pin or release its payment account', () async {
    final path = '${dir.path}/old.db';
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 1, onCreate: createSchema),
    );
    await db.insert('accounts', {
      'id': 'card',
      'name': '卡',
      'type': 'ebk:8',
      'group_name': '',
      'currency': 'CNY',
      'opening': 1000,
      'color': 0,
    });
    await db.insert('transactions', {
      'id': 'old',
      'version': 1,
      'type': 'expense',
      'occurred': date.millisecondsSinceEpoch,
      'offset_minutes': 480,
      'currency': 'CNY',
      'total': 150,
      'title': '旧交易',
      'note': '',
    });
    await db.insert('account_movement', {
      'id': 'payment',
      'tx': 'old',
      'position': 0,
      'account': 'card',
      'amount': -150,
      'settled': 150,
    });
    await db.insert('categories', {
      'id': 'legacy-milk',
      'parent': '食品',
      'label': '牛奶',
      'kind': 'product',
      'color': 0,
      'icon': 30,
    });
    await db.insert('line_item', {
      'id': 'item',
      'tx': 'old',
      'position': 0,
      'ledger': Ledger.trip.id,
      'category': 'legacy-milk',
      'name': '牛奶',
      'price': 150,
      'quantity': 1000,
      'actual': 150,
    });
    await db.close();
    Future<MoneyRepository> upgraded() =>
        MoneyRepository.open(factory: databaseFactoryFfi, path: path);
    final before = await upgraded();
    addTearDown(before.close);
    expect(before.data.entries.single.title, '旧交易');
    expect(
      before.data.entryCategories,
      contains(before.data.entries.single.items.single.category),
    );
    expect(before.data.lastPayments, {Ledger.trip: 'card'});
    final pocket = await before.addAccount(const Account('零钱', 'ebk:1', 0));
    await before.setDefaultAccount(Ledger.trip, pocket);
    await before.close();
    final after = await upgraded();
    addTearDown(after.close);
    expect(after.data.defaultPaymentAccount(Ledger.trip), pocket);
    expect(after.data.defaultPaymentAccount(Ledger.daily), 'card');
    await expectLater(
      after.setDefaultAccount(Ledger.trip, 'missing'),
      throwsFormatException,
    );
    expect(after.data.fixedAccounts, {Ledger.trip: pocket});
    await after.setDefaultAccount(Ledger.trip, null);
    expect(after.data.defaultPaymentAccount(Ledger.trip), 'card');
    expect(after.data.positions()['card']!.balance, 850);
  });

  test('a template and its transaction roll back together, including the photo and sync rows', () async {
    final wallet = await store.addAccount(const Account('零钱', 'ebk:4', 5000));
    final photo = File('${dir.path}/receipt.jpg')..writeAsStringSync('receipt');
    final draft = EntryViewModel(store);
    addTearDown(draft.dispose);
    draft.title = '超市采购';
    draft.note = '整单优惠';
    draft.changeTime(date);
    draft.setPhotos([photo.path]);
    draft.setItem(
      const Item(
        '牛奶',
        2000,
        2000,
        Ledger.daily,
        Category.dairy,
        fixedDiscount: 400,
      ),
    );
    draft.setItem(const Item('洗漱包', 4800, 1000, Ledger.trip, Category.travel));
    draft.setAmount('80');
    draft.selectPayment(1, wallet);
    draft.updatePayment(0, settled: '60');
    draft.updatePayment(1, settled: '20');
    expect(draft.canSave, isTrue);
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/test.db');
    await db.execute(
      '''CREATE TRIGGER fail_template BEFORE INSERT ON template_payment
      BEGIN SELECT RAISE(ABORT, 'test failure'); END''',
    );
    await expectLater(
      draft.save(templateName: '采购清单'),
      throwsA(isA<DatabaseException>()),
    );
    expect(store.data.entries, isEmpty);
    expect(await db.query('transactions'), isEmpty);
    expect(await db.query('entry_template'), isEmpty);
    expect(
      await db.query(
        'pending_changes',
        where: "entity IN ('template','transaction')",
      ),
      isEmpty,
    );
    expect(Directory('${dir.path}/test.db.photos').listSync(), isEmpty);
    await db.execute('DROP TRIGGER fail_template');
    await draft.save(templateName: '采购清单');
    expect(
      await db.query(
        'pending_changes',
        where: "entity IN ('template','transaction')",
      ),
      hasLength(2),
    );
    await reopen();
    final old = store.data.entries.single;
    expect(old.photos, hasLength(1));
    expect(store.data.positions()[bank]!.balance, 94000);
    final template = store.data.templates.single;
    expect(template.items.first.quantity, 2000);
    expect(template.items.first.fixedDiscount, 400);
    final use = EntryViewModel(
      store,
      template: template,
      initialBook: Ledger.work,
    );
    addTearDown(use.dispose);
    expect(use.title, '超市采购');
    expect(use.note, '整单优惠');
    expect(use.photos, isEmpty);
    expect(use.local.year, DateTime.now().year);
    expect(use.canSave, isTrue);
    await use.save();
    await reopen();
    final entries = store.data.entries;
    expect(entries.map((e) => e.id).toSet(), hasLength(2));
    expect(
      entries.expand((e) => e.items).map((i) => i.id).toSet(),
      hasLength(4),
    );
    expect(
      entries.expand((e) => e.movements).map((p) => p.id).toSet(),
      hasLength(4),
    );
    expect(entries.first.amountFor(Ledger.daily), 3600);
    expect(entries.first.amountFor(Ledger.trip), 4400);
    expect(entries.first.photos, isEmpty);
    expect(store.data.positions()[wallet]!.balance, 1000);
    await store.deleteTemplate(template);
    await reopen();
    expect(store.data.templates, isEmpty);
    expect(store.data.entries, hasLength(2));
    expect(File(old.photos.single).existsSync(), isTrue);
  });

  test(
    'a v2 database keeps its fixed account while adding template tables',
    () async {
      final path = '${dir.path}/v2.db';
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 2, onCreate: createSchema),
      );
      await db.insert('accounts', {
        'id': 'bank',
        'name': '工资卡',
        'type': 'ebk:8',
        'group_name': '',
        'opening': 9000,
        'currency': 'CNY',
        'color': 0,
      });
      await db.update(
        'ledgers',
        {'default_account': 'bank'},
        where: 'id=?',
        whereArgs: ['work'],
      );
      await db.close();
      final upgraded = await MoneyRepository.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      addTearDown(upgraded.close);
      expect(upgraded.data.fixedAccounts, {Ledger.work: 'bank'});
      final template = EntryViewModel(
        upgraded,
        editingTemplate: true,
        initialBook: Ledger.work,
      );
      addTearDown(template.dispose);
      await template.saveTemplate('午餐');
      expect(upgraded.data.templates.single.total, isNull);
      expect(upgraded.data.positions()['bank']!.balance, 9000);
      expect(upgraded.data.lastPayments, isEmpty);
    },
  );

  test('sample generation rolls back, retries and preserves local edits and deletions', () async {
    final cash = await store.addAccount(const Account('现金', 'ebk:1', 12345));
    final quote = Quote('USD', 'CNY', dayKey(DateTime.now()), '7.13');
    await store.saveQuotes([quote]);
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/test.db');
    await db.execute(
      '''CREATE TRIGGER fail_samples BEFORE INSERT ON asset_valuation
      BEGIN SELECT RAISE(ABORT, 'test failure'); END''',
    );
    await expectLater(
      store.generateSamples(),
      throwsA(isA<DatabaseException>()),
    );
    await db.execute('DROP TRIGGER fail_samples');
    await reopen();
    expect(store.data.accounts.keys, [bank, cash]);
    expect(store.data.entries, isEmpty);

    await Future.wait([store.generateSamples(), store.generateSamples()]);
    final initial = store.data;
    expect(initial.accounts, hasLength(9));
    expect(initial.positions()[cash]!.balance, 12345);
    expect(initial.quote('USD')!.rate, '7.13');
    expect(
      initial.entries.map((e) => (e.localTime.year, e.localTime.month)).toSet(),
      hasLength(6),
    );
    expect(initial.entries.where((e) => e.title == '超市采购'), hasLength(6));
    expect(Report(initial.entries, initial.base).missing, isEmpty);
    final original = initial.entries.firstWhere((e) => e.title == '超市采购');
    expect(original.amountFor(Ledger.trip), 4320);
    await store.save(
      Entry(
        id: original.id,
        version: original.version,
        type: original.type,
        code: original.code,
        title: '已核对',
        time: original.time,
        items: original.items,
        movements: original.movements,
        total: original.total,
      ),
    );
    await store.delete(initial.entries.firstWhere((e) => e.title == '房租'));
    await store.deleteValue(initial.valuations.first);
    await reopen();
    await store.generateSamples();
    expect(store.data.entries, hasLength(initial.entries.length - 1));
    expect(store.data.valuations, hasLength(initial.valuations.length - 1));
    expect(
      store.data.entries.singleWhere((e) => e.id == original.id).title,
      '已核对',
    );
  });

  test('a receipt survives reopening, editing a split, a failed write and deletion', () async {
    final card = await store.addAccount(const Account('储值卡', 'ebk:4', 9000));
    final wechat = await store.addAccount(const Account('微信', 'ebk:4', 3000));
    final path = File('${dir.path}/demo.jpg')..writeAsStringSync('receipt');
    Entry receipt({
      int share = 5000,
      int version = 0,
      List<Item> lines = purchaseItems,
      List<String>? photos,
    }) => Entry(
      id: 'food',
      version: version,
      type: CategoryType.expense,
      time: date,
      code: 'CNY',
      total: 12000,
      photos: photos ?? [path.path],
      items: lines,
      note: '小票',
      movements: [
        Movement(card, -share, share),
        Movement(wechat, -2000, 2000),
        Movement(bank, share - 10000, 10000 - share),
      ],
    );
    await store.save(receipt());
    await path.delete();
    await reopen();
    final original = store.data.entries.single;
    expect(original.items.length, 4);
    expect(original.note, '小票');
    final managed = File(original.photos.single);
    expect(managed.readAsStringSync(), 'receipt');
    final positions = store.data.positions();
    expect(
      (
        positions[bank]!.balance,
        positions[card]!.balance,
        positions[wechat]!.balance,
      ),
      (95000, 4000, 1000),
    );
    expect(Report([original], 'CNY').expenses, 12000);
    expect(Report([original], 'CNY', ledger: Ledger.daily).expenses, 4000);
    expect(Report([original], 'CNY', ledger: Ledger.trip).expenses, 4800);
    expect(Report([original], 'CNY', ledger: Ledger.work).expenses, 3200);
    final updated = receipt(share: 4000, version: 1, photos: original.photos);
    await store.save(updated);
    await expectLater(store.save(updated), throwsFormatException);
    final invalidLines = [...purchaseItems]
      ..first = const Item(
        '测试',
        1250,
        2000,
        Ledger('missing', '已删除'),
        Category.dairy,
      );
    await expectLater(
      store.save(receipt(version: 2, lines: invalidLines, photos: [])),
      throwsFormatException,
    );
    // Missing books are now caught before the transaction. Exercise rollback
    // after the original lines and attachment links have been removed too.
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/test.db');
    await db.execute('''
      CREATE TRIGGER reject_line BEFORE INSERT ON line_item
      BEGIN SELECT RAISE(ABORT, 'fixture'); END
    ''');
    await expectLater(
      store.save(receipt(version: 2, photos: [])),
      throwsA(isA<DatabaseException>()),
    );
    await db.execute('DROP TRIGGER reject_line');
    await reopen();
    final current = store.data.entries.single;
    expect(current.version, 2);
    expect(current.movements.first.amount, -4000);
    expect(current.items.length, 4);
    expect(current.photos.single, managed.path);
    expect(store.data.positions()[bank]!.balance, 94000);
    await store.delete(current);
    await reopen();
    expect(store.data.entries, isEmpty);
    expect(managed.existsSync(), false);
    expect(store.data.positions()[bank]!.balance, 100000);
  });

  test(
    'payroll splits, mixed-currency payments and reconciliation to a cent',
    () async {
      final fund = await store.addAccount(
        const Account('公积金', 'local:provident', 0),
      );
      final usd = await store.addAccount(
        const Account('美元账户', 'ebk:8', 20000, code: 'USD'),
      );
      Entry payroll(int deposit) => Entry(
        id: 'pay',
        type: CategoryType.income,
        time: date,
        code: 'CNY',
        total: 1310000,
        movements: [
          Movement(bank, 1250000, 1250000),
          Movement(fund, deposit, deposit),
        ],
        items: const [
          Item('工资', 1350000, 1000, Ledger.work, Category.salary),
          Item('税', 40000, 1000, Ledger.work, Category.tax),
        ],
      );
      await expectLater(store.save(payroll(59999)), throwsFormatException);
      await store.save(payroll(60000));
      await store.save(
        Entry(
          id: 'shop',
          type: CategoryType.expense,
          time: date,
          code: 'USD',
          total: 10000,
          movements: [Movement(usd, -4000, 4000), Movement(bank, -42000, 6000)],
          items: const [
            Item('旅行用品', 10000, 1000, Ledger.trip, Category.travel),
          ],
        ),
      );
      await reopen();
      final report = Report(store.data.entries, 'CNY');
      expect(report.missing.single.id, 'shop');
      expect(report.income, 1310000);
      expect(
        report.surplus,
        Report(store.data.entries, 'CNY', gross: true).surplus,
      );
      expect(store.data.positions()[bank]!.balance, 1308000);
      expect(store.data.positions()[usd]!.balance, 16000);
    },
  );

  test('transfers, historical valuation cutoffs, corrected valuation and net contributions', () async {
    final fund = await store.addAccount(const Account('投资', 'ebk:7', 0));
    final transfer = Category.values.firstWhere(
      (c) => c.kind == LineKind.transfer,
    );
    Future<void> invest(int day, int amount) => store.save(
      Entry(
        id: 'buy-$day',
        type: CategoryType.transfer,
        time: DateTime(2025, 1, day),
        code: 'CNY',
        total: amount,
        movements: [
          Movement(bank, -amount, amount),
          Movement(fund, amount, amount),
        ],
        items: [Item('投入', amount, 1000, Ledger.daily, transfer)],
      ),
    );
    await invest(1, 1000000);
    await store.saveValue(
      Valuation('first', fund, DateTime(2025, 1, 2), 1050000),
    );
    await invest(3, 200000);
    expect(store.data.positions()[fund]!.value, 1250000);
    await store.saveValue(
      Valuation('second', fund, DateTime(2025, 1, 4), 1270000),
    );
    await reopen();
    final position = store.data.positions()[fund]!;
    expect(
      (position.gain, position.invested, position.value),
      (70000, 1200000, 1270000),
    );
    expect(Report(store.data.entries, 'CNY').surplus, 0);
    expect(store.data.positions(asOf: DateTime(2025, 1, 2))[fund]!.gain, 50000);
    await invest(2, 10000);
    expect(store.data.positions()[fund]!.gain, 60000);
    await store.deleteValue(store.data.valuations.first);
    expect(store.data.positions()[fund]!.value, 1250000);
    await store.saveValue(
      Valuation('first', fund, DateTime(2025, 1, 2), 1080000, version: 1),
    );
    expect(store.data.positions()[fund]!.value, 1280000);
  });

  test('book labels and snapshots survive a restart and new quotes', () async {
    final usd = await store.addAccount(
      const Account('美元账户', 'ebk:8', 20000, code: 'USD'),
    );
    final book = await store.addBook('海岛');
    const saved = Quote('USD', 'CNY', '2025-01-01', '7.20');
    await store.saveQuotes([
      saved,
      const Quote('USD', 'CNY', '2025-01-01', '7.21', manual: false),
    ]);
    expect(store.data.quote('USD', on: date)!.rate, '7.20');
    expect(store.data.quote('USD', on: DateTime(2024, 12, 31)), isNull);
    await store.save(
      Entry(
        id: 'travel',
        type: CategoryType.expense,
        time: date,
        code: 'USD',
        total: 10000,
        fx: const {'CNY': saved},
        movements: [Movement(usd, -10000, 10000)],
        items: [Item('酒店', 10000, 1000, book, Category.home)],
      ),
    );
    await store.saveQuotes([const Quote('USD', 'CNY', '2025-02-01', '6.80')]);
    await reopen();
    expect(store.data.books.last, book);
    expect(Report(store.data.entries, 'CNY', ledger: book).expenses, 72000);
    expect(
      store.data.quote('USD')!.convert(store.data.positions()[usd]!.value),
      68000,
    );
    expect(saved.convertLines([1, 1, 1]), [8, 7, 7]);
    expect(saved.convertLines([3, 4, -2]), [22, 29, -15]);
    expect(const Quote('JPY', 'CNY', '2025-01-01', '0.048').convert(500), 2400);
    expect(const Quote('CNY', 'KWD', '2025-01-01', '0.042').convert(100), 42);
  });
}
