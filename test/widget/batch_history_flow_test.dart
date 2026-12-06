import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/ui/features/ledger/views/ledger_page.dart';

import '../support/batch_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cny;
  late int expenseCategory;
  late int otherCategory;
  late int incomeCategory;
  late int tagGroup;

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
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    otherCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '购物',
        colorRgb: 0x336699,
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
  }

  Future<int> createExpense({
    int amount = 1000,
    int hour = 10,
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: cny,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime.utc(2026, 6, 5, hour),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<int> createIncome({int amount = 2000}) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: cny,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: incomeCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime.utc(2026, 6, 5, 9),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  Future<void> pumpLedger(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: LedgerPage(store: ledger.store)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> enterSelection(WidgetTester tester) async {
    // Selecting lives in the toolbar overflow menu.
    await tester.tap(find.byKey(const Key('ledgerOverflowMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerSelectMode')));
    await tester.pumpAndSettle();
  }

  testWidgets('selection mode counts the picked rows and can be exited', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createExpense(amount: 100);
    await createExpense(amount: 200, hour: 11);
    await pumpLedger(tester);

    await enterSelection(tester);
    expect(find.text('已选 0 笔'), findsOneWidget);
    final disabled = tester.widget<IconButton>(
      find.byKey(const Key('ledgerBatchActions')),
    );
    expect(disabled.onPressed, isNull);

    await tester.tap(find.textContaining('-¥1.00'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 笔'), findsOneWidget);

    await tester.tap(find.textContaining('-¥2.00'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ledgerSelectionClose')));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsNothing);
    expect(find.byKey(const Key('ledgerFab')), findsOneWidget);
  });

  testWidgets('the action sheet offers all six actions', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createExpense();
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥10.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();

    for (final key in <String>[
      'batchActionCategory',
      'batchActionAccount',
      'batchActionAddTags',
      'batchActionRemoveTags',
      'batchActionClearTags',
      'batchActionDelete',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget);
    }
  });

  testWidgets('changing the category applies and exits selection', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final first = await createExpense(amount: 100);
    final second = await createExpense(amount: 200, hour: 11);
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥1.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('-¥2.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionCategory')));
    await tester.pumpAndSettle();

    expect(find.text('批量改分类'), findsOneWidget);
    await tester.tap(find.text('购物'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('使用一级分类「购物」'));
    await tester.pumpAndSettle();

    expect(find.text('已选 2 笔'), findsNothing);
    final rows = await committedRows(ledger.database);
    expect(rows, hasLength(2));
    expect(rows.every((row) => row.categoryId == otherCategory), isTrue);
    expect(rows.map((row) => row.id).toSet(), <int>{first, second});
  });

  testWidgets('a mixed type selection reports the row and keeps the selection', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final expenseId = await createExpense(amount: 100);
    await createIncome(amount: 300);
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥1.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('+¥3.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionCategory')));
    await tester.pumpAndSettle();
    // The target is an income category, so the expense row is incompatible.
    await tester.tap(find.text('收入').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('工资'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('使用一级分类「工资」'));
    await tester.pumpAndSettle();

    expect(find.text('整批未保存'), findsOneWidget);
    expect(find.textContaining('流水 #$expenseId'), findsOneWidget);
    await tester.tap(find.text('保留选择'));
    await tester.pumpAndSettle();

    // The selection is still there and nothing changed.
    expect(find.text('已选 2 笔'), findsOneWidget);
    final rows = await committedRows(ledger.database);
    expect(rows.every((row) => row.categoryId != otherCategory), isTrue);
  });

  testWidgets('deleting asks for the fixed count and cancelling keeps it', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createExpense(amount: 100);
    await createExpense(amount: 200, hour: 11);
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥1.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('-¥2.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionDelete')));
    await tester.pumpAndSettle();

    expect(find.text('删除 2 笔流水？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsOneWidget);
    expect(await committedRows(ledger.database), hasLength(2));

    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchDeleteConfirm')));
    await tester.pumpAndSettle();

    expect(find.text('已选 2 笔'), findsNothing);
    expect(await committedRows(ledger.database), isEmpty);
    expect(find.text('还没有流水'), findsOneWidget);
  });

  testWidgets('clearing tags keeps the tag entities', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final tag = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '标签'),
    );
    final id = await createExpense(tagIds: <int>{tag});
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥10.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionClearTags')));
    await tester.pumpAndSettle();

    expect(await linkedTagIds(ledger.database, id), isEmpty);
    expect(await ledger.store.tags.findTag(tag), isNotNull);
  });

  testWidgets('adding tags uses only available candidates', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final visible = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '可见'),
    );
    final hidden = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '隐藏'),
    );
    await ledger.store.tags.setTagHidden(hidden, true);
    final id = await createExpense();
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥10.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionAddTags')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(Key('tagPickerGroup-$tagGroup')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('tagPickerTag-$visible')), findsOneWidget);
    expect(find.byKey(Key('tagPickerTag-$hidden')), findsNothing);
    await tester.tap(find.byKey(Key('tagPickerTag-$visible')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();

    expect(await linkedTagIds(ledger.database, id), <int>{visible});
  });

  testWidgets('the remove picker offers the union including hidden tags', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final visible = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '可见'),
    );
    final hidden = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '隐藏'),
    );
    final id = await createExpense(tagIds: <int>{visible, hidden});
    await ledger.store.tags.setTagHidden(hidden, true);
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥10.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionRemoveTags')));
    await tester.pumpAndSettle();

    // A tag that is not referenced by the selection is not offered.
    expect(find.byKey(Key('tagPickerTag-$visible')), findsOneWidget);
    expect(find.byKey(Key('tagPickerTag-$hidden')), findsOneWidget);
    await tester.tap(find.byKey(Key('tagPickerTag-$hidden')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();

    expect(await linkedTagIds(ledger.database, id), <int>{visible});
  });

  testWidgets('cancelling the tag picker keeps the selection and links', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final tag = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '标签'),
    );
    final id = await createExpense(tagIds: <int>{tag});
    await pumpLedger(tester);
    await enterSelection(tester);
    await tester.tap(find.textContaining('-¥10.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionRemoveTags')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagPickerTag-$tag')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('已选 1 笔'), findsOneWidget);
    expect(await linkedTagIds(ledger.database, id), <int>{tag});
    expect(await committedRows(ledger.database), hasLength(1));
  });
}
