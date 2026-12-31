import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/backup_snapshot.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/home/home_view_model.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late String path;
  late MoneyRepository repo;
  late String bank;

  Future<MoneyRepository> open() =>
      MoneyRepository.open(factory: databaseFactoryFfi, path: path);

  Future<void> reopen() async {
    await repo.close();
    repo = await open();
  }

  EntryTemplate template(
    String id,
    String name, {
    int version = 0,
    int? total = 1000,
    List<TemplatePayment> payments = const [],
    Category category = Category.dairy,
  }) => EntryTemplate(
    id: id,
    version: version,
    name: name,
    type: CategoryType.expense,
    code: 'CNY',
    book: Ledger.daily,
    category: category,
    total: total,
    payments: payments,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-templates-');
    path = '${dir.path}/templates.db';
    repo = await open();
    bank = await repo.addAccount(receiptAccounts['bank']!);
  });

  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });

  test(
    'v10 migration keeps newest-first order, visibility and rule snapshots',
    () async {
      await repo.close();
      path = '${dir.path}/old.db';
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 10, onCreate: createSchema),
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
      for (final (rowid, id) in [(4, 'older'), (9, 'newer')]) {
        await db.insert('entry_template', {
          'rowid': rowid,
          'id': id,
          'version': 1,
          'name': id,
          'type': 'expense',
          'currency': 'CNY',
          'total': 100,
          'title': '',
          'note': '',
          'ledger': Ledger.daily.id,
          'category': Category.dairy.id,
        });
      }
      await db.close();
      repo = await open();
      expect(repo.data.templates.map((t) => t.id), ['newer', 'older']);
      expect(repo.data.templates.map((t) => t.position), [8, 3]);
      expect(repo.data.templates.every((t) => !t.hidden), isTrue);
      expect(repo.data.visibleTemplates, hasLength(2));
      final added = template('added', '新模板', payments: [TemplatePayment(bank)]);
      await repo.saveTemplate(added);
      expect(repo.data.templates.map((t) => t.id), ['added', 'newer', 'older']);
      expect(repo.data.templates.first.position, 9);
      expect(repo.data.templates.first.version, 1);
      final stale = repo.data.templates.last;
      await repo.setTemplateHidden(stale, true);
      await expectLater(repo.deleteTemplate(stale), throwsFormatException);
      expect(repo.data.templates, hasLength(3));
    },
  );

  test('hide, restore, reorder and delete persist through repository and HomeViewModel', () async {
    for (final (id, name) in [('one', '咖啡'), ('two', '午餐'), ('three', '房租')]) {
      await repo.saveTemplate(
        template(id, name, payments: [TemplatePayment(bank)]),
      );
    }
    final home = HomeViewModel(repo, autoRefresh: false);
    addTearDown(home.dispose);
    expect(home.report.entries, isEmpty);
    final lunch = repo.data.templates.firstWhere((t) => t.id == 'two');
    await repo.setTemplateHidden(lunch, true);
    expect(repo.data.visibleTemplates.map((t) => t.name), ['房租', '咖啡']);
    expect(repo.data.templates.map((t) => t.name), ['房租', '午餐', '咖啡']);
    expect(repo.data.templates[1].hidden, isTrue);
    await repo.setTemplateHidden(repo.data.templates[1], false);
    await repo.reorderTemplates([
      repo.data.templates[2],
      repo.data.templates[1],
      repo.data.templates[0],
    ]);
    await reopen();
    expect(repo.data.templates.map((t) => t.name), ['咖啡', '午餐', '房租']);
    expect(repo.data.templates.map((t) => t.position), [2, 1, 0]);
    expect(repo.data.templates.map((t) => t.version), [2, 3, 2]);
    await repo.deleteTemplate(repo.data.templates[1]);
    await reopen();
    expect(repo.data.templates.map((t) => t.name), ['咖啡', '房租']);
    expect(repo.data.templates.map((t) => t.position), [2, 0]);
  });

  test('drafts, recurring snapshots and saved entries keep working after template changes', () async {
    await repo.saveTemplate(
      template('breakfast', '早餐', payments: [TemplatePayment(bank)]),
    );
    await repo.saveRecurringRule(
      RecurringRule(
        id: 'rule',
        name: '早餐规则',
        template: template(
          'breakfast',
          '早餐',
          payments: [TemplatePayment(bank)],
        ),
        mode: RecurringMode.confirmation,
        startDate: DateTime.utc(2025),
        atMinutes: 0,
        utcOffsetMinutes: 0,
        frequency: const RecurringDaily(),
      ),
    );
    final draft = EntryViewModel(
      repo,
      template: repo.data.templates.single,
      initialBook: Ledger.daily,
    );
    draft.setAmount('12.34');
    await draft.keepDraft();
    draft.dispose();
    await repo.setTemplateHidden(repo.data.templates.single, true);
    expect(repo.data.visibleTemplates, isEmpty);
    final restored = EntryViewModel.resume(
      repo,
      repo.drafts.value.records.single,
    );
    expect(restored.template?.name, '早餐');
    expect(restored.canSave, isTrue);
    await restored.save();
    restored.dispose();
    expect(repo.data.entries.single.total, 1234);
    expect(repo.data.recurringRules.single.template.name, '早餐');
    await repo.deleteTemplate(repo.data.templates.single);
    expect(repo.data.recurringRules.single.template.name, '早餐');
    expect(repo.data.entries.single.total, 1234);
    await repo.processRecurring(now: DateTime.utc(2025, 1, 1));
    expect(repo.data.recurringTasks.single.rule.template.name, '早餐');
  });

  test('backup schema 9 upgrades template defaults and current backup keeps state and order', () async {
    await repo.saveTemplate(
      template('one', '咖啡', payments: [TemplatePayment(bank)]),
    );
    await repo.saveTemplate(
      template('two', '午餐', payments: [TemplatePayment(bank)]),
    );
    final hidden = repo.data.templates.first;
    await repo.setTemplateHidden(hidden, true);
    await repo.reorderTemplates(repo.data.templates.reversed.toList());
    final saved = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(saved.dispose);
    expect(saved.snapshot.schema, backupSchema);
    final json =
        jsonDecode(jsonEncode(saved.snapshot.toJson())) as Map<String, dynamic>;
    json['schema'] = 9;
    for (final row in (json['tables'] as Map)['entry_template'] as List) {
      for (final field in ['hidden', 'position']) {
        (row as Map).remove(field);
      }
    }
    final legacy = BackupSnapshot.fromJson(json);
    expect(legacy.schema, backupSchema);
    expect(
      legacy.rows('entry_template').every((r) => r['hidden'] == 0),
      isTrue,
    );
    expect(legacy.rows('entry_template').map((r) => r['position']).toList(), [
      0,
      1,
    ]);
    await repo.setTemplateHidden(repo.data.templates.first, false);
    await repo.reorderTemplates(repo.data.templates.reversed.toList());
    final plan = await repo.previewRestore(
      saved,
      mode: RestoreMode.merge,
      choices: {
        for (final row in repo.data.templates)
          'template:${row.id}': RestoreChoice.backup,
      },
    );
    addTearDown(plan.dispose);
    expect(plan.error, isNull);
    await repo.restoreBackup(plan);
    await reopen();
    expect(repo.data.templates.map((t) => t.id), ['one', 'two']);
    expect(
      repo.data.templates.firstWhere((t) => t.id == hidden.id).hidden,
      isTrue,
    );
  });
}
