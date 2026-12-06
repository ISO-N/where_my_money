import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/ui/features/ledger/view_models/transaction_form_controller.dart';

import '../support/test_ledger.dart';

void main() {
  test('editing only the note of an adjustment keeps its difference', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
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
        initialBalanceMinor: 10000,
        openingBalanceTime: opening,
      ),
    );
    final occurred = ledger.store.timeService.deviceNow();
    final saved = await ledger.store.transactions.saveAdjustment(
      AdjustmentDraft(
        transactionId: null,
        accountId: accountId,
        occurredAt: occurred,
        targetBalance: BigInt.from(8000),
        fixedDifferenceMinor: null,
        confirmedDifferenceMinor: -2000,
        note: '调整',
        tagIds: const <int>{},
      ),
    );
    expect(saved.needsConfirmation, isFalse);

    final controller = TransactionFormController(
      store: ledger.store,
      transactionId: saved.transactionId,
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.keepDifference, isTrue);
    expect(controller.targetController.text, '80.00');
    // Changing the target switches the save flow to recomputation.
    controller.setTargetText('70.00');
    await controller.refreshAdjustmentPreview();
    expect(controller.keepDifference, isFalse);
    // Changing it back restores the saved difference.
    controller.setTargetText('80.00');
    await controller.refreshAdjustmentPreview();
    expect(controller.keepDifference, isTrue);
  });

  test('changing the transaction kind clears incompatible fields', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final accountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0,
        builtinIconKey: null,
      ),
    );
    final controller = TransactionFormController(store: ledger.store);
    addTearDown(controller.dispose);
    await controller.load();
    controller
      ..setSource(accountId)
      ..setCategory((await ledger.store.categories.findCategory(categoryId))!);
    await controller.setKind(TransactionKind.transfer);
    expect(controller.category, isNull);
    expect(controller.destinationId, isNull);
    expect(controller.requiresDestination, isTrue);
  });

  test(
    'loading an existing transaction preloads its tags and type keeps them',
    () async {
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
      final accountId = await ledger.store.accounts.createAccount(
        const AccountDraft(
          name: '现金',
          type: AccountType.cash,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final categoryId = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '餐饮',
          colorRgb: 0,
          builtinIconKey: null,
        ),
      );
      final groupId = await ledger.store.tags.createGroup(
        const TagGroupDraft(name: '工作'),
      );
      final trip = await ledger.store.tags.createTag(
        TagDraft(groupId: groupId, name: '出差'),
      );
      final other = await ledger.store.tags.createTag(
        TagDraft(groupId: groupId, name: '私人'),
      );
      final id = await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: accountId,
          destinationAccountId: null,
          amountMinor: 1000,
          destinationAmountMinor: null,
          categoryId: categoryId,
          occurredAt: ledger.store.timeService.deviceNow(),
          note: '',
          isOpeningBalance: false,
          tagIds: <int>{trip},
        ),
      );

      final controller = TransactionFormController(
        store: ledger.store,
        transactionId: id,
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.tagIds, <int>{trip});
      expect(controller.selectedTags.single.name, '出差');
      expect(controller.isDirty, isFalse);

      controller.setTags(<int>{trip, other});
      expect(controller.isDirty, isTrue);

      await controller.setKind(TransactionKind.transfer);
      expect(controller.tagIds, <int>{trip, other});
    },
  );

  test('a new form becomes dirty when only tags change', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final tag = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出差'),
    );
    final controller = TransactionFormController(store: ledger.store);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.isDirty, isFalse);
    controller.setTags(<int>{tag});
    expect(controller.isDirty, isTrue);
  });

  test('saving keeps the final tag set and reports limit errors without '
      'clearing fields', () async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    final accountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0,
        builtinIconKey: null,
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final tags = <int>[
      for (var index = 0; index < 11; index++)
        await ledger.store.tags.createTag(
          TagDraft(groupId: groupId, name: '标签$index'),
        ),
    ];
    final category = await ledger.store.categories.findCategory(categoryId);

    final controller = TransactionFormController(store: ledger.store);
    addTearDown(controller.dispose);
    await controller.load();
    controller
      ..setSource(accountId)
      ..setCategory(category)
      ..amountController.text = '12.34'
      ..setTags(tags.take(10).toSet());
    final saved = await controller.save();
    expect(saved.succeeded, isTrue);
    final page = await ledger.store.transactions.loadPage(
      filter: const TransactionFilter(),
    );
    expect(page.items.single.tags, hasLength(10));

    final failing = TransactionFormController(store: ledger.store);
    addTearDown(failing.dispose);
    await failing.load();
    failing
      ..setSource(accountId)
      ..setCategory(category)
      ..amountController.text = '5.00'
      ..setTags(tags.toSet());
    final result = await failing.save();
    expect(result.succeeded, isFalse);
    expect(failing.fieldErrors['tagIds'], contains('10'));
    expect(failing.amountController.text, '5.00');
    expect(failing.isSubmitting, isFalse);
  });

  test(
    'editing only tags of an adjustment keeps its recorded difference',
    () async {
      final ledger = await openTestLedger();
      addTearDown(ledger.close);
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
          initialBalanceMinor: 10000,
          openingBalanceTime: opening,
        ),
      );
      final occurred = ledger.store.timeService.deviceNow();
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: accountId,
        occurredAt: occurred,
        targetBalance: BigInt.from(8000),
      );
      final saved = await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: accountId,
          occurredAt: occurred,
          targetBalance: BigInt.from(8000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: preview.storableDifference,
          note: '调整',
          tagIds: const <int>{},
        ),
      );
      final groupId = await ledger.store.tags.createGroup(
        const TagGroupDraft(name: '工作'),
      );
      final tag = await ledger.store.tags.createTag(
        TagDraft(groupId: groupId, name: '出差'),
      );

      final controller = TransactionFormController(
        store: ledger.store,
        transactionId: saved.transactionId,
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.keepDifference, isTrue);
      controller.setTags(<int>{tag});
      final result = await controller.save();
      expect(result.succeeded, isTrue);
      final item = await ledger.store.transactions.findTransaction(
        saved.transactionId!,
      );
      expect(item?.record.amountMinor, -2000);
      expect(item?.tags.single.id, tag);
    },
  );
}
