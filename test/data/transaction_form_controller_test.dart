import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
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
}
