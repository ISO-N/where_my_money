import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/ledger/view_models/batch_entry_view_model.dart';
import 'package:where_my_money/ui/features/ledger/views/batch_entry_page.dart';

import '../support/batch_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/viewport.dart';
import '../support/page_wiring.dart';

void main() {
  useCompactFileViewport();
  late TestLedger ledger;
  late int cny;
  late int usd;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;

  Future<void> pumpBatchPage(
    WidgetTester tester, {
    List<BatchPendingItem> initialItems = const <BatchPendingItem>[],
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BatchEntryPage(
          deps: ledgerDepsFor(ledger.store),
          initialItems: initialItems,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> addItemThroughForm(
    WidgetTester tester, {
    required String amount,
    String categoryName = '餐饮',
    String? note,
  }) async {
    await tester.tap(find.byKey(const Key('batchAdd')));
    await tester.pumpAndSettle();
    expect(find.text('添加待提交项'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('transactionAmount')), amount);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(categoryName).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择一级分类「$categoryName」'));
    await tester.pumpAndSettle();
    if (note != null) {
      await tester.dragUntilVisible(
        find.text('时区、备注与图片'),
        find.byType(ListView).first,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('时区、备注与图片'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.byKey(const Key('transactionNote')),
        find.byType(ListView).first,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('transactionNote')), note);
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('加入待提交列表'));
    await tester.pumpAndSettle();
  }

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    cny = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '人民币',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    usd = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '美元',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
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
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: null,
      ),
    );
  }

  testWidgets('empty batch disables saving and shows the empty state', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpBatchPage(tester);

    expect(find.text('待提交列表为空'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('batchSave')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('a single item batch shows the count and commits', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpBatchPage(tester);
    await addItemThroughForm(tester, amount: '12.34', note: '午餐');

    expect(find.byKey(const Key('batchSave')), findsOneWidget);
    expect(find.text('保存整批 (1 笔)'), findsOneWidget);
    expect(find.byKey(const Key('batchIssue-k1')), findsNothing);

    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();

    final rows = await committedRows(ledger.database);
    expect(rows, hasLength(1));
    expect(rows.single.amountMinor, 1234);
    expect(rows.single.note, '午餐');
  });

  testWidgets('the page has no floating action and ends with the add card', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final now = ledger.store.timeService.deviceNow();
    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'one',
        sequence: 0,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 100,
        occurredAt: now,
      ),
    ];
    await pumpBatchPage(tester, initialItems: items);

    // The conflicting floating action is gone; adding lives in the bottom bar
    // and in the dashed card at the end of the list.
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byKey(const Key('batchAdd')), findsOneWidget);
    final addCard = find.byKey(const Key('batchAddCard'));
    expect(addCard, findsOneWidget);
    expect(tester.getSize(addCard).height, greaterThanOrEqualTo(48));
    expect(
      tester.getTopLeft(addCard).dy,
      greaterThan(tester.getTopLeft(find.byKey(const Key('batchItem-one'))).dy),
    );

    await tester.tap(addCard);
    await tester.pumpAndSettle();
    expect(find.text('添加待提交项'), findsOneWidget);
  });

  testWidgets('a wide window pairs two pending cards per row', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kExpandedViewportSize);
    await openLedger();
    final now = ledger.store.timeService.deviceNow();
    final items = <BatchPendingItem>[
      for (var index = 0; index < 3; index++)
        await pendingItemFor(
          ledger,
          key: 'k$index',
          sequence: index,
          kind: TransactionKind.expense,
          accountId: cny,
          categoryId: expenseCategory,
          amountMinor: 100 + index,
          occurredAt: now,
        ),
    ];
    await pumpBatchPage(tester, initialItems: items);

    final first = tester.getTopLeft(find.byKey(const Key('batchItem-k0')));
    final second = tester.getTopLeft(find.byKey(const Key('batchItem-k1')));
    final third = tester.getTopLeft(find.byKey(const Key('batchItem-k2')));
    expect(second.dy, first.dy);
    expect(second.dx, greaterThan(first.dx));
    expect(third.dy, greaterThan(first.dy));
  });

  testWidgets('a rejected card is outlined and explains itself inside', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final now = ledger.store.timeService.deviceNow();
    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'broken',
        sequence: 0,
        kind: TransactionKind.income,
        accountId: cny,
        // An expense category on an income row is rejected.
        categoryId: expenseCategory,
        amountMinor: 200,
        occurredAt: now,
      ),
    ];
    await pumpBatchPage(tester, initialItems: items);
    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();

    final cardFinder = find.byKey(const Key('batchItem-broken'));
    final scheme = Theme.of(tester.element(cardFinder)).colorScheme;
    final card = tester.widget<Card>(cardFinder);
    final shape = card.shape! as RoundedRectangleBorder;
    expect(shape.side.color, scheme.error);

    // The explanation is a full multi line text inside the card, not a single
    // truncated line.
    final issueFinder = find.byKey(const Key('batchIssue-broken'));
    expect(issueFinder, findsOneWidget);
    expect(tester.widget<Text>(issueFinder).maxLines, isNull);
    final cardRect = tester.getRect(cardFinder);
    final issueRect = tester.getRect(issueFinder);
    expect(issueRect.left, greaterThanOrEqualTo(cardRect.left));
    expect(issueRect.right, lessThanOrEqualTo(cardRect.right));
  });

  testWidgets('the entered amount text is restored when editing the item', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpBatchPage(tester);
    await addItemThroughForm(tester, amount: '12.340');

    expect(await committedRows(ledger.database), isEmpty);
    await tester.tap(find.textContaining('1. 支出'));
    await tester.pumpAndSettle();

    expect(find.text('编辑待提交项'), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(const Key('transactionAmount')),
    );
    expect(field.controller?.text, '12.340');
  });

  testWidgets('eleven items are listed and saved together', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final items = <BatchPendingItem>[
      for (var index = 0; index < 11; index++)
        await pendingItemFor(
          ledger,
          key: 'k$index',
          sequence: index,
          kind: TransactionKind.expense,
          accountId: cny,
          categoryId: expenseCategory,
          amountMinor: 100 + index,
          occurredAt: ledger.store.timeService.deviceNow(),
        ),
    ];
    await pumpBatchPage(tester, initialItems: items);

    expect(find.text('保存整批 (11 笔)'), findsOneWidget);
    expect(find.byKey(const Key('batchItem-k0')), findsOneWidget);

    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();
    expect(await committedRows(ledger.database), hasLength(11));
  });

  testWidgets('four kinds are labelled in the list', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final now = ledger.store.timeService.deviceNow();
    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'income',
        sequence: 0,
        kind: TransactionKind.income,
        accountId: cny,
        categoryId: incomeCategory,
        amountMinor: 100,
        occurredAt: now,
      ),
      await pendingItemFor(
        ledger,
        key: 'expense',
        sequence: 1,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 100,
        occurredAt: now,
      ),
      await pendingItemFor(
        ledger,
        key: 'transfer',
        sequence: 2,
        kind: TransactionKind.transfer,
        accountId: cny,
        destinationAccountId: usd,
        categoryId: transferCategory,
        amountMinor: 100,
        destinationAmountMinor: 14,
        occurredAt: now,
      ),
      await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 3,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(500),
        occurredAt: now,
      ),
    ];
    await pumpBatchPage(tester, initialItems: items);

    expect(find.textContaining('收入'), findsOneWidget);
    expect(find.textContaining('支出'), findsOneWidget);
    expect(find.textContaining('转账'), findsWidgets);
    expect(find.textContaining('余额调整'), findsOneWidget);
    expect(find.text('保存整批 (4 笔)'), findsOneWidget);
  });

  testWidgets('errors stay located after the item above is removed', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final now = ledger.store.timeService.deviceNow();
    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'first',
        sequence: 0,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 100,
        occurredAt: now,
      ),
      await pendingItemFor(
        ledger,
        key: 'broken',
        sequence: 1,
        kind: TransactionKind.income,
        accountId: cny,
        // An expense category on an income row is rejected.
        categoryId: expenseCategory,
        amountMinor: 200,
        occurredAt: now,
      ),
      await pendingItemFor(
        ledger,
        key: 'third',
        sequence: 2,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 300,
        occurredAt: now,
      ),
    ];
    await pumpBatchPage(tester, initialItems: items);

    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('batchIssue-broken')), findsOneWidget);
    expect(await committedRows(ledger.database), isEmpty);

    await tester.tap(find.byKey(const Key('batchRemove-first')));
    await tester.pumpAndSettle();
    expect(find.text('保存整批 (2 笔)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('batchIssue-broken')), findsOneWidget);
    expect(find.byKey(const Key('batchIssue-third')), findsNothing);
    expect(await committedRows(ledger.database), isEmpty);
  });

  testWidgets('a batch with an adjustment asks for confirmation first', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final now = ledger.store.timeService.deviceNow();
    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'expense',
        sequence: 0,
        kind: TransactionKind.expense,
        accountId: cny,
        categoryId: expenseCategory,
        amountMinor: 2000,
        occurredAt: now,
      ),
      await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 1,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(9000),
        occurredAt: now,
      ),
    ];
    await pumpBatchPage(tester, initialItems: items);

    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();
    expect(find.text('确认整批调整'), findsOneWidget);
    expect(find.byKey(const Key('batchAdjustment-adjust')), findsOneWidget);

    // Cancelling returns to the untouched list.
    await tester.tap(find.byKey(const Key('batchConfirmCancel')));
    await tester.pumpAndSettle();
    expect(find.text('保存整批 (2 笔)'), findsOneWidget);
    expect(await committedRows(ledger.database), isEmpty);

    // Confirming writes both items in one transaction.
    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchConfirmSave')));
    await tester.pumpAndSettle();
    final rows = await committedRows(ledger.database);
    expect(rows, hasLength(2));
    expect((await ledger.store.transactions.accountBalance(cny)).toInt(), 9000);
  });

  testWidgets('a changed difference asks for confirmation again', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final items = <BatchPendingItem>[
      await pendingItemFor(
        ledger,
        key: 'adjust',
        sequence: 0,
        kind: TransactionKind.adjustment,
        accountId: cny,
        targetBalance: BigInt.from(900),
        occurredAt: ledger.store.timeService.deviceNow(),
      ),
    ];
    await pumpBatchPage(tester, initialItems: items);

    await tester.tap(find.byKey(const Key('batchSave')));
    await tester.pumpAndSettle();
    expect(find.text('确认整批调整'), findsOneWidget);

    // A ledger change moves the difference while the user is confirming.
    await ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: cny,
        destinationAccountId: null,
        amountMinor: 400,
        destinationAmountMinor: null,
        categoryId: incomeCategory,
        occurredAt: ledger.store.timeService.deviceNow(),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    await tester.tap(find.byKey(const Key('batchConfirmSave')));
    await tester.pumpAndSettle();

    // The stale confirmation is refused and the refreshed preview is shown.
    expect(find.text('确认整批调整'), findsOneWidget);

    await tester.tap(find.byKey(const Key('batchConfirmSave')));
    await tester.pumpAndSettle();
    expect(await committedRows(ledger.database), hasLength(2));
    expect((await ledger.store.transactions.accountBalance(cny)).toInt(), 900);
  });

  testWidgets('leaving a non empty batch asks before discarding', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpBatchPage(tester);
    await addItemThroughForm(tester, amount: '5.00');
    expect(find.text('保存整批 (1 笔)'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃待提交列表'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('保存整批 (1 笔)'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    expect(find.text('保存整批 (1 笔)'), findsNothing);
    expect(await committedRows(ledger.database), isEmpty);
  });

  testWidgets('each adjustment card stacks the three balances', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(360, 800));
    const big = '¥9,999,999,999,999.99';
    final lines = <BatchAdjustmentLine>[
      const BatchAdjustmentLine(
        itemKey: 'long',
        accountName: '人民币账户名称很长很长很长',
        currencyCode: 'CNY',
        occurredLabel: '2026-06-05 10:30',
        balanceBeforeLabel: '¥0.00',
        targetLabel: big,
        differenceLabel: big,
        differenceIsNegative: false,
        isStorable: true,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(home: BatchAdjustmentConfirmPage(lines: lines, itemCount: 1)),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final cardRect = tester.getRect(
      find.byKey(const Key('batchAdjustment-long')),
    );
    for (final label in <String>['调整前余额', '目标余额', '调整差额']) {
      expect(find.text(label), findsOneWidget);
      final rect = tester.getRect(find.text(label));
      expect(rect.left, greaterThanOrEqualTo(cardRect.left));
      expect(rect.right, lessThanOrEqualTo(cardRect.right));
    }
    // A maximum length balance never collides with its label and never leaves
    // the card; the label column keeps its own space.
    final labelRect = tester.getRect(find.text('调整前余额'));
    final amountRect = tester.getRect(find.text(big).first);
    expect(labelRect.right, lessThanOrEqualTo(amountRect.left));
    expect(amountRect.left, greaterThanOrEqualTo(cardRect.left));
    expect(amountRect.right, lessThanOrEqualTo(cardRect.right));
  });

  testWidgets('a wide confirmation pairs two cards per row', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kExpandedViewportSize);
    final lines = <BatchAdjustmentLine>[
      const BatchAdjustmentLine(
        itemKey: 'a',
        accountName: '人民币',
        currencyCode: 'CNY',
        occurredLabel: '2026-06-05 10:30',
        balanceBeforeLabel: '¥10.00',
        targetLabel: '¥20.00',
        differenceLabel: '+¥10.00',
        differenceIsNegative: false,
        isStorable: true,
      ),
      const BatchAdjustmentLine(
        itemKey: 'b',
        accountName: '美元卡',
        currencyCode: 'USD',
        occurredLabel: '2026-06-05 11:00',
        balanceBeforeLabel: '\$1.00',
        targetLabel: '\$2.00',
        differenceLabel: '+\$1.00',
        differenceIsNegative: false,
        isStorable: true,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(home: BatchAdjustmentConfirmPage(lines: lines, itemCount: 2)),
    );
    await tester.pumpAndSettle();

    final first = tester.getTopLeft(find.byKey(const Key('batchAdjustment-a')));
    final second = tester.getTopLeft(
      find.byKey(const Key('batchAdjustment-b')),
    );
    expect(second.dy, first.dy);
    expect(second.dx, greaterThan(first.dx));
  });

  testWidgets('abandoning the sub form keeps the batch item unchanged', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpBatchPage(tester);
    await addItemThroughForm(tester, amount: '12.34');
    final itemTile = find.textContaining('1. 支出');

    await tester.tap(itemTile);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('transactionAmount')), '99.99');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的更改'), findsOneWidget);
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();

    // Back on the batch list with the original value.
    expect(find.text('保存整批 (1 笔)'), findsOneWidget);
    await tester.tap(itemTile);
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const Key('transactionAmount')),
    );
    expect(field.controller?.text, '12.34');
  });
}
