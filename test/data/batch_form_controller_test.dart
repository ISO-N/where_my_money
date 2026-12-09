import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/batch_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/controller_wiring.dart';

void main() {
  late TestLedger ledger;
  late int cny;
  late int usd;
  late int expenseCategory;
  late int incomeCategory;
  late int tagGroup;

  Future<int> createAccount(String name, String currencyCode) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currencyCode,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
  }

  Future<int> createTag(String name) {
    return ledger.store.tags.createTag(TagDraft(groupId: tagGroup, name: name));
  }

  Future<BatchPendingItem> existingItem({
    String key = 'k1',
    int sequence = 3,
    TransactionKind kind = TransactionKind.expense,
    int? accountId,
    int? categoryId,
    int amountMinor = 1234,
    String amountText = '12.34',
    Set<int> tagIds = const <int>{},
    String note = '原备注',
  }) {
    return pendingItemFor(
      ledger,
      key: key,
      sequence: sequence,
      kind: kind,
      accountId: accountId ?? cny,
      destinationAccountId: kind == TransactionKind.transfer ? usd : null,
      destinationAmountMinor: kind == TransactionKind.transfer ? 100 : null,
      categoryId: categoryId ?? expenseCategory,
      amountMinor: amountMinor,
      occurredAt: ledger.store.timeService.deviceNow(),
      tagIds: tagIds,
      note: note,
      amountText: amountText,
    );
  }

  setUp(() async {
    ledger = await openTestLedger();
    cny = await createAccount('人民币', 'CNY');
    usd = await createAccount('美元', 'USD');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    tagGroup = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '分组'),
    );
  });

  tearDown(() => ledger.close());

  test('collect returns a snapshot and writes nothing', () async {
    final category = await ledger.store.categories.findCategory(
      expenseCategory,
    );
    final tag = await createTag('出差');
    final controller = newTransactionFormController(
      ledger.store,
      collectOnly: true,
    );
    addTearDown(controller.dispose);
    await controller.load();
    controller
      ..setSource(cny)
      ..setCategory(category)
      ..amountController.text = '12.34'
      ..noteController.text = '午餐'
      ..setTags(<int>{tag});

    final result = await controller.collect(itemKey: 'k1', joinSequence: 2);

    expect(result.succeeded, isTrue);
    final item = result.pendingItem!;
    expect(item.itemKey, 'k1');
    expect(item.joinSequence, 2);
    expect(item.kind, TransactionKind.expense);
    expect(item.sourceAccountId, cny);
    expect(item.categoryId, expenseCategory);
    expect(item.amountMinor, 1234);
    expect(item.amountText, '12.34');
    expect(item.note, '午餐');
    expect(item.tagIds, <int>{tag});
    expect(item.sourceCurrencyCode, 'CNY');
    expect(item.sourceCurrencyMinorDigits, 2);
    expect(item.isOpeningBalance, isFalse);
    expect(await committedRows(ledger.database), isEmpty);
  });

  test('editing a pending item keeps its identity and raw input', () async {
    final tag = await createTag('标签');
    final original = await existingItem(tagIds: <int>{tag});
    final controller = newTransactionFormController(
      ledger.store,
      collectOnly: true,
      pendingItem: original,
    );
    addTearDown(controller.dispose);
    await controller.load();

    expect(controller.isEditingPendingItem, isTrue);
    expect(controller.isEditing, isFalse);
    expect(controller.amountController.text, '12.34');
    expect(controller.noteController.text, '原备注');
    expect(controller.tagIds, <int>{tag});

    controller.amountController.text = '20.00';
    final result = await controller.collect(
      itemKey: original.itemKey,
      joinSequence: original.joinSequence,
    );
    final edited = result.pendingItem!;
    expect(edited.itemKey, original.itemKey);
    expect(edited.joinSequence, original.joinSequence);
    expect(edited.amountMinor, 2000);
    expect(edited.amountText, '20.00');
    expect(await committedRows(ledger.database), isEmpty);
    // The original snapshot object is immutable and unaffected.
    expect(original.amountMinor, 1234);
  });

  test(
    'a changed account currency is reviewed instead of reinterpreted',
    () async {
      final original = await existingItem();
      await forceAccountCurrency(ledger.database, cny, 'USD');
      final controller = newTransactionFormController(
        ledger.store,
        collectOnly: true,
        pendingItem: original,
      );
      addTearDown(controller.dispose);
      await controller.load();

      expect(controller.currencyReviewMessage, contains('USD'));
      expect(controller.amountController.text, '12.34');
      final result = await controller.collect(
        itemKey: original.itemKey,
        joinSequence: original.joinSequence,
      );
      expect(result.succeeded, isFalse);
      expect(controller.fieldErrors['sourceAccountId'], contains('USD'));
      expect(controller.amountController.text, '12.34');
    },
  );

  test(
    'switching kind keeps the tags and clears an incompatible category',
    () async {
      final tag = await createTag('保留标签');
      final controller = newTransactionFormController(
        ledger.store,
        collectOnly: true,
      );
      addTearDown(controller.dispose);
      await controller.load();
      controller
        ..setSource(cny)
        ..setCategory(
          await ledger.store.categories.findCategory(expenseCategory),
        )
        ..amountController.text = '30.00'
        ..setTags(<int>{tag});

      await controller.setKind(TransactionKind.income);

      expect(controller.tagIds, <int>{tag});
      expect(controller.category, isNull);
      final result = await controller.collect(itemKey: 'k', joinSequence: 1);
      expect(result.succeeded, isFalse);
      expect(controller.fieldErrors['categoryId'], isNotNull);

      controller.setCategory(
        await ledger.store.categories.findCategory(incomeCategory),
      );
      final fixed = await controller.collect(itemKey: 'k', joinSequence: 1);
      expect(fixed.succeeded, isTrue);
      expect(fixed.pendingItem!.tagIds, <int>{tag});
      expect(fixed.pendingItem!.kind, TransactionKind.income);
    },
  );

  test(
    'an adjustment collects its target balance instead of a difference',
    () async {
      final controller = newTransactionFormController(
        ledger.store,
        collectOnly: true,
        initialKind: TransactionKind.adjustment,
      );
      addTearDown(controller.dispose);
      await controller.load();
      controller
        ..setSource(cny)
        ..targetController.text = '-15.50';
      final result = await controller.collect(itemKey: 'adj', joinSequence: 1);
      expect(result.succeeded, isTrue);
      final item = result.pendingItem!;
      expect(item.targetBalance, BigInt.from(-1550));
      expect(item.categoryId, isNull);
      expect(item.amountMinor, 0);
      expect(item.isOpeningBalance, isFalse);
    },
  );

  test('a missing transfer destination is reported in collect mode', () async {
    final controller = newTransactionFormController(
      ledger.store,
      collectOnly: true,
      initialKind: TransactionKind.transfer,
    );
    addTearDown(controller.dispose);
    await controller.load();
    controller
      ..setSource(cny)
      ..amountController.text = '10.00';
    final result = await controller.collect(itemKey: 'k', joinSequence: 1);
    expect(result.succeeded, isFalse);
    expect(controller.fieldErrors['destinationAccountId'], isNotNull);
    expect(controller.amountController.text, '10.00');
  });

  test(
    'commit mode still writes through the single transaction path',
    () async {
      final controller = newTransactionFormController(ledger.store);
      addTearDown(controller.dispose);
      await controller.load();
      controller
        ..setSource(cny)
        ..setCategory(
          await ledger.store.categories.findCategory(expenseCategory),
        )
        ..amountController.text = '9.99';
      final result = await controller.save();
      expect(result.succeeded, isTrue);
      expect(await committedRows(ledger.database), hasLength(1));
    },
  );
}
