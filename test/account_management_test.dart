import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/backup_snapshot.dart';
import 'package:where_my_money/data/local/money_database.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/domain/balance.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/domain/statistics.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository repo;
  late String bank;
  String getPath() => '${dir.path}/money.db';
  Future<MoneyRepository> open() =>
      MoneyRepository.open(factory: databaseFactoryFfi, path: getPath());
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-accounts-');
    repo = await open();
    bank = await repo.addAccount(const Account('主卡', 'ebk:8', 100000));
  });
  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });

  EntryTemplate template(String account) => EntryTemplate(
    id: 'template',
    name: '早餐',
    type: CategoryType.expense,
    code: 'CNY',
    book: Ledger.daily,
    category: Category.dairy,
    total: 1000,
    payments: [TemplatePayment(account)],
  );

  test(
    'deactivation and asset inclusion are independent and preserve history',
    () async {
      final old = await repo.addAccount(const Account('旧卡', 'ebk:8', 20000));
      await repo.setAccountHidden(old, true);
      expect(AccountSummary(repo.data, null).assets, 120000);
      await repo.setAccountIncluded(old, false);
      expect(AccountSummary(repo.data, null).assets, 100000);
      await repo.setAccountHidden(old, false);
      expect(AccountSummary(repo.data, null).assets, 100000);
      expect(repo.data.positions()[old]!.balance, 20000);
      await repo.setAccountIncluded(old, true);
      expect(AccountSummary(repo.data, null).assets, 120000);
      final debt = await repo.addAccount(
        const Account('旧信用卡', 'ebk:3', -30000),
      );
      await repo.setAccountHidden(debt, true);
      expect(AccountSummary(repo.data, null).liabilities, 30000);
      await repo.setAccountIncluded(debt, false);
      expect(AccountSummary(repo.data, null).liabilities, 0);
      expect(repo.data.positions()[debt]!.balance, -30000);
      await repo.save(purchase(bank));
      final before = Report(repo.data.entries, 'CNY').expenses;
      await repo.setAccountIncluded(bank, false);
      await repo.setAccountHidden(bank, true);
      expect(Report(repo.data.entries, 'CNY').expenses, before);
      expect(
        ChartData.balances(repo.data, Metric.netWorth, DateTime.now()).total,
        20000,
      );
      await repo.close();
      repo = await open();
      expect(repo.data.accounts[bank]!.hidden, isTrue);
      expect(repo.data.accounts[bank]!.includeInAssets, isFalse);
      expect(repo.data.positions()[bank]!.balance, 88000);
    },
  );

  test(
    'excluded foreign accounts do not create missing-rate asset warnings',
    () async {
      final usd = await repo.addAccount(
        const Account('美元', 'ebk:8', 10000, code: 'USD'),
      );
      await repo.setAccountHidden(usd, true);
      expect(AccountSummary(repo.data, null).missing, contains('USD'));
      expect(
        ChartData.balances(
          repo.data,
          Metric.netWorth,
          DateTime.now(),
        ).incomplete,
        isTrue,
      );
      await repo.setAccountIncluded(usd, false);
      expect(AccountSummary(repo.data, null).missing, isEmpty);
      expect(
        ChartData.balances(
          repo.data,
          Metric.netWorth,
          DateTime.now(),
        ).incomplete,
        isFalse,
      );
      expect(repo.data.positions()[usd]!.balance, 10000);
    },
  );

  test(
    'editing preserves financial fields and rejects stale or duplicate updates',
    () async {
      await repo.save(purchase(bank));
      final original = repo.data.accounts[bank]!;
      await repo.updateAccount(
        bank,
        original.copyWith(
          name: '新名称',
          group: '银行',
          color: 0x112233,
          customIcon: 1,
        ),
      );
      expect(repo.data.accounts[bank]!.version, original.version + 1);
      expect(repo.data.positions()[bank]!.balance, 88000);
      expect(repo.data.entries.single.movements.single.accountId, bank);
      await expectLater(
        repo.updateAccount(bank, original.copyWith(name: '过期修改')),
        throwsFormatException,
      );
      final other = await repo.addAccount(
        const Account('重名', 'ebk:8', 0, group: '银行'),
      );
      await expectLater(
        repo.updateAccount(
          other,
          repo.data.accounts[other]!.copyWith(name: '新名称'),
        ),
        throwsFormatException,
      );
      expect(repo.data.accounts[other]!.name, '重名');
      expect(repo.data.accounts[bank]!.name, '新名称');
      final current = repo.data.accounts[bank]!;
      await expectLater(
        repo.updateAccount(
          bank,
          Account(
            '修改币种',
            current.typeId,
            current.opening,
            code: 'USD',
            version: current.version,
          ),
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'sorting persists and rejects incomplete lists without partial updates',
    () async {
      final a = await repo.addAccount(const Account('A', 'ebk:1', 0));
      final b = await repo.addAccount(const Account('B', 'ebk:1', 0));
      await repo.reorderAccounts([b, bank, a]);
      expect(repo.data.accounts.keys, [b, bank, a]);
      await expectLater(repo.reorderAccounts([a, bank]), throwsFormatException);
      expect(repo.data.accounts.keys, [b, bank, a]);
      await repo.close();
      repo = await open();
      expect(repo.data.accounts.keys, [b, bank, a]);
    },
  );

  test(
    'inactive accounts stay readable but cannot be used for new transactions',
    () async {
      await repo.save(purchase(bank));
      await repo.setDefaultAccount(Ledger.daily, bank);
      final active = await repo.addAccount(const Account('零钱', 'ebk:4', 0));
      final draft = EntryViewModel(repo)..setAmount('10');
      addTearDown(draft.dispose);
      await repo.setAccountHidden(bank, true);
      expect(draft.accountError, contains('已停用'));
      expect(draft.canSave, isFalse);
      expect(repo.data.defaultPaymentAccount(Ledger.daily), active);
      final current = repo.data.entries.single;
      await repo.save(
        Entry(
          id: current.id,
          version: current.version,
          type: current.type,
          time: current.time,
          code: current.code,
          total: current.total,
          items: current.items,
          movements: current.movements,
          note: '保留旧账户',
        ),
      );
      expect(repo.data.entries.single.note, '保留旧账户');
      await expectLater(
        repo.save(
          Entry(
            id: 'new',
            type: current.type,
            time: current.time,
            code: current.code,
            total: current.total,
            items: current.items,
            movements: current.movements,
          ),
        ),
        throwsFormatException,
      );
      final local = await MoneyDatabase.open(
        factory: databaseFactoryFfi,
        path: '${dir.path}/direct.db',
      );
      try {
        await local.addAccount(
          'stopped',
          const Account('停用', 'ebk:8', 0, hidden: true),
        );
        await expectLater(
          local.save(purchase('stopped')),
          throwsFormatException,
        );
        expect((await local.load()).entries, isEmpty);
      } finally {
        await local.close();
      }
    },
  );

  test(
    'templates and recurring items survive deactivation and posting can retry',
    () async {
      await repo.saveTemplate(template(bank));
      await repo.saveRecurringRule(
        RecurringRule(
          id: 'rule',
          name: '每日早餐',
          template: template(bank),
          mode: RecurringMode.automatic,
          startDate: DateTime.utc(2025, 1, 1),
          endDate: DateTime.utc(2025, 1, 1),
          frequency: const RecurringDaily(),
          atMinutes: 0,
          utcOffsetMinutes: 0,
        ),
      );
      await repo.setAccountHidden(bank, true);
      expect(repo.data.templates, hasLength(1));
      await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
      expect(repo.data.entries, isEmpty);
      expect(
        repo.data.recurringTasks.single.state.status,
        RecurringOccurrenceStatus.failed,
      );
      expect(repo.data.recurringTasks.single.state.error, contains('停用'));
      await repo.close();
      repo = await open();
      await repo.setAccountHidden(bank, false);
      await repo.retryRecurring(repo.data.recurringTasks.single.key);
      expect(repo.data.entries, hasLength(1));
      await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
      expect(repo.data.entries, hasLength(1));
    },
  );

  test(
    'new refunds reject inactive accounts while existing refunds retain them',
    () async {
      await repo.save(purchase(bank));
      final source = repo.data.entries.single;
      final refund = RefundViewModel(repo, source.id)
        ..select(source.items.first.id!, true)
        ..setQuantity(source.items.first.id!, '1');
      addTearDown(refund.dispose);
      await refund.save();
      final saved = repo.data.entries.singleWhere(
        (e) => e.refundOf == source.id,
      );
      await repo.setAccountHidden(bank, true);
      final balance = repo.data.positions()[bank]!.balance;
      final old = RefundViewModel(repo, source.id, editing: saved)
        ..setNote('核对原收款账户');
      addTearDown(old.dispose);
      expect(old.canSave, isTrue);
      await old.save();
      expect(repo.data.positions()[bank]!.balance, balance);
      final fresh = RefundViewModel(repo, source.id)
        ..select(source.items.last.id!, true);
      addTearDown(fresh.dispose);
      expect(fresh.validation, contains('停用'));
      expect(fresh.canSave, isFalse);
      await expectLater(fresh.save(), throwsFormatException);
      expect(repo.data.positions()[bank]!.balance, balance);
    },
  );

  test(
    'drafts recover after restoring an account or deleting the last account',
    () async {
      await repo.setAccountHidden(bank, true);
      final inactive = EntryViewModel(repo)..setAmount('10');
      addTearDown(inactive.dispose);
      expect(inactive.accountError, contains('停用'));
      expect(inactive.canSave, isFalse);
      await repo.setAccountHidden(bank, false);
      expect(inactive.canSave, isTrue);
      await repo.deleteAccount(bank, repo.data.accounts[bank]!);
      expect(inactive.accountError, contains('删除'));
      final empty = EntryViewModel(repo)..setAmount('10');
      addTearDown(empty.dispose);
      expect(empty.canSave, isFalse);
      expect(empty.accountNotice, contains('重新选择'));
      final replacement = await repo.addAccount(
        const Account('新账户', 'ebk:8', 0),
      );
      empty.selectPayment(0, replacement);
      expect(empty.accountError, isNull);
      expect(empty.canSave, isTrue);
    },
  );

  test('deletion protects references and removes an unused account', () async {
    final free = await repo.addAccount(const Account('误建', 'ebk:1', 100));
    await repo.deleteAccount(free, repo.data.accounts[free]!);
    expect(repo.data.accounts, isNot(contains(free)));
    await repo.setDefaultAccount(Ledger.daily, bank);
    await expectLater(
      repo.deleteAccount(bank, repo.data.accounts[bank]!),
      throwsFormatException,
    );
    await repo.setDefaultAccount(Ledger.daily, null);
    await repo.saveTemplate(template(bank));
    await expectLater(
      repo.deleteAccount(bank, repo.data.accounts[bank]!),
      throwsFormatException,
    );
    await repo.deleteTemplate(repo.data.templates.single);
    await repo.saveRecurringRule(
      RecurringRule(
        id: 'rule',
        name: '确认',
        template: template(bank),
        mode: RecurringMode.confirmation,
        startDate: DateTime.utc(2025, 1, 1),
        endDate: DateTime.utc(2025, 1, 1),
        frequency: const RecurringDaily(),
        atMinutes: 0,
        utcOffsetMinutes: 0,
      ),
    );
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
    expect(
      repo.data.accountReferences(bank).keys,
      containsAll(['周期规则', '周期事项']),
    );
    await expectLater(
      repo.deleteAccount(bank, repo.data.accounts[bank]!),
      throwsFormatException,
    );
    final investment = await repo.addAccount(const Account('估值', 'ebk:7', 0));
    await repo.saveValue(
      Valuation('value', investment, DateTime.utc(2025), 1000),
    );
    await expectLater(
      repo.deleteAccount(investment, repo.data.accounts[investment]!),
      throwsFormatException,
    );
    await repo.save(purchase(bank));
    expect(repo.data.accountReferences(bank), contains('交易'));
    await expectLater(
      repo.deleteAccount(bank, repo.data.accounts[bank]!),
      throwsFormatException,
    );
  });

  test(
    'backup restore preserves settings and legacy snapshots receive defaults',
    () async {
      final other = await repo.addAccount(const Account('备用', 'ebk:8', 20000));
      await repo.reorderAccounts([other, bank]);
      await repo.setAccountHidden(bank, true);
      await repo.setAccountIncluded(other, false);
      final backup = await repo.openBackup((await repo.createBackup()).path);
      addTearDown(backup.dispose);
      expect(backup.snapshot.schema, backupSchema);
      await repo.setAccountHidden(bank, false);
      final plan = await repo.previewRestore(backup);
      addTearDown(plan.dispose);
      expect(plan.error, isNull);
      await repo.restoreBackup(plan);
      expect(repo.data.accounts.keys, [other, bank]);
      expect(repo.data.accounts[bank]!.hidden, isTrue);
      expect(repo.data.accounts[other]!.includeInAssets, isFalse);
      final json = jsonDecode(
        jsonEncode(backup.snapshot.toJson()),
      ) as Map<String, dynamic>;
      json['schema'] = 7;
      for (final row in (json['tables'] as Map)['ledgers'] as List) {
        for (final field in ['hidden', 'position', 'version']) {
          (row as Map).remove(field);
        }
      }
      for (final row in (json['tables'] as Map)['accounts'] as List) {
        for (final key in [
          'hidden',
          'include_in_assets',
          'position',
          'version',
        ]) {
          (row as Map).remove(key);
        }
      }
      for (final row in (json['tables'] as Map)['entry_template'] as List) {
        for (final field in ['hidden', 'position']) {
          (row as Map).remove(field);
        }
      }
      final legacy = BackupSnapshot.fromJson(json);
      expect(legacy.schema, backupSchema);
      expect(
        legacy
            .rows('accounts')
            .every(
              (r) =>
                  r['hidden'] == 0 &&
                  r['include_in_assets'] == 1 &&
                  r['version'] == 1,
            ),
        isTrue,
      );
    },
  );

  test('a v7 database upgrades with stable account IDs and balances', () async {
    final path = '${dir.path}/old.db';
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 7, onCreate: createSchema),
    );
    await db.insert('accounts', {
      'id': 'old',
      'name': '旧卡',
      'type': 'ebk:8',
      'group_name': '',
      'currency': 'CNY',
      'opening': 12345,
      'color': 0,
    });
    await db.close();
    final upgraded = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    try {
      expect(upgraded.data.accounts['old']!.hidden, isFalse);
      expect(upgraded.data.accounts['old']!.includeInAssets, isTrue);
      expect(upgraded.data.positions()['old']!.balance, 12345);
      expect(upgraded.data.accounts['old']!.version, 1);
    } finally {
      await upgraded.close();
    }
  });

  test(
    'merge restores account settings and order with local version protection',
    () async {
      final other = await repo.addAccount(
        const Account('备份账户', 'ebk:8', 20000),
      );
      await repo.reorderAccounts([other, bank]);
      await repo.setAccountHidden(bank, true);
      await repo.setAccountIncluded(bank, false);
      final backup = await repo.openBackup((await repo.createBackup()).path);
      addTearDown(backup.dispose);
      await repo.reorderAccounts([bank, other]);
      await repo.setAccountHidden(bank, false);
      await repo.setAccountIncluded(bank, true);
      final before = repo.data.accounts[bank]!;
      final keep = await repo.previewRestore(backup, mode: RestoreMode.merge);
      addTearDown(keep.dispose);
      expect(keep.error, isNull);
      expect(
        keep.conflicts.map((c) => c.id),
        containsAll(['account:$bank', 'account:$other']),
      );
      await repo.restoreBackup(keep);
      expect(repo.data.accounts[bank]!.hidden, isFalse);
      expect(repo.data.accounts.keys, [bank, other]);
      final use = await repo.previewRestore(
        backup,
        mode: RestoreMode.merge,
        choices: {
          'account:$bank': RestoreChoice.backup,
          'account:$other': RestoreChoice.backup,
        },
      );
      addTearDown(use.dispose);
      expect(use.error, isNull);
      await repo.restoreBackup(use);
      expect(repo.data.accounts[bank]!.hidden, isTrue);
      expect(repo.data.accounts[bank]!.includeInAssets, isFalse);
      expect(repo.data.accounts[bank]!.version, before.version + 1);
      expect(repo.data.accounts.keys, [other, bank]);
      expect(AccountSummary(repo.data, null).assets, 20000);
      await repo.close();
      repo = await open();
      expect(repo.data.accounts[bank]!.hidden, isTrue);
      expect(repo.data.positions()[bank]!.balance, 100000);
    },
  );

  test(
    'failed readback rolls back account edits and pending changes',
    () async {
      final db = await databaseFactoryFfi.openDatabase(
        getPath(),
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        await db.execute(
          "CREATE TRIGGER bad_account AFTER UPDATE ON accounts BEGIN UPDATE accounts SET currency='INVALID' WHERE id=NEW.id; END",
        );
        final original = repo.data.accounts[bank]!;
        final pending = await db.query('pending_changes');
        await expectLater(
          repo.updateAccount(bank, original.copyWith(name: '应回滚')),
          throwsFormatException,
        );
        expect(repo.data.accounts[bank]!.name, original.name);
        expect((await db.query('accounts')).single['name'], original.name);
        expect(await db.query('pending_changes'), pending);
      } finally {
        await db.close();
      }
    },
  );
}
