import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/accounts/views/account_detail_page.dart';
import 'package:where_my_money/ui/features/accounts/views/account_migration_page.dart';
import 'package:where_my_money/ui/features/accounts/views/account_reconciliation_page.dart';

import '../support/test_ledger.dart';
import '../support/viewport.dart';
import '../support/page_wiring.dart';

const String kZone = 'Asia/Shanghai';

void main() {
  useCompactFileViewport();
  late TestLedger ledger;
  late int cnyA;
  late int cnyB;
  late int expenseCategory;

  int ms(int month, int day, {int hour = 10}) =>
      DateTime.utc(2026, month, day, hour - 8).millisecondsSinceEpoch;

  Future<int> newAccount({
    String currency = 'CNY',
    String name = '账户',
    AccountType type = AccountType.checking,
    int initial = 0,
    int? creditLimitMinor,
    int? statementDay,
  }) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: type,
        currencyCode: currency,
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: creditLimitMinor,
        statementDay: statementDay,
        initialBalanceMinor: initial,
        openingBalanceTime: initial == 0
            ? null
            : ledger.store.timeService.startOfDay(
                date: DateTime.utc(2026, 5, 1),
                timezoneId: kZone,
              ),
      ),
    );
  }

  Future<int> addExpense({
    int? accountId,
    int amount = 1000,
    int month = 6,
    int day = 10,
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId ?? cnyA,
        destinationAccountId: null,
        amountMinor: amount,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        occurredAt: ledger.store.timeService.resolveLocal(
          wall: DateTime.utc(2026, month, day, 10),
          timezoneId: kZone,
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<void> confirmUpTo(int accountId, String end) async {
    final preview = await ledger.store.reconcile.preview(
      accountId: accountId,
      startDate: '2026-01-01',
      endDate: end,
      timezoneId: kZone,
    );
    await ledger.store.reconcile.confirm(preview.token);
  }

  Future<void> markReview(int accountId, int reviewFromMs) async {
    await ledger.database.customStatement(
      'UPDATE account_reconciliations SET review_from_ms = ? '
      'WHERE account_id = ?',
      <Object?>[reviewFromMs, accountId],
    );
  }

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    // A taller surface keeps the reconciliation header, the pinned balance bar
    // and the lazy entry rows visible in one viewport.
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pumpAndSettle();
  }

  /// Host with an 'open' button so a page can pop back to something.
  Future<void> pumpHosted(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Center(
              child: TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => page)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Scrolls the page's single list until [finder] is on screen.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> enterDate(WidgetTester tester, Key field, String value) async {
    await tester.enterText(find.byKey(field), value);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    cnyA = await newAccount(name: '现金A');
    cnyB = await newAccount(name: '现金B');
    await newAccount(currency: 'USD', name: '美元');
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
  }

  group('account detail summary', () {
    testWidgets('a never reconciled account shows the count and both entries', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await addExpense();
      await addExpense(amount: 2000, day: 12);
      await addExpense(amount: 3000, day: 15);

      await pumpPage(
        tester,
        AccountDetailPage(deps: accountsDepsFor(ledger.store), accountId: cnyA),
      );

      expect(find.byKey(const Key('accountReconciliationSummary')), findsOne);
      expect(find.text('从未对账'), findsOne);
      expect(find.text('3 笔'), findsWidgets);
      expect(find.byKey(const Key('accountReconcileEntry')), findsOne);
      expect(find.byKey(const Key('accountMigrationEntry')), findsOne);
      expect(find.byKey(const Key('accountNeedsReview')), findsNothing);
      expect(find.text('迁移全部流水'), findsOne);
    });

    testWidgets('a review reminder stays visible with zero pending rows', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await confirmUpTo(cnyA, '2026-06-30');
      await markReview(cnyA, ms(6, 3));

      await pumpPage(
        tester,
        AccountDetailPage(deps: accountsDepsFor(ledger.store), accountId: cnyA),
      );

      expect(find.byKey(const Key('accountNeedsReview')), findsOne);
      expect(find.text('0 笔'), findsOne);
      expect(find.textContaining('需要复核'), findsWidgets);
    });

    testWidgets('a credit card shows its signed book balance', (
      WidgetTester tester,
    ) async {
      await openLedger();
      final card = await newAccount(
        name: '信用卡',
        type: AccountType.creditCard,
        creditLimitMinor: 100000,
        statementDay: 10,
      );
      await addExpense(accountId: card, amount: 5000);

      await pumpPage(
        tester,
        AccountDetailPage(deps: accountsDepsFor(ledger.store), accountId: card),
      );

      expect(find.byKey(const Key('accountReconciliationSummary')), findsOne);
      // The summary keeps the signed balance instead of the debt presentation.
      expect(find.text('-¥50.00'), findsWidgets);
    });

    testWidgets(
      'a hidden account keeps its reconciliation and migration entries',
      (WidgetTester tester) async {
        await openLedger();
        await addExpense();
        await ledger.store.accounts.setAccountHidden(cnyA, true);

        await pumpPage(
          tester,
          AccountDetailPage(
            deps: accountsDepsFor(ledger.store),
            accountId: cnyA,
          ),
        );

        expect(find.byKey(const Key('accountReconcileEntry')), findsOne);
        expect(find.byKey(const Key('accountMigrationEntry')), findsOne);

        await tester.tap(find.byKey(const Key('accountReconcileEntry')));
        await tester.pumpAndSettle();
        expect(find.textContaining('对账'), findsWidgets);
        expect(find.textContaining('未对账'), findsWidgets);
      },
    );
  });

  group('reconciliation page', () {
    testWidgets('invalid input keeps the text and shows a located error', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await pumpPage(
        tester,
        AccountReconciliationPage(
          deps: accountsDepsFor(ledger.store),
          accountId: cnyA,
        ),
      );

      await enterDate(tester, const Key('reconcileStart'), '2026-02-30');
      expect(find.text('请输入核对起始日'), findsOne);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('reconcileStart')))
            .controller!
            .text,
        '2026-02-30',
      );
      expect(find.byKey(const Key('reconcileClosing')), findsNothing);

      // Fixing the input previews again.
      await enterDate(tester, const Key('reconcileStart'), '2026-06-01');
      expect(find.byKey(const Key('reconcileClosing')), findsOne);
    });

    testWidgets('boundaries and entries follow the inclusive start and '
        'exclusive end', (WidgetTester tester) async {
      await openLedger();
      // Before the range, at the start, inside, and at the ending instant.
      await addExpense(amount: 100, month: 5, day: 31);
      await addExpense(amount: 200, month: 6, day: 1);
      await addExpense(amount: 300, month: 6, day: 20);
      // A row at the exclusive end (2026-07-01 00:00 Shanghai) is excluded.
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: cnyA,
          destinationAccountId: null,
          amountMinor: 400,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 7, 1),
            timezoneId: kZone,
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );

      await pumpPage(
        tester,
        AccountReconciliationPage(
          deps: accountsDepsFor(ledger.store),
          accountId: cnyA,
        ),
      );
      await enterDate(tester, const Key('reconcileStart'), '2026-06-01');
      await enterDate(tester, const Key('reconcileEnd'), '2026-06-30');

      expect(find.text('期初余额'), findsOne);
      expect(find.text('期末余额'), findsOne);
      // Opening is the May 31 row alone.
      expect(find.text('-1.00 CNY'), findsOne);
      expect(find.text('-2.00 CNY'), findsOne);
      expect(find.text('余额 -3.00 CNY'), findsOne);
      expect(find.text('-3.00 CNY'), findsOne);
      expect(find.text('-4.00 CNY'), findsNothing);
      // Opening 100 + 200 + 300 = 600 out of the account.
      expect(
        tester.widget<Text>(find.byKey(const Key('reconcileClosing'))).data,
        '-6.00 CNY',
      );
    });

    testWidgets('a zero difference row is rendered as a real row', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await addExpense(amount: 500, month: 6, day: 10);
      await ledger.database.customStatement(
        'INSERT INTO transactions (kind, source_account_id, currency_code, '
        'amount_minor, occurred_at_ms, local_date, timezone_id, '
        'utc_offset_minutes, note, is_opening_balance, created_at_ms, '
        'updated_at_ms) VALUES (?, ?, ?, 0, ?, ?, ?, 480, ?, 0, ?, ?)',
        <Object?>[
          'adjustment',
          cnyA,
          'CNY',
          ms(6, 11),
          '2026-06-11',
          kZone,
          '零差额',
          ms(6, 11),
          ms(6, 11),
        ],
      );

      await pumpPage(
        tester,
        AccountReconciliationPage(
          deps: accountsDepsFor(ledger.store),
          accountId: cnyA,
        ),
      );
      await enterDate(tester, const Key('reconcileStart'), '2026-06-01');
      await enterDate(tester, const Key('reconcileEnd'), '2026-06-30');

      expect(find.textContaining('余额调整'), findsWidgets);
      // The opening balance and the zero difference row both read 0.00.
      expect(find.text('0.00 CNY'), findsNWidgets(2));
      expect(
        tester.widget<Text>(find.byKey(const Key('reconcileClosing'))).data,
        '-5.00 CNY',
      );
    });

    testWidgets('a stale preview is refreshed and must be confirmed again', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await addExpense(amount: 500, month: 6, day: 10);
      await pumpPage(
        tester,
        AccountReconciliationPage(
          deps: accountsDepsFor(ledger.store),
          accountId: cnyA,
        ),
      );
      await enterDate(tester, const Key('reconcileStart'), '2026-06-01');
      await enterDate(tester, const Key('reconcileEnd'), '2026-06-30');

      // A write behind the page invalidates the preview on screen.
      await addExpense(amount: 100, month: 6, day: 12);
      await scrollTo(tester, find.byKey(const Key('reconcileConfirm')));
      await tester.tap(find.byKey(const Key('reconcileConfirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();

      expect(find.textContaining('流水已变化'), findsWidgets);
      // Nothing was saved by the rejected attempt.
      expect((await ledger.store.reconcile.loadSummary(cnyA)).state, isNull);

      // The refreshed preview can be confirmed.
      await scrollTo(tester, find.byKey(const Key('reconcileConfirm')));
      await tester.tap(find.byKey(const Key('reconcileConfirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();

      expect(find.textContaining('2026-06-30'), findsWidgets);
      final state = await ledger.store.reconcile.loadSummary(cnyA);
      expect(state.state!.confirmedLocalDate, '2026-06-30');
    });
  });

  group('adjustment prefill', () {
    testWidgets('the adjustment form starts at the last representable minute', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await addExpense(amount: 500, month: 6, day: 10);
      await pumpPage(
        tester,
        AccountReconciliationPage(
          deps: accountsDepsFor(ledger.store),
          accountId: cnyA,
        ),
      );
      await enterDate(tester, const Key('reconcileStart'), '2026-06-01');
      await enterDate(tester, const Key('reconcileEnd'), '2026-06-30');

      await scrollTo(tester, find.byKey(const Key('reconcileAdjust')));
      await tester.tap(find.byKey(const Key('reconcileAdjust')));
      await tester.pumpAndSettle();

      // The target field is prefilled and the time is the last representable
      // minute of the cutoff day. The field is checked before scrolling: the
      // long form may move it offstage later.
      expect(find.text('目标余额'), findsWidgets);
      await scrollTo(tester, find.text('发生时间'));
      expect(find.text('2026-06-30 23:59'), findsOne);

      // Cancelling returns to the same range without writing.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('reconcileEnd')))
            .controller!
            .text,
        '2026-06-30',
      );
      final rows = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transactions')
          .getSingle();
      expect(rows.read<int>('c'), 1);
    });

    testWidgets('a skipped cutoff day asks for another adjustment date', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await pumpPage(
        tester,
        AccountReconciliationPage(
          deps: accountsDepsFor(ledger.store),
          accountId: cnyA,
        ),
      );
      await tester.tap(find.byKey(const Key('reconcileTimezone')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Apia');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pacific/Apia'));
      await tester.pumpAndSettle();

      // 2011-12-30 does not exist in Pacific/Apia.
      await enterDate(tester, const Key('reconcileStart'), '2011-12-30');
      await enterDate(tester, const Key('reconcileEnd'), '2011-12-30');
      await scrollTo(tester, find.byKey(const Key('reconcileAdjust')));
      await tester.tap(find.byKey(const Key('reconcileAdjust')));
      await tester.pumpAndSettle();

      expect(find.textContaining('没有有效时刻'), findsOne);
    });

    testWidgets('a hidden account cannot start a new adjustment', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await ledger.store.accounts.setAccountHidden(cnyA, true);
      await pumpPage(
        tester,
        AccountReconciliationPage(
          deps: accountsDepsFor(ledger.store),
          accountId: cnyA,
        ),
      );
      await enterDate(tester, const Key('reconcileStart'), '2026-06-01');
      await enterDate(tester, const Key('reconcileEnd'), '2026-06-30');
      await scrollTo(tester, find.byKey(const Key('reconcileAdjust')));
      await tester.tap(find.byKey(const Key('reconcileAdjust')));
      await tester.pumpAndSettle();

      // The entry point refuses instead of opening a form that cannot save.
      expect(find.textContaining('已隐藏'), findsOne);
      expect(find.byKey(const Key('transactionTarget')), findsNothing);
      final rows = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transactions')
          .getSingle();
      expect(rows.read<int>('c'), 0);
    });
  });

  group('migration page', () {
    testWidgets('lists only usable same currency targets', (
      WidgetTester tester,
    ) async {
      await openLedger();
      final hiddenTarget = await newAccount(name: '隐藏目标');
      await ledger.store.accounts.setAccountHidden(hiddenTarget, true);
      await addExpense(amount: 500);
      await pumpPage(
        tester,
        AccountMigrationPage(
          deps: accountsDepsFor(ledger.store),
          sourceAccountId: cnyA,
        ),
      );

      await scrollTo(tester, find.byKey(const Key('migrationTarget')));
      await tester.tap(find.byKey(const Key('migrationTarget')));
      await tester.pumpAndSettle();
      expect(find.textContaining('现金B'), findsWidgets);
      expect(find.textContaining('隐藏目标'), findsNothing);
      expect(find.textContaining('美元'), findsNothing);
    });

    testWidgets('shows an empty state when no target is available', (
      WidgetTester tester,
    ) async {
      await openLedger();
      // Remove the only other CNY account.
      await ledger.store.accounts.deleteAccount(cnyB);
      await pumpPage(
        tester,
        AccountMigrationPage(
          deps: accountsDepsFor(ledger.store),
          sourceAccountId: cnyA,
        ),
      );
      expect(find.byKey(const Key('migrationNoTargets')), findsOne);
      expect(find.byKey(const Key('migrationCommit')), findsOne);
    });

    testWidgets('both conflict directions are listed and block the commit', (
      WidgetTester tester,
    ) async {
      await openLedger();
      final forward = await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: cnyA,
          destinationAccountId: null,
          amountMinor: 100,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 6, 5, 10),
            timezoneId: kZone,
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      expect(forward, isPositive);
      // A -> B and B -> A transfers both become B -> B.
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: cnyA,
          destinationAccountId: cnyB,
          amountMinor: 100,
          destinationAmountMinor: 100,
          categoryId: await ledger.store.categories.createCategory(
            const CategoryDraft(
              kind: TransactionKind.transfer,
              parentId: null,
              name: '转账',
              colorRgb: 0x2196F3,
              builtinIconKey: null,
            ),
          ),
          occurredAt: ledger.store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 6, 6, 10),
            timezoneId: kZone,
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      await pumpPage(
        tester,
        AccountMigrationPage(
          deps: accountsDepsFor(ledger.store),
          sourceAccountId: cnyA,
        ),
      );
      await scrollTo(tester, find.byKey(const Key('migrationTarget')));
      await tester.tap(find.byKey(const Key('migrationTarget')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('现金B').last);
      await tester.pumpAndSettle();

      await scrollTo(tester, find.byKey(const Key('migrationCommit')));
      expect(find.textContaining('迁移后会变成同账户转账'), findsNWidgets(2));
      final commit = tester.widget<FilledButton>(
        find.byKey(const Key('migrationCommit')),
      );
      expect(commit.onPressed, isNull);
    });

    testWidgets('a stale migration preview is refreshed before it commits', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await addExpense(amount: 500);
      await pumpPage(
        tester,
        AccountMigrationPage(
          deps: accountsDepsFor(ledger.store),
          sourceAccountId: cnyA,
        ),
      );
      await scrollTo(tester, find.byKey(const Key('migrationTarget')));
      await tester.tap(find.byKey(const Key('migrationTarget')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('现金B').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('1 笔（去重后）'), findsOne);

      // A new source row behind the page invalidates the preview.
      await addExpense(amount: 200, day: 12);
      await scrollTo(tester, find.byKey(const Key('migrationCommit')));
      await tester.tap(find.byKey(const Key('migrationCommit')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '迁移'));
      await tester.pumpAndSettle();

      expect(find.textContaining('流水已变化'), findsWidgets);
      expect(find.textContaining('2 笔（去重后）'), findsOne);

      await scrollTo(tester, find.byKey(const Key('migrationCommit')));
      await tester.tap(find.byKey(const Key('migrationCommit')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '迁移'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已迁移 2 笔流水'), findsWidgets);
      expect(await ledger.store.transactions.accountBalance(cnyA), BigInt.zero);
    });
  });

  group('delete dependency handshake', () {
    testWidgets(
      'migration from the blocked delete dialog releases the delete',
      (WidgetTester tester) async {
        await openLedger();
        await addExpense(amount: 500);
        await pumpHosted(
          tester,
          AccountDetailPage(
            deps: accountsDepsFor(ledger.store),
            accountId: cnyA,
          ),
        );

        await tester.tap(find.byKey(const Key('accountOverflowMenu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('accountDelete')));
        await tester.pumpAndSettle();
        expect(find.text('无法删除账户'), findsOne);
        await tester.tap(find.widgetWithText(OutlinedButton, '迁移全部流水'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('migrationTarget')), findsOne);

        await scrollTo(tester, find.byKey(const Key('migrationTarget')));
        await tester.tap(find.byKey(const Key('migrationTarget')));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('现金B').last);
        await tester.pumpAndSettle();
        await scrollTo(tester, find.byKey(const Key('migrationCommit')));
        await tester.tap(find.byKey(const Key('migrationCommit')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '迁移'));
        await tester.pumpAndSettle();
        // The migration page is left by the user; returning re-reads the delete
        // dependencies and asks for a fresh delete confirmation.
        await tester.pageBack();
        await tester.pumpAndSettle();

        // The delete flow resumes by itself and asks for a fresh confirmation.
        expect(find.text('删除账户'), findsWidgets);
        await tester.tap(find.widgetWithText(FilledButton, '删除'));
        await tester.pumpAndSettle();

        expect(find.text('open'), findsOne);
        expect(await ledger.store.accounts.findAccount(cnyA), isNull);
        expect(
          await ledger.store.transactions.accountBalance(cnyB),
          BigInt.from(-500),
        );
      },
    );

    testWidgets('cancelling the migration writes nothing and keeps the page', (
      WidgetTester tester,
    ) async {
      await openLedger();
      await addExpense(amount: 500);
      await pumpHosted(
        tester,
        AccountMigrationPage(
          deps: accountsDepsFor(ledger.store),
          sourceAccountId: cnyA,
        ),
      );
      await scrollTo(tester, find.byKey(const Key('migrationTarget')));
      await tester.tap(find.byKey(const Key('migrationTarget')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('现金B').last);
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOne);
      expect(
        await ledger.store.transactions.accountBalance(cnyA),
        BigInt.from(-500),
      );
      expect(await ledger.store.transactions.accountBalance(cnyB), BigInt.zero);
    });
  });
}
