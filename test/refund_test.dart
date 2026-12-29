import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/domain/statistics.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';

import 'fixtures/receipts.dart';

Entry changedEntry(Entry source, {List<Item>? items, String? note}) => Entry(
  id: source.id,
  version: source.version,
  type: source.type,
  refundOf: source.refundOf,
  time: source.time,
  offset: source.offset,
  code: source.code,
  total: source.total,
  movements: source.movements,
  items: items ?? source.items,
  fx: source.fx,
  photos: source.photos,
  title: source.title,
  note: note ?? source.note,
);

void main() {
  test(
    'quantity suggestions round cumulative returns and retain actual amounts',
    () {
      const item = Item(
        '商品',
        3,
        3000,
        Ledger.daily,
        Category.dairy,
        id: 'item',
      );
      expect(const RefundedItem(item, 5, 0, 0).suggestedAmount(1000), 2);
      expect(const RefundedItem(item, 5, 1000, 2).suggestedAmount(1000), 1);
      expect(const RefundedItem(item, 5, 2000, 3).suggestedAmount(1000), 2);
      expect(const RefundedItem(item, 5, 2000, 4).suggestedAmount(1000), 1);
      expect(const RefundedItem(item, 5, 0, 2).suggestedAmount(0), 0);
      expect(const RefundedItem(item, 5, 3000, 5).suggestedAmount(1000), 0);
    },
  );

  group('persisted refunds', () {
    sqfliteFfiInit();
    late Directory dir;
    late MoneyRepository store;
    late String bank;
    String getPath() => '${dir.path}/refunds.db';
    Future<MoneyRepository> open() =>
        MoneyRepository.open(factory: databaseFactoryFfi, path: getPath());
    Entry getPurchase() => store.data.entryById('purchase')!;
    String itemId([int index = 0]) => getPurchase().items[index].id!;
    RefundViewModel draft({Entry? editing}) {
      final result = RefundViewModel(store, 'purchase', editing: editing);
      addTearDown(result.dispose);
      return result;
    }

    Future<void> reopen() async {
      await store.close();
      store = await open();
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('wmm-refund-');
      store = await open();
      bank = await store.addAccount(const Account('银行卡', 'ebk:8', 100000));
      await store.save(purchase(bank, paid: 10800));
    });
    tearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });

    test('a partial item return survives restart and reconciles reports and cash flow', () async {
      final original = getPurchase();
      final id = itemId();
      final vm = draft()
        ..select(id, true)
        ..setQuantity(id, '1');
      expect(vm.line(id)!.amount, '11.25');
      expect(vm.canSave, isTrue);
      await vm.save();
      await reopen();
      final summary = store.data.refundsFor(getPurchase());
      final refund = summary.refunds.single;
      expect(
        (summary.item(id)!.quantity, summary.item(id)!.remainingQuantity),
        (1000, 1000),
      );
      expect(refund.items.single.originalItemId, id);
      expect(refund.items.single.returnedQuantity, 1000);
      expect((summary.amount, summary.net), (1125, 9675));
      expect(getPurchase().total, original.total);
      expect(
        getPurchase().items.map((i) => i.id),
        original.items.map((i) => i.id),
      );
      expect(getPurchase().totals.lines.map((l) => l.amount), [
        2250,
        1350,
        4320,
        2880,
      ]);
      expect(store.data.positions()[bank]!.balance, 90325);
      final report = Report(store.data.entries, 'CNY');
      expect(
        (report.expenses, report.income, report.surplus),
        (9675, 0, -9675),
      );
      expect(
        Report(store.data.entries, 'CNY', ledger: Ledger.daily).expenses,
        2475,
      );
      expect(
        Report(store.data.entries, 'CNY', ledger: Ledger.trip).expenses,
        4320,
      );
      for (final (metric, value) in [
        (Metric.expense, 9675),
        (Metric.income, 0),
        (Metric.outflow, 10800),
        (Metric.inflow, 1125),
        (Metric.cashFlow, -9675),
        (Metric.accountExpense, 9675),
        (Metric.accountInflow, 1125),
      ]) {
        final chart = ChartData.transactions(
          store.data,
          metric,
          report,
          entries: store.data.entries,
        );
        expect(chart.total, value, reason: metric.name);
      }
    });

    test(
      'two offline drafts cannot return the same purchased quantity twice',
      () async {
        final id = itemId();
        final first = draft()..select(id, true);
        final second = draft()..select(id, true);
        final results = await Future.wait([
          first.save().then((_) => true, onError: (Object _) => false),
          second.save().then((_) => true, onError: (Object _) => false),
        ]);
        expect(results.where((result) => result), hasLength(1));
        expect(
          store.data.refundsFor(getPurchase()).item(id)!.remainingQuantity,
          0,
        );
        expect(store.data.entries.where((e) => e.isRefund), hasLength(1));
        await reopen();
        expect(store.data.refundsFor(getPurchase()).amount, 2250);
      },
    );

    test('price adjustments preserve stock and manual amounts survive quantity edits', () async {
      final id = itemId();
      final vm = draft()
        ..select(id, true)
        ..setAdjustment(id, true)
        ..setAmount(id, '3.00');
      await vm.save();
      var summary = store.data.refundsFor(getPurchase());
      expect((summary.item(id)!.quantity, summary.amount), (0, 300));
      final returned = draft()
        ..select(id, true)
        ..setQuantity(id, '1')
        ..setAmount(id, '10');
      returned.setQuantity(id, '0.5');
      expect(returned.line(id)!.amount, '10');
      await returned.save();
      summary = store.data.refundsFor(getPurchase());
      expect((summary.item(id)!.quantity, summary.amount), (500, 1300));
      final malformed = draft()
        ..select(id, true)
        ..setQuantity(id, '0.0001');
      expect(malformed.canSave, isFalse);
      await expectLater(malformed.save(), throwsFormatException);
    });

    test('editing and deleting refunds releases quantity and rejects stale versions', () async {
      final id = itemId();
      final first = draft()
        ..select(id, true)
        ..setQuantity(id, '1');
      await first.save();
      final old = store.data.entries.singleWhere((e) => e.isRefund);
      final edit = draft(editing: old)
        ..setQuantity(id, '2')
        ..setAmount(id, '22.50');
      expect(edit.canSave, isTrue);
      await edit.save();
      expect(
        store.data.refundsFor(getPurchase()).item(id)!.remainingQuantity,
        0,
      );
      await expectLater(store.delete(old), throwsFormatException);
      final current = store.data.entryById(old.id)!;
      final adjusted = draft(editing: current)
        ..setAdjustment(id, true)
        ..setAmount(id, '2');
      await adjusted.save();
      expect(
        store.data.refundsFor(getPurchase()).item(id)!.remainingQuantity,
        2000,
      );
      await store.delete(store.data.entryById(old.id)!);
      expect(store.data.refundsFor(getPurchase()).refunds, isEmpty);
      expect(store.data.positions()[bank]!.balance, 89200);
      await reopen();
      expect(store.data.entries, hasLength(1));
    });

    test(
      'linked purchases retain financial details while notes remain editable',
      () async {
        final vm = draft()
          ..select(itemId(), true)
          ..setQuantity(itemId(), '1');
        await vm.save();
        final original = getPurchase();
        await store.save(changedEntry(original, note: '已核对退款'));
        expect(getPurchase().note, '已核对退款');
        expect(
          getPurchase().items.map((i) => i.id),
          original.items.map((i) => i.id),
        );
        final lines = [...getPurchase().items];
        final old = lines.first;
        lines[0] = Item(
          old.name,
          old.price,
          old.quantity,
          Ledger.work,
          old.category,
          id: old.id,
        );
        await expectLater(
          store.save(changedEntry(getPurchase(), items: lines)),
          throwsFormatException,
        );
        await expectLater(store.delete(getPurchase()), throwsFormatException);
        await reopen();
        expect(store.data.refundsFor(getPurchase()).amount, 1125);
        expect(getPurchase().note, '已核对退款');
      },
    );

    test('a failed transaction rolls back the refund, quantity and pending operation and can retry', () async {
      final db = await databaseFactoryFfi.openDatabase(getPath());
      final pending = await db.query('pending_changes');
      await db.execute('''CREATE TRIGGER fail_refund BEFORE INSERT ON line_item
        WHEN NEW.original_item IS NOT NULL
        BEGIN SELECT RAISE(ABORT, 'refund test failure'); END''');
      final id = itemId();
      final vm = draft()
        ..select(id, true)
        ..setQuantity(id, '1');
      await expectLater(vm.save(), throwsA(isA<DatabaseException>()));
      expect(vm.busy, isFalse);
      expect(vm.line(id)!.quantity, '1');
      expect(await db.query('pending_changes'), pending);
      expect(await db.query('transactions'), hasLength(1));
      expect(store.data.refundsFor(getPurchase()).item(id)!.quantity, 0);
      await db.execute('DROP TRIGGER fail_refund');
      await vm.save();
      await expectLater(vm.save(), throwsFormatException);
      expect(store.data.refundsFor(getPurchase()).refunds, hasLength(1));
    });

    test(
      'one refund retains the ledger and category of each selected item',
      () async {
        final vm = draft()
          ..select(itemId(), true)
          ..setQuantity(itemId(), '1')
          ..select(itemId(2), true);
        await vm.save();
        final refund = store.data.entries.singleWhere((e) => e.isRefund);
        expect(refund.total, 5445);
        expect(
          Report(store.data.entries, 'CNY', ledger: Ledger.trip).expenses,
          0,
        );
        expect(
          Report(store.data.entries, 'CNY', ledger: Ledger.daily).expenses,
          2475,
        );
        expect(
          Report(store.data.entries, 'CNY', ledger: Ledger.work).expenses,
          2880,
        );
        final bad = refund.items.first;
        await expectLater(
          store.save(
            changedEntry(
              refund,
              items: [
                Item(
                  bad.name,
                  bad.price,
                  1000,
                  Ledger.work,
                  bad.category,
                  id: bad.id,
                  originalItemId: bad.originalItemId,
                  returnedQuantity: bad.returnedQuantity,
                ),
                refund.items.last,
              ],
            ),
          ),
          throwsFormatException,
        );
      },
    );

    test('cross-currency refunds use their own dated quote and the actual receiving account', () async {
      final usd = await store.addAccount(
        const Account('美元卡', 'ebk:8', 20000, code: 'USD'),
      );
      await store.saveQuotes([
        const Quote('USD', 'CNY', '2025-01-01', '7.20'),
        const Quote('USD', 'CNY', '2025-02-01', '6.80'),
      ]);
      await store.save(
        Entry(
          id: 'foreign',
          type: CategoryType.expense,
          time: DateTime(2025, 1, 1),
          code: 'USD',
          total: 10000,
          movements: [Movement(usd, -10000, 10000)],
          items: const [
            Item('外币商品', 10000, 1000, Ledger.trip, Category.travel),
          ],
          fx: const {'CNY': Quote('USD', 'CNY', '2025-01-01', '7.20')},
        ),
      );
      final source = store.data.entryById('foreign')!;
      final vm = RefundViewModel(store, source.id)
        ..changeTime(DateTime(2025, 2, 1))
        ..select(source.items.single.id!, true)
        ..setQuantity(source.items.single.id!, '0.5')
        ..setAccount(bank)
        ..setActual('340.00');
      addTearDown(vm.dispose);
      await vm.save();
      await reopen();
      final refund = store.data
          .refundsFor(store.data.entryById('foreign')!)
          .refunds
          .single;
      expect(refund.total, 5000);
      expect(refund.movements.single.amount, 34000);
      expect(refund.fx['CNY']!.rate, '6.80');
      expect(store.data.entryById('foreign')!.fx['CNY']!.rate, '7.20');
      final report = Report([refund], 'CNY');
      expect((report.expenses, report.income), (-34000, 0));
      expect(store.data.positions()[bank]!.balance, 123200);
      final earlier = draft()
        ..select(itemId(), true)
        ..changeTime(DateTime(2000));
      expect(earlier.canSave, isFalse);
    });

    test('split purchases require an explicit refund destination and leave recent payments intact', () async {
      final wallet = await store.addAccount(const Account('微信零钱', 'ebk:4', 0));
      final source = getPurchase();
      await store.save(
        Entry(
          id: source.id,
          version: source.version,
          type: source.type,
          time: source.time,
          offset: source.offset,
          code: source.code,
          total: source.total,
          title: source.title,
          items: source.items,
          movements: [
            Movement(bank, -8000, 8000),
            Movement(wallet, -2800, 2800),
          ],
        ),
      );
      final vm = draft()..select(itemId(2), true);
      expect(vm.accountId, isNull);
      expect(vm.canSave, isFalse);
      vm.setAccount(wallet);
      await vm.save();
      expect(store.data.positions()[bank]!.balance, 92000);
      expect(store.data.positions()[wallet]!.balance, 1520);
      expect(store.data.lastPayments[Ledger.trip], bank);
      final report = Report(store.data.entries, 'CNY', ledger: Ledger.trip);
      final chart = ChartData.transactions(
        store.data,
        Metric.accountExpense,
        report,
        entries: store.data.entries,
      );
      expect(chart.total, 0);
      expect(chart.groups[wallet]!.amount, lessThan(0));
      expect(chart.groups.values.fold(0, (sum, row) => sum + row.amount), 0);
    });

    test('missing historical refund quotes stay missing on edits and excess actual refunds are visible', () async {
      final usd = await store.addAccount(
        const Account('美元卡', 'ebk:8', 20000, code: 'USD'),
      );
      await store.save(
        Entry(
          id: 'no-quote',
          type: CategoryType.expense,
          time: DateTime(2025),
          code: 'USD',
          total: 1000,
          movements: [Movement(usd, -1000, 1000)],
          items: const [Item('商品', 1000, 1000, Ledger.daily, Category.dairy)],
        ),
      );
      final source = store.data.entryById('no-quote')!;
      final id = source.items.single.id!;
      final vm = RefundViewModel(store, source.id)
        ..select(id, true)
        ..setAmount(id, '12.00');
      addTearDown(vm.dispose);
      expect(vm.amountNotice(id), isNotNull);
      await vm.save();
      final refund = store.data.entries.singleWhere((e) => e.isRefund);
      expect(Report([refund], 'CNY').missing, [refund]);
      await store.saveQuotes([const Quote('USD', 'CNY', '2025-01-01', '7.20')]);
      final edit = RefundViewModel(store, source.id, editing: refund)
        ..setNote('保留历史汇率状态');
      addTearDown(edit.dispose);
      expect(edit.rate, isNull);
      await edit.save();
      expect(store.data.entryById(refund.id)!.fx, isEmpty);
      expect(store.data.refundsFor(source).net, -200);
    });

    test('read-back validation rolls back an invalid returned quantity produced inside SQLite', () async {
      final db = await databaseFactoryFfi.openDatabase(getPath());
      await db.execute(
        '''CREATE TRIGGER corrupt_refund AFTER INSERT ON line_item
        WHEN NEW.original_item IS NOT NULL BEGIN
          UPDATE line_item SET returned_quantity=3000 WHERE id=NEW.id;
        END''',
      );
      final vm = draft()
        ..select(itemId(), true)
        ..setQuantity(itemId(), '1');
      await expectLater(vm.save(), throwsFormatException);
      expect(await db.query('transactions'), hasLength(1));
      expect(await db.query('line_item'), hasLength(4));
      expect(store.data.positions()[bank]!.balance, 89200);
      expect(store.data.refundsFor(getPurchase()).refunds, isEmpty);
      await db.execute('DROP TRIGGER corrupt_refund');
      await vm.save();
      expect(store.data.refundsFor(getPurchase()).amount, 1125);
    });

    test('v3 data upgrades without changing original identifiers and accepts refunds', () async {
      final path = '${dir.path}/v3.db';
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 3, onCreate: createSchema),
      );
      await db.insert('accounts', {
        'id': 'old-bank',
        'name': '旧银行卡',
        'type': 'ebk:8',
        'group_name': '',
        'currency': 'CNY',
        'opening': 10000,
        'color': 0,
      });
      await db.insert('transactions', {
        'id': 'old',
        'version': 1,
        'type': 'expense',
        'occurred': DateTime(2025).millisecondsSinceEpoch,
        'offset_minutes': 480,
        'currency': 'CNY',
        'total': 2250,
        'title': '旧小票',
        'note': '',
      });
      await db.insert('account_movement', {
        'id': 'old-payment',
        'tx': 'old',
        'position': 0,
        'account': 'old-bank',
        'amount': -2250,
        'settled': 2250,
      });
      await db.insert('line_item', {
        'id': 'old-milk',
        'tx': 'old',
        'position': 0,
        'ledger': Ledger.daily.id,
        'category': Category.dairy.id,
        'name': '鲜牛奶',
        'price': 1250,
        'quantity': 2000,
        'actual': 2250,
      });
      await db.close();
      final upgraded = await MoneyRepository.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      addTearDown(upgraded.close);
      expect(upgraded.data.entries.single.items.single.id, 'old-milk');
      expect(upgraded.data.entries.single.refundOf, isNull);
      final vm = RefundViewModel(upgraded, 'old')
        ..select('old-milk', true)
        ..setQuantity('old-milk', '1');
      addTearDown(vm.dispose);
      await vm.save();
      expect(
        upgraded.data.refundsFor(upgraded.data.entryById('old')!).amount,
        1125,
      );
      expect(upgraded.data.positions()['old-bank']!.balance, 8875);
    });
  });
}
