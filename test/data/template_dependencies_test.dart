import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_migration.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import '../support/fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late int groupId;
  late int cashAccount;
  late int secondAccount;
  late int usdAccount;
  late int expenseCategory;
  late int transferCategory;
  late int tagGroupId;
  late int tagId;

  setUp(() async {
    ledger = await openTestLedger();
    groupId = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: '钱包', builtinIconKey: null),
    );
    cashAccount = await ledger.store.accounts.createAccount(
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
    secondAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '组内账户',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: groupId,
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
        colorRgb: 0x778899,
        builtinIconKey: null,
      ),
    );
    tagGroupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    tagId = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroupId, name: '周末'),
    );
  });

  tearDown(() => ledger.close());

  Future<int> expenseTemplate({
    String name = '早餐',
    int source = 0,
    int? category,
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.templates.createTemplate(
      TransactionTemplateDraft(
        name: name,
        kind: TransactionKind.expense,
        sourceAccountId: source == 0 ? cashAccount : source,
        sourceCurrency: CurrencyReview.of(cny),
        amountMinor: 1000,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: category ?? expenseCategory,
        note: '',
        tagIds: tagIds,
      ),
    );
  }

  Future<int> transferTemplate({
    String name = '转账',
    bool hidden = false,
  }) async {
    final id = await ledger.store.templates.createTemplate(
      TransactionTemplateDraft(
        name: name,
        kind: TransactionKind.transfer,
        sourceAccountId: cashAccount,
        sourceCurrency: CurrencyReview.of(cny),
        amountMinor: 7000,
        destinationAccountId: usdAccount,
        destinationCurrency: CurrencyReview.of(usd),
        destinationAmountMinor: 1000,
        categoryId: transferCategory,
        note: '',
        tagIds: const <int>{},
      ),
    );
    if (hidden) {
      await ledger.store.templates.setTemplateHidden(id, true);
    }
    return id;
  }

  group('accounts', () {
    test('a pure template reference blocks deletion and is navigable',
        () async {
      final templateId = await expenseTemplate();
      final blockers = await ledger.store.accounts.accountDeleteBlockers(
        cashAccount,
      );
      expect(blockers.single, contains('模板'));
      final dependency = await ledger.store.accounts.accountTemplateDependencies(
        cashAccount,
      );
      expect(dependency.totalCount, 1);
      expect(dependency.items.single.templateId, templateId);
      expect(dependency.items.single.name, '早餐');
      expect(
        dependency.items.single.roles,
        contains(TemplateReferenceRole.sourceAccount),
      );
      await expectLater(
        ledger.store.accounts.deleteAccount(cashAccount),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.accounts.findAccount(cashAccount), isNotNull);
    });

    test('a transfer destination reference blocks the destination account',
        () async {
      final templateId = await transferTemplate();
      final dependency = await ledger.store.accounts.accountTemplateDependencies(
        usdAccount,
      );
      expect(dependency.totalCount, 1);
      expect(dependency.items.single.templateId, templateId);
      expect(
        dependency.items.single.roles,
        <TemplateReferenceRole>{TemplateReferenceRole.destinationAccount},
      );
      await expectLater(
        ledger.store.accounts.deleteAccount(usdAccount),
        throwsA(isA<LedgerFailure>()),
      );
    });

    test('hidden templates keep blocking and stay listed', () async {
      final templateId = await transferTemplate(hidden: true);
      final dependency = await ledger.store.accounts.accountTemplateDependencies(
        cashAccount,
      );
      expect(dependency.totalCount, 1);
      expect(dependency.items.single.hidden, isTrue);
      expect(dependency.blockers.single, contains('已隐藏'));
      await expectLater(
        ledger.store.accounts.deleteAccount(cashAccount),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.templates.findTemplate(templateId), isNotNull);
    });

    test('same-name templates stay distinguishable by identity', () async {
      final first = await expenseTemplate();
      final second = await expenseTemplate();
      final dependency = await ledger.store.accounts.accountTemplateDependencies(
        cashAccount,
      );
      expect(dependency.totalCount, 2);
      expect(
        dependency.items.map((item) => item.templateId),
        <int>[first, second],
      );
      expect(dependency.items.map((item) => item.name), <String>['早餐', '早餐']);
    });

    test('the total count is not limited by the sample size', () async {
      for (var index = 0; index < 25; index++) {
        await expenseTemplate(name: '模板$index');
      }
      final dependency = await ledger.store.accounts.accountTemplateDependencies(
        cashAccount,
      );
      expect(dependency.totalCount, 25);
      expect(dependency.items.length, lessThan(25));
      expect(dependency.blockers.last, contains('另有'));
    });

    test('a group with one template-only child is not partially deleted',
        () async {
      await expenseTemplate(source: secondAccount);
      await ledger.database.customStatement(
        'INSERT INTO account_reconciliations (account_id, confirmed_local_date, '
        'timezone_id, cutoff_at_ms, confirmed_at_ms, review_from_ms, '
        "state_revision) VALUES (?, '2026-06-01', 'Asia/Shanghai', "
        '1780000000000, 1780000001000, NULL, 1)',
        <Object?>[secondAccount],
      );
      final groupDependency = await ledger.store.accounts
          .groupTemplateDependencies(groupId);
      expect(groupDependency.totalCount, 1);
      await expectLater(
        ledger.store.accounts.deleteGroup(groupId),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.accounts.findGroup(groupId), isNotNull);
      expect(await ledger.store.accounts.findAccount(secondAccount), isNotNull);
      final rows = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM account_reconciliations')
          .getSingle();
      expect(rows.read<int>('c'), 1);
    });

    test('a template reference locks the currency on either side', () async {
      await transferTemplate();
      expect(await ledger.store.accounts.isCurrencyLocked(usdAccount), isTrue);
      await expectLater(
        ledger.store.accounts.updateAccount(
          usdAccount,
          const AccountDraft(
            name: '美元卡',
            type: AccountType.checking,
            currencyCode: 'CNY',
            groupId: null,
            builtinIconKey: null,
            creditLimitMinor: null,
            statementDay: null,
            initialBalanceMinor: 0,
            openingBalanceTime: null,
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      final unchanged = await ledger.store.accounts.findAccount(usdAccount);
      expect(unchanged!.currency.code, 'USD');
    });

    test('a currency change before a template save requires a new review',
        () async {
      await ledger.store.accounts.updateAccount(
        cashAccount,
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
      // The form still carries the old CNY review; the write refuses it.
      await expectLater(
        expenseTemplate(),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.templates.loadTemplates(), isEmpty);
      // Re-reviewing with the current currency is accepted.
      final id = await ledger.store.templates.createTemplate(
        TransactionTemplateDraft(
          name: '美股',
          kind: TransactionKind.expense,
          sourceAccountId: cashAccount,
          sourceCurrency: CurrencyReview.of(usd),
          amountMinor: 1000,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          note: '',
          tagIds: const <int>{},
        ),
      );
      expect(id, greaterThan(0));
    });
  });

  group('categories and tags', () {
    test('a category with a template reference is blocked and listed',
        () async {
      final templateId = await expenseTemplate();
      final dependency = await ledger.store.categories
          .categoryTemplateDependencies(expenseCategory);
      expect(dependency.totalCount, 1);
      expect(dependency.items.single.templateId, templateId);
      await expectLater(
        ledger.store.categories.deleteCategory(expenseCategory),
        throwsA(isA<LedgerFailure>()),
      );
      final blockers = await ledger.store.categories.categoryDeleteBlockers(
        expenseCategory,
      );
      expect(blockers.single, contains('模板'));
    });

    test('mixed transaction and template references are both reported',
        () async {
      await ledger.store.transactions.createTransaction(
        testInput(sourceAccountId: cashAccount, categoryId: expenseCategory),
      );
      await expenseTemplate();
      final blockers = await ledger.store.categories.categoryDeleteBlockers(
        expenseCategory,
      );
      expect(blockers.any((line) => line.startsWith('流水 #')), isTrue);
      expect(blockers.any((line) => line.contains('模板')), isTrue);
      await expectLater(
        ledger.store.categories.deleteCategory(expenseCategory),
        throwsA(isA<LedgerFailure>()),
      );
    });

    test('a parent category is still blocked by its children', () async {
      final parent = await ledger.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '生活',
          colorRgb: 0x111111,
          builtinIconKey: null,
        ),
      );
      final child = await ledger.store.categories.createCategory(
        CategoryDraft(
          kind: TransactionKind.expense,
          parentId: parent,
          name: '餐饮',
          colorRgb: 0x222222,
          builtinIconKey: null,
        ),
      );
      await ledger.store.templates.createTemplate(
        TransactionTemplateDraft(
          name: '子分类模板',
          kind: TransactionKind.expense,
          sourceAccountId: cashAccount,
          sourceCurrency: CurrencyReview.of(cny),
          amountMinor: 500,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: child,
          note: '',
          tagIds: const <int>{},
        ),
      );
      await expectLater(
        ledger.store.categories.deleteCategory(parent),
        throwsA(isA<LedgerFailure>()),
      );
      await expectLater(
        ledger.store.categories.deleteCategory(child),
        throwsA(isA<LedgerFailure>()),
      );
      final blockers = await ledger.store.categories.categoryDeleteBlockers(
        parent,
      );
      expect(blockers.first, contains('子分类'));
    });

    test('a tag used by templates is blocked until every link is cleared',
        () async {
      final ids = <int>[
        for (var index = 0; index < 10; index++)
          await expenseTemplate(
            name: '标签模板$index',
            tagIds: <int>{tagId},
          ),
      ];
      final dependency = await ledger.store.tags.tagDependencies(tagId);
      expect(dependency.templates.totalCount, 10);
      expect(dependency.isReferenced, isTrue);
      expect(dependency.blockers.any((line) => line.contains('模板')), isTrue);
      await expectLater(
        ledger.store.tags.deleteTag(tagId),
        throwsA(isA<LedgerFailure>()),
      );

      for (final id in ids) {
        await ledger.store.templates.updateTemplate(
          id,
          TransactionTemplateDraft(
            name: '无标签',
            kind: TransactionKind.expense,
            sourceAccountId: cashAccount,
            sourceCurrency: CurrencyReview.of(cny),
            amountMinor: 1000,
            destinationAccountId: null,
            destinationCurrency: null,
            destinationAmountMinor: null,
            categoryId: expenseCategory,
            note: '',
            tagIds: const <int>{},
          ),
        );
      }
      expect((await ledger.store.tags.tagDependencies(tagId)). isEmpty, isTrue);
      await ledger.store.tags.deleteTag(tagId);
      expect(await ledger.store.tags.findTag(tagId), isNull);
    });

    test('a new reference after the preview still blocks the delete', () async {
      expect((await ledger.store.accounts.accountDeleteBlockers(cashAccount)),
          isEmpty);
      expect((await ledger.store.tags.tagDependencies(tagId)).isEmpty, isTrue);
      await expenseTemplate(tagIds: <int>{tagId});
      // The delete re-reads inside its transaction, not the earlier preview.
      await expectLater(
        ledger.store.tags.deleteTag(tagId),
        throwsA(isA<LedgerFailure>()),
      );
      await expectLater(
        ledger.store.accounts.deleteAccount(cashAccount),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.tags.findTag(tagId), isNotNull);
      expect(await ledger.store.accounts.findAccount(cashAccount), isNotNull);
    });

    test('the tag reverse index serves template dependency queries', () async {
      await expenseTemplate(tagIds: <int>{tagId});
      final plan = await ledger.database
          .customSelect(
            'EXPLAIN QUERY PLAN SELECT t.id, t.name FROM template_tags tt '
            'JOIN transaction_templates t ON t.id = tt.template_id '
            'WHERE tt.tag_id = ?',
            variables: <Variable<Object>>[Variable<int>(tagId)],
          )
          .get();
      final details = <String>[
        for (final row in plan) row.read<String>('detail'),
      ].join(' | ');
      expect(details, contains('template_tags_tag_template'));
    });
  });

  group('migration independence', () {
    test('an emptied account keeps its template references and currency lock',
        () async {
      await expenseTemplate(source: secondAccount);
      await ledger.store.transactions.createTransaction(
        testInput(sourceAccountId: secondAccount, categoryId: expenseCategory),
      );
      final preview = await ledger.store.migration.preview(
        sourceAccountId: secondAccount,
        targetAccountId: cashAccount,
      );
      await ledger.store.migration.commit(
        AccountMigrationConfirmation(
          sourceAccountId: preview.source.accountId,
          targetAccountId: preview.target.accountId,
          sourceCurrencyCode: preview.source.currencyCode,
          sourceCurrencyMinorDigits: preview.source.currencyMinorDigits,
          targetCurrencyCode: preview.target.currencyCode,
          targetCurrencyMinorDigits: preview.target.currencyMinorDigits,
          sourceLedgerRevision: preview.source.ledgerRevision,
          targetLedgerRevision: preview.target.ledgerRevision,
          transactionIds: preview.transactionIds,
        ),
      );
      expect(
        (await ledger.store.transactions.transactionUsageCount(secondAccount)),
        0,
      );
      final dependency = await ledger.store.accounts.accountTemplateDependencies(
        secondAccount,
      );
      expect(dependency.totalCount, 1);
      expect(await ledger.store.accounts.isCurrencyLocked(secondAccount), isTrue);
      await expectLater(
        ledger.store.accounts.deleteAccount(secondAccount),
        throwsA(isA<LedgerFailure>()),
      );
    });
  });
}
