import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/fixtures.dart';
import '../support/test_ledger.dart';
import '../support/viewport.dart';

Future<void> _pumpApp(WidgetTester tester, TestLedger ledger) async {
  await tester.pumpWidget(
    WhereMyMoneyApp(openLedger: () async => ledger.store),
  );
  await tester.pumpAndSettle();
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> _openTemplateDetail(WidgetTester tester, int templateId) async {
  await tester.tap(find.byKey(const Key('navPlans')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('templateTile_$templateId')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('templateApply')));
  await tester.pumpAndSettle();
}

void main() {
  useCompactFileViewport();
  late TestLedger ledger;
  late int accountId;
  late int secondAccountId;
  late int categoryId;
  late int tagId;
  late int templateId;

  Future<void> setUpLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    accountId = await ledger.store.accounts.createAccount(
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
    secondAccountId = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '储蓄',
        type: AccountType.savings,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '早餐'),
    );
    templateId = await ledger.store.templates.createTemplate(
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
        note: '模板备注',
        tagIds: <int>{tagId},
      ),
    );
  }

  testWidgets('detail applies the template with the current time and saves', (
    WidgetTester tester,
  ) async {
    await setUpLedger();
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await _openTemplateDetail(tester, templateId);
    expect(find.text('记一笔'), findsOneWidget);
    // Prefilled fields: exact amount, note, category, single tag and the
    // device current time at application.
    expect(find.text('15.00'), findsOneWidget);
    // The note sits in the collapsed low frequency area and is summarized.
    expect(find.textContaining('备注已填'), findsOneWidget);
    expect(find.text('餐饮'), findsWidgets);
    expect(find.text('2026-12-04 18:30'), findsOneWidget);
    expect(find.text('早餐'), findsWidgets);
    // Nothing is written by applying.
    final before = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(before.read<int>('c'), 0);

    await tester.tap(find.byKey(const Key('transactionSave')));
    await tester.pumpAndSettle();
    expect(find.text('流水已保存'), findsOneWidget);
    final rows = await ledger.database
        .customSelect(
          'SELECT kind, source_account_id, amount_minor, category_id, '
          'occurred_at_ms, note FROM transactions',
        )
        .get();
    expect(rows, hasLength(1));
    expect(rows.single.read<String>('kind'), 'expense');
    expect(rows.single.read<int>('source_account_id'), accountId);
    expect(rows.single.read<int>('amount_minor'), 1500);
    expect(rows.single.read<int>('category_id'), categoryId);
    expect(rows.single.read<int>('occurred_at_ms'), 1796380200000);
    expect(rows.single.read<String>('note'), '模板备注');
    final tags = await ledger.database
        .customSelect('SELECT tag_id FROM transaction_tags')
        .get();
    expect(tags.single.read<int>('tag_id'), tagId);
    // The template itself never changes by being applied.
    final template = await ledger.store.templates.findTemplate(templateId);
    expect(template!.template.amountMinor, 1500);
  });

  testWidgets(
    'a hidden reference is flagged and must be repaired before save',
    (WidgetTester tester) async {
      await setUpLedger();
      await ledger.database.customStatement(
        'UPDATE accounts SET hidden = 1 WHERE id = ?',
        <Object?>[accountId],
      );
      await _pumpApp(tester, ledger);
      addTearDown(() => _disposeApp(tester));

      await _openTemplateDetail(tester, templateId);
      expect(
        find.byKey(const Key('transactionTemplateIssues')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('transactionSave')));
      await tester.pumpAndSettle();
      // Keeping the copied hidden account is not a historical exemption.
      expect(find.text('该账户已隐藏，不能用于新记账'), findsOneWidget);
      final rows = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transactions')
          .getSingle();
      expect(rows.read<int>('c'), 0);

      // Repair by choosing an available account, then save.
      await tester.tap(find.byKey(const Key('transactionSource')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('储蓄 (CNY)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transactionSave')));
      await tester.pumpAndSettle();
      final saved = await ledger.database
          .customSelect('SELECT source_account_id FROM transactions')
          .getSingle();
      expect(saved.read<int>('source_account_id'), secondAccountId);
    },
  );

  testWidgets('choosing a template over current input asks before replacing', (
    WidgetTester tester,
  ) async {
    await setUpLedger();
    // With auto save off the typed input is not stored as a draft, so only the
    // field replacement confirmation stands between the user and the template.
    await ledger.store.settings.saveAutoSaveDraft(false);
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    await tester.tap(find.byKey(const Key('ledgerFab')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('transactionAmount')), '88');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('transactionUseTemplate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('templateOption_$templateId')));
    await tester.pumpAndSettle();
    expect(find.text('替换当前输入'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    // Cancelling keeps every current field untouched.
    expect(find.text('88'), findsOneWidget);
    final drafts = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_drafts')
        .getSingle();
    expect(drafts.read<int>('c'), 0);

    await tester.tap(find.byKey(const Key('transactionUseTemplate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('templateOption_$templateId')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '替换'));
    await tester.pumpAndSettle();
    expect(find.text('15.00'), findsOneWidget);
  });

  testWidgets('a stored draft offers continue, discard and cancel', (
    WidgetTester tester,
  ) async {
    await setUpLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(
        DraftFormPayload(amountText: '12.50', sourceAccountId: accountId),
      ),
    );
    await _pumpApp(tester, ledger);
    addTearDown(() => _disposeApp(tester));

    // Cancel keeps the draft and returns to the template detail.
    await _openTemplateDetail(tester, templateId);
    expect(find.text('已有未完成的记账草稿'), findsOneWidget);
    await tester.tap(find.byKey(const Key('templateDraftCancel')));
    await tester.pumpAndSettle();
    expect(find.text('模板详情'), findsOneWidget);
    expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNotNull);

    // Continue restores the old draft only, without mixing template fields.
    await tester.tap(find.byKey(const Key('templateApply')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('templateDraftContinue')));
    await tester.pumpAndSettle();
    expect(find.text('12.50'), findsOneWidget);
    expect(find.text('模板备注'), findsNothing);

    // The restored draft is already persisted, so leaving writes no prompt.
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    expect(find.text('模板详情'), findsOneWidget);
    expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNotNull);

    // Discard the stored draft and apply the template.
    await tester.tap(find.byKey(const Key('templateApply')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('templateDraftDiscard')));
    await tester.pumpAndSettle();
    expect(find.text('15.00'), findsOneWidget);
    // The old draft is gone; with auto save on the prefilled copy is now the
    // stored snapshot of the same slot.
    final prefilledDraft = await ledger.store.drafts.find(
      DraftSlot.newTransaction,
    );
    expect(prefilledDraft, isNotNull);
    expect(prefilledDraft!.payload.form!.amountText, '15.00');
  });

  testWidgets(
    'a prefilled form counts as unsaved input when auto save is off',
    (WidgetTester tester) async {
      await setUpLedger();
      await ledger.store.settings.saveAutoSaveDraft(false);
      await _pumpApp(tester, ledger);
      addTearDown(() => _disposeApp(tester));

      await _openTemplateDetail(tester, templateId);
      await tester.tap(find.byType(BackButton).last);
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的更改'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '放弃'));
      await tester.pumpAndSettle();
      expect(find.text('模板详情'), findsOneWidget);
      final drafts = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM transaction_drafts')
          .getSingle();
      expect(drafts.read<int>('c'), 0);
    },
  );
}
