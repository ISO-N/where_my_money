import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/test_ledger.dart';

Future<void> _pumpApp(WidgetTester tester, LedgerStore store) async {
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(WhereMyMoneyApp(openLedger: () async => store));
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

class _TagFixture {
  const _TagFixture({
    required this.ledger,
    required this.accountId,
    required this.categoryId,
    required this.groupId,
    required this.trip,
    required this.report,
    required this.bothId,
    required this.onlyTripId,
    required this.plainId,
  });

  final TestLedger ledger;
  final int accountId;
  final int categoryId;
  final int groupId;
  final int trip;
  final int report;
  final int bothId;
  final int onlyTripId;
  final int plainId;
}

Future<_TagFixture> _createFixture() async {
  final ledger = await openTestLedger();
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
      builtinIconKey: null,
    ),
  );
  final groupId = await ledger.store.tags.createGroup(
    const TagGroupDraft(name: '工作'),
  );
  final trip = await ledger.store.tags.createTag(
    TagDraft(groupId: groupId, name: '出差'),
  );
  final report = await ledger.store.tags.createTag(
    TagDraft(groupId: groupId, name: '报销'),
  );
  Future<int> create({
    required String note,
    required int day,
    Set<int> tags = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 1000,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime(2026, 6, day, 10),
          timezoneId: 'Asia/Shanghai',
        ),
        note: note,
        isOpeningBalance: false,
        tagIds: tags,
      ),
    );
  }

  final bothId = await create(note: '出差报销', day: 2, tags: <int>{trip, report});
  final onlyTripId = await create(note: '出差', day: 3, tags: <int>{trip});
  final plainId = await create(note: '普通', day: 4);
  return _TagFixture(
    ledger: ledger,
    accountId: accountId,
    categoryId: categoryId,
    groupId: groupId,
    trip: trip,
    report: report,
    bothId: bothId,
    onlyTripId: onlyTripId,
    plainId: plainId,
  );
}

Future<void> _openFilter(WidgetTester tester) async {
  await tester.tap(find.byTooltip('筛选'));
  await tester.pumpAndSettle();
}

Future<void> _selectTagInPicker(
  WidgetTester tester, {
  required int groupId,
  required int tagId,
  bool expandGroup = true,
}) async {
  if (expandGroup) {
    await tester.tap(find.byKey(Key('tagPickerGroup-$groupId')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(Key('tagPickerTag-$tagId')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('tagPickerConfirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tags can be chosen, shown and edited on a transaction', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ledger = await openTestLedger();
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
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    final trip = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出差'),
    );
    expect(accountId, greaterThan(0));
    expect(categoryId, greaterThan(0));
    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.byKey(const Key('ledgerFab')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('transactionAmount')), '50');
    await tester.tap(find.byKey(const Key('transactionCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择一级分类「餐饮」'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionTags')));
    await tester.pumpAndSettle();
    await _selectTagInPicker(tester, groupId: groupId, tagId: trip);
    expect(find.text('出差'), findsOneWidget);
    expect(find.text('已选 1 / 10'), findsOneWidget);
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    // The tag is the extra fact of the row's summary line.
    expect(find.textContaining('标签：出差'), findsOneWidget);

    // Detail shows the tag; the edit form preloads it and changing the type
    // keeps the selection.
    await tester.tap(find.text('餐饮').last);
    await tester.pumpAndSettle();
    expect(find.text('流水详情'), findsOneWidget);
    expect(find.text('标签'), findsOneWidget);
    expect(find.text('出差'), findsOneWidget);
    await tester.tap(find.byTooltip('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('出差'), findsOneWidget);
    await tester.tap(find.text('转账'));
    await tester.pumpAndSettle();
    expect(find.text('出差'), findsOneWidget);

    // Leaving with only the type changed asks before discarding.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的更改'), findsOneWidget);
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    expect(find.text('流水详情'), findsOneWidget);

    // Removing the only tag is also an unsaved change.
    await tester.tap(find.byTooltip('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionTags')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagPickerTag-$trip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();
    expect(find.text('出差'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的更改'), findsOneWidget);
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    // The discarded change did not touch the saved tag.
    expect(find.text('出差'), findsOneWidget);
  });

  testWidgets('a newly selected hidden tag is localized and keeps input', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _createFixture();
    final ledger = fixture.ledger;
    addTearDown(ledger.close);
    final second = await ledger.store.tags.createTag(
      TagDraft(groupId: fixture.groupId, name: '晚点隐藏'),
    );
    await _pumpApp(tester, ledger.store);
    addTearDown(() => _disposeApp(tester));

    // The row shows its tags as the single extra fact, so the row is located
    // by that summary instead of the note text.
    await tester.tap(find.textContaining('标签：出差、报销'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionTags')));
    await tester.pumpAndSettle();
    // Existing tags keep their group expanded.
    await tester.tap(find.byKey(Key('tagPickerTag-$second')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();
    await ledger.store.tags.setTagHidden(second, true);

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    expect(find.textContaining('标签已隐藏'), findsWidgets);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('transactionAmount')))
          .controller!
          .text,
      '10.00',
    );
    final saved = await ledger.store.transactions.findTransaction(
      fixture.bothId,
    );
    expect(saved?.tags.map((tag) => tag.id), <int>[
      fixture.trip,
      fixture.report,
    ]);
  });

  testWidgets('filter modes, independent clearing and tag renaming refresh', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _createFixture();
    addTearDown(fixture.ledger.close);
    await _pumpApp(tester, fixture.ledger.store);
    addTearDown(() => _disposeApp(tester));

    // Hidden tag and hidden category still participate in history filtering.
    await fixture.ledger.store.tags.setTagHidden(fixture.trip, true);
    await fixture.ledger.store.categories.setCategoryHidden(
      fixture.categoryId,
      true,
    );

    await _openFilter(tester);
    await tester.enterText(find.byKey(const Key('filterNote')), '出差');
    await tester.tap(find.byKey(const Key('filterPickTags')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('tagPickerGroup-${fixture.groupId}')));
    await tester.pumpAndSettle();
    expect(find.text('出差'), findsOneWidget);
    expect(find.text('已隐藏'), findsOneWidget);
    await _selectTagInPicker(
      tester,
      groupId: fixture.groupId,
      tagId: fixture.trip,
      expandGroup: false,
    );
    await tester.tap(find.text('包含任一'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();

    expect(find.textContaining('标签 出差（包含任一）'), findsOneWidget);
    expect(find.textContaining('备注包含「出差」'), findsOneWidget);
    expect(find.text('共 2 笔'), findsOneWidget);
    expect(find.text('已隐藏'), findsWidgets);

    // Cancelling the filter page keeps the applied condition.
    await _openFilter(tester);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('标签 出差（包含任一）'), findsOneWidget);

    // Renaming the tag is reflected after returning to the ledger tab.
    await fixture.ledger.store.tags.updateTag(
      fixture.trip,
      TagUpdate(groupId: fixture.groupId, name: '出差改'),
    );
    await tester.tap(find.byKey(const Key('navSettings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('navLedger')));
    await tester.pumpAndSettle();
    expect(find.textContaining('标签 出差改（包含任一）'), findsOneWidget);

    // Clearing only the tag condition keeps the note condition.
    await _openFilter(tester);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('filterNote')))
          .controller!
          .text,
      '出差',
    );
    await tester.tap(find.byKey(const Key('filterClearTags')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();
    expect(find.textContaining('（包含任一）'), findsNothing);
    expect(find.textContaining('备注包含「出差」'), findsOneWidget);
    expect(find.text('共 2 笔'), findsOneWidget);
  });

  testWidgets('editing a tagged transaction out of the filter refreshes it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = await _createFixture();
    addTearDown(fixture.ledger.close);
    await _pumpApp(tester, fixture.ledger.store);
    addTearDown(() => _disposeApp(tester));

    await _openFilter(tester);
    await tester.tap(find.byKey(const Key('filterPickTags')));
    await tester.pumpAndSettle();
    await _selectTagInPicker(
      tester,
      groupId: fixture.groupId,
      tagId: fixture.trip,
    );
    await tester.tap(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();
    expect(find.text('共 2 笔'), findsOneWidget);

    // The row shows its tags as the single extra fact, so the row is located
    // by that summary instead of the note text.
    await tester.tap(find.textContaining('标签：出差、报销'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionTags')));
    await tester.pumpAndSettle();
    // The group is expanded because the transaction already carries tags.
    await tester.tap(find.byKey(Key('tagPickerTag-${fixture.trip}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    expect(find.text('流水详情'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // The original filter is kept and the edited row no longer matches.
    expect(find.textContaining('标签 出差'), findsOneWidget);
    expect(find.text('共 1 笔'), findsOneWidget);
    final saved = await fixture.ledger.store.transactions.findTransaction(
      fixture.bothId,
    );
    expect(saved?.tags.map((tag) => tag.id), <int>[fixture.report]);
  });
}
