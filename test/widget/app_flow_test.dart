import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/database/ledger_database_exceptions.dart';
import 'package:where_my_money/data/database/ledger_database_opener.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/core/motion.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  Future<LedgerStore> Function() openLedger,
) async {
  await tester.pumpWidget(WhereMyMoneyApp(openLedger: openLedger));
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  useCompactFileViewport();
  testWidgets('first launch lands on the ledger and shows the account entry', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    await _pumpApp(tester, () async => ledger.store);
    addTearDown(() => _disposeApp(tester));

    expect(find.text('还没有资金账户'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '创建账户'), findsOneWidget);
    expect(find.text('流水'), findsWidgets);
    expect(find.text('账户'), findsWidgets);
    expect(find.text('模板与计划'), findsWidgets);
    expect(find.text('设置'), findsWidgets);
  });

  testWidgets('empty tabs show their placeholder states', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    await _pumpApp(tester, () async => ledger.store);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.byKey(const Key('navPlans')));
    await tester.pumpAndSettle();
    expect(find.text('还没有普通模板'), findsOneWidget);
    await tester.tap(find.text('计划交易'));
    await tester.pumpAndSettle();
    expect(find.textContaining('周期计划'), findsOneWidget);

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    expect(find.text('还没有账户'), findsOneWidget);
  });

  testWidgets('a blocked save shakes the form and keeps the field visible', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    await _pumpApp(tester, () async => ledger.store);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.widgetWithText(FilledButton, '创建账户'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('accountFormName')), '零钱');
    await tester.tap(find.byKey(const Key('accountFormSave')));
    await tester.pumpAndSettle();

    // Submitting without an amount is blocked: the amount error shows, the
    // field stays in the viewport and the body runs its damping shake once.
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pump();
    expect(find.text('请输入金额'), findsOneWidget);
    final shake = tester.widget<MotionShake>(find.byType(MotionShake));
    expect(shake.trigger, greaterThan(0));
    expect(
      tester.getRect(find.byKey(const Key('transactionAmount'))).top,
      greaterThanOrEqualTo(0),
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
    'creates the first account and continues to the transaction form',
    (WidgetTester tester) async {
      final ledger = await openTestLedger();
      await _pumpApp(tester, () async => ledger.store);
      addTearDown(() => _disposeApp(tester));

      await tester.tap(find.widgetWithText(FilledButton, '创建账户'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('accountFormName')), '零钱');
      await tester.tap(find.byKey(const Key('accountFormSave')));
      await tester.pumpAndSettle();

      // A new account continues into the first transaction form.
      expect(find.text('记一笔'), findsOneWidget);
      expect(find.text('当前类型暂无可用分类，可在选择器中添加预设或新建。'), findsOneWidget);

      // Any input makes the form dirty; backing out asks for confirmation.
      await tester.enterText(find.byKey(const Key('transactionAmount')), '10');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的更改'), findsOneWidget);
      await tester.tap(find.text('放弃'));
      await tester.pumpAndSettle();
      expect(find.text('还没有流水'), findsOneWidget);

      await tester.tap(find.byKey(const Key('navAccounts')));
      await tester.pumpAndSettle();
      expect(find.text('零钱'), findsOneWidget);
    },
  );

  testWidgets('records the first expense using preset categories', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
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
    await _pumpApp(tester, () async => ledger.store);
    addTearDown(() => _disposeApp(tester));

    expect(find.text('还没有流水'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ledgerFab')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('transactionAmount')), '50');
    await tester.tap(find.byKey(const Key('transactionCategory')));
    await tester.pumpAndSettle();

    // No categories yet: import the bundled presets from the picker.
    expect(find.text('当前类型没有可用分类'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '添加预设分类'));
    await tester.pumpAndSettle();
    expect(find.text('食品饮料'), findsOneWidget);
    await tester.tap(find.text('食品饮料'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('食品').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();

    expect(find.text('食品'), findsOneWidget);
    // The overview components repeat the same amount, so the list is scoped.
    expect(
      find.descendant(
        of: find.byKey(const Key('ledgerList')),
        matching: find.text('-¥50.00'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    expect(find.text('-¥50.00'), findsWidgets);
  });

  testWidgets('keeps invalid amount input and reports the allowed precision', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    await _pumpApp(tester, () async => ledger.store);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.byKey(const Key('ledgerFab')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('transactionAmount')),
      '12.345',
    );
    await tester.tap(find.byKey(const Key('transactionCategory')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择一级分类「餐饮」'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();

    expect(find.textContaining('2 位小数'), findsOneWidget);
    expect(find.text('12.345'), findsOneWidget);
    expect(find.text('记一笔'), findsOneWidget);
  });

  testWidgets('credit card display setting updates the account list', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 6, 1),
      timezoneId: 'Asia/Shanghai',
    );
    await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '信用卡',
        type: AccountType.creditCard,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'credit_card',
        creditLimitMinor: 500000,
        statementDay: 20,
        initialBalanceMinor: -80000,
        openingBalanceTime: opening,
      ),
    );
    await _pumpApp(tester, () async => ledger.store);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    expect(find.text('欠款'), findsOneWidget);
    expect(find.text('¥800.00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('navSettings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示可用额度'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('navAccounts')));
    await tester.pumpAndSettle();
    expect(find.text('可用'), findsOneWidget);
    expect(find.text('¥4,200.00'), findsOneWidget);
  });

  testWidgets('filters by note and clears back to the full list', (
    WidgetTester tester,
  ) async {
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
        initialBalanceMinor: 0,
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
    for (final note in <String>['早餐', '地铁']) {
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: accountId,
          destinationAccountId: null,
          amountMinor: 100,
          destinationAmountMinor: null,
          categoryId: categoryId,
          occurredAt: opening,
          note: note,
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
    }
    await _pumpApp(tester, () async => ledger.store);
    addTearDown(() => _disposeApp(tester));

    // The note is the extra fact of the two line summary.
    expect(find.textContaining('早餐'), findsOneWidget);
    expect(find.textContaining('地铁'), findsOneWidget);

    await tester.tap(find.byTooltip('筛选'));
    await tester.pumpAndSettle();
    // The main condition list scrolls vertically; the tag mode control has its
    // own horizontal scroller, so pick the outer one explicitly.
    await tester.scrollUntilVisible(
      find.byKey(const Key('filterNote')),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(find.byKey(const Key('filterNote')), '早餐');
    await tester.tap(find.byKey(const Key('filterApply')));
    await tester.pumpAndSettle();

    // Only the row of the matching note remains; the filter bar also names it.
    expect(find.textContaining('· 早餐'), findsOneWidget);
    expect(find.textContaining('地铁'), findsNothing);
    expect(find.textContaining('备注包含'), findsOneWidget);

    // The active condition bar clears from its fixed trailing button.
    await tester.tap(find.byKey(const Key('filterChipBarClear')));
    await tester.pumpAndSettle();
    expect(find.textContaining('· 地铁'), findsOneWidget);
  });

  testWidgets('open failure explains the problem and retries', (
    WidgetTester tester,
  ) async {
    final ledger = await openTestLedger();
    var attempts = 0;
    await _pumpApp(tester, () async {
      attempts++;
      if (attempts == 1) {
        throw const LedgerOpenException('测试用的打开失败');
      }
      return ledger.store;
    });
    addTearDown(() => _disposeApp(tester));

    expect(find.text('账本打开失败'), findsOneWidget);
    expect(find.text('测试用的打开失败'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('还没有资金账户'), findsOneWidget);
  });

  testWidgets('a newer ledger asks the user to upgrade', (
    WidgetTester tester,
  ) async {
    await _pumpApp(
      tester,
      () async => throw const LedgerVersionTooNewException(
        fileVersion: 2,
        supportedVersion: 1,
      ),
    );
    expect(find.text('需要升级应用'), findsOneWidget);
    expect(find.textContaining('请升级应用'), findsOneWidget);
  });
}
