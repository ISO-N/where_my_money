import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/backup_archive.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';

EntryTemplate _template({
  String id = 'tpl',
  String name = '房租模板',
  String bank = '',
  CategoryType type = CategoryType.expense,
  String code = 'CNY',
  int? total = 300000,
  Ledger book = Ledger.daily,
  Category category = Category.dairy,
  List<Item> items = const [],
  List<TemplatePayment>? payments,
  String title = '房租',
}) => EntryTemplate(
  id: id,
  name: name,
  type: type,
  code: code,
  book: book,
  category: category,
  total: total,
  title: title,
  items: items,
  payments: payments ?? [TemplatePayment(bank)],
);

RecurringRule _rule({
  String id = 'rent',
  int version = 0,
  String name = '房租',
  required EntryTemplate template,
  bool enabled = true,
  RecurringMode mode = RecurringMode.automatic,
  DateTime? start,
  DateTime? end,
  int atMinutes = 9 * 60,
  int utcOffsetMinutes = 480,
  RecurringFrequency frequency = const RecurringDaily(),
}) => RecurringRule(
  id: id,
  version: version,
  name: name,
  template: template,
  enabled: enabled,
  mode: mode,
  startDate: start ?? DateTime.utc(2025, 1, 1),
  endDate: end,
  atMinutes: atMinutes,
  utcOffsetMinutes: utcOffsetMinutes,
  frequency: frequency,
);

String _key(RecurringRule rule, DateTime localDate) =>
    occurrenceKey(rule.id, rule.plannedUtc(localDate));

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late MoneyRepository repo;
  late String bank;
  late String pocket;
  late String usd;

  Future<MoneyRepository> open([String file = 'money.db']) =>
      MoneyRepository.open(
        factory: databaseFactoryFfi,
        path: '${dir.path}/$file',
        backupClock: () => DateTime.utc(2026, 12, 1, 12),
      );

  Future<RestorePlan> restorePlan(
    OpenBackup source, {
    RestoreMode mode = RestoreMode.replace,
    Map<String, RestoreChoice> choices = const {},
  }) async {
    final plan = await repo.previewRestore(
      source,
      mode: mode,
      choices: choices,
    );
    addTearDown(plan.dispose);
    return plan;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-recurring-store-');
    repo = await open();
    bank = await repo.addAccount(const Account('储蓄卡', 'ebk:8', 100000));
    pocket = await repo.addAccount(const Account('零钱', 'ebk:4', 50000));
    usd = await repo.addAccount(
      const Account('美元账户', 'ebk:8', 2000, code: 'USD'),
    );
  });

  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });

  test('automatic rules catch up offline, persist across restart and are idempotent', () async {
    final template = _template(bank: bank);
    final rule = _rule(
      template: template,
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 3),
    );
    await repo.saveRecurringRule(rule);
    expect(repo.data.recurringRules, hasLength(1));

    await repo.processRecurring(now: DateTime.utc(2025, 1, 1, 0, 59));
    expect(repo.data.entries, isEmpty);
    expect(repo.data.recurringTasks, isEmpty);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 1, 1));
    expect(repo.data.entries, hasLength(1));
    await repo.processRecurring(now: DateTime.utc(2025, 1, 10));
    expect(repo.data.entries, hasLength(3));
    expect(repo.data.recurringTasks, hasLength(3));
    expect(
      repo.data.recurringTasks.every(
        (task) => task.state.status == RecurringOccurrenceStatus.posted,
      ),
      isTrue,
    );
    expect(repo.data.recurringTasks.map((task) => task.key).toSet(), {
      _key(rule, DateTime.utc(2025, 1, 1)),
      _key(rule, DateTime.utc(2025, 1, 2)),
      _key(rule, DateTime.utc(2025, 1, 3)),
    });
    expect(repo.data.positions()[bank]!.balance, 100000 - 3 * 300000);

    await repo.processRecurring(now: DateTime.utc(2025, 1, 10));
    expect(repo.data.entries, hasLength(3));
    expect(repo.data.recurringTasks, hasLength(3));

    await repo.close();
    repo = await open();
    expect(repo.data.recurringRules.single.id, rule.id);
    expect(repo.data.entries, hasLength(3));
    expect(repo.data.recurringTasks, hasLength(3));
    final restored = repo.data.entries.firstWhere(
      (entry) => entry.id == _key(rule, DateTime.utc(2025, 1, 1)),
    );
    expect(restored.offset, 480);
    expect(restored.time, DateTime.utc(2025, 1, 1, 1));
    expect(restored.id, _key(rule, DateTime.utc(2025, 1, 1)));
    await repo.processRecurring(now: DateTime.utc(2025, 1, 10));
    expect(repo.data.entries, hasLength(3));
  });

  test('same-key concurrent processing produces one entry', () async {
    final rule = _rule(
      template: _template(bank: bank),
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 1),
    );
    await repo.saveRecurringRule(rule);
    await Future.wait([
      repo.processRecurring(now: DateTime.utc(2025, 1, 2)),
      repo.processRecurring(now: DateTime.utc(2025, 1, 2)),
      repo.processRecurring(now: DateTime.utc(2025, 1, 2)),
    ]);
    expect(repo.data.entries, hasLength(1));
    expect(repo.data.recurringTasks, hasLength(1));
    expect(
      repo.data.recurringTasks.single.state.status,
      RecurringOccurrenceStatus.posted,
    );

    expect(repo.data.entries.length, 1);
    expect(
      repo.data.recurringTasks.single.state.status,
      RecurringOccurrenceStatus.posted,
    );
  });

  test(
    'two connections racing the same due key leave one durable occurrence',
    () async {
      final rule = _rule(
        template: _template(bank: bank),
        start: DateTime.utc(2025, 1, 1),
        end: DateTime.utc(2025, 1, 1),
      );
      await repo.saveRecurringRule(rule);
      final other = await open();
      addTearDown(other.close);
      await Future.wait([
        repo.processRecurring(now: DateTime.utc(2025, 1, 2)),
        other.processRecurring(now: DateTime.utc(2025, 1, 2)),
      ]);
      expect(repo.data.entries, hasLength(1));
      expect(other.data.entries, hasLength(1));
      expect(
        repo.data.recurringTasks.single.state.status,
        RecurringOccurrenceStatus.posted,
      );
    },
  );

  test('paused rules resume by catching up missed occurrences', () async {
    final rule = _rule(
      template: _template(bank: bank),
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 2),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2, 2));
    expect(repo.data.entries, hasLength(2));

    await repo.setRecurringEnabled(repo.data.recurringRules.single, false);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 10));
    expect(repo.data.entries, hasLength(2));
    expect(repo.data.recurringRules.single.enabled, isFalse);

    final extended = repo.data.recurringRules.single.copyWith(
      endDate: DateTime.utc(2025, 1, 4),
      enabled: true,
    );
    await repo.saveRecurringRule(extended);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 10));
    expect(repo.data.entries, hasLength(4));
    expect(repo.data.recurringTasks, hasLength(4));
  });

  test('offline catch-up persists more than one hundred pages without dropping occurrences', () async {
    final rule = _rule(
      template: _template(bank: bank),
      start: DateTime.utc(2024, 1, 1),
      end: DateTime.utc(2024, 12, 31),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
    expect(repo.data.entries, hasLength(366));
    expect(repo.data.recurringTasks, hasLength(366));
    expect(
      repo.data.recurringTasks.map((task) => task.key).toSet(),
      hasLength(366),
    );
    expect(repo.data.positions()[bank]!.balance, 100000 - 366 * 300000);
  });

  test('confirmation occurrences are pending and do not affect balances or reports', () async {
    final rule = _rule(
      template: _template(bank: bank, total: null),
      mode: RecurringMode.confirmation,
      start: DateTime.utc(2025, 1, 1),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2, 2));
    expect(repo.data.entries, isEmpty);
    expect(repo.data.recurringTasks, hasLength(2));
    expect(
      repo.data.recurringTasks.every(
        (task) => task.state.status == RecurringOccurrenceStatus.pending,
      ),
      isTrue,
    );
    expect(repo.data.positions()[bank]!.balance, 100000);
    expect(Report(repo.data.entries, 'CNY').expenses, 0);

    final key = _key(rule, DateTime.utc(2025, 1, 1));
    final task = repo.data.recurringTasks.firstWhere((t) => t.key == key);
    final entry = Entry(
      id: key,
      type: CategoryType.expense,
      time: task.occurrence.plannedTime,
      offset: rule.utcOffsetMinutes,
      code: 'CNY',
      total: 123400,
      title: '一月房租',
      movements: [Movement(bank, -123400, 123400)],
      items: const [Item('房租', 123400, 1000, Ledger.daily, Category.dairy)],
    );
    await repo.save(entry, recurringKey: key);
    expect(repo.data.entries, hasLength(1));
    expect(repo.data.positions()[bank]!.balance, 100000 - 123400);
    expect(
      repo.data.recurringTasks.firstWhere((t) => t.key == key).state.status,
      RecurringOccurrenceStatus.posted,
    );
    expect(
      repo.data.recurringTasks.where((t) => t.key != key).single.state.status,
      RecurringOccurrenceStatus.pending,
    );
  });

  test(
    'confirmation save rolls back entry and occurrence atomically on failure',
    () async {
      final rule = _rule(
        template: _template(bank: bank, total: null),
        mode: RecurringMode.confirmation,
        start: DateTime.utc(2025, 1, 1),
        end: DateTime.utc(2025, 1, 1),
      );
      await repo.saveRecurringRule(rule);
      await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
      final key = _key(rule, DateTime.utc(2025, 1, 1));
      final invalid = Entry(
        id: key,
        type: CategoryType.expense,
        time: DateTime.utc(2025, 1, 1, 1),
        offset: 480,
        code: 'CNY',
        total: 0,
        movements: [Movement(bank, 0, 0)],
        items: const [Item('房租', 0, 1000, Ledger.daily, Category.dairy)],
      );
      await expectLater(
        repo.save(invalid, recurringKey: key),
        throwsFormatException,
      );
      expect(repo.data.entries, isEmpty);
      expect(repo.data.positions()[bank]!.balance, 100000);
      expect(
        repo.data.recurringTasks.single.state.status,
        RecurringOccurrenceStatus.pending,
      );

      final valid = Entry(
        id: key,
        type: CategoryType.expense,
        time: DateTime.utc(2025, 1, 1, 1),
        offset: 480,
        code: 'CNY',
        total: 500,
        movements: [Movement(bank, -500, 500)],
        items: const [Item('房租', 500, 1000, Ledger.daily, Category.dairy)],
      );
      await repo.save(valid, recurringKey: key);
      expect(repo.data.entries, hasLength(1));
      expect(
        repo.data.recurringTasks.single.state.status,
        RecurringOccurrenceStatus.posted,
      );
      await expectLater(
        repo.save(valid, recurringKey: key),
        throwsFormatException,
      );
      expect(repo.data.entries, hasLength(1));
    },
  );

  test('database failure rolls back both the occurrence transition and transaction', () async {
    final rule = _rule(
      template: _template(bank: bank, total: null),
      mode: RecurringMode.confirmation,
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 1),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
    final key = _key(rule, DateTime.utc(2025, 1, 1));
    final raw = await databaseFactoryFfi.openDatabase('${dir.path}/money.db');
    addTearDown(raw.close);
    await raw.execute('''
      CREATE TRIGGER reject_confirmation_tx BEFORE INSERT ON transactions
      WHEN NEW.id='$key'
      BEGIN SELECT RAISE(ABORT, 'injected failure'); END
    ''');
    final entry = Entry(
      id: key,
      type: CategoryType.expense,
      time: DateTime.utc(2025, 1, 1, 1),
      offset: 480,
      code: 'CNY',
      total: 500,
      movements: [Movement(bank, -500, 500)],
      items: const [Item('房租', 500, 1000, Ledger.daily, Category.dairy)],
    );
    await expectLater(repo.save(entry, recurringKey: key), throwsA(anything));
    expect(await raw.query('transactions'), isEmpty);
    expect(
      (await raw.query(
        'recurring_occurrence',
        where: 'id=?',
        whereArgs: [key],
      )).single['status'],
      'pending',
    );
    expect(repo.data.entries, isEmpty);
    expect(
      repo.data.recurringTasks.single.state.status,
      RecurringOccurrenceStatus.pending,
    );
    expect(repo.data.positions()[bank]!.balance, 100000);
  });

  test(
    'generated entries keep their scheduled dates with fixed extreme offsets',
    () async {
      final west = _rule(
        id: 'west',
        template: _template(bank: bank, total: 1000),
        start: DateTime.utc(2025, 3, 8),
        end: DateTime.utc(2025, 3, 10),
        atMinutes: 23 * 60 + 30,
        utcOffsetMinutes: -300,
      );
      final east = _rule(
        id: 'east',
        template: _template(bank: bank, total: 1000),
        start: DateTime.utc(2025, 3, 8),
        end: DateTime.utc(2025, 3, 10),
        atMinutes: 30,
        utcOffsetMinutes: 840,
      );
      await repo.saveRecurringRule(west);
      await repo.saveRecurringRule(east);
      await repo.processRecurring(now: DateTime.utc(2025, 3, 12));
      expect(repo.data.entries, hasLength(6));
      for (final entry in repo.data.entries) {
        final local = entry.localTime;
        if (entry.offset == -300) {
          expect(
            entry.time,
            DateTime.utc(
              local.year,
              local.month,
              local.day,
              local.hour,
              local.minute,
            ).add(const Duration(minutes: 300)),
          );
          expect(local.hour, 23);
          expect(local.minute, 30);
        } else {
          expect(entry.offset, 840);
          expect(local.hour, 0);
          expect(local.minute, 30);
          expect(
            entry.time,
            DateTime.utc(local.year, local.month, local.day - 1, 10, 30),
          );
        }
      }
    },
  );

  test('skip and retry preserve a single state per occurrence', () async {
    final rule = _rule(
      template: _template(bank: bank),
      mode: RecurringMode.confirmation,
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 2),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 3, 2));
    final first = _key(rule, DateTime.utc(2025, 1, 1));
    final second = _key(rule, DateTime.utc(2025, 1, 2));
    await repo.skipRecurring(first);
    expect(
      repo.data.recurringTasks.firstWhere((t) => t.key == first).state.status,
      RecurringOccurrenceStatus.skipped,
    );
    await expectLater(repo.skipRecurring(first), throwsFormatException);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 3, 2));
    expect(repo.data.entries, isEmpty);
    expect(repo.data.recurringTasks, hasLength(2));
    expect(
      repo.data.recurringTasks.firstWhere((t) => t.key == second).state.status,
      RecurringOccurrenceStatus.pending,
    );

    final failedRule = _rule(
      id: 'failed',
      template: _template(bank: bank, total: null),
      mode: RecurringMode.automatic,
      start: DateTime.utc(2025, 2, 1),
      end: DateTime.utc(2025, 2, 1),
    );
    await expectLater(
      repo.saveRecurringRule(failedRule),
      throwsFormatException,
    );
    final savedFailedRule = _rule(
      id: 'failed',
      template: _template(bank: bank, total: null),
      mode: RecurringMode.confirmation,
      start: DateTime.utc(2025, 2, 1),
      end: DateTime.utc(2025, 2, 1),
    );
    await repo.saveRecurringRule(savedFailedRule);
    await repo.processRecurring(now: DateTime.utc(2025, 2, 2));
    final failedKey = _key(savedFailedRule, DateTime.utc(2025, 2, 1));
    final failed = repo.data.recurringTasks.firstWhere(
      (t) => t.key == failedKey,
    );
    expect(failed.state.status, RecurringOccurrenceStatus.pending);
    await expectLater(repo.retryRecurring(failedKey), throwsFormatException);
    await repo.skipRecurring(failedKey);
    expect(
      repo.data.recurringTasks
          .firstWhere((t) => t.key == failedKey)
          .state
          .status,
      RecurringOccurrenceStatus.skipped,
    );
    await expectLater(repo.retryRecurring(second), throwsFormatException);
  });

  test(
    'automatic failure can be skipped or retried after the cause is fixed',
    () async {
      final rule = _rule(
        template: _template(bank: bank),
        start: DateTime.utc(2025, 1, 1),
        end: DateTime.utc(2025, 1, 2),
      );
      await repo.saveRecurringRule(rule);
      final category = repo.data.categories.category(Category.dairy.id)!;
      await repo.setCategoryHidden(category, true);
      await repo.processRecurring(now: DateTime.utc(2025, 1, 3, 2));
      final skippedKey = _key(rule, DateTime.utc(2025, 1, 1));
      final retriedKey = _key(rule, DateTime.utc(2025, 1, 2));
      expect(
        repo.data.recurringTasks.every(
          (task) => task.state.status == RecurringOccurrenceStatus.failed,
        ),
        isTrue,
      );
      await repo.skipRecurring(skippedKey);
      expect(
        repo.data.recurringTasks
            .firstWhere((task) => task.key == skippedKey)
            .state
            .status,
        RecurringOccurrenceStatus.skipped,
      );
      await repo.setCategoryHidden(category, false);
      await repo.retryRecurring(retriedKey);
      expect(repo.data.entries, hasLength(1));
      expect(
        repo.data.recurringTasks
            .firstWhere((task) => task.key == retriedKey)
            .state
            .status,
        RecurringOccurrenceStatus.posted,
      );
      expect(
        repo.data.recurringTasks
            .firstWhere((task) => task.key == skippedKey)
            .state
            .status,
        RecurringOccurrenceStatus.skipped,
      );
    },
  );

  test('pausing stops catch-up, resuming catches up, and hidden categories fail safely then retry', () async {
    final rule = _rule(
      template: _template(bank: bank),
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 2),
    );
    await repo.saveRecurringRule(rule);
    await repo.setRecurringEnabled(repo.data.recurringRules.single, false);
    expect(repo.data.recurringRules.single.enabled, isFalse);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 5));
    expect(repo.data.entries, isEmpty);
    expect(repo.data.recurringTasks, isEmpty);
    await repo.setRecurringEnabled(repo.data.recurringRules.single, true);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 5));
    expect(repo.data.entries, hasLength(2));

    final category = repo.data.categories.category(Category.dairy.id)!;
    final hiddenRule = _rule(
      id: 'hidden',
      template: _template(bank: bank),
      start: DateTime.utc(2025, 3, 1),
      end: DateTime.utc(2025, 3, 1),
    );
    await repo.saveRecurringRule(hiddenRule);
    await repo.setCategoryHidden(category, true);
    await repo.processRecurring(now: DateTime.utc(2025, 3, 2));
    final key = _key(hiddenRule, DateTime.utc(2025, 3, 1));
    final task = repo.data.recurringTasks.firstWhere((t) => t.key == key);
    expect(task.state.status, RecurringOccurrenceStatus.failed);
    expect(task.state.error, isNotEmpty);
    await repo.setCategoryHidden(category, false);
    await repo.retryRecurring(key);
    expect(
      repo.data.recurringTasks.firstWhere((t) => t.key == key).state.status,
      RecurringOccurrenceStatus.posted,
    );
    expect(repo.data.entries, hasLength(3));
  });

  test('editing a rule keeps existing occurrences and snapshots for later catch-up', () async {
    final rule = _rule(
      template: _template(bank: bank, total: 10000),
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 2),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 1, 2));
    final first = repo.data.recurringTasks.single;
    expect(first.rule.template.total, 10000);

    final updated = repo.data.recurringRules.single.copyWith(
      name: '新房租',
      template: _template(bank: pocket, total: 20000),
    );
    await repo.saveRecurringRule(updated);
    expect(repo.data.recurringRules.single.version, 2);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2, 2));
    final oldTask = repo.data.recurringTasks.firstWhere(
      (t) => t.key == _key(rule, DateTime.utc(2025, 1, 1)),
    );
    final newTask = repo.data.recurringTasks.firstWhere(
      (t) => t.key == _key(rule, DateTime.utc(2025, 1, 2)),
    );
    expect(oldTask.rule.name, '房租');
    expect(oldTask.rule.template.total, 10000);
    expect(newTask.rule.name, '新房租');
    expect(newTask.rule.template.total, 20000);
    expect(repo.data.entries.map((e) => e.total).toSet(), {10000, 20000});
  });

  test(
    'stale rule versions are rejected for edits and pause toggles',
    () async {
      final rule = _rule(
        template: _template(bank: bank),
        start: DateTime.utc(2025, 1, 1),
        end: DateTime.utc(2025, 1, 1),
      );
      await repo.saveRecurringRule(rule);
      final stale = repo.data.recurringRules.single;
      await repo.saveRecurringRule(stale.copyWith(name: '第一次修改'));
      await expectLater(
        repo.saveRecurringRule(stale.copyWith(name: '过期修改')),
        throwsFormatException,
      );
      await expectLater(
        repo.setRecurringEnabled(stale, false),
        throwsFormatException,
      );
      expect(repo.data.recurringRules.single.name, '第一次修改');
      expect(repo.data.recurringRules.single.version, 2);
    },
  );

  test('deleting a generated entry preserves posted status and prevents resurrection', () async {
    final rule = _rule(
      template: _template(bank: bank),
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 1),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
    final entry = repo.data.entries.single;
    await repo.delete(entry);
    expect(repo.data.entries, isEmpty);
    expect(repo.data.positions()[bank]!.balance, 100000);
    final task = repo.data.recurringTasks.single;
    expect(task.state.status, RecurringOccurrenceStatus.posted);
    expect(task.state.entryId, entry.id);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
    expect(repo.data.entries, isEmpty);
  });

  test(
    'rule snapshot survives deleting an unrelated manual template',
    () async {
      final manual = _template(id: 'manual', bank: bank);
      await repo.saveTemplate(manual);
      final rule = _rule(
        template: _template(id: 'manual', bank: bank, total: 12345),
        start: DateTime.utc(2025, 1, 1),
        end: DateTime.utc(2025, 1, 1),
      );
      await repo.saveRecurringRule(rule);
      await repo.deleteTemplate(repo.data.templates.single);
      expect(repo.data.templates, isEmpty);
      expect(repo.data.recurringRules.single.template.total, 12345);
      await repo.processRecurring(now: DateTime.utc(2025, 1, 2));
      expect(repo.data.entries.single.total, 12345);
    },
  );

  test('accounts and categories remain available in merged backups and restore replacements', () async {
    final rule = _rule(
      template: _template(bank: bank),
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 2),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 1, 2));
    final archive = await repo.createBackup();
    final source = await repo.openBackup(archive.path);
    addTearDown(source.dispose);

    await repo.processRecurring(now: DateTime.utc(2025, 1, 2, 2));
    expect(repo.data.recurringTasks, hasLength(2));
    final replay = await restorePlan(source, mode: RestoreMode.merge);
    expect(replay.canRestore, isTrue);
    await repo.restoreBackup(replay);
    expect(repo.data.recurringTasks, hasLength(2));
    expect(repo.data.entries, hasLength(2));

    final fresh = await open('merge-target.db');
    addTearDown(fresh.close);
    final one = await fresh.previewRestore(source, mode: RestoreMode.replace);
    expect(one.canRestore, isTrue);
    await fresh.restoreBackup(one);
    expect(fresh.data.recurringTasks, hasLength(1));
    final merged = await fresh.previewRestore(source, mode: RestoreMode.merge);
    expect(merged.canRestore, isTrue);
    await fresh.restoreBackup(merged);
    expect(fresh.data.recurringRules, hasLength(1));
    expect(fresh.data.recurringTasks, hasLength(1));
    expect(fresh.data.entries, hasLength(1));
  });

  test('generated transactions preserve payroll deductions, split accounts, currency and snapshot rates', () async {
    final payroll = _rule(
      id: 'payroll',
      template: _template(
        bank: bank,
        type: CategoryType.income,
        book: Ledger.work,
        category: Category.salary,
        total: 1250000,
        title: '工资',
        items: const [
          Item('基本工资', 1000000, 1000, Ledger.work, Category.salary),
          Item('奖金', 300000, 1000, Ledger.work, Category.bonus),
          Item('补贴', 50000, 1000, Ledger.work, Category.allowance),
          Item('个税', 40000, 1000, Ledger.work, Category.tax),
          Item('社保', 60000, 1000, Ledger.work, Category.insurance),
        ],
      ),
      start: DateTime.utc(2025, 1, 10),
      end: DateTime.utc(2025, 1, 10),
      frequency: RecurringMonthly(const [MonthlyDayOfMonth(10)]),
    );
    await repo.saveRecurringRule(payroll);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 11));
    final payrollEntry = repo.data.entries.single;
    expect(payrollEntry.total, 1250000);
    expect(payrollEntry.movements.single.amount, 1250000);
    expect(Report([payrollEntry], 'CNY').income, 1250000);

    final usdRule = _rule(
      id: 'usd',
      template: _template(bank: usd, code: 'USD', total: 10000),
      start: DateTime.utc(2025, 2, 1),
      end: DateTime.utc(2025, 2, 1),
    );
    await repo.saveQuotes([
      const Quote('USD', 'CNY', '2025-01-31', '7.1234', manual: true),
    ]);
    await repo.saveRecurringRule(usdRule);
    await repo.processRecurring(now: DateTime.utc(2025, 2, 2));
    final usdEntry = repo.data.entries.firstWhere(
      (e) => e.id == _key(usdRule, DateTime.utc(2025, 2, 1)),
    );
    expect(usdEntry.code, 'USD');
    expect(usdEntry.fx['CNY']?.rate, '7.1234');
    expect(usdEntry.fx['CNY']?.day, '2025-01-31');
    expect(usdEntry.inCurrency('CNY')!.single.amount, 71234);

    final splitRule = _rule(
      id: 'split',
      template: _template(
        bank: bank,
        total: 7200,
        payments: [
          TemplatePayment(bank, settled: 3600),
          TemplatePayment(usd, settled: 3600, actual: 500),
        ],
      ),
      start: DateTime.utc(2025, 3, 1),
      end: DateTime.utc(2025, 3, 1),
    );
    await repo.saveRecurringRule(splitRule);
    await repo.processRecurring(now: DateTime.utc(2025, 3, 2));
    final split = repo.data.entries.firstWhere(
      (e) => e.id == _key(splitRule, DateTime.utc(2025, 3, 1)),
    );
    expect(split.movements.map((m) => (m.accountId, m.amount, m.settled)), [
      (bank, -3600, 3600),
      (usd, -500, 3600),
    ]);
    expect(repo.data.positions()[usd]!.balance, 2000 - 10000 - 500);
  });

  test(
    'schema 5 and 6 databases upgrade to schema 7 without losing data',
    () async {
      for (final version in [5, 6]) {
        final path = '${dir.path}/v$version.db';
        final db = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: version,
            onCreate: createSchema,
          ),
        );
        await db.insert('accounts', {
          'id': 'old-bank',
          'name': '旧卡',
          'type': 'ebk:8',
          'group_name': '',
          'currency': 'CNY',
          'opening': 10000,
          'color': 0,
        });
        if (version == 5) {
          await db.insert('categories', {
            'id': 'old-cat',
            'parent': '旧分类',
            'label': '旧房租',
            'kind': 'product',
            'color': 7,
            'icon': 30,
          });
        }
        await db.close();
        final upgraded = await open('v$version.db');
        expect(upgraded.data.accounts['old-bank']?.name, '旧卡');
        expect(upgraded.data.recurringRules, isEmpty);
        final raw = await databaseFactoryFfi.openDatabase(path);
        expect(
          (await raw.rawQuery('PRAGMA user_version')).single['user_version'],
          7,
        );
        final tables = await raw.query('sqlite_master', where: "type='table'");
        expect(
          tables.map((row) => row['name']),
          containsAll(['recurring_rule', 'recurring_occurrence']),
        );
        await raw.close();
        await upgraded.close();
      }
    },
  );

  test(
    'a schema 6 backup restores with post-upgrade schema and stays empty',
    () async {
      final legacyPath = '${dir.path}/legacy6.db';
      final legacy = await databaseFactoryFfi.openDatabase(
        legacyPath,
        options: OpenDatabaseOptions(version: 6, onCreate: createSchema),
      );
      await legacy.insert('accounts', {
        'id': 'legacy-bank',
        'name': '旧卡',
        'type': 'ebk:8',
        'group_name': '',
        'currency': 'CNY',
        'opening': 10000,
        'color': 0,
      });
      await legacy.close();
      final legacyRepo = await MoneyRepository.open(
        factory: databaseFactoryFfi,
        path: legacyPath,
      );
      final saved = await legacyRepo.createBackup();
      await legacyRepo.close();
      final opened = await repo.openBackup(saved.path);
      addTearDown(opened.dispose);
      expect(opened.snapshot.rows('recurring_rule'), isEmpty);
      expect(opened.snapshot.rows('recurring_occurrence'), isEmpty);
      final plan = await restorePlan(opened);
      expect(plan.canRestore, isTrue);
      await repo.restoreBackup(plan);
      expect(repo.data.accounts['legacy-bank']?.name, '旧卡');
      expect(repo.data.recurringRules, isEmpty);
    },
  );

  test(
    'merge restores a rule when local only holds a posted occurrence marker',
    () async {
      final rule = _rule(
        template: _template(bank: bank),
        start: DateTime.utc(2025, 1, 1),
        end: DateTime.utc(2025, 1, 1),
      );
      await repo.saveRecurringRule(rule);
      await repo.processRecurring(now: DateTime.utc(2025, 1, 1, 2));
      final source = await repo.openBackup((await repo.createBackup()).path);
      addTearDown(source.dispose);
      await repo.delete(repo.data.entries.single);
      expect(repo.data.recurringRules, hasLength(1));
      expect(repo.data.entries, isEmpty);
      expect(
        repo.data.recurringTasks.single.state.status,
        RecurringOccurrenceStatus.posted,
      );
      final merge = await restorePlan(source, mode: RestoreMode.merge);
      expect(merge.canRestore, isTrue);
      await repo.restoreBackup(merge);
      expect(repo.data.recurringRules, hasLength(1));
      expect(
        repo.data.recurringTasks.single.state.status,
        RecurringOccurrenceStatus.posted,
      );
      expect(repo.data.entries, isEmpty);
    },
  );

  test('backup replace and merge preserve rules, tasks and occurrence deduplication', () async {
    final rule = _rule(
      template: _template(bank: bank),
      start: DateTime.utc(2025, 1, 1),
      end: DateTime.utc(2025, 1, 2),
    );
    await repo.saveRecurringRule(rule);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 1, 2));
    final saved = await repo.createBackup();
    final opened = await repo.openBackup(saved.path);
    addTearDown(opened.dispose);
    expect(opened.snapshot.rows('recurring_rule'), hasLength(1));
    expect(opened.snapshot.rows('recurring_occurrence'), hasLength(1));

    // Merge is idempotent for the same occurrence key.
    final merge = await restorePlan(opened, mode: RestoreMode.merge);
    expect(merge.canRestore, isTrue);
    await repo.restoreBackup(merge);
    expect(repo.data.recurringRules, hasLength(1));
    expect(repo.data.recurringTasks, hasLength(1));
    expect(repo.data.entries, hasLength(1));

    // A later occurrence in local data combines with the backup rule without
    // duplicating the first occurrence. The conflict is resolved locally.
    await repo.processRecurring(now: DateTime.utc(2025, 1, 2, 2));
    expect(repo.data.recurringTasks, hasLength(2));
    final live = await repo.createBackup();
    final liveOpened = await repo.openBackup(live.path);
    addTearDown(liveOpened.dispose);

    final fresh = await open('replace.db');
    addTearDown(fresh.close);
    final replacePlan = await fresh.previewRestore(opened);
    expect(replacePlan.canRestore, isTrue);
    await fresh.restoreBackup(replacePlan);
    expect(fresh.data.recurringRules, hasLength(1));
    expect(fresh.data.recurringTasks, hasLength(1));
    expect(fresh.data.entries, hasLength(1));
    await fresh.processRecurring(now: DateTime.utc(2025, 1, 2, 2));
    expect(fresh.data.entries, hasLength(2));
    expect(fresh.data.recurringTasks, hasLength(2));

    // Merge into the restored one-occurrence database adds the second
    // occurrence while keeping one row per stable key.
    final mergePlanning = await fresh.previewRestore(
      liveOpened,
      mode: RestoreMode.merge,
      choices: {'recurring:rent': RestoreChoice.local},
    );
    expect(mergePlanning.canRestore, isTrue);
    await fresh.restoreBackup(mergePlanning);
    expect(fresh.data.recurringTasks, hasLength(2));
    expect(fresh.data.entries, hasLength(2));
  });
}
