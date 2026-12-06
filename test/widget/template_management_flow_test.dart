import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/fixtures.dart';
import '../support/test_ledger.dart';

Future<void> _pumpApp(WidgetTester tester, TestLedger ledger) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    WhereMyMoneyApp(openLedger: () async => ledger.store),
  );
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> _openPlans(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('navPlans')));
  await tester.pumpAndSettle();
}

Future<void> _dragFirstRow(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byIcon(Icons.drag_handle).first),
  );
  await tester.pump(const Duration(milliseconds: 200));
  for (var step = 0; step < 10; step++) {
    await gesture.moveBy(const Offset(0, 25));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty plans state creates a template and shows its detail', (
    WidgetTester tester,
  ) async {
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
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    // The four top level entries stay in place.
    expect(find.text('流水'), findsWidgets);
    expect(find.text('账户'), findsWidgets);
    expect(find.text('模板与计划'), findsWidgets);
    expect(find.text('设置'), findsWidgets);

    await _openPlans(tester);
    expect(find.text('还没有普通模板'), findsOneWidget);
    // The plan partition keeps its own tab, with its create and calendar
    // entries and its own empty state.
    expect(find.text('计划交易'), findsOneWidget);
    await tester.tap(find.text('计划交易'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plansCreate')), findsOneWidget);
    expect(find.byKey(const Key('plansCalendarEntry')), findsOneWidget);
    expect(find.text('还没有周期计划'), findsOneWidget);

    await tester.tap(find.text('普通模板'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('templateCreate')));
    await tester.pumpAndSettle();
    expect(find.text('新建模板'), findsWidgets);
    await tester.enterText(find.byKey(const Key('templateName')), '早餐');
    await tester.enterText(find.byKey(const Key('templateAmount')), '15');
    await tester.tap(find.byKey(const Key('templateCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择一级分类「餐饮」'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('templateSave')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('templateTile_1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('templateTile_1')));
    await tester.pumpAndSettle();
    expect(find.text('模板详情'), findsOneWidget);
    expect(find.text('早餐'), findsOneWidget);
    expect(find.text('现金'), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('支出'), findsOneWidget);
    final stored = await ledger.store.templates.loadTemplates();
    expect(stored.single.template.name, '早餐');
    expect(stored.single.template.sourceAccountId, accountId);
    expect(stored.single.template.categoryId, categoryId);
    // Creating and viewing a template never writes a transaction.
    final rows = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(rows.read<int>('c'), 0);
  });

  testWidgets('management hides, restores, sorts and deletes templates', (
    WidgetTester tester,
  ) async {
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
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    Future<int> template(String name) => ledger.store.templates.createTemplate(
      TransactionTemplateDraft(
        name: name,
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        sourceCurrency: CurrencyReview.of(cny),
        amountMinor: 1500,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: categoryId,
        note: '',
        tagIds: const <int>{},
      ),
    );
    final first = await template('早餐');
    final second = await template('午餐');
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await _openPlans(tester);
    expect(find.byKey(Key('templateTile_$first')), findsOneWidget);
    expect(find.byKey(Key('templateTile_$second')), findsOneWidget);

    await tester.tap(find.byKey(const Key('templateManageEntry')));
    await tester.pumpAndSettle();
    expect(find.text('模板管理'), findsOneWidget);
    expect(find.byKey(Key('manageTemplate_$first')), findsOneWidget);

    // Hide the second template; it stays reachable in management only.
    await tester.tap(find.byKey(Key('manageTemplate_$second')));
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byType(Scaffold).last),
    ).pop();
    await tester.pumpAndSettle();
    final secondMenu = find.descendant(
      of: find.byKey(Key('manageTemplate_$second')),
      matching: find.byType(PopupMenuButton<String>),
    );
    await tester.tap(secondMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('隐藏模板').last);
    await tester.pumpAndSettle();
    expect(find.text('已隐藏'), findsOneWidget);

    // The daily list only offers the visible subset.
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(Key('templateTile_$first')), findsOneWidget);
    expect(find.byKey(Key('templateTile_$second')), findsNothing);

    // Restore from management and confirm the original identity returns.
    await tester.tap(find.byKey(const Key('templateManageEntry')));
    await tester.pumpAndSettle();
    await tester.tap(secondMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复模板').last);
    await tester.pumpAndSettle();
    final restored = await ledger.store.templates.findTemplate(second);
    expect(restored!.template.hidden, isFalse);
    expect(restored.template.name, '午餐');

    // Reorder through the shared sort page.
    await tester.tap(find.byKey(const Key('templateSort')));
    await tester.pumpAndSettle();
    expect(find.text('模板排序'), findsOneWidget);
    await _dragFirstRow(tester);
    // Let the transient message from the previous step clear so it cannot
    // cover the fixed submit area.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final ordered = await ledger.store.templates.loadTemplates();
    expect(ordered.first.template.id, second);

    // Delete the first template after confirmation.
    final firstMenu = find.descendant(
      of: find.byKey(Key('manageTemplate_$first')),
      matching: find.byType(PopupMenuButton<String>),
    );
    await tester.tap(firstMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除模板').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('manageTemplate_$first')), findsNothing);
    expect(await ledger.store.templates.loadTemplates(), hasLength(1));
  });

  testWidgets('the form keeps input on cancel and asks before discarding', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    addTearDown(ledger.close);
    await ledger.store.accounts.createAccount(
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
    await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await _openPlans(tester);
    await tester.tap(find.byKey(const Key('templateCreate')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('templateName')), '草稿模板');

    // Cancelling the category picker keeps the current input untouched.
    await tester.tap(find.byKey(const Key('templateCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    expect(find.text('草稿模板'), findsWidgets);

    // Leaving with unsaved input asks first; cancel keeps the form.
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的模板'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.text('草稿模板'), findsWidgets);

    // Confirming the discard writes nothing at all.
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '放弃'));
    await tester.pumpAndSettle();
    expect(find.text('还没有普通模板'), findsOneWidget);
    expect(await ledger.store.templates.loadTemplates(), isEmpty);
    final drafts = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_drafts')
        .getSingle();
    expect(drafts.read<int>('c'), 0);
  });

  testWidgets('a template only dependency opens its detail and stays blocking', (
    WidgetTester tester,
  ) async {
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
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    await ledger.store.templates.createTemplate(
      TransactionTemplateDraft(
        name: '早餐模板',
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        sourceCurrency: CurrencyReview.of(cny),
        amountMinor: 1500,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: categoryId,
        note: '',
        tagIds: const <int>{},
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('现金').last);
    await tester.pumpAndSettle();
    // Deleting lives in the account detail overflow menu.
    await tester.tap(find.byKey(const Key('accountOverflowMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('accountDelete')));
    await tester.pumpAndSettle();
    expect(find.text('无法删除账户'), findsOneWidget);
    expect(find.textContaining('查看相关模板'), findsOneWidget);

    await tester.tap(find.byKey(const Key('blockerOpenTemplates')));
    await tester.pumpAndSettle();
    expect(find.text('模板详情'), findsOneWidget);
    expect(find.text('早餐模板'), findsOneWidget);

    // Returning re-reads the dependencies; the account is still blocked.
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    expect(find.text('无法删除账户'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '关闭'));
    await tester.pumpAndSettle();
    expect(await ledger.store.accounts.findAccount(accountId), isNotNull);
  });
}
