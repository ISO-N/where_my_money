import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/ui/features/ledger/view_models/template_application_controller.dart';

import '../support/fixtures.dart';
import '../support/test_ledger.dart';
import '../support/controller_wiring.dart';

void main() {
  late TestLedger ledger;
  late int cnyAccount;
  late int usdAccount;
  late int categoryId;
  late int tagId;
  late int templateId;

  setUp(() async {
    ledger = await openTestLedger();
    cnyAccount = await ledger.store.accounts.createAccount(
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
    usdAccount = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '美元卡',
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
    categoryId = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '出行'),
    );
    templateId = await ledger.store.templates.createTemplate(
      TransactionTemplateDraft(
        name: '跨境转账',
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount,
        sourceCurrency: CurrencyReview.of(cny),
        amountMinor: 7000,
        destinationAccountId: usdAccount,
        destinationCurrency: CurrencyReview.of(usd),
        destinationAmountMinor: 1000,
        categoryId: categoryId,
        note: '每月固定',
        tagIds: <int>{tagId},
      ),
    );
  });

  tearDown(() => ledger.close());

  TemplateApplicationController controller() => TemplateApplicationController(
    templates: ledger.store.templates,
    templateApplication: ledger.store.templateApplication,
    drafts: ledger.store.drafts,
    timeService: ledger.store.timeService,
  );

  Future<int> draftCount() async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_drafts')
        .getSingle();
    return row.read<int>('c');
  }

  test('start reads the copy, the visible list and any stored draft', () async {
    final start = await controller().start(templateId);
    expect(start.seed.templateName, '跨境转账');
    expect(start.seed.amountMinor, 7000);
    expect(start.seed.destinationAmountMinor, 1000);
    expect(start.seed.sourceCurrency, CurrencyReview.of(cny));
    expect(start.seed.destinationCurrency, CurrencyReview.of(usd));
    expect(start.seed.tagIds, <int>{tagId});
    expect(start.seed.note, '每月固定');
    expect(start.draft, isNull);
    expect(start.requiresDraftChoice, isFalse);
    expect(start.templates.map((view) => view.template.id), <int>[templateId]);
    // Starting is read only: no draft and no ledger row appears.
    expect(await draftCount(), 0);
  });

  test('the applied instant is the device time at application', () async {
    final application = controller();
    final start = await application.start(templateId);
    final result = application.readyWithoutDraft(start);
    expect(result.isReady, isTrue);
    final expected = ledger.store.timeService.deviceNow();
    expect(result.occurredAt!.occurredAtMs, expected.occurredAtMs);
    expect(result.occurredAt!.timezoneId, 'Asia/Shanghai');
    expect(result.occurredAt!.localWall.hour, expected.localWall.hour);
  });

  test(
    'a later template edit or delete cannot change a prepared copy',
    () async {
      final start = await controller().start(templateId);
      await ledger.store.templates.updateTemplate(
        templateId,
        TransactionTemplateDraft(
          name: '改过的名称',
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          sourceCurrency: CurrencyReview.of(cny),
          amountMinor: 9999,
          destinationAccountId: usdAccount,
          destinationCurrency: CurrencyReview.of(usd),
          destinationAmountMinor: 2000,
          categoryId: categoryId,
          note: '新备注',
          tagIds: const <int>{},
        ),
      );
      expect(start.seed.templateName, '跨境转账');
      expect(start.seed.kind, TransactionKind.transfer);
      expect(start.seed.amountMinor, 7000);
      expect(start.seed.destinationAmountMinor, 1000);
      expect(start.seed.tagIds, <int>{tagId});

      await ledger.store.templates.deleteTemplate(templateId);
      expect(start.seed.templateName, '跨境转账');
      expect(start.seed.note, '每月固定');
    },
  );

  test('hidden templates are not offered and cannot be started', () async {
    await ledger.store.templates.setTemplateHidden(templateId, true);
    final application = controller();
    expect(await application.loadTemplates(), isEmpty);
    await expectLater(application.start(templateId), throwsA(anything));
  });

  group('draft triad', () {
    Future<TemplateApplicationStart> startWithDraft({
      String amount = '12.50',
    }) async {
      await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(
          DraftFormPayload(amountText: amount, sourceAccountId: cnyAccount),
        ),
      );
      return controller().start(templateId);
    }

    test('cancel keeps the stored draft and prefills nothing', () async {
      final application = controller();
      final start = await startWithDraft();
      final result = await application.choose(
        start,
        TemplateDraftChoice.cancel,
      );
      expect(result.isCancelled, isTrue);
      expect(result.seed, isNull);
      expect(await draftCount(), 1);
      final draft = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(draft!.payload.form!.amountText, '12.50');
    });

    test(
      'continuing restores the old draft without mixing template fields',
      () async {
        final application = controller();
        final start = await startWithDraft();
        final result = await application.choose(
          start,
          TemplateDraftChoice.continueOldDraft,
        );
        expect(result.isResumeDraft, isTrue);
        expect(result.seed, isNull);
        expect(result.draft!.payload.form!.amountText, '12.50');
        // The template is untouched and the slot is still stored.
        expect(await draftCount(), 1);
        final view = await ledger.store.templates.findTemplate(templateId);
        expect(view!.template.amountMinor, 7000);
      },
    );

    test(
      'discarding removes only the new slot and returns a fresh copy',
      () async {
        final application = controller();
        final start = await startWithDraft();
        // Another logical slot keeps working.
        await ledger.store.drafts.save(
          DraftSlot.batch,
          TransactionDraftPayload.batch(const <DraftBatchItemPayload>[
            DraftBatchItemPayload(
              itemKey: 'a',
              joinSequence: 0,
              form: DraftFormPayload(amountText: '1'),
            ),
          ]),
        );
        final result = await application.choose(
          start,
          TemplateDraftChoice.discardAndApply,
        );
        expect(result.isReady, isTrue);
        expect(result.seed!.amountMinor, 7000);
        expect(
          await ledger.store.drafts.find(DraftSlot.newTransaction),
          isNull,
        );
        expect(await ledger.store.drafts.find(DraftSlot.batch), isNotNull);
      },
    );

    test('a draft changed after starting is never discarded', () async {
      final application = controller();
      final start = await startWithDraft();
      ledger.timeSource.currentUtc = ledger.timeSource.currentUtc.add(
        const Duration(seconds: 1),
      );
      await ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(
          DraftFormPayload(amountText: '20', sourceAccountId: cnyAccount),
        ),
      );
      final result = await application.choose(
        start,
        TemplateDraftChoice.discardAndApply,
      );
      expect(result.isFailed, isTrue);
      expect(result.seed, isNull);
      final kept = await ledger.store.drafts.find(DraftSlot.newTransaction);
      expect(kept!.payload.form!.amountText, '20');
    });

    test('a template hidden after starting keeps the old draft', () async {
      final application = controller();
      final start = await startWithDraft();
      await ledger.store.templates.setTemplateHidden(templateId, true);
      final result = await application.choose(
        start,
        TemplateDraftChoice.discardAndApply,
      );
      expect(result.isFailed, isTrue);
      expect(await draftCount(), 1);
    });
  });
  group('currency review at the write boundary', () {
    test('a stale reviewed currency refuses the write', () async {
      final expenseCategory = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '餐饮',
          colorRgb: 0x445566,
          builtinIconKey: null,
        ),
      );
      final input = testInput(
        sourceAccountId: cnyAccount,
        categoryId: expenseCategory,
      );
      await expectLater(
        ledger.store.transactions.createTransaction(
          TransactionInput(
            kind: input.kind,
            sourceAccountId: input.sourceAccountId,
            destinationAccountId: null,
            amountMinor: 1000,
            destinationAmountMinor: null,
            categoryId: input.categoryId,
            occurredAt: input.occurredAt,
            note: '',
            isOpeningBalance: false,
            tagIds: const <int>{},
            sourceCurrencyReview: const CurrencyReview(
              code: 'USD',
              minorDigits: 2,
            ),
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(
        (await ledger.database
                .customSelect('SELECT COUNT(*) AS c FROM transactions')
                .getSingle())
            .read<int>('c'),
        0,
      );
      // A matching review (or no review at all) keeps the previous behaviour.
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: input.kind,
          sourceAccountId: input.sourceAccountId,
          destinationAccountId: null,
          amountMinor: 1000,
          destinationAmountMinor: null,
          categoryId: input.categoryId,
          occurredAt: input.occurredAt,
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
          sourceCurrencyReview: CurrencyReview.of(cny),
        ),
      );
      expect(
        (await ledger.database
                .customSelect('SELECT COUNT(*) AS c FROM transactions')
                .getSingle())
            .read<int>('c'),
        1,
      );
    });

    test('a restored draft with an old currency needs a new review', () async {
      // A fresh account: the fixture template locks the shared account currency.
      final plainAccount = await ledger.store.accounts.createAccount(
        const AccountDraft(
          name: '普通账户',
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
      final expenseCategory = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '餐饮',
          colorRgb: 0x778899,
          builtinIconKey: null,
        ),
      );
      final draftSlot = DraftSlot.newTransaction;
      await ledger.store.drafts.save(
        draftSlot,
        TransactionDraftPayload.single(
          DraftFormPayload(
            kind: TransactionKind.expense,
            amountText: '10',
            sourceAccountId: plainAccount,
            categoryId: expenseCategory,
            sourceCurrencyCode: 'CNY',
            sourceCurrencyMinorDigits: 2,
          ),
        ),
      );
      // The draft no longer locks the account, so the currency may change.
      await ledger.store.accounts.updateAccount(
        plainAccount,
        const AccountDraft(
          name: '现金',
          type: AccountType.cash,
          currencyCode: 'USD',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );

      final controller = newTransactionFormController(ledger.store);
      addTearDown(controller.dispose);
      await controller.load();
      final draft = await ledger.store.drafts.find(draftSlot);
      await controller.restoreDraft(draft!);
      expect(controller.sourceCurrencyReview, CurrencyReview.of(cny));

      // The stored minor amount is never silently reinterpreted as USD.
      final blocked = await controller.save();
      expect(blocked.succeeded, isFalse);
      expect(controller.fieldErrors['amount'], isNotNull);
      expect(
        (await ledger.database
                .customSelect('SELECT COUNT(*) AS c FROM transactions')
                .getSingle())
            .read<int>('c'),
        0,
      );

      // Retyping the amount is the explicit re-review under the new currency.
      controller.amountController.text = '11';
      final saved = await controller.save();
      expect(saved.succeeded, isTrue);
      final row = await ledger.database
          .customSelect('SELECT currency_code, amount_minor FROM transactions')
          .getSingle();
      expect(row.read<String>('currency_code'), 'USD');
      expect(row.read<int>('amount_minor'), 1100);
    });
  });
}
