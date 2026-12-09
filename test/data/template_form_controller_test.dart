import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/ui/features/plans/view_models/template_form_controller.dart';

import '../support/fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int cnyAccount;
  late int usdAccount;
  late int expenseCategory;
  late int transferCategory;
  late int tagId;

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
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0x112233,
        builtinIconKey: null,
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x445566,
        builtinIconKey: null,
      ),
    );
    final groupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: groupId, name: '周末'),
    );
  });

  tearDown(() => ledger.close());

  Future<TemplateFormController> newController({int? templateId}) async {
    final controller = TemplateFormController(
      accountRepository: ledger.store.accounts,
      categories: ledger.store.categories,
      tags: ledger.store.tags,
      templates: ledger.store.templates,
      templateId: templateId,
    );
    addTearDown(controller.dispose);
    await controller.load();
    return controller;
  }

  Future<int> templateCount() async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_templates')
        .getSingle();
    return row.read<int>('c');
  }

  TransactionTemplateDraft draftFor({
    String name = '早餐',
    TransactionKind kind = TransactionKind.expense,
    int amountMinor = 1500,
    int? destinationAccountId,
    int? destinationAmountMinor,
    int? categoryId,
    Set<int> tagIds = const <int>{},
  }) {
    return TransactionTemplateDraft(
      name: name,
      kind: kind,
      sourceAccountId: cnyAccount,
      sourceCurrency: CurrencyReview.of(cny),
      amountMinor: amountMinor,
      destinationAccountId: destinationAccountId,
      destinationCurrency: destinationAccountId == null
          ? null
          : CurrencyReview.of(usd),
      destinationAmountMinor: destinationAmountMinor,
      categoryId: categoryId ?? expenseCategory,
      note: '',
      tagIds: tagIds,
    );
  }

  test('blank names and missing fields are located without saving', () async {
    final controller = await newController();
    controller.nameController.text = '   ';
    expect(await controller.save(), isFalse);
    expect(controller.fieldErrors['name'], isNotNull);
    expect(await templateCount(), 0);

    controller.nameController.text = '早餐';
    controller.amountController.text = '0';
    expect(await controller.save(), isFalse);
    expect(controller.fieldErrors['amount'], isNotNull);

    controller.amountController.text = '15';
    expect(await controller.save(), isFalse);
    expect(controller.fieldErrors['categoryId'], isNotNull);
    expect(await templateCount(), 0);
  });

  test('a cross currency transfer needs a positive received amount', () async {
    final controller = await newController();
    controller.nameController.text = '跨境';
    controller
      ..setKind(TransactionKind.transfer)
      ..setDestination(usdAccount)
      ..setCategory(
        await ledger.store.categories.findCategory(transferCategory),
      );
    controller.amountController.text = '70';
    expect(await controller.save(), isFalse);
    expect(controller.fieldErrors['destinationAmount'], isNotNull);

    controller.destinationAmountController.text = '0';
    expect(await controller.save(), isFalse);
    expect(controller.fieldErrors['destinationAmount'], isNotNull);

    controller.destinationAmountController.text = '10';
    expect(await controller.save(), isTrue);
    final view = (await ledger.store.templates.loadTemplates()).single;
    expect(view.template.destinationAmountMinor, 1000);
  });

  test('a same currency transfer stores the equal received amount', () async {
    // A second CNY account so both sides share the currency.
    final otherCny = await ledger.store.accounts.createAccount(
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
    final controller = await newController();
    controller.nameController.text = '同币种';
    await controller.setKind(TransactionKind.transfer);
    controller.setDestination(otherCny);
    controller.setCategory(
      await ledger.store.categories.findCategory(transferCategory),
    );
    controller.amountController.text = '70';
    expect(await controller.save(), isTrue);
    final view = (await ledger.store.templates.loadTemplates()).single;
    expect(view.template.destinationAmountMinor, 7000);
    expect(view.template.destinationAccountId, otherCny);
  });

  test('a failed save keeps every input', () async {
    final controller = await newController();
    controller.nameController.text = '不能保存';
    controller.amountController.text = '12.34';
    controller.noteController.text = '备注保留';
    controller.setCategory(
      await ledger.store.categories.findCategory(expenseCategory),
    );
    controller.setTags(<int>{tagId});
    await ledger.database.customStatement(
      'CREATE TRIGGER test_fail_tags BEFORE INSERT ON template_tags '
      "BEGIN SELECT RAISE(ABORT, 'simulated'); END",
    );
    expect(await controller.save(), isFalse);
    expect(controller.formError, isNotNull);
    expect(controller.nameController.text, '不能保存');
    expect(controller.amountController.text, '12.34');
    expect(controller.noteController.text, '备注保留');
    expect(controller.tagIds, <int>{tagId});
    expect(await templateCount(), 0);
  });

  test('editing only the name keeps saved hidden references', () async {
    final id = await ledger.store.templates.createTemplate(
      draftFor(tagIds: <int>{tagId}),
    );
    await ledger.database.customStatement(
      'UPDATE accounts SET hidden = 1 WHERE id = ?',
      <Object?>[cnyAccount],
    );
    await ledger.database.customStatement(
      'UPDATE categories SET hidden = 1 WHERE id = ?',
      <Object?>[expenseCategory],
    );
    await ledger.database.customStatement('UPDATE tags SET hidden = 1');

    final controller = await newController(templateId: id);
    expect(controller.existing!.hasUnavailableReference, isTrue);
    controller.nameController.text = '早餐（改）';
    expect(await controller.save(), isTrue);
    final view = await ledger.store.templates.findTemplate(id);
    expect(view!.template.name, '早餐（改）');
    expect(view.template.sourceAccountId, cnyAccount);
    expect(view.tags.single.id, tagId);
  });

  test(
    'a type switch clears the destination side but keeps tags and note',
    () async {
      final id = await ledger.store.templates.createTemplate(
        TransactionTemplateDraft(
          name: '跨境',
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          sourceCurrency: CurrencyReview.of(cny),
          amountMinor: 7000,
          destinationAccountId: usdAccount,
          destinationCurrency: CurrencyReview.of(usd),
          destinationAmountMinor: 1000,
          categoryId: transferCategory,
          note: '备注保留',
          tagIds: <int>{tagId},
        ),
      );
      final controller = await newController(templateId: id);
      await controller.setKind(TransactionKind.expense);
      expect(controller.destinationId, isNull);
      expect(controller.category, isNull);
      expect(controller.tagIds, <int>{tagId});
      controller.setCategory(
        await ledger.store.categories.findCategory(expenseCategory),
      );
      expect(await controller.save(), isTrue);
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.kind, TransactionKind.expense);
      expect(view.template.destinationAccountId, isNull);
      expect(view.template.destinationAmountMinor, isNull);
      expect(view.template.note, '备注保留');
    },
  );

  test('saving a template never writes a transaction', () async {
    final controller = await newController();
    controller.nameController.text = '早餐';
    controller.amountController.text = '15';
    controller.setCategory(
      await ledger.store.categories.findCategory(expenseCategory),
    );
    expect(controller.isDirty, isTrue);
    expect(await controller.save(), isTrue);
    expect(controller.isDirty, isFalse);
    final transactions = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(transactions.read<int>('c'), 0);
    final accounts = await ledger.store.accounts.findAccount(cnyAccount);
    expect(accounts!.ledgerRevision, 0);
  });
}
