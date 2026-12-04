import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';

import '../support/test_ledger.dart';

/// Creates a ledger file with a small tag fixture and one related transaction.
Future<
  ({
    TestLedger ledger,
    int work,
    int scene,
    int trip,
    int privateTag,
    int meetup,
    int transactionId,
  })
>
_setupLedger(File file) async {
  final ledger = await openTestLedger(executor: fileExecutor(file));
  final opening = ledger.store.timeService.startOfDay(
    date: DateTime.utc(2026, 6, 1),
    timezoneId: 'Asia/Shanghai',
  );
  final accountId = await ledger.store.accounts.createAccount(
    AccountDraft(
      name: '现金',
      type: AccountType.cash,
      currencyCode: 'CNY',
      groupId: null,
      builtinIconKey: null,
      creditLimitMinor: null,
      statementDay: null,
      initialBalanceMinor: 100000,
      openingBalanceTime: opening,
    ),
  );
  final categoryId = await ledger.store.categories.createCategory(
    const CategoryDraft(
      kind: TransactionKind.expense,
      parentId: null,
      name: '餐饮',
      colorRgb: 0xFF6B22,
      builtinIconKey: 'food',
    ),
  );
  final work = await ledger.store.tags.createGroup(
    const TagGroupDraft(name: '工作'),
  );
  final scene = await ledger.store.tags.createGroup(
    const TagGroupDraft(name: '场景'),
  );
  final trip = await ledger.store.tags.createTag(
    TagDraft(groupId: work, name: '出差'),
  );
  final privateTag = await ledger.store.tags.createTag(
    TagDraft(groupId: work, name: '私人'),
  );
  final meetup = await ledger.store.tags.createTag(
    TagDraft(groupId: scene, name: '聚会'),
  );
  final transactionId = await ledger.store.transactions.createTransaction(
    TransactionInput(
      kind: TransactionKind.expense,
      sourceAccountId: accountId,
      destinationAccountId: null,
      amountMinor: 1000,
      destinationAmountMinor: null,
      categoryId: categoryId,
      occurredAt: opening,
      note: '带标签',
      isOpeningBalance: false,
      tagIds: const <int>{},
    ),
  );
  await ledger.database.customStatement(
    'INSERT INTO transaction_tags (transaction_id, tag_id) VALUES (?, ?)',
    <Object?>[transactionId, trip],
  );
  return (
    ledger: ledger,
    work: work,
    scene: scene,
    trip: trip,
    privateTag: privateTag,
    meetup: meetup,
    transactionId: transactionId,
  );
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wmm_tag_manage');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  File databaseFile(String name) => File(p.join(tempDir.path, '$name.sqlite'));

  test(
    'moving a tag keeps its identity, links and appends to the group',
    () async {
      final file = databaseFile('move');
      final setup = await _setupLedger(file);
      addTearDown(setup.ledger.close);

      await setup.ledger.store.tags.updateTag(
        setup.trip,
        TagUpdate(groupId: setup.scene, name: '出差'),
      );

      final moved = await setup.ledger.store.tags.findTag(setup.trip);
      expect(moved?.id, setup.trip);
      expect(moved?.groupId, setup.scene);
      expect(moved?.groupName, '场景');
      expect(moved?.sortOrder, 1);
      expect(
        (await setup.ledger.store.tags.loadGroups()).map(
          (summary) => summary.tagCount,
        ),
        <int>[1, 2],
      );
      final linkCount = await setup.ledger.database
          .customSelect(
            'SELECT COUNT(*) AS c FROM transaction_tags '
            'WHERE transaction_id = ? AND tag_id = ?',
            variables: <Variable<int>>[
              Variable<int>(setup.transactionId),
              Variable<int>(setup.trip),
            ],
          )
          .getSingle();
      expect(linkCount.read<int>('c'), 1);

      final sceneTags = await setup.ledger.store.tags.loadTags(
        groupId: setup.scene,
      );
      expect(sceneTags.map((tag) => tag.id), <int>[setup.meetup, setup.trip]);
    },
  );

  test(
    'group and tag orders persist across reopen and stay independent',
    () async {
      final file = databaseFile('reorder');
      final setup = await _setupLedger(file);

      await setup.ledger.store.tags.reorderGroups(<int>[
        setup.scene,
        setup.work,
      ]);
      await setup.ledger.store.tags.reorderTags(setup.work, <int>[
        setup.privateTag,
        setup.trip,
      ]);
      await setup.ledger.store.tags.setTagHidden(setup.privateTag, true);
      await setup.ledger.close();

      final reopened = await openTestLedger(executor: fileExecutor(file));
      final groups = await reopened.store.tags.loadGroups();
      expect(groups.map((summary) => summary.group.id), <int>[
        setup.scene,
        setup.work,
      ]);
      final workTags = await reopened.store.tags.loadTags(groupId: setup.work);
      expect(workTags.map((tag) => tag.id), <int>[
        setup.privateTag,
        setup.trip,
      ]);
      expect(workTags.first.hidden, isTrue);
      final sceneTags = await reopened.store.tags.loadTags(
        groupId: setup.scene,
      );
      expect(sceneTags.map((tag) => tag.id), <int>[setup.meetup]);
      await reopened.close();
    },
  );

  test('a failed tag reorder keeps the stored order', () async {
    final file = databaseFile('reorder_failure');
    final setup = await _setupLedger(file);
    addTearDown(setup.ledger.close);

    await setup.ledger.database.customStatement(
      'CREATE TRIGGER fail_tag_order BEFORE UPDATE OF sort_order ON tags '
      "WHEN NEW.sort_order = 1 BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );
    await expectLater(
      setup.ledger.store.tags.reorderTags(setup.work, <int>[
        setup.privateTag,
        setup.trip,
      ]),
      throwsA(anything),
    );
    final tags = await setup.ledger.store.tags.loadTags(groupId: setup.work);
    expect(tags.map((tag) => tag.id), <int>[setup.trip, setup.privateTag]);
    expect(tags.map((tag) => tag.sortOrder), <int>[0, 1]);
  });

  test('reordering requires the complete current scope', () async {
    final file = databaseFile('reorder_scope');
    final setup = await _setupLedger(file);
    addTearDown(setup.ledger.close);

    await expectLater(
      setup.ledger.store.tags.reorderTags(setup.work, <int>[setup.trip]),
      throwsA(isA<LedgerFailure>()),
    );
    await expectLater(
      setup.ledger.store.tags.reorderGroups(<int>[setup.work, setup.work]),
      throwsA(isA<LedgerFailure>()),
    );
  });

  test('batch creation trims names and appends in input order', () async {
    final file = databaseFile('batch');
    final setup = await _setupLedger(file);
    addTearDown(setup.ledger.close);

    final ids = await setup.ledger.store.tags.createTags(setup.scene, <String>[
      ' 甲 ',
      '乙',
    ]);
    expect(ids, hasLength(2));
    final tags = await setup.ledger.store.tags.loadTags(groupId: setup.scene);
    expect(tags.map((tag) => tag.id), <int>[setup.meetup, ...ids]);
    expect(tags.map((tag) => tag.name), <String>['聚会', '甲', '乙']);
    expect(tags.map((tag) => tag.sortOrder), <int>[0, 1, 2]);
  });

  test('batch creation reports every invalid row and saves nothing', () async {
    final file = databaseFile('batch_errors');
    final setup = await _setupLedger(file);
    addTearDown(setup.ledger.close);

    final hidden = await setup.ledger.store.tags.createTag(
      TagDraft(groupId: setup.work, name: '报销'),
    );
    await setup.ledger.store.tags.setTagHidden(hidden, true);
    final before = await setup.ledger.store.tags.loadTags();

    LedgerFailure? failure;
    try {
      await setup.ledger.store.tags.createTags(setup.scene, <String>[
        '  ',
        '甲',
        ' 甲 ',
        '报销',
      ]);
    } on LedgerFailure catch (error) {
      failure = error;
    }
    expect(failure, isNotNull);
    expect(failure!.kind, LedgerFailureKind.validation);
    expect(
      failure.fieldErrors.keys,
      containsAll(<String>['names[0]', 'names[2]', 'names[3]']),
    );
    expect(failure.fieldErrors['names[0]'], contains('不能为空'));
    expect(failure.fieldErrors['names[2]'], contains('重复'));
    expect(failure.fieldErrors['names[3]'], contains('同名'));
    expect(await setup.ledger.store.tags.loadTags(), hasLength(before.length));

    final ids = await setup.ledger.store.tags.createTags(setup.scene, <String>[
      '甲',
      '丙',
    ]);
    expect(ids, hasLength(2));
    expect(
      (await setup.ledger.store.tags.loadTags(groupId: setup.scene))
          .map((tag) => tag.name),
      <String>['聚会', '甲', '丙'],
    );
  });

  test('a failing batch insert rolls back every new tag', () async {
    final file = databaseFile('batch_failure');
    final setup = await _setupLedger(file);
    addTearDown(setup.ledger.close);

    await setup.ledger.database.customStatement(
      'CREATE TRIGGER fail_batch_tag BEFORE INSERT ON tags '
      "WHEN NEW.name = '乙' BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );
    await expectLater(
      setup.ledger.store.tags.createTags(setup.scene, <String>['甲', '乙']),
      throwsA(anything),
    );
    final sceneTags = await setup.ledger.store.tags.loadTags(
      groupId: setup.scene,
    );
    expect(sceneTags.map((tag) => tag.name), <String>['聚会']);
  });

  test('a group containing only hidden tags cannot be deleted', () async {
    final file = databaseFile('group_block');
    final setup = await _setupLedger(file);
    addTearDown(setup.ledger.close);

    await setup.ledger.store.tags.setTagHidden(setup.trip, true);
    final dependencies = await setup.ledger.store.tags.groupDependencies(
      setup.work,
    );
    expect(dependencies.tagIds, <int>[setup.trip, setup.privateTag]);

    await expectLater(
      setup.ledger.store.tags.deleteGroup(setup.work),
      throwsA(
        isA<LedgerFailure>()
            .having(
              (failure) => failure.kind,
              'kind',
              LedgerFailureKind.referenceInUse,
            )
            .having(
              (failure) => failure.blockingItems,
              'blockingItems',
              contains(contains('出差')),
            ),
      ),
    );
    expect(await setup.ledger.store.tags.findGroup(setup.work), isNotNull);
    expect(await setup.ledger.store.tags.findTag(setup.trip), isNotNull);

    // Moving the last tags out makes the group deletable.
    await setup.ledger.store.tags.updateTag(
      setup.trip,
      TagUpdate(groupId: setup.scene, name: '出差'),
    );
    await setup.ledger.store.tags.updateTag(
      setup.privateTag,
      TagUpdate(groupId: setup.scene, name: '私人'),
    );
    await setup.ledger.store.tags.deleteGroup(setup.work);
    expect(await setup.ledger.store.tags.findGroup(setup.work), isNull);
  });

  test(
    'all four transaction kinds block tag deletion with sample ids',
    () async {
      final file = databaseFile('tag_block');
      final setup = await _setupLedger(file);
      addTearDown(setup.ledger.close);
      final store = setup.ledger.store;

      final accounts = await store.accounts.loadAccounts();
      final accountId = accounts.first.id;
      final secondAccountId = await store.accounts.createAccount(
        AccountDraft(
          name: '储蓄',
          type: AccountType.savings,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final incomeCategory = await store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.income,
          parentId: null,
          name: '工资',
          colorRgb: 0x4CD964,
          builtinIconKey: null,
        ),
      );
      final transferCategory = await store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.transfer,
          parentId: null,
          name: '转账',
          colorRgb: 0x2196F3,
          builtinIconKey: null,
        ),
      );
      final expenseCategory = await store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '工资外',
          colorRgb: 0x999999,
          builtinIconKey: null,
        ),
      );
      final occurred = store.timeService.deviceNow();
      final incomeId = await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.income,
          sourceAccountId: accountId,
          destinationAccountId: null,
          amountMinor: 5000,
          destinationAmountMinor: null,
          categoryId: incomeCategory,
          occurredAt: occurred,
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final transferId = await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: accountId,
          destinationAccountId: secondAccountId,
          amountMinor: 1000,
          destinationAmountMinor: null,
          categoryId: transferCategory,
          occurredAt: occurred,
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final adjustmentPreview = await store.transactions.previewAdjustment(
        accountId: accountId,
        occurredAt: occurred,
        targetBalance: BigInt.zero,
      );
      final adjusted = await store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: accountId,
          occurredAt: occurred,
          targetBalance: BigInt.zero,
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: adjustmentPreview.storableDifference,
          note: '调整',
          tagIds: const <int>{},
        ),
      );
      for (final transactionId in <int>[
        setup.transactionId,
        incomeId,
        transferId,
        adjusted.transactionId!,
      ]) {
        await setup.ledger.database.customStatement(
          'INSERT OR IGNORE INTO transaction_tags (transaction_id, tag_id) '
          'VALUES (?, ?)',
          <Object?>[transactionId, setup.trip],
        );
      }
      // A surviving transaction keeps an unrelated tag association so the
      // deletion can be shown to remove only the targeted tag links.
      final survivorId = await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: accountId,
          destinationAccountId: null,
          amountMinor: 300,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: occurred,
          note: '保留',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      await setup.ledger.database.customStatement(
        'INSERT INTO transaction_tags (transaction_id, tag_id) VALUES (?, ?)',
        <Object?>[survivorId, setup.privateTag],
      );

      final dependencies = await store.tags.tagDependencies(setup.trip);
      expect(dependencies.transactionCount, 4);
      expect(dependencies.transactionIds, hasLength(4));
      await expectLater(
        store.tags.deleteTag(setup.trip),
        throwsA(
          isA<LedgerFailure>()
              .having(
                (failure) => failure.kind,
                'kind',
                LedgerFailureKind.referenceInUse,
              )
              .having(
                (failure) => failure.blockingItems,
                'blockingItems',
                isNotEmpty,
              ),
        ),
      );
      expect(await store.tags.findTag(setup.trip), isNotNull);

      // Deleting the referencing transactions clears the links.
      for (final transactionId in <int>[
        setup.transactionId,
        incomeId,
        transferId,
        adjusted.transactionId!,
      ]) {
        await store.transactions.deleteTransaction(transactionId);
      }
      await expectLater(store.tags.deleteTag(setup.trip), completes);
      expect(await store.tags.findTag(setup.trip), isNull);
      final remaining = await setup.ledger.database
          .customSelect('SELECT transaction_id, tag_id FROM transaction_tags')
          .get();
      expect(remaining, hasLength(1));
      expect(remaining.single.read<int>('transaction_id'), survivorId);
      expect(remaining.single.read<int>('tag_id'), setup.privateTag);
      expect(await store.tags.findTag(setup.privateTag), isNotNull);
    },
  );

  test(
    'a new reference added after the preview still blocks deletion',
    () async {
      final file = databaseFile('tag_preview');
      final setup = await _setupLedger(file);
      addTearDown(setup.ledger.close);
      final store = setup.ledger.store;

      // The preview sees no references for the unused tag.
      final preview = await store.tags.tagDependencies(setup.privateTag);
      expect(preview.transactionCount, 0);

      // Another transaction starts referencing it before the delete commits.
      await setup.ledger.database.customStatement(
        'INSERT INTO transaction_tags (transaction_id, tag_id) VALUES (?, ?)',
        <Object?>[setup.transactionId, setup.privateTag],
      );
      await expectLater(
        store.tags.deleteTag(setup.privateTag),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await store.tags.findTag(setup.privateTag), isNotNull);
      expect(
        (await store.tags.tagDependencies(setup.privateTag)).transactionCount,
        1,
      );

      // Clearing the new reference makes both cleanliness steps possible.
      await setup.ledger.database.customStatement(
        'DELETE FROM transaction_tags WHERE tag_id = ?',
        <Object?>[setup.privateTag],
      );
      await store.tags.deleteTag(setup.privateTag);
      expect(await store.tags.findTag(setup.privateTag), isNull);
      expect(await store.tags.findTag(setup.trip), isNotNull);
    },
  );
}
