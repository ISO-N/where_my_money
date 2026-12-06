import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';

import '../support/fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cnyAccount;
  late int usdAccount;
  late int expenseCategory;
  late int transferCategory;

  setUp(() async {
    ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    cnyAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '人民币',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    usdAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '美元',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: null,
      ),
    );
  });

  tearDown(() => ledger.close());

  Future<int> group(String name) async {
    final existing = (await ledger.store.tags.loadGroups())
        .where((summary) => summary.group.name == name)
        .firstOrNull;
    return existing?.group.id ??
        ledger.store.tags.createGroup(TagGroupDraft(name: name));
  }

  Future<int> tag(String groupName, String name) async {
    final groupId = await group(groupName);
    return ledger.store.tags.createTag(TagDraft(groupId: groupId, name: name));
  }

  Future<Set<int>> linkedTagIds(int transactionId) async {
    final rows = await ledger.database
        .customSelect(
          'SELECT tag_id FROM transaction_tags WHERE transaction_id = ?',
          variables: <Variable<int>>[Variable<int>(transactionId)],
        )
        .get();
    return <int>{for (final row in rows) row.read<int>('tag_id')};
  }

  Future<int> ledgerRevision(int accountId) async {
    final row = await ledger.database
        .customSelect(
          'SELECT ledger_revision FROM accounts WHERE id = ?',
          variables: <Variable<int>>[Variable<int>(accountId)],
        )
        .getSingle();
    return row.read<int>('ledger_revision');
  }

  Future<int> transactionCount() async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    return row.read<int>('c');
  }

  Future<int> createExpense({
    Set<int> tagIds = const <int>{},
    String note = '',
    int amountMinor = 1000,
    int? sourceAccountId,
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: sourceAccountId ?? cnyAccount,
        destinationAccountId: null,
        amountMinor: amountMinor,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime(2026, 6, 2, 10),
          timezoneId: 'Asia/Shanghai',
        ),
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  test('copyWith replaces tags only when asked to', () {
    final input = TransactionInput(
      kind: TransactionKind.expense,
      sourceAccountId: 1,
      destinationAccountId: null,
      amountMinor: 100,
      destinationAmountMinor: null,
      categoryId: 1,
      occurredAt: testTime(),
      note: '',
      isOpeningBalance: false,
      tagIds: const <int>{3},
    );
    expect(input.copyWith(note: 'x').tagIds, <int>{3});
    expect(input.copyWith(tagIds: const <int>{4}).tagIds, <int>{4});
    expect(input.copyWith(tagIds: const <int>{}).tagIds, isEmpty);
  });

  test('creates and edits a transaction with a final tag set', () async {
    final trip = await tag('工作', '出差');
    final report = await tag('场景', '报销');

    final id = await createExpense(tagIds: <int>{trip, report});
    expect(await linkedTagIds(id), <int>{trip, report});
    final item = await ledger.store.transactions.findTransaction(id);
    expect(item?.tags.map((tag) => tag.id), <int>[trip, report]);
    expect(item?.tags.map((tag) => tag.groupName), <String>['工作', '场景']);

    // Editing only the note keeps the explicit final set untouched.
    await ledger.store.transactions.updateTransaction(
      id,
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: item!.record.occurredAt,
        note: '只改备注',
        isOpeningBalance: false,
        tagIds: item.tags.map((tag) => tag.id).toSet(),
      ),
    );
    expect(await linkedTagIds(id), <int>{trip, report});

    await ledger.store.transactions.updateTransaction(
      id,
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: item.record.occurredAt,
        note: '只改备注',
        isOpeningBalance: false,
        tagIds: <int>{report},
      ),
    );
    expect(await linkedTagIds(id), <int>{report});

    await ledger.store.transactions.updateTransaction(
      id,
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: item.record.occurredAt,
        note: '只改备注',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    expect(await linkedTagIds(id), isEmpty);
    final reloaded = await ledger.store.transactions.findTransaction(id);
    expect(reloaded?.record.note, '只改备注');
    expect(reloaded?.tags, isEmpty);
  });

  test('duplicate selections collapse and ten tags are accepted', () async {
    final tags = <int>[
      for (var index = 0; index < 10; index++) await tag('工作', '标签$index'),
    ];
    final id = await createExpense(tagIds: <int>{tags[0], tags[0], ...tags});
    expect(await linkedTagIds(id), tags.toSet());
    expect(
      (await ledger.store.transactions.findTransaction(id))!.tags,
      hasLength(10),
    );

    final extra = await tag('工作', '标签10');
    final before = await transactionCount();
    final revisionBefore = await ledgerRevision(cnyAccount);
    await expectLater(
      createExpense(tagIds: <int>{...tags, extra}),
      throwsA(
        isA<LedgerFailure>()
            .having(
              (failure) => failure.kind,
              'kind',
              LedgerFailureKind.validation,
            )
            .having(
              (failure) => failure.fieldErrors['tagIds'],
              'fieldErrors[tagIds]',
              contains('10'),
            ),
      ),
    );
    expect(await transactionCount(), before);
    expect(await ledgerRevision(cnyAccount), revisionBefore);
  });

  test('saved hidden tags count toward the limit and may be kept', () async {
    final tags = <int>[
      for (var index = 0; index < 10; index++) await tag('工作', '标签$index'),
    ];
    final id = await createExpense(tagIds: tags.toSet());
    final item = await ledger.store.transactions.findTransaction(id);
    await ledger.store.tags.setTagHidden(tags.first, true);
    final extra = await tag('工作', '新标签');

    await expectLater(
      ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: cnyAccount,
          destinationAccountId: null,
          amountMinor: 1000,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: item!.record.occurredAt,
          note: '',
          isOpeningBalance: false,
          tagIds: <int>{...tags, extra},
        ),
      ),
      throwsA(isA<LedgerFailure>()),
    );

    // Keeping the hidden tag and replacing one available tag is accepted.
    await ledger.store.transactions.updateTransaction(
      id,
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: item.record.occurredAt,
        note: '',
        isOpeningBalance: false,
        tagIds: <int>{...tags.skip(1), extra},
      ),
    );
    final updated = (await ledger.store.transactions.findTransaction(id))!;
    expect(updated.tags, hasLength(10));
    expect(
      updated.tags.any((tag) => tag.id == tags.first && tag.hidden),
      isFalse,
    );
  });

  test('new hidden or deleted tags cannot be added', () async {
    final available = await tag('工作', '可用');
    final hidden = await tag('工作', '已隐藏');
    final removed = await tag('工作', '已删除');
    await ledger.store.tags.setTagHidden(hidden, true);
    await ledger.store.tags.deleteTag(removed);

    await expectLater(
      createExpense(tagIds: <int>{available, hidden}),
      throwsA(
        isA<LedgerFailure>().having(
          (failure) => failure.fieldErrors['tagIds'],
          'fieldErrors[tagIds]',
          contains('已隐藏'),
        ),
      ),
    );
    await expectLater(
      createExpense(tagIds: <int>{removed}),
      throwsA(isA<LedgerFailure>()),
    );
    expect(await transactionCount(), 0);
  });

  test('a failing tag link rolls the whole write back', () async {
    final keep = await tag('工作', '保留');
    final fail = await tag('工作', '失败');
    final id = await createExpense(tagIds: <int>{keep});
    final revisionBefore = await ledgerRevision(cnyAccount);
    final item = await ledger.store.transactions.findTransaction(id);

    await ledger.database.customStatement(
      'CREATE TRIGGER fail_tag_link BEFORE INSERT ON transaction_tags '
      "WHEN NEW.tag_id = $fail BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );
    await expectLater(
      ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: cnyAccount,
          destinationAccountId: null,
          amountMinor: 500,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: item!.record.occurredAt,
          note: '不应保存',
          isOpeningBalance: false,
          tagIds: <int>{keep, fail},
        ),
      ),
      throwsA(anything),
    );
    final unchanged = await ledger.store.transactions.findTransaction(id);
    expect(unchanged?.record.amountMinor, 1000);
    expect(unchanged?.record.note, '');
    expect(await linkedTagIds(id), <int>{keep});
    expect(await ledgerRevision(cnyAccount), revisionBefore);

    // Creating a new transaction with the failing tag leaves no row behind.
    final countBefore = await transactionCount();
    await expectLater(
      createExpense(tagIds: <int>{fail}, note: '新流水'),
      throwsA(anything),
    );
    expect(await transactionCount(), countBefore);
  });

  test(
    'a cross currency transfer keeps tags from either account and deletes',
    () async {
      final trip = await tag('工作', '出差');
      final transferId = await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          destinationAccountId: usdAccount,
          amountMinor: 10000,
          destinationAmountMinor: 1400,
          categoryId: transferCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime(2026, 6, 2, 10),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '换汇',
          isOpeningBalance: false,
          tagIds: <int>{trip},
        ),
      );
      for (final accountId in <int>[cnyAccount, usdAccount]) {
        final page = await ledger.store.transactions.loadPage(
          filter: TransactionFilter(accountIds: <int>{accountId}),
        );
        expect(page.items, hasLength(1));
        expect(page.items.single.record.id, transferId);
        expect(page.items.single.tags.single.name, '出差');
      }

      await ledger.store.transactions.deleteTransaction(transferId);
      expect(
        await ledger.store.transactions.accountBalance(cnyAccount),
        BigInt.zero,
      );
      expect(
        await ledger.store.transactions.accountBalance(usdAccount),
        BigInt.zero,
      );
      expect(await ledger.store.tags.findTag(trip), isNotNull);
      expect(await linkedTagIds(transferId), isEmpty);
    },
  );

  test('manual adjustments carry tags and keep their difference', () async {
    final trip = await tag('工作', '出差');
    final item = await ledger.store.transactions
        .previewAdjustment(
          accountId: cnyAccount,
          occurredAt: ledger.store.timeService.deviceNow(),
          targetBalance: BigInt.from(-2000),
        )
        .then((preview) {
          return ledger.store.transactions.saveAdjustment(
            AdjustmentDraft(
              transactionId: null,
              accountId: cnyAccount,
              occurredAt: ledger.store.timeService.deviceNow(),
              targetBalance: BigInt.from(-2000),
              fixedDifferenceMinor: null,
              confirmedDifferenceMinor: preview.storableDifference,
              note: '调整',
              tagIds: <int>{trip},
            ),
          );
        });
    expect(item.needsConfirmation, isFalse);
    final adjustmentId = item.transactionId!;
    final saved = await ledger.store.transactions.findTransaction(adjustmentId);
    expect(saved?.record.kind, TransactionKind.adjustment);
    expect(saved?.record.categoryId, isNull);
    expect(saved?.record.amountMinor, -2000);
    expect(saved?.tags.single.id, trip);

    // Only changing tags keeps the recorded difference and adds another tag.
    final other = await tag('场景', '私人');
    await expectLater(
      ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: adjustmentId,
          accountId: cnyAccount,
          occurredAt: saved!.record.occurredAt,
          targetBalance: null,
          fixedDifferenceMinor: saved.record.amountMinor,
          confirmedDifferenceMinor: null,
          note: '标签调整',
          tagIds: <int>{other},
        ),
      ),
      completes,
    );
    final edited = await ledger.store.transactions.findTransaction(
      adjustmentId,
    );
    expect(edited?.record.amountMinor, -2000);
    expect(edited?.record.note, '标签调整');
    expect(edited?.tags.single.id, other);
  });

  test(
    'no tags are written before a recomputed difference is confirmed',
    () async {
      final trip = await tag('工作', '出差');
      final occurred = ledger.store.timeService.deviceNow();
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: cnyAccount,
        occurredAt: occurred,
        targetBalance: BigInt.from(1500),
      );
      final before = await transactionCount();
      final pending = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cnyAccount,
          occurredAt: occurred,
          targetBalance: BigInt.from(1500),
          fixedDifferenceMinor: null,
          // A mismatching confirmation returns a preview without writing.
          confirmedDifferenceMinor: 0,
          note: '',
          tagIds: <int>{trip},
        ),
      );
      expect(pending.needsConfirmation, isTrue);
      expect(await transactionCount(), before);
      final linkCount = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transaction_tags')
          .getSingle();
      expect(linkCount.read<int>('c'), 0);

      // If a selected tag became hidden before confirmation, nothing is saved.
      await ledger.store.tags.setTagHidden(trip, true);
      await expectLater(
        ledger.store.transactions.saveAdjustment(
          AdjustmentDraft(
            transactionId: null,
            accountId: cnyAccount,
            occurredAt: occurred,
            targetBalance: BigInt.from(1500),
            fixedDifferenceMinor: null,
            confirmedDifferenceMinor: preview.storableDifference,
            note: '',
            tagIds: <int>{trip},
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await transactionCount(), before);
    },
  );

  test('zero difference adjustments can be tagged', () async {
    final trip = await tag('工作', '出差');
    final occurred = ledger.store.timeService.deviceNow();
    final preview = await ledger.store.transactions.previewAdjustment(
      accountId: cnyAccount,
      occurredAt: occurred,
      targetBalance: BigInt.zero,
    );
    expect(preview.storableDifference, 0);
    final result = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: cnyAccount,
        occurredAt: occurred,
        targetBalance: BigInt.zero,
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: preview.storableDifference,
        note: '',
        tagIds: <int>{trip},
      ),
    );
    final saved = await ledger.store.transactions.findTransaction(
      result.transactionId!,
    );
    expect(saved?.record.amountMinor, 0);
    expect(saved?.tags.single.id, trip);
  });

  test(
    'an opening adjustment starts without tags and can gain them later',
    () async {
      final opening = ledger.store.timeService.startOfDay(
        date: DateTime.utc(2026, 6, 1),
        timezoneId: 'Asia/Shanghai',
      );
      final accountId = await ledger.store.accounts.createAccount(
        AccountDraft(
          name: '储蓄',
          type: AccountType.savings,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 50000,
          openingBalanceTime: opening,
        ),
      );
      final row = await ledger.database
          .customSelect(
            'SELECT id FROM transactions WHERE source_account_id = ? '
            'AND is_opening_balance = 1',
            variables: <Variable<int>>[Variable<int>(accountId)],
          )
          .getSingle();
      final openingId = row.read<int>('id');
      final started = await ledger.store.transactions.findTransaction(
        openingId,
      );
      expect(started?.tags, isEmpty);

      final trip = await tag('工作', '出差');
      await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: openingId,
          accountId: accountId,
          occurredAt: started!.record.occurredAt,
          targetBalance: null,
          fixedDifferenceMinor: started.record.amountMinor,
          confirmedDifferenceMinor: null,
          note: '',
          tagIds: <int>{trip},
        ),
      );
      final updated = await ledger.store.transactions.findTransaction(
        openingId,
      );
      expect(updated?.record.amountMinor, 50000);
      expect(updated?.tags.single.id, trip);
    },
  );

  test('list and detail show the same tags after rename and move', () async {
    final trip = await tag('工作', '出差');
    final private = await tag('工作', '私人');
    final id = await createExpense(tagIds: <int>{trip, private});
    final scene = await group('场景');

    await ledger.store.tags.updateTag(
      trip,
      TagUpdate(groupId: scene, name: '出差报销'),
    );

    final page = await ledger.store.transactions.loadPage(
      filter: TransactionFilter(tagIds: <int>{trip}),
    );
    expect(page.items, hasLength(1));
    final item = page.items.single;
    expect(item.record.id, id);
    expect(item.tags.map((tag) => tag.name), <String>['私人', '出差报销']);
    expect(item.tags.map((tag) => tag.id), <int>[private, trip]);
    final detail = await ledger.store.transactions.findTransaction(id);
    expect(detail!.tags.map((tag) => tag.id), item.tags.map((tag) => tag.id));
    expect(await linkedTagIds(id), <int>{trip, private});
  });

  test('hidden tags are flagged on list and detail', () async {
    final trip = await tag('工作', '出差');
    final id = await createExpense(tagIds: <int>{trip});
    await ledger.store.tags.setTagHidden(trip, true);

    final page = await ledger.store.transactions.loadPage(
      filter: TransactionFilter.empty,
    );
    final item = page.items.single;
    expect(item.record.id, id);
    expect(item.tags.single.hidden, isTrue);
    expect(item.referencesHiddenObject, isTrue);
    final detail = await ledger.store.transactions.findTransaction(id);
    expect(detail?.tags.single.hidden, isTrue);
  });
}
