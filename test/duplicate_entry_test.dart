import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository store;
  late String bank;

  Future<MoneyRepository> open() => MoneyRepository.open(
    factory: databaseFactoryFfi,
    path: '${dir.path}/journal.db',
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-duplicate-');
    store = await open();
    bank = await store.addAccount(receiptAccounts['bank']!);
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  EntryViewModel duplicate(Entry source) {
    final model = EntryViewModel(store, duplicateSource: source);
    addTearDown(model.dispose);
    return model;
  }

  test('a refunded receipt copies all books, discounts and splits into independent rows', () async {
    final cash = await store.addAccount(receiptAccounts['cash']!);
    final photo = await File('${dir.path}/receipt.jpg').writeAsBytes([1, 2, 3]);
    final items = [...purchaseItems];
    items[2] = items[2].withDiscount(0);
    await store.save(
      Entry(
        id: 'purchase',
        type: CategoryType.expense,
        time: DateTime.utc(2024, 2, 1),
        code: 'CNY',
        title: '超市采购',
        note: '周末',
        total: 10800,
        items: items,
        movements: [Movement(bank, -7800, 7800), Movement(cash, -3000, 3000)],
        photos: [photo.path],
      ),
    );
    final source = store.data.entries.single;
    final milk = source.items.first.id!;
    final refund = RefundViewModel(store, source.id)
      ..select(milk, true)
      ..setQuantity(milk, '1')
      ..setAmount(milk, '10')
      ..setAccount(bank);
    addTearDown(refund.dispose);
    await refund.save();
    expect(
      () => duplicate(store.data.refundsFor(source).refunds.single),
      throwsFormatException,
    );

    final copy = duplicate(source);
    expect(
      (copy.original, copy.template, copy.recurringTask),
      (null, null, null),
    );
    expect((copy.title, copy.note, copy.total), ('超市采购', '周末', 10800));
    expect(copy.photos, isEmpty);
    expect(copy.payments.map((p) => p.settled), ['78.00', '30.00']);
    expect(copy.items.every((i) => i.id == null), isTrue);
    expect(copy.payments.every((p) => p.id == null), isTrue);
    expect(copy.totals!.lines.map((l) => l.amount), [2083, 1250, 4800, 2667]);
    await copy.flushDraft();
    expect(store.drafts.value.records.single.photos, isEmpty);
    expect(store.data.positions()[bank]!.balance, 93200);
    expect(store.data.entries, hasLength(2));
    copy.setTitle('第二次采购');
    copy.updatePayment(0, settled: '70');
    expect(copy.canSave, isFalse);
    copy.updatePayment(1, settled: '38');
    final saving = copy.save();
    await expectLater(copy.save(), throwsFormatException);
    await saving;
    await expectLater(copy.save(), throwsFormatException);
    await store.close();
    store = await open();
    expect(store.drafts.value.records, isEmpty);
    expect(store.data.entries, hasLength(3));
    final original = store.data.entryById(source.id)!;
    expect((original.title, original.version), (source.title, source.version));
    expect(await File(original.photos.single).readAsBytes(), [1, 2, 3]);
    expect(store.data.refundsFor(original).item(milk)!.remainingQuantity, 1000);
    final posted = store.data.entries.singleWhere((e) => e.title == '第二次采购');
    expect(posted.id, isNot(source.id));
    expect((posted.version, posted.refundOf), (1, null));
    expect(posted.photos, isEmpty);
    expect(store.data.refundsFor(posted).items.first.remainingQuantity, 2000);
    final oldItems = source.items.map((item) => item.id).toSet();
    final oldMovements = source.movements.map((m) => m.id).toSet();
    for (final line in posted.items) {
      expect(oldItems.contains(line.id!), isFalse);
    }
    for (final row in posted.movements) {
      expect(oldMovements.contains(row.id!), isFalse);
    }
    expect(posted.items[2].fixedDiscount, 0);
    expect(Ledger.values.map(posted.amountFor), [3333, 4800, 2667]);
    expect(store.data.positions()[bank]!.balance, 86200);
    expect(store.data.positions()[cash]!.balance, 19200);
  });

  test('a copy uses local-day quotes and survives deletion of the source across restart', () async {
    final usd = await store.addAccount(receiptAccounts['usd']!);
    final when = DateTime.utc(2024, 2, 1, 20, 10, 22, 987);
    await store.save(
      Entry(
        id: 'usd',
        type: CategoryType.expense,
        time: when,
        offset: 480,
        code: 'USD',
        total: 10000,
        items: const [Item('乳品', 10000, 1000, Ledger.daily, Category.dairy)],
        movements: [Movement(usd, -4000, 4000), Movement(bank, -42000, 6000)],
        fx: const {
          'CNY': Quote('USD', 'CNY', '2024-02-02', '6.80'),
          'EUR': Quote('USD', 'EUR', '2024-02-02', '0.9'),
        },
      ),
    );
    final source = store.data.entries.single;
    final missing = duplicate(source);
    expect((missing.rate, missing.canSave), (null, true));
    await missing.discardDraft();
    final now = DateTime.now();
    await store.saveQuotes([
      const Quote('USD', 'CNY', '2024-02-01', '6.40'),
      const Quote('USD', 'CNY', '2024-02-02', '6.70'),
      Quote.ratio(
        'USD',
        'CNY',
        dayKey(now),
        RateRatio(BigInt.from(22), BigInt.from(3)),
      ),
    ]);
    final copy = duplicate(source);
    expect(dayKey(copy.local), dayKey(now));
    expect(copy.rate!.convert(300), 2200);
    expect(copy.payments.last.actual, '420.00');
    copy.changeTime(when, offset: 0);
    expect(copy.rate!.rate, '6.40');
    copy.toggleSourceTime();
    expect(copy.local, source.localTime);
    expect(copy.rate!.rate, '6.70');
    await copy.keepDraft();
    await store.delete(source);
    await store.close();
    store = await open();
    final record = store.drafts.value.records.single;
    final resumed = EntryViewModel.resume(store, record);
    final stale = EntryViewModel.resume(store, record);
    addTearDown(resumed.dispose);
    addTearDown(stale.dispose);
    expect((resumed.isDuplicate, resumed.usingSourceTime), (true, true));
    expect(resumed.local, source.localTime);
    resumed.toggleSourceTime();
    expect(dayKey(resumed.local), dayKey(now));
    await resumed.save();
    await expectLater(stale.save(), throwsFormatException);
    final posted = store.data.entries.single;
    expect(posted.offset, now.timeZoneOffset.inMinutes);
    expect(posted.fx.keys, ['CNY']);
    expect(
      (posted.fx['CNY']!.numerator, posted.fx['CNY']!.denominator),
      ('22', '3'),
    );
    expect(posted.movements.last.amount, -42000);
    expect(store.drafts.value.records, isEmpty);
  });

  test(
    'hidden accounts and categories must be replaced on a new receipt',
    () async {
      final cash = await store.addAccount(receiptAccounts['cash']!);
      await store.save(purchase(bank));
      await store.setAccountHidden(bank, true);
      await store.setCategoryHidden(
        store.data.categories.category(Category.dairy.id)!,
        true,
      );
      final source = store.data.entries.single;
      final copy = duplicate(source);
      expect(copy.payments.single.account, bank);
      expect(copy.accountNotice, contains('已停用'));
      expect(copy.categoryNotice, contains('已隐藏'));
      await expectLater(copy.save(), throwsFormatException);
      copy.selectPayment(0, cash);
      expect(copy.canSave, isFalse);
      copy.setItemCategory(0, Category.bakery);
      await copy.save();
      final posted = store.data.entries.singleWhere((e) => e.id != source.id);
      expect(posted.items.first.category, Category.bakery);
      expect(posted.movements.single.accountId, cash);
      expect(
        store.data.entryById(source.id)!.items.first.category,
        Category.dairy,
      );
    },
  );

  test('a payroll copy preserves signed additions and deductions', () async {
    await store.save(payslip(bank));
    final source = store.data.entries.single;
    final copy = duplicate(source);
    expect(copy.income, isTrue);
    expect(copy.totals!.deductions, 100000);
    await copy.save();
    final posted = store.data.entries.singleWhere((e) => e.id != source.id);
    expect(
      posted.items.map((item) => item.amount),
      payslipItems.map((item) => item.amount),
    );
    expect(posted.movements.single.amount, 1250000);
    expect(store.data.positions()[bank]!.balance, 2600000);
  });

  test('a transfer copy preserves both account currencies and allows a new amount received', () async {
    final usd = await store.addAccount(receiptAccounts['usd']!);
    final transfer =
        EntryViewModel(
            store,
            initialAccount: bank,
            initialType: CategoryType.transfer,
          )
          ..setAmount('700')
          ..updatePayment(1, actual: '100');
    addTearDown(transfer.dispose);
    await transfer.save();
    final source = store.data.entries.single;
    final copy = duplicate(source);
    expect(copy.payments.map((p) => p.account), [bank, usd]);
    expect(copy.payments.last.actual, '100.00');
    copy.updatePayment(1, actual: '98.50');
    await copy.save();
    final posted = store.data.entries.singleWhere((e) => e.id != source.id);
    expect(posted.transfer, isTrue);
    expect(posted.movements.map((m) => m.amount), [-70000, 9850]);
    expect(posted.items.single.id, isNot(source.items.single.id));
    expect(store.data.positions()[usd]!.balance, 69850);
  });

  test('duplicating an automatic transaction at the same instant leaves one linked occurrence', () async {
    final day = DateTime.utc(2025, 1, 1);
    await store.saveRecurringRule(
      RecurringRule(
        id: 'daily',
        name: '早餐',
        startDate: day,
        atMinutes: 540,
        utcOffsetMinutes: 480,
        frequency: const RecurringDaily(),
        mode: RecurringMode.automatic,
        template: EntryTemplate(
          id: 'meal',
          name: '早餐',
          type: CategoryType.expense,
          code: 'CNY',
          total: 1200,
          book: Ledger.daily,
          category: Category.dairy,
          payments: [TemplatePayment(bank)],
        ),
      ),
    );
    final now = day.add(const Duration(hours: 2));
    await store.processRecurring(now: now);
    final source = store.data.entries.single;
    final copy = duplicate(source)..toggleSourceTime();
    await copy.save();
    await store.processRecurring(now: now);
    expect(store.data.recurringTasks.single.state.entryId, source.id);
    expect(store.data.entries, hasLength(2));
    final posted = store.data.entries.singleWhere((e) => e.id != source.id);
    expect((posted.time, posted.offset), (source.time, 480));
    expect(store.data.positions()[bank]!.balance, 97600);
  });
}
