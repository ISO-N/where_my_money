import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/backup_snapshot.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/backup_archive.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/statistics.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';

import 'fixtures/receipts.dart';

Entry changedEntry(Entry source, {int? version, int? total, String? note}) =>
    Entry(
      id: source.id,
      version: version ?? source.version,
      type: source.type,
      time: source.time,
      offset: source.offset,
      code: source.code,
      total: total ?? source.total,
      title: source.title,
      note: note ?? source.note,
      items: source.items,
      movements: total == null
          ? source.movements
          : [
              Movement(
                source.movements.first.accountId,
                -total,
                total,
                id: source.movements.first.id,
              ),
            ],
      photos: source.photos,
      fx: source.fx,
      refundOf: source.refundOf,
    );

void main() {
  sqfliteFfiInit();

  group('category catalog and history', () {
    late Directory dir;
    late MoneyRepository repo;
    late String bank;
    final receiptTime = DateTime.utc(2025, 3, 10, 12);

    Future<MoneyRepository> open([String name = 'money.db']) =>
        MoneyRepository.open(
          factory: databaseFactoryFfi,
          path: '${dir.path}/$name',
        );

    Future<void> reopen() async {
      await repo.close();
      repo = await open();
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('wmm-category-');
      repo = await open();
      bank = await repo.addAccount(const Account('测试卡', 'ebk:8', 100000));
    });

    tearDown(() async {
      await repo.close();
      await dir.delete(recursive: true);
    });

    test('renaming and moving keep stable IDs and follow history, refunds, templates and reports', () async {
      await repo.save(
        Entry(
          id: 'purchase',
          type: CategoryType.expense,
          time: receiptTime,
          offset: 480,
          code: 'CNY',
          total: 2250,
          movements: [Movement(bank, -2250, 2250)],
          items: const [
            Item(
              '鲜牛奶',
              1250,
              2000,
              Ledger.daily,
              Category.dairy,
              id: 'milk-line',
            ),
          ],
        ),
      );
      await repo.saveTemplate(
        EntryTemplate(
          id: 'milk-template',
          name: '牛奶早餐',
          type: CategoryType.expense,
          code: 'CNY',
          book: Ledger.daily,
          category: Category.dairy,
          total: 2250,
          items: const [Item('鲜牛奶', 1250, 2000, Ledger.daily, Category.dairy)],
        ),
      );
      final original = repo.data.entries.singleWhere((e) => e.id == 'purchase');
      final refund = RefundViewModel(repo, 'purchase')
        ..select(original.items.single.id!, true)
        ..setQuantity(original.items.single.id!, '1');
      addTearDown(refund.dispose);
      await refund.save();

      final beforeBalance = repo.data.positions()[bank]!.balance;
      final beforeAmounts = (
        repo.data.entries.singleWhere((e) => e.id == 'purchase').total,
        repo.data.entries
            .singleWhere((e) => e.id == 'purchase')
            .items
            .single
            .price,
        repo.data.entries
            .singleWhere((e) => e.id == 'purchase')
            .items
            .single
            .name,
        repo.data.entries.singleWhere((e) => e.id == 'purchase').offset,
      );
      final oldGroup = repo.data.categories.group(
        repo.data.categories.category(Category.dairy.id)!.groupId!,
      )!;
      final pet = await repo.saveCategoryGroup(
        type: CategoryType.expense,
        label: '宠物生活',
        iconId: 1,
        color: 0x112233,
      );
      final dairy = repo.data.categories.category(Category.dairy.id)!;
      final moved = await repo.saveCategory(
        category: dairy,
        type: CategoryType.expense,
        groupId: pet.id,
        label: '宠物奶制品',
        iconId: dairy.iconId,
        color: dairy.color,
        position: 0,
      );
      expect(moved.id, dairy.id);
      expect(moved.id, isNot('group/${pet.id}'));
      expect(repo.data.categories.group(oldGroup.id)!.label, '食品');
      expect(repo.data.categories.parentOfId(moved.id), '宠物生活');

      final entry = repo.data.entries.singleWhere((e) => e.id == 'purchase');
      expect(entry.items.single.category.id, dairy.id);
      expect(entry.items.single.category.label, '宠物奶制品');
      expect(entry.items.single.category.parent, '宠物生活');
      expect((
        entry.total,
        entry.items.single.price,
        entry.items.single.name,
        entry.offset,
      ), beforeAmounts);
      final savedRefund = repo.data.entries.firstWhere((row) => row.isRefund);
      expect(savedRefund.items.single.category.label, '宠物奶制品');
      expect(savedRefund.items.single.category.parent, '宠物生活');
      expect(repo.data.templates.single.category.label, '宠物奶制品');
      expect(repo.data.templates.single.items.single.category.label, '宠物奶制品');
      expect(repo.data.positions()[bank]!.balance, beforeBalance);

      final report = Report(repo.data.entries, 'CNY');
      final secondary = ChartData.transactions(
        repo.data,
        Metric.secondaryExpense,
        report,
      );
      final primary = ChartData.transactions(
        repo.data,
        Metric.primaryExpense,
        report,
      );
      expect(secondary.groups.keys, contains(dairy.id));
      expect(secondary.groups[dairy.id]!.name, '宠物奶制品');
      expect(secondary.groups[dairy.id]!.amount, 1125);
      expect(primary.groups.keys, contains(pet.id));
      expect(primary.groups[pet.id]!.name, '宠物生活');
      expect(primary.groups[pet.id]!.amount, 1125);

      await reopen();
      expect(repo.data.categories.category(dairy.id)!.label, '宠物奶制品');
      expect(repo.data.categories.parentOfId(dairy.id), '宠物生活');
      expect(
        repo.data.entries
            .firstWhere((e) => e.isRefund)
            .items
            .single
            .category
            .parent,
        '宠物生活',
      );
      expect(repo.data.templates.single.items.single.category.label, '宠物奶制品');
      expect(repo.data.positions()[bank]!.balance, beforeBalance);
    });

    test('hidden category stays readable for history and refunds while blocking new selections', () async {
      await repo.save(
        Entry(
          id: 'purchase',
          type: CategoryType.expense,
          time: receiptTime,
          offset: 480,
          code: 'CNY',
          total: 2250,
          movements: [Movement(bank, -2250, 2250)],
          items: const [
            Item(
              '鲜牛奶',
              1250,
              2000,
              Ledger.daily,
              Category.dairy,
              id: 'milk-line',
            ),
          ],
        ),
      );
      await repo.saveTemplate(
        EntryTemplate(
          id: 'dairy-template',
          name: '乳品',
          type: CategoryType.expense,
          code: 'CNY',
          book: Ledger.daily,
          category: Category.dairy,
          items: const [Item('鲜牛奶', 1250, 2000, Ledger.daily, Category.dairy)],
        ),
      );
      final dairy = repo.data.categories.category(Category.dairy.id)!;
      await repo.setCategoryHidden(dairy, true);
      final hidden = repo.data.categories.category(dairy.id)!;
      expect(hidden.hidden, isTrue);
      expect(repo.data.categories.visible(dairy.id, Ledger.daily.id), isFalse);
      expect(
        repo.data.newCategories(CategoryType.expense, Ledger.daily),
        isNot(contains(dairy)),
      );

      final current = repo.data.entries.singleWhere((e) => e.id == 'purchase');
      expect(current.items.single.category.id, dairy.id);
      expect(current.items.single.category.label, '乳品');
      final balance = repo.data.positions()[bank]!.balance;
      expect(balance, 97750);

      final refund = RefundViewModel(repo, 'purchase')
        ..select(current.items.single.id!, true)
        ..setQuantity(current.items.single.id!, '1');
      addTearDown(refund.dispose);
      expect(refund.canSave, isTrue, reason: refund.validation);
      await refund.save();
      expect(repo.data.entries.where((e) => e.isRefund), hasLength(1));
      expect(repo.data.positions()[bank]!.balance, 98875);

      await repo.save(
        changedEntry(
          repo.data.entries.singleWhere((e) => e.id == 'purchase'),
          version: current.version,
          note: '仅改备注',
        ),
      );
      final edited = repo.data.entries.singleWhere((e) => e.id == 'purchase');
      expect(edited.note, '仅改备注');
      expect(edited.items.single.category.id, dairy.id);
      expect(repo.data.templates.single.category.id, dairy.id);

      final rejected = EntryViewModel(repo);
      addTearDown(rejected.dispose);
      rejected
        ..setAmount('10')
        ..setCategory(dairy);
      expect(rejected.categoryUnavailable, isTrue);
      expect(rejected.canSave, isFalse);
      await expectLater(rejected.save(), throwsFormatException);

      await reopen();
      expect(repo.data.categories.category(dairy.id)!.hidden, isTrue);
      expect(repo.data.templates.single.category.id, dairy.id);
      expect(repo.data.entries, hasLength(2));
      expect(repo.data.positions()[bank]!.balance, 98875);
    });

    test('category group range is stored independently and inherited by new or moved children', () async {
      final group = await repo.saveCategoryGroup(
        type: CategoryType.expense,
        label: '出行专用',
        iconId: 1,
        color: 0,
      );
      final first = await repo.saveCategory(
        type: CategoryType.expense,
        groupId: group.id,
        label: '机票',
        iconId: 1,
        color: 0,
      );
      await repo.setCategoryGroupVisibleIn(group, Ledger.trip, false);
      expect(
        repo.data.categories.groupLedgerVisibility[Ledger.trip.id],
        contains(group.id),
      );
      expect(repo.data.categories.visible(first.id, Ledger.trip.id), isFalse);
      expect(repo.data.categories.visible(first.id, Ledger.daily.id), isTrue);

      final newest = await repo.saveCategory(
        type: CategoryType.expense,
        groupId: group.id,
        label: '火车票',
        iconId: 1,
        color: 0,
      );
      expect(repo.data.categories.visible(newest.id, Ledger.trip.id), isFalse);
      expect(repo.data.categories.visible(newest.id, Ledger.work.id), isTrue);

      final existing = repo.data.categories.category(Category.dairy.id)!;
      final moved = await repo.saveCategory(
        category: existing,
        type: CategoryType.expense,
        groupId: group.id,
        label: existing.label,
        iconId: existing.iconId,
        color: existing.color,
        position: repo.data.categories.categoriesInGroup(group.id).length,
      );
      expect(repo.data.categories.visible(moved.id, Ledger.trip.id), isFalse);
      expect(repo.data.categories.visible(moved.id, Ledger.daily.id), isTrue);
      expect(
        repo.data.categories.ledgerVisibility[Ledger.trip.id] ??
            const <String>{},
        isNot(contains(moved.id)),
      );
      expect(first.id, isNot(newest.id));

      await reopen();
      expect(
        repo.data.categories.groupLedgerVisibility[Ledger.trip.id],
        contains(group.id),
      );
      expect(repo.data.categories.visible(moved.id, Ledger.trip.id), isFalse);
      expect(repo.data.categories.visible(newest.id, Ledger.trip.id), isFalse);
      final fresh = await repo.saveCategory(
        type: CategoryType.expense,
        groupId: group.id,
        label: '租车',
        iconId: 1,
        color: 0,
      );
      expect(repo.data.categories.visible(fresh.id, Ledger.trip.id), isFalse);
      expect(repo.data.categories.visible(fresh.id, Ledger.daily.id), isTrue);
    });

    test('referenced categories refuse deletion while unreferenced ones delete cleanly', () async {
      await repo.save(purchase(bank));
      await repo.saveTemplate(
        EntryTemplate(
          id: 'dairy-template',
          name: '乳品',
          type: CategoryType.expense,
          code: 'CNY',
          book: Ledger.daily,
          category: Category.dairy,
          items: const [Item('鲜牛奶', 1250, 2000, Ledger.daily, Category.dairy)],
        ),
      );
      final dairy = repo.data.categories.category(Category.dairy.id)!;
      final refs = await repo.categoryReferences(dairy.id);
      expect(refs.transactions, 1);
      expect(refs.templates, 1);
      await expectLater(repo.deleteCategory(dairy), throwsFormatException);
      expect(repo.data.categories.category(dairy.id), isNotNull);

      final group = await repo.saveCategoryGroup(
        type: CategoryType.expense,
        label: '临时分类',
        iconId: 1,
        color: 0,
      );
      final unused = await repo.saveCategory(
        type: CategoryType.expense,
        groupId: group.id,
        label: '未引用',
        iconId: 1,
        color: 0,
      );
      expect((await repo.categoryReferences(unused.id)).referenced, isFalse);
      await repo.deleteCategory(unused);
      expect(repo.data.categories.category(unused.id), isNull);
      await repo.deleteCategoryGroup(group);
      expect(repo.data.categories.group(group.id), isNull);
      await reopen();
      expect(repo.data.categories.category(unused.id), isNull);
      expect(repo.data.categories.group(group.id), isNull);
      expect(repo.data.categories.category(dairy.id), isNotNull);
    });

    for (final detailed in [false, true]) {
      test(
        'a ${detailed ? "detailed" : "simple"} hidden template requires choosing an available category',
        () async {
          await repo.saveTemplate(
            EntryTemplate(
              id: 'milk-template',
              name: '鲜牛奶模板',
              type: CategoryType.expense,
              code: 'CNY',
              book: Ledger.daily,
              category: Category.dairy,
              total: 1250,
              items: [
                if (detailed)
                  const Item('鲜牛奶', 1250, 1000, Ledger.daily, Category.dairy),
              ],
            ),
          );
          final dairy = repo.data.categories.category(Category.dairy.id)!;
          await repo.setCategoryHidden(dairy, true);
          final template = repo.data.templates.single;
          final model = EntryViewModel(
            repo,
            template: template,
            initialBook: Ledger.daily,
          );
          addTearDown(model.dispose);
          expect(model.templateCategoryNotice, isNotNull);
          expect(model.canSave, isFalse);
          expect(model.category.id, dairy.id);

          final replacement = repo.data.categories
              .newEntryOptions(CategoryType.expense, Ledger.daily)
              .first;
          model.setCategory(replacement);
          if (detailed) {
            expect(model.canSave, isFalse);
            expect(model.templateCategoryNotice, isNotNull);
            model.setItemCategory(0, replacement);
          }
          expect(
            model.canSave,
            isTrue,
            reason: model.expression ?? '可用分类应允许保存',
          );
          expect(model.category.id, replacement.id);
          expect(model.templateCategoryNotice, isNull);
          await model.save();
          expect(
            repo.data.entries.single.items.single.category.id,
            replacement.id,
          );
          expect(repo.data.entries.single.total, 1250);
        },
      );
    }

    test('switching books retains an explicit unavailable category until it is reselected', () async {
      final dairy = repo.data.categories.category(Category.dairy.id)!;
      await repo.setCategoryVisibleIn(dairy, Ledger.trip, false);
      final draft = EntryViewModel(repo)
        ..setCategory(dairy)
        ..setAmount('12.50')
        ..setBook(Ledger.trip);
      addTearDown(draft.dispose);
      expect(draft.category.id, dairy.id);
      expect(draft.canSave, isFalse);
      expect(draft.categoryNotice, isNotNull);
      final replacement = draft.options.first;
      draft.setCategory(replacement);
      expect(draft.canSave, isTrue);
      expect(draft.categoryNotice, isNull);
      await draft.save();
      expect(repo.data.entries.single.items.single.ledger, Ledger.trip);
      expect(repo.data.entries.single.items.single.category.id, replacement.id);
    });

    test(
      'historical categories remain editable when every category is hidden',
      () async {
        final create = EntryViewModel(repo)
          ..setCategory(repo.data.categories.category(Category.dairy.id)!)
          ..setAmount('12.50');
        addTearDown(create.dispose);
        await create.save();
        for (final group
            in repo.data.categories.groupsFor(CategoryType.expense).toList()) {
          await repo.setCategoryGroupHidden(group, true);
        }
        final original = repo.data.entries.single;
        final edit = EntryViewModel(repo, original: original)..setNote('补充说明');
        addTearDown(edit.dispose);
        expect(edit.hasSelectableCategory, isFalse);
        expect(edit.canSave, isTrue);
        await edit.save();
        expect(repo.data.entries.single.note, '补充说明');
        expect(
          repo.data.entries.single.items.single.category.id,
          Category.dairy.id,
        );
        expect(repo.data.entries.single.total, 1250);
        final fresh = EntryViewModel(repo)..setAmount('1');
        addTearDown(fresh.dispose);
        expect(fresh.canSave, isFalse);
      },
    );
  });

  group('migrations', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('wmm-category-migration-');
    });

    tearDown(() async {
      await dir.delete(recursive: true);
    });

    for (final version in [1, 2, 3, 4, 5]) {
      test(
        'v$version database upgrades to current schema and retains legacy categories',
        () async {
          final path = '${dir.path}/v$version.db';
          final db = await databaseFactoryFfi.openDatabase(
            path,
            options: OpenDatabaseOptions(
              version: version,
              onCreate: createSchema,
            ),
          );
          await db.insert('accounts', {
            'id': 'old-card',
            'name': '旧卡',
            'type': 'ebk:8',
            'group_name': '',
            'currency': 'CNY',
            'opening': 10000,
            'color': 0,
          });
          await db.insert('categories', {
            'id': 'legacy-local',
            'parent': '旧分类',
            'label': '旧牛奶',
            'kind': 'product',
            'color': 7,
            'icon': 30,
          });
          await db.insert('transactions', {
            'id': 'old-tx',
            'version': 1,
            'type': 'expense',
            'occurred': DateTime.utc(2025, 1, 1).millisecondsSinceEpoch,
            'offset_minutes': 480,
            'currency': 'CNY',
            'total': 2250,
            'title': '旧交易',
            'note': '',
          });
          await db.insert('account_movement', {
            'id': 'old-pay',
            'tx': 'old-tx',
            'position': 0,
            'account': 'old-card',
            'amount': -2250,
            'settled': 2250,
          });
          await db.insert('line_item', {
            'id': 'old-line',
            'tx': 'old-tx',
            'position': 0,
            'ledger': Ledger.daily.id,
            'category': 'legacy-local',
            'name': '旧牛奶',
            'price': 1250,
            'quantity': 2000,
            'actual': 2250,
          });
          await db.close();

          final upgraded = await MoneyRepository.open(
            factory: databaseFactoryFfi,
            path: path,
          );
          try {
            expect(upgraded.data.entries.single.id, 'old-tx');
            expect(upgraded.data.entries.single.items.single.id, 'old-line');
            expect(
              upgraded.data.entries.single.items.single.category.id,
              'legacy-local',
            );
            expect(
              upgraded.data.entryCategories.map((c) => c.id),
              contains('legacy-local'),
            );
            expect(
              upgraded.data.categories.category(Category.dairy.id),
              isNotNull,
            );
            final raw = await databaseFactoryFfi.openDatabase(path);
            final tables = await raw.query(
              'sqlite_master',
              where: "type='table'",
            );
            expect(
              tables.map((r) => r['name']),
              containsAll([
                'category_groups',
                'category_ledger_visibility',
                'category_group_ledger_visibility',
                'recurring_rule',
              ]),
            );
            await raw.close();
          } finally {
            await upgraded.close();
          }
        },
      );
    }
  });

  group('category backups', () {
    late Directory dir;
    late MoneyRepository repo;

    Future<MoneyRepository> open([String name = 'money.db']) =>
        MoneyRepository.open(
          factory: databaseFactoryFfi,
          path: '${dir.path}/$name',
        );

    Future<OpenBackup> backup() async {
      final saved = await repo.createBackup();
      final opened = await repo.openBackup(saved.path);
      addTearDown(opened.dispose);
      return opened;
    }

    Future<RestorePlan> preview(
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
      dir = await Directory.systemTemp.createTemp('wmm-category-backup-');
      repo = await open();
      await repo.addAccount(const Account('测试卡', 'ebk:8', 100000));
    });

    tearDown(() async {
      await repo.close();
      await dir.delete(recursive: true);
    });

    test('schema 5 backup keeps deleted presets deleted, restores local categories and ignores v6-only groups', () async {
      final localGroup = await repo.saveCategoryGroup(
        type: CategoryType.expense,
        label: '自定义组',
        iconId: 1,
        color: 0,
      );
      final local = await repo.saveCategory(
        type: CategoryType.expense,
        groupId: localGroup.id,
        label: '自定义项',
        iconId: 1,
        color: 0,
      );
      await repo.setCategoryGroupVisibleIn(localGroup, Ledger.work, false);
      await repo.deleteCategory(
        repo.data.categories.category(Category.bakery.id)!,
      );
      expect(repo.data.categories.category(Category.bakery.id), isNull);

      final current = await backup();
      final json = jsonDecode(
        jsonEncode(current.snapshot.toJson()),
      ) as Map<String, dynamic>;
      final tables = Map<String, dynamic>.from(json['tables'] as Map);
      for (final table in [
        'category_groups',
        'category_ledger_visibility',
        'category_group_ledger_visibility',
        'recurring_rule',
        'recurring_occurrence',
      ]) {
        tables.remove(table);
      }
      tables['categories'] = [
        for (final raw in tables['categories'] as List)
          {
            'rowid': raw['rowid'],
            'id': raw['id'],
            'parent': raw['parent'],
            'label': raw['label'],
            'kind': raw['kind'],
            'color': raw['color'],
            'icon': raw['icon'],
          },
      ];
      for (final row in tables['accounts'] as List) {
        for (final field in [
          'hidden',
          'include_in_assets',
          'position',
          'version',
        ]) {
          (row as Map).remove(field);
        }
      }
      for (final row in tables['ledgers'] as List) {
        for (final field in ['hidden', 'position', 'version']) {
          (row as Map).remove(field);
        }
      }
      final v5 = BackupSnapshot.fromJson({'schema': 5, 'tables': tables});
      expect(
        v5.rows('categories').any((r) => r['id'] == Category.bakery.id),
        isFalse,
      );
      expect(v5.rows('categories').any((r) => r['id'] == local.id), isTrue);
      expect(
        v5.rows('categories').any((r) => r['id'] == Category.dairy.id),
        isTrue,
      );

      final opened = await _openArchive(
        repo,
        v5,
        '${dir.path}/normalized.wmmbackup',
      );
      addTearDown(opened.dispose);
      final fresh = await open('restored.db');
      try {
        final plan = await fresh.previewRestore(opened);
        expect(plan.error, isNull);
        await fresh.restoreBackup(plan);
        await plan.dispose();
        expect(fresh.data.categories.category(Category.bakery.id), isNull);
        expect(fresh.data.categories.category(local.id), isNotNull);
        expect(fresh.data.categories.parentOfId(local.id), '自定义组');
        expect(fresh.data.categories.groupLedgerVisibility, isEmpty);
      } finally {
        await fresh.close();
      }
    });

    test('schema 7 backup round trip includes unreferenced custom categories and group visibility', () async {
      final group = await repo.saveCategoryGroup(
        type: CategoryType.expense,
        label: '未使用组',
        iconId: 1,
        color: 9,
      );
      final child = await repo.saveCategory(
        type: CategoryType.expense,
        groupId: group.id,
        label: '未使用项',
        iconId: 1,
        color: 9,
        hidden: true,
      );
      await repo.setCategoryGroupVisibleIn(group, Ledger.daily, false);
      final source = await backup();
      final fresh = await open('restored.db');
      try {
        final plan = await fresh.previewRestore(source);
        expect(plan.error, isNull);
        await fresh.restoreBackup(plan);
        await plan.dispose();
        expect(fresh.data.categories.group(group.id)?.label, '未使用组');
        expect(fresh.data.categories.category(child.id)?.hidden, isTrue);
        expect(
          fresh.data.categories.groupLedgerVisibility[Ledger.daily.id],
          contains(group.id),
        );
        expect(
          fresh.data.categories.visible(child.id, Ledger.daily.id),
          isFalse,
        );
      } finally {
        await fresh.close();
      }
    });

    test('merge handles an edited category catalog as one conflict and honors backup choice', () async {
      final original = await backup();
      final dairy = repo.data.categories.category(Category.dairy.id)!;
      await repo.saveCategory(
        category: dairy,
        type: CategoryType.expense,
        groupId: dairy.groupId!,
        label: '本地改名的乳品',
        iconId: dairy.iconId,
        color: dairy.color,
      );
      final plan = await preview(original, mode: RestoreMode.merge);
      expect(plan.error, isNull);
      expect(
        plan.conflicts.where((c) => c.id == 'category_catalog:all'),
        hasLength(1),
      );
      expect(plan.conflicts.single.title, contains('分类'));
      await repo.restoreBackup(plan);
      await plan.dispose();
      expect(
        repo.data.categories.category(Category.dairy.id)!.label,
        '本地改名的乳品',
      );
      final chosen = await preview(
        original,
        mode: RestoreMode.merge,
        choices: const {'category_catalog:all': RestoreChoice.backup},
      );
      expect(chosen.error, isNull);
      await repo.restoreBackup(chosen);
      await chosen.dispose();
      expect(repo.data.categories.category(Category.dairy.id)!.label, '乳品');
      expect(repo.data.categories.category(Category.bakery.id), isNotNull);
    });
  });
}

Future<OpenBackup> _openArchive(
  MoneyRepository repo,
  BackupSnapshot snapshot,
  String path,
) async {
  final work = await Directory.systemTemp.createTemp('wmm-category-archive-');
  try {
    await File('${work.path}/data.json')
        .writeAsString(jsonEncode(snapshot.toJson()), flush: true);
    await BackupArchive.write(work.path, path, DateTime.utc(2026, 1, 1));
  } finally {
    await work.delete(recursive: true);
  }
  return repo.openBackup(path);
}
