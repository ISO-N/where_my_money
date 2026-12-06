import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/ledger/views/transaction_form_page.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int accountId;

  Future<void> openLedger({bool autoSave = true}) async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    accountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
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
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    if (!autoSave) {
      await ledger.store.settings.saveAutoSaveDraft(false);
    }
  }

  /// Pumps a host page and opens the transaction form as a pushed route.
  Future<void> pumpForm(WidgetTester tester, {int? transactionId}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('openForm'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => TransactionFormPage(
                      store: ledger.store,
                      transactionId: transactionId,
                      initialKind: TransactionKind.expense,
                      initialAccountId: accountId,
                    ),
                  ),
                ),
                child: const Text('记一笔'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('openForm')));
    await tester.pumpAndSettle();
  }

  Future<void> settleAutoSave(WidgetTester tester) async {
    await tester.pump(kDraftAutoSaveDelay + const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
  }

  Future<TransactionDraft?> draftOf(DraftSlot slot) async {
    // The draft write is driven by the page's fake async zone; give the
    // database futures a real turn before reading.
    return ledger.store.drafts.find(slot);
  }

  testWidgets('a stored draft is offered and restored into the form', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      const TransactionDraftPayload.single(
        DraftFormPayload(
          kind: TransactionKind.expense,
          amountText: '42',
          note: '草稿备注',
          sourceAccountId: 1,
          dateText: '2026-06-10',
          timeText: '09:30',
          timezoneId: 'Asia/Shanghai',
        ),
      ),
    );

    await pumpForm(tester);
    expect(find.text('继续上次的输入'), findsOneWidget);
    await tester.tap(find.byKey(const Key('draftResume')));
    await tester.pumpAndSettle();

    final amount = tester.widget<TextField>(
      find.byKey(const Key('transactionAmount')),
    );
    expect(amount.controller!.text, '42');
    // The note lives in the collapsed low frequency area: its summary proves
    // the restored value, and expanding shows the text itself.
    expect(find.textContaining('备注已填'), findsOneWidget);
    await tester.ensureVisible(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    expect(find.text('草稿备注'), findsOneWidget);
    expect(find.text('继续上次的输入'), findsNothing);
  });

  testWidgets('discarding the offered draft leaves an empty form', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      const TransactionDraftPayload.single(
        DraftFormPayload(amountText: '42', note: '草稿备注'),
      ),
    );

    await pumpForm(tester);
    await tester.tap(find.byKey(const Key('draftDiscard')));
    await tester.pumpAndSettle();

    final amount = tester.widget<TextField>(
      find.byKey(const Key('transactionAmount')),
    );
    expect(amount.controller!.text, isEmpty);
    expect(find.text('草稿备注'), findsNothing);
    expect(await draftOf(DraftSlot.newTransaction), isNull);
  });

  testWidgets('typing is snapshotted and a reopened form offers it', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpForm(tester);
    await tester.enterText(find.byKey(const Key('transactionAmount')), '18');
    await tester.ensureVisible(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('transactionNote')), '晚饭');
    await settleAutoSave(tester);

    final stored = await draftOf(DraftSlot.newTransaction);
    expect(stored, isNotNull);
    expect(stored!.payload.form!.amountText, '18');
    expect(stored.payload.form!.note, '晚饭');

    // Leave and reopen: the saved snapshot is offered again.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpForm(tester);
    expect(find.text('继续上次的输入'), findsOneWidget);
    await tester.tap(find.byKey(const Key('draftResume')));
    await tester.pumpAndSettle();
    final amount = tester.widget<TextField>(
      find.byKey(const Key('transactionAmount')),
    );
    expect(amount.controller!.text, '18');
    expect(find.textContaining('备注已填'), findsOneWidget);
    await tester.ensureVisible(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('时区、备注与图片'));
    await tester.pumpAndSettle();
    expect(find.text('晚饭'), findsOneWidget);
  });

  testWidgets('with automatic saving off the stored draft is never replaced', (
    WidgetTester tester,
  ) async {
    await openLedger(autoSave: false);
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      const TransactionDraftPayload.single(
        DraftFormPayload(amountText: 'OLD', note: '旧草稿'),
      ),
    );

    await pumpForm(tester);
    await tester.tap(find.byKey(const Key('draftResume')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('transactionAmount')), 'NEW');
    await settleAutoSave(tester);

    // No newer snapshot was written.
    final stored = await draftOf(DraftSlot.newTransaction);
    expect(stored!.payload.form!.amountText, 'OLD');
    expect(stored.payload.form!.note, '旧草稿');

    // Leaving asks for confirmation and keeps the old draft resumable.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的更改'), findsOneWidget);
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    final afterLeave = await draftOf(DraftSlot.newTransaction);
    expect(afterLeave, isNotNull);
    expect(afterLeave!.payload.form!.amountText, 'OLD');
  });

  testWidgets('discarding unsaved edits removes the automatic snapshot', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpForm(tester);
    await tester.enterText(find.byKey(const Key('transactionAmount')), '25');
    await settleAutoSave(tester);
    expect(await draftOf(DraftSlot.newTransaction), isNotNull);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的更改'), findsOneWidget);
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();

    expect(await draftOf(DraftSlot.newTransaction), isNull);
    // Back on the host page, nothing was saved to the ledger.
    final rows = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(rows.read<int>('c'), 0);
  });
}
