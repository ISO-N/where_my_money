import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/ui/core/widgets.dart';
import 'package:where_my_money/ui/features/ledger/views/ledger_page.dart';

import '../support/batch_fixtures.dart';
import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/viewport.dart';
import '../support/page_wiring.dart';

void main() {
  useCompactFileViewport();
  late TestLedger ledger;
  late int cny;
  late int usd;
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
    int day = 5,
    String note = '',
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
          wall: DateTime.utc(2026, 6, day, hour),
          timezoneId: 'Asia/Shanghai',
        ),
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<int> createTransfer({
    int amount = 10000,
    int received = 1400,
    int? categoryId,
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: cny,
        destinationAccountId: usd,
        amountMinor: amount,
        destinationAmountMinor: received,
        sourceCurrencyReview: const CurrencyReview(code: 'CNY', minorDigits: 2),
        destinationCurrencyReview: const CurrencyReview(
          code: 'USD',
          minorDigits: 2,
        ),
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime.utc(2026, 6, 5, 10),
          timezoneId: 'Asia/Shanghai',
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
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

  Future<void> pumpLedger(
    WidgetTester tester, {
    TransactionFilter filter = TransactionFilter.empty,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LedgerPage(
          key: ObjectKey(filter),
          deps: ledgerDepsFor(ledger.store),
          initialFilter: filter,
        ),
      ),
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

  /// Long pressing a row is the fast path into selection mode.
  Future<void> gatherByLongPress(WidgetTester tester) async {
    await tester.longPress(find.byType(TransactionTile).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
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

  testWidgets(
    'a mixed type selection reports the row and keeps the selection',
    (WidgetTester tester) async {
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
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('categoryPickerContent')),
          matching: find.text('收入'),
        ),
      );
      await tester.pumpAndSettle();
      // The picker is a modal layer, so scope the row to its content.
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('categoryPickerContent')),
          matching: find.text('工资'),
        ),
      );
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
    },
  );

  testWidgets('more than three issues open the scrollable list layer', (
    WidgetTester tester,
  ) async {
    await openLedger();
    for (var index = 0; index < 4; index++) {
      await createExpense(amount: 100 * (index + 1), hour: 9 + index);
    }
    await pumpLedger(tester);
    await enterSelection(tester);
    for (var index = 0; index < 4; index++) {
      await tester.tap(find.textContaining('-¥${index + 1}.00'));
      await tester.pumpAndSettle();
    }
    expect(find.text('已选 4 笔'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ledgerBatchActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('batchActionCategory')));
    await tester.pumpAndSettle();
    // An income category cannot be used by any of the four expense rows.
    await tester.tap(find.text('收入').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('工资'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('使用一级分类「工资」'));
    await tester.pumpAndSettle();

    // Four problems no longer fit the compact dialog: they open the list layer
    // with one row per still conflicting transaction.
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const Key('batchIssuesKeep')), findsOneWidget);
    expect(find.textContaining('4 项没能一起处理'), findsOneWidget);
    expect(find.text('去处理'), findsNWidgets(4));
    await tester.tap(find.byKey(const Key('batchIssuesKeep')));
    await tester.pumpAndSettle();

    // Nothing changed and the selection is still usable.
    expect(find.text('已选 4 笔'), findsOneWidget);
    expect(await committedRows(ledger.database), hasLength(4));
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
    // The picker is a modal layer; closing it cancels the selection.
    await tester.tap(find.byKey(const Key('modalClose')));
    await tester.pumpAndSettle();

    expect(find.text('已选 1 笔'), findsOneWidget);
    expect(await linkedTagIds(ledger.database, id), <int>{tag});
    expect(await committedRows(ledger.database), hasLength(1));
  });

  testWidgets('rows are grouped per natural day under a net header', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(400, 700));
    await openLedger();
    for (var index = 0; index < 10; index++) {
      await createExpense(amount: 100 + index, hour: index);
      await createExpense(amount: 200 + index, hour: index, day: 4);
    }
    await pumpLedger(tester);

    expect(find.text('6月5日 周五'), findsOneWidget);
    // Only income and expense count towards the net of the day.
    expect(find.text('净支出 ¥10.45'), findsOneWidget);

    // Scrolling into the older day keeps its header pinned at the top.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('6月4日 周四'), findsOneWidget);
    expect(find.text('净支出 ¥20.45'), findsOneWidget);
    final pinned = tester.getTopLeft(find.text('6月4日 周四')).dy;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('6月4日 周四')).dy, pinned);
  });

  testWidgets('the summary line carries account, first tag, count and note', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(360, 800));
    await openLedger();
    final first = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '出差'),
    );
    final second = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '报销'),
    );
    final full = await createExpense(
      amount: 100,
      note: '午饭',
      tagIds: <int>{first, second},
    );
    final plain = await createExpense(amount: 200, hour: 11);
    await pumpLedger(tester);

    expect(find.text('人民币 · 出差 (+1) · 午饭'), findsOneWidget);
    // A row without a note or a tag still names its account, and the missing
    // note leaves no reserved segment and no extra line.
    expect(find.text('人民币'), findsOneWidget);
    final fullRow = tester.getSize(find.byKey(Key('ledgerRow-$full')));
    final plainRow = tester.getSize(find.byKey(Key('ledgerRow-$plain')));
    expect(plainRow.height, fullRow.height);
    // The title keeps at least 160dp at 360dp window width: the amount column
    // can never take more than the space left over by that minimum.
    final title = tester.getRect(find.byKey(Key('ledgerRowTitle-$full')));
    final amount = tester.getRect(find.byKey(Key('ledgerRowAmount-$full')));
    expect(amount.left - title.left, greaterThanOrEqualTo(160));
  });

  testWidgets('a cross currency transfer shows both amounts right aligned', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: null,
      ),
    );
    await createTransfer(categoryId: transferCategory);
    await pumpLedger(tester);

    expect(find.text('¥100.00'), findsOneWidget);
    expect(find.text('+\$14.00'), findsOneWidget);
    final source = tester.getRect(find.text('¥100.00'));
    final received = tester.getRect(find.text('+\$14.00'));
    expect(received.top, greaterThan(source.top));
    expect(received.right, source.right);
    // The received line is muted and the two lines do not compete for width.
    expect(find.text('人民币 → 美元'), findsOneWidget);
  });

  testWidgets('a medium window spreads one row over three segments', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(760, 1000));
    await openLedger();
    final tag = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroup, name: '出差'),
    );
    final id = await createExpense(amount: 100, note: '午饭', tagIds: <int>{tag});
    await pumpLedger(tester);

    final row = find.byKey(Key('ledgerRow-$id'));
    expect(tester.getSize(row).height, 58);
    final rowRect = tester.getRect(row);
    final title = tester.getRect(find.byKey(Key('ledgerRowTitle-$id')));
    final account = tester.getRect(find.text('人民币'));
    final amount = tester.getRect(find.text('-¥1.00'));
    expect(title.left, rowRect.left + 16 + 32 + 8);
    expect(account.left, greaterThan(title.right));
    expect(amount.left, greaterThan(account.right));
    expect(amount.right, rowRect.right - 16);
    // The note sits under the title in the left segment.
    final note = tester.getRect(find.text('午饭'));
    expect(note.top, greaterThan(title.top));
    expect(note.right, lessThanOrEqualTo(account.left));
  });

  testWidgets('the filter bar only exists while a filter is active', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createExpense(amount: 100);
    await pumpLedger(tester);
    expect(find.byKey(const Key('filterChipBarClear')), findsNothing);

    await pumpLedger(
      tester,
      filter: const TransactionFilter(
        kinds: <TransactionKind>{TransactionKind.expense},
      ),
    );
    expect(find.byKey(const Key('filterChipBarClear')), findsOneWidget);
    expect(find.text('类型 支出'), findsOneWidget);
    expect(tester.getSize(find.byType(FilterChipBar)).height, 44);

    await tester.tap(find.byKey(const Key('filterChipBarClear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('filterChipBarClear')), findsNothing);
  });

  testWidgets('filter bar and pending row still leave four rows on screen', (
    WidgetTester tester,
  ) async {
    useViewport(tester, const Size(400, 700));
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    cny = fixture.sourceAccountId;
    final accountCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '日用',
        colorRgb: 0x336699,
        builtinIconKey: null,
      ),
    );
    for (var index = 0; index < 8; index++) {
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: cny,
          destinationAccountId: null,
          amountMinor: 100 + index,
          destinationAmountMinor: null,
          categoryId: accountCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 6, 5, index),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
    }
    // A plan whose category is hidden fails to post and stays pending, which
    // keeps the warning row on screen next to the filter bar.
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        frequency: ScheduledFrequency.daily,
        startDate: '2026-12-01',
      ),
    );
    await ledger.store.categories.setCategoryHidden(fixture.categoryId, true);
    ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 5, 4);
    final now = ledger.timeSource.nowUtc().millisecondsSinceEpoch;
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(
      await ledger.store.scheduledOccurrences.loadPendingOccurrences(),
      isNotEmpty,
    );

    await pumpLedger(
      tester,
      filter: const TransactionFilter(
        kinds: <TransactionKind>{TransactionKind.expense},
      ),
    );

    expect(find.text('类型 支出'), findsOneWidget);
    final banner = find.byKey(const Key('ledgerPendingBanner'));
    expect(banner, findsOneWidget);
    expect(tester.getSize(banner).height, 40);
    // Four rows are fully inside the first screen with both present.
    final rows = tester.widgetList<TransactionTile>(
      find.byType(TransactionTile),
    );
    expect(rows.length, greaterThanOrEqualTo(4));
    final fourth = tester.getRect(find.byType(TransactionTile).at(3));
    expect(fourth.bottom, lessThanOrEqualTo(700));
  });

  testWidgets('an expanded window keeps the list beside the detail pane', (
    WidgetTester tester,
  ) async {
    useViewport(tester, kExpandedViewportSize);
    await openLedger();
    final id = await createExpense(amount: 100);
    await pumpLedger(tester);

    // Nothing selected: the pane reports the range and guides to entry.
    expect(find.byKey(const Key('ledgerPaneOverview')), findsOneWidget);
    expect(find.text('已加载 1 笔'), findsOneWidget);
    expect(find.byKey(const Key('ledgerPaneEntry')), findsOneWidget);
    expect(find.text('流水详情'), findsNothing);

    await tester.tap(find.byKey(Key('ledgerRow-$id')));
    await tester.pumpAndSettle();
    // The row opens inline; the list is not pushed out of view.
    expect(find.text('流水详情'), findsOneWidget);
    expect(find.byKey(Key('ledgerRow-$id')), findsOneWidget);
    expect(find.byKey(const Key('ledgerPaneOverview')), findsNothing);

    // Editing still pushes the full form, and both panes catch up afterwards.
    await tester.tap(find.byTooltip('编辑'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transactionAmount')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('transactionAmount')), '123');
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();

    expect(find.text('流水详情'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(Key('ledgerRow-$id')),
        matching: find.textContaining('-¥123.00'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a long press gathers a row without moving any text', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createExpense(amount: 100);
    await createExpense(amount: 200, hour: 11);
    await pumpLedger(tester);
    final titleBefore = tester.getTopLeft(find.text('餐饮').first);

    await gatherByLongPress(tester);

    expect(find.text('已选 1 笔'), findsOneWidget);
    expect(tester.getTopLeft(find.text('餐饮').first), titleBefore);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    // The record action shrank away and the action bar slid in.
    expect(find.byKey(const Key('ledgerFab')), findsNothing);
    expect(find.byKey(const Key('ledgerSelectionBar')), findsOneWidget);
    expect(find.byKey(const Key('ledgerBatchBarCategory')), findsOneWidget);
    expect(find.byKey(const Key('ledgerBatchBarDelete')), findsOneWidget);
  });

  testWidgets('select all covers the loaded rows and can be undone', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createExpense(amount: 100);
    await createExpense(amount: 200, hour: 11);
    await pumpLedger(tester);
    await gatherByLongPress(tester);
    expect(find.text('已选 1 笔'), findsOneWidget);
    expect(find.text('全选当前已加载 (2)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ledgerSelectAll')));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 笔'), findsOneWidget);
    expect(find.text('取消全选当前已加载 (2)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ledgerSelectAll')));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 笔'), findsOneWidget);
    expect(find.text('全选当前已加载 (2)'), findsOneWidget);
  });

  testWidgets('pulling does not refresh while rows are gathered', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await createExpense(amount: 100);
    await pumpLedger(tester);

    bool acceptsNotification() {
      final indicator = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      final scrollable = tester.element(find.byType(CustomScrollView));
      return indicator.notificationPredicate(
        ScrollUpdateNotification(
          metrics: FixedScrollMetrics(
            minScrollExtent: 0,
            maxScrollExtent: 1000,
            pixels: 0,
            viewportDimension: 600,
            axisDirection: AxisDirection.down,
            devicePixelRatio: 1,
          ),
          context: scrollable,
        ),
      );
    }

    expect(acceptsNotification(), isTrue);
    await gatherByLongPress(tester);
    expect(acceptsNotification(), isFalse);
    // The gathered page and the row itself stay untouched.
    expect(find.text('已选 1 笔'), findsOneWidget);
    expect(find.text('-¥1.00'), findsOneWidget);
  });
}
