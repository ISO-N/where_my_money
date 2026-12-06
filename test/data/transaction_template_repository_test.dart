import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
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

/// One template draft with sensible defaults for the tests below.
TransactionTemplateDraft draftFor({
  String name = '早餐',
  TransactionKind kind = TransactionKind.expense,
  int sourceAccountId = 1,
  int amountMinor = 1500,
  int? destinationAccountId,
  int? destinationAmountMinor,
  int? categoryId = 1,
  String note = '',
  Set<int> tagIds = const <int>{},
  CurrencyReview? sourceCurrency,
  CurrencyReview? destinationCurrency,
}) {
  return TransactionTemplateDraft(
    name: name,
    kind: kind,
    sourceAccountId: sourceAccountId,
    sourceCurrency: sourceCurrency ?? CurrencyReview.of(cny),
    amountMinor: amountMinor,
    destinationAccountId: destinationAccountId,
    destinationCurrency: destinationCurrency,
    destinationAmountMinor: destinationAmountMinor,
    categoryId: categoryId,
    note: note,
    tagIds: tagIds,
  );
}

void main() {
  late TestLedger ledger;
  late int cnyAccount;
  late int usdAccount;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;
  late int tagGroupId;
  late int coffeeTag;
  late int travelTag;

  setUp(() async {
    ledger = await openTestLedger();
    cnyAccount = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '人民币现金',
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
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x445566,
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
    coffeeTag = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroupId, name: '早餐'),
    );
    travelTag = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroupId, name: '出行'),
    );
  });

  tearDown(() => ledger.close());

  Future<int> createExpenseTemplate({Set<int> tagIds = const <int>{}}) {
    return ledger.store.templates.createTemplate(
      draftFor(
        sourceAccountId: cnyAccount,
        categoryId: expenseCategory,
        tagIds: tagIds,
      ),
    );
  }

  /// Every committed ledger value a template save must never change.
  Future<String> ledgerSnapshot() async {
    final transactions = await ledger.database
        .customSelect(
          'SELECT id, kind, source_account_id, amount_minor, updated_at_ms '
          'FROM transactions ORDER BY id',
        )
        .get();
    final accounts = await ledger.database
        .customSelect(
          'SELECT id, currency_code, ledger_revision FROM accounts ORDER BY id',
        )
        .get();
    final reconciliation = await ledger.database
        .customSelect(
          'SELECT account_id, confirmed_local_date, review_from_ms, '
          'state_revision FROM account_reconciliations ORDER BY account_id',
        )
        .get();
    return <String>[
      for (final row in transactions) Map<String, Object?>.from(row.data).toString(),
      for (final row in accounts) Map<String, Object?>.from(row.data).toString(),
      for (final row in reconciliation)
        Map<String, Object?>.from(row.data).toString(),
    ].join('|');
  }

  group('round trip', () {
    test('income, expense and both transfer shapes survive', () async {
      final before = await ledgerSnapshot();
      final expenseId = await ledger.store.templates.createTemplate(
        draftFor(
          name: '早餐',
          sourceAccountId: cnyAccount,
          amountMinor: 1500,
          categoryId: expenseCategory,
          note: '固定早餐',
          tagIds: <int>{coffeeTag},
        ),
      );
      final incomeId = await ledger.store.templates.createTemplate(
        draftFor(
          name: '工资',
          kind: TransactionKind.income,
          sourceAccountId: cnyAccount,
          amountMinor: 500000,
          categoryId: incomeCategory,
        ),
      );
      final sameCurrencyId = await ledger.store.templates.createTemplate(
        draftFor(
          name: '同币种转账',
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          amountMinor: 7000,
          destinationAccountId: usdAccount,
          destinationAmountMinor: 1000,
          destinationCurrency: CurrencyReview.of(usd),
          categoryId: transferCategory,
        ),
      );
      final templates = await ledger.store.templates.loadTemplates();
      expect(templates.map((view) => view.template.id), <int>[
        expenseId,
        incomeId,
        sameCurrencyId,
      ]);
      final expense = templates.first;
      expect(expense.template.name, '早餐');
      expect(expense.template.kind, TransactionKind.expense);
      expect(expense.sourceAccountName, '人民币现金');
      expect(expense.categoryName, '餐饮');
      expect(expense.template.amountMinor, 1500);
      expect(expense.template.note, '固定早餐');
      expect(expense.tags.single.name, '早餐');
      final transfer = templates.last;
      expect(transfer.template.kind, TransactionKind.transfer);
      expect(transfer.destinationAccountName, '美元卡');
      expect(transfer.template.destinationAmountMinor, 1000);
      // A template save never writes a transaction or touches a balance.
      expect(await ledgerSnapshot(), before);
      expect(ledger.store.transactions.accountBalance(cnyAccount), completes);
      expect(await ledger.store.transactions.accountBalance(cnyAccount),
          BigInt.zero);
    });

    test('maintenance never changes transactions, revisions or reconciliation',
        () async {
      await ledger.store.transactions.createTransaction(
        testInput(
          sourceAccountId: cnyAccount,
          categoryId: expenseCategory,
          amountMinor: 4200,
        ),
      );
      await ledger.database.customStatement(
        'INSERT INTO account_reconciliations (account_id, confirmed_local_date, '
        'timezone_id, cutoff_at_ms, confirmed_at_ms, review_from_ms, '
        "state_revision) VALUES (?, '2026-06-01', 'Asia/Shanghai', "
        '1780000000000, 1780000001000, NULL, 2)',
        <Object?>[cnyAccount],
      );
      final before = await ledgerSnapshot();
      final id = await createExpenseTemplate(tagIds: <int>{coffeeTag});
      await ledger.store.templates.updateTemplate(
        id,
        draftFor(
          name: '改名',
          sourceAccountId: cnyAccount,
          categoryId: expenseCategory,
          tagIds: <int>{travelTag},
        ),
      );
      await ledger.store.templates.deleteTemplate(id);
      expect(await ledgerSnapshot(), before);
      expect(
        await ledger.store.transactions.accountBalance(cnyAccount),
        BigInt.from(-4200),
      );
    });

    test('editing updates fields while keeping the identity', () async {
      final id = await createExpenseTemplate(tagIds: <int>{coffeeTag});
      await ledger.store.templates.updateTemplate(
        id,
        draftFor(
          name: '午餐',
          sourceAccountId: cnyAccount,
          amountMinor: 3200,
          categoryId: expenseCategory,
          note: '改为午餐',
          tagIds: <int>{coffeeTag, travelTag},
        ),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.id, id);
      expect(view.template.name, '午餐');
      expect(view.template.amountMinor, 3200);
      expect(view.template.note, '改为午餐');
      expect(view.tags.map((tag) => tag.name), <String>['早餐', '出行']);
    });

    test('a type switch clears the destination side and keeps tags and note',
        () async {
      final id = await ledger.store.templates.createTemplate(
        draftFor(
          name: '转账',
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          amountMinor: 7000,
          destinationAccountId: usdAccount,
          destinationAmountMinor: 1000,
          destinationCurrency: CurrencyReview.of(usd),
          categoryId: transferCategory,
          note: '备注保留',
          tagIds: <int>{coffeeTag},
        ),
      );
      await ledger.store.templates.updateTemplate(
        id,
        draftFor(
          name: '转账',
          kind: TransactionKind.expense,
          sourceAccountId: cnyAccount,
          amountMinor: 7000,
          categoryId: expenseCategory,
          note: '备注保留',
          tagIds: <int>{coffeeTag},
        ),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.kind, TransactionKind.expense);
      expect(view.template.destinationAccountId, isNull);
      expect(view.template.destinationAmountMinor, isNull);
      expect(view.tags.single.id, coffeeTag);
      expect(view.template.note, '备注保留');
    });

    test('names and hidden states come from the current references', () async {
      final id = await createExpenseTemplate();
      await ledger.database.customStatement(
        "UPDATE accounts SET name = '改名的现金' WHERE id = ?",
        <Object?>[cnyAccount],
      );
      await ledger.database.customStatement(
        "UPDATE categories SET name = '改名的分类' WHERE id = ?",
        <Object?>[expenseCategory],
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.sourceAccountName, '改名的现金');
      expect(view.categoryName, '改名的分类');
      expect(view.hasUnavailableReference, isFalse);
    });

    test('a missing template is reported instead of created', () async {
      await expectLater(
        ledger.store.templates.updateTemplate(
          999,
          draftFor(sourceAccountId: cnyAccount, categoryId: expenseCategory),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.templates.loadTemplates(), isEmpty);
    });

    test('a deleted reference is refused with a located field error', () async {
      await expectLater(
        ledger.store.templates.createTemplate(
          draftFor(sourceAccountId: 999, categoryId: expenseCategory),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.templates.loadTemplates(), isEmpty);
    });
  });

  group('hidden references', () {
    test('an edit may keep the saved hidden reference', () async {
      final id = await createExpenseTemplate(tagIds: <int>{coffeeTag});
      await ledger.database.customStatement(
        'UPDATE accounts SET hidden = 1 WHERE id = ?',
        <Object?>[cnyAccount],
      );
      await ledger.database.customStatement(
        'UPDATE categories SET hidden = 1 WHERE id = ?',
        <Object?>[expenseCategory],
      );
      await ledger.database.customStatement('UPDATE tags SET hidden = 1');
      await ledger.store.templates.updateTemplate(
        id,
        draftFor(
          name: '仅改名称',
          sourceAccountId: cnyAccount,
          categoryId: expenseCategory,
          tagIds: <int>{coffeeTag},
        ),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.name, '仅改名称');
      expect(view.sourceAccountHidden, isTrue);
      expect(view.categoryHidden, isTrue);
      expect(view.tags.single.hidden, isTrue);
    });

    test('a newly chosen hidden reference is refused', () async {
      final id = await createExpenseTemplate();
      await ledger.database.customStatement(
        'UPDATE accounts SET hidden = 1 WHERE id = ?',
        <Object?>[usdAccount],
      );
      await expectLater(
        ledger.store.templates.updateTemplate(
          id,
          draftFor(sourceAccountId: usdAccount, categoryId: expenseCategory),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.sourceAccountId, cnyAccount);
    });

    test('a hidden tag newly chosen is refused, a saved one may stay',
        () async {
      final id = await createExpenseTemplate(tagIds: <int>{coffeeTag});
      await ledger.database.customStatement(
        'UPDATE tags SET hidden = 1 WHERE id = ?',
        <Object?>[travelTag],
      );
      await expectLater(
        ledger.store.templates.updateTemplate(
          id,
          draftFor(
            sourceAccountId: cnyAccount,
            categoryId: expenseCategory,
            tagIds: <int>{coffeeTag, travelTag},
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      await ledger.database.customStatement(
        'UPDATE tags SET hidden = 1 WHERE id = ?',
        <Object?>[coffeeTag],
      );
      await ledger.store.templates.updateTemplate(
        id,
        draftFor(
          name: '保留隐藏标签',
          sourceAccountId: cnyAccount,
          categoryId: expenseCategory,
          tagIds: <int>{coffeeTag},
        ),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.name, '保留隐藏标签');
      expect(view.tags.single.id, coffeeTag);
    });
  });

  group('currency review', () {
    test('a changed currency code or precision is refused', () async {
      await expectLater(
        ledger.store.templates.createTemplate(
          draftFor(
            sourceAccountId: cnyAccount,
            categoryId: expenseCategory,
            sourceCurrency: const CurrencyReview(code: 'USD', minorDigits: 2),
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      await expectLater(
        ledger.store.templates.createTemplate(
          draftFor(
            sourceAccountId: cnyAccount,
            categoryId: expenseCategory,
            sourceCurrency: const CurrencyReview(code: 'CNY', minorDigits: 3),
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(await ledger.store.templates.loadTemplates(), isEmpty);
    });

    test('an edit refuses a stale destination currency snapshot', () async {
      final id = await ledger.store.templates.createTemplate(
        draftFor(
          name: '跨币种',
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          amountMinor: 7000,
          destinationAccountId: usdAccount,
          destinationAmountMinor: 1000,
          destinationCurrency: CurrencyReview.of(usd),
          categoryId: transferCategory,
        ),
      );
      await expectLater(
        ledger.store.templates.updateTemplate(
          id,
          draftFor(
            name: '跨币种',
            kind: TransactionKind.transfer,
            sourceAccountId: cnyAccount,
            amountMinor: 7000,
            destinationAccountId: usdAccount,
            destinationAmountMinor: 1000,
            destinationCurrency: CurrencyReview.of(cny),
            categoryId: transferCategory,
          ),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.destinationAmountMinor, 1000);
    });
  });

  group('order, hidden state and deletion', () {
    test('new templates append and the order stays stable', () async {
      final first = await createExpenseTemplate();
      final second = await ledger.store.templates.createTemplate(
        draftFor(name: '第二', sourceAccountId: cnyAccount, categoryId: expenseCategory),
      );
      final third = await ledger.store.templates.createTemplate(
        draftFor(name: '第三', sourceAccountId: cnyAccount, categoryId: expenseCategory),
      );
      expect(
        (await ledger.store.templates.loadTemplates())
            .map((view) => view.template.id),
        <int>[first, second, third],
      );
      await ledger.store.templates.reorderTemplates(<int>[third, first, second]);
      expect(
        (await ledger.store.templates.loadTemplates())
            .map((view) => view.template.id),
        <int>[third, first, second],
      );
      expect(
        (await ledger.store.templates.loadTemplates())
            .map((view) => view.template.sortOrder),
        <int>[0, 1, 2],
      );
    });

    test('a file ledger keeps templates, order and hidden state on reopen',
        () async {
      final directory = Directory.systemTemp.createTempSync('wmm_template_');
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File(p.join(directory.path, 'ledger.sqlite'));

      final first = await openTestLedger(executor: fileExecutor(file));
      final accountId = await first.store.accounts.createAccount(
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
      final categoryId = await first.store.categories.createCategory(
        const CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '餐饮',
          colorRgb: 0x112233,
          builtinIconKey: null,
        ),
      );
      final groupId = await first.store.tags.createGroup(
        const TagGroupDraft(name: '场景'),
      );
      final tagId = await first.store.tags.createTag(
        TagDraft(groupId: groupId, name: '早餐'),
      );
      final visible = await first.store.templates.createTemplate(
        draftFor(
          name: '可见',
          sourceAccountId: accountId,
          categoryId: categoryId,
          tagIds: <int>{tagId},
        ),
      );
      final hidden = await first.store.templates.createTemplate(
        draftFor(
          name: '隐藏',
          sourceAccountId: accountId,
          categoryId: categoryId,
        ),
      );
      await first.store.templates.setTemplateHidden(hidden, true);
      await first.store.templates.reorderTemplates(<int>[hidden, visible]);
      await first.close();

      final second = await openTestLedger(executor: fileExecutor(file));
      addTearDown(second.close);
      final all = await second.store.templates.loadTemplates();
      expect(all.map((view) => view.template.id), <int>[hidden, visible]);
      expect(all.map((view) => view.template.hidden), <bool>[true, false]);
      expect(all.last.tags.single.name, '早餐');
      expect(
        (await second.store.templates.loadTemplates(includeHidden: false))
            .map((view) => view.template.id),
        <int>[visible],
      );
    });

    test('hiding removes a template from the daily list but not management',
        () async {
      final visible = await createExpenseTemplate();
      final hidden = await ledger.store.templates.createTemplate(
        draftFor(name: '隐藏项', sourceAccountId: cnyAccount, categoryId: expenseCategory),
      );
      await ledger.store.templates.setTemplateHidden(hidden, true);
      expect(
        (await ledger.store.templates.loadTemplates()).map((view) => view.template.id),
        <int>[visible, hidden],
      );
      expect(
        (await ledger.store.templates.loadTemplates(includeHidden: false))
            .map((view) => view.template.id),
        <int>[visible],
      );
      await ledger.store.templates.setTemplateHidden(hidden, false);
      final restored = await ledger.store.templates.findTemplate(hidden);
      expect(restored!.template.hidden, isFalse);
      expect(restored.template.name, '隐藏项');
    });

    test('duplicate names stay independent identities', () async {
      final first = await createExpenseTemplate();
      final second = await ledger.store.templates.createTemplate(
        draftFor(sourceAccountId: cnyAccount, categoryId: expenseCategory),
      );
      expect(first, isNot(second));
      final all = await ledger.store.templates.loadTemplates();
      expect(all.map((view) => view.template.name), <String>['早餐', '早餐']);
    });

    test('reordering requires the complete id set, hidden included', () async {
      final first = await createExpenseTemplate();
      final second = await ledger.store.templates.createTemplate(
        draftFor(name: '第二', sourceAccountId: cnyAccount, categoryId: expenseCategory),
      );
      await ledger.store.templates.setTemplateHidden(second, true);
      await expectLater(
        ledger.store.templates.reorderTemplates(<int>[first]),
        throwsA(isA<LedgerFailure>()),
      );
      await ledger.store.templates.reorderTemplates(<int>[second, first]);
      expect(
        (await ledger.store.templates.loadTemplates())
            .map((view) => view.template.id),
        <int>[second, first],
      );
    });

    test('deleting removes the template and only its own tag links', () async {
      final id = await createExpenseTemplate(tagIds: <int>{coffeeTag});
      await ledger.store.templates.deleteTemplate(id);
      expect(await ledger.store.templates.loadTemplates(), isEmpty);
      expect(
        (await ledger.database
                .customSelect('SELECT COUNT(*) AS c FROM template_tags')
                .getSingle())
            .read<int>('c'),
        0,
      );
      // The tag itself and the accounts stay.
      expect(await ledger.store.tags.findTag(coffeeTag), isNotNull);
      expect(await ledger.store.accounts.findAccount(cnyAccount), isNotNull);
      await expectLater(
        ledger.store.templates.deleteTemplate(id),
        throwsA(isA<LedgerFailure>()),
      );
    });
  });

  group('atomicity', () {
    Future<void> failOnTable(String table, String operation) async {
      await ledger.database.customStatement(
        'CREATE TRIGGER test_fail_$table $operation ON $table '
        "BEGIN SELECT RAISE(ABORT, 'simulated'); END",
      );
    }

    test('a tag link failure rolls the whole template save back', () async {
      await failOnTable('template_tags', 'BEFORE INSERT');
      await expectLater(
        ledger.store.templates.createTemplate(
          draftFor(
            name: '不会保存',
            sourceAccountId: cnyAccount,
            categoryId: expenseCategory,
            tagIds: <int>{coffeeTag},
          ),
        ),
        throwsA(anything),
      );
      expect(
        (await ledger.database
                .customSelect('SELECT COUNT(*) AS c FROM transaction_templates')
                .getSingle())
            .read<int>('c'),
        0,
      );
      expect(
        (await ledger.database
                .customSelect('SELECT COUNT(*) AS c FROM template_tags')
                .getSingle())
            .read<int>('c'),
        0,
      );
    });

    test('a failed edit keeps the previous fields and links', () async {
      final id = await createExpenseTemplate(tagIds: <int>{coffeeTag});
      await failOnTable('template_tags', 'BEFORE INSERT');
      await expectLater(
        ledger.store.templates.updateTemplate(
          id,
          draftFor(
            name: '新名称',
            sourceAccountId: cnyAccount,
            categoryId: expenseCategory,
            tagIds: <int>{travelTag},
          ),
        ),
        throwsA(anything),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view!.template.name, '早餐');
      expect(view.tags.single.id, coffeeTag);
    });

    test('a failed delete keeps the template and its links', () async {
      final id = await createExpenseTemplate(tagIds: <int>{coffeeTag});
      await failOnTable('transaction_templates', 'BEFORE DELETE');
      await expectLater(
        ledger.store.templates.deleteTemplate(id),
        throwsA(anything),
      );
      final view = await ledger.store.templates.findTemplate(id);
      expect(view, isNotNull);
      expect(view!.tags.single.id, coffeeTag);
    });

    test('a failed reorder keeps the previous complete order', () async {
      final first = await createExpenseTemplate();
      final second = await ledger.store.templates.createTemplate(
        draftFor(name: '第二', sourceAccountId: cnyAccount, categoryId: expenseCategory),
      );
      await ledger.database.customStatement(
        'CREATE TRIGGER test_fail_order BEFORE UPDATE ON transaction_templates '
        'WHEN NEW.sort_order = 1 BEGIN SELECT RAISE(ABORT, \'simulated\'); END',
      );
      await expectLater(
        ledger.store.templates.reorderTemplates(<int>[second, first]),
        throwsA(anything),
      );
      expect(
        (await ledger.store.templates.loadTemplates())
            .map((view) => view.template.id),
        <int>[first, second],
      );
    });
  });
}
