import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/local/dao/ledger_dao.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/reconciliation.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/services/account_hierarchy_service.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/import_format_parser.dart';
import 'package:where_my_money/domain/value_objects/account_operation_commands.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/reconciliation_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';

import '../support/accounting_harness.dart';
import '../support/import_harness.dart';
import '../support/ledger_harness.dart';
import '../support/report_harness.dart';

CreateAccountWithOpening _child(
  String name, {
  required String currency,
  required AccountType type,
  required AccountNature nature,
  int amount = 0,
  int occurredAt = 1000,
  int sortOrder = 0,
}) => CreateAccountWithOpening(
  details: AccountDetails(
    name: name,
    currencyCode: currency,
    accountType: type,
    nature: nature,
    iconKey: 'wallet',
    sortOrder: sortOrder,
  ),
  occurredAt: occurredAt,
  openingAmountMinor: amount,
  utcOffsetMinutes: 480,
);

Future<String> _createGroup(
  LedgerHarness ledger, {
  String name = '组合账户',
  AccountType type = AccountType.cash,
  AccountNature nature = AccountNature.asset,
  List<CreateAccountWithOpening>? children,
}) async => success(
  await ledger.accounts.createGroup(
    CreateAccountGroup(
      details: AccountDetails(
        name: name,
        currencyCode: '',
        accountType: type,
        nature: nature,
        iconKey: 'folder',
      ),
      subAccounts:
          children ??
          [
            _child(
              '$name-人民币',
              currency: 'CNY',
              type: type,
              nature: nature,
              amount: 10000,
              sortOrder: 0,
            ),
            _child(
              '$name-美元',
              currency: 'USD',
              type: type,
              nature: nature,
              amount: 2000,
              sortOrder: 1,
            ),
          ],
    ),
  ),
);

AccountDetails _copyDetails(
  AccountDetails details, {
  AccountType? accountType,
  AccountNature? nature,
  bool? isHidden,
  bool? includeInStatistics,
}) => AccountDetails(
  name: details.name,
  currencyCode: details.currencyCode,
  accountType: accountType ?? details.accountType,
  nature: nature ?? details.nature,
  iconKey: details.iconKey,
  colorArgb: details.colorArgb,
  sortOrder: details.sortOrder,
  isHidden: isHidden ?? details.isHidden,
  includeInStatistics: includeInStatistics ?? details.includeInStatistics,
  note: details.note,
  statementDay: details.statementDay,
  creditLimitMinor: details.creditLimitMinor,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AccountingHarness h;
  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
    success(await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
  });
  tearDown(() => h.ledger.close());

  test('group creation, subaccount append/reorder, parent delete protection and clear flow stay atomic', () async {
    final groupId = await _createGroup(h.ledger);
    var hierarchy = await h.ledger.accountReads.loadHierarchy();
    final group = hierarchy.byId(groupId)!;
    expect(group.kind, 'group');
    expect(group.parentId, isNull);
    expect(group.details.currencyCode, isEmpty);
    expect(group.isGroup, isTrue);
    final initialChildren = hierarchy.childrenOf(groupId);
    expect(initialChildren, hasLength(2));
    for (final child in initialChildren) {
      expect(child.kind, 'leaf');
      expect(child.parentId, groupId);
      expect(hierarchy.projectionOf(child.id), isNotNull);
    }
    expect(await h.ledger.uow.run((tx) => tx.opening(groupId)), isNull);
    expect(await h.ledger.uow.run((tx) => tx.projection(groupId)), isNull);
    expect((await h.audit.auditAll()).isClean, isTrue);

    final appended = success(
      await h.ledger.accounts.createSubAccount(
        CreateSubAccount(
          parentId: groupId,
          child: _child(
            '追加子账户',
            currency: 'CNY',
            type: AccountType.cash,
            nature: AccountNature.asset,
            amount: 500,
            occurredAt: 1001,
            sortOrder: 2,
          ),
        ),
      ),
    );
    hierarchy = await h.ledger.accountReads.loadHierarchy();
    final children = hierarchy.childrenOf(groupId);
    expect(children.map((row) => row.id), contains(appended));
    expect(children.map((row) => row.details.sortOrder), [0, 1, 2]);

    final reversed = children.reversed.toList();
    success(await h.ledger.accounts.reorder(ReorderAccounts(reversed)));
    hierarchy = await h.ledger.accountReads.loadHierarchy();
    final reordered = hierarchy.childrenOf(groupId);
    expect(reordered.map((row) => row.id), reversed.map((row) => row.id));
    expect(reordered.map((row) => row.details.sortOrder), [0, 1, 2]);

    final report = await h.ledger.accounts.inspectDelete(groupId);
    expect(report.childAccounts, 3);
    expect(report.canDelete, isFalse);
    final blocked = failure(
      await h.ledger.accounts.delete(groupId, Revision(1)),
    );
    expect(blocked, isA<ReferenceInUse>());
    expect(blocked.message, contains('3 个存活子账户'));
    expect(
      (await h.ledger.accountReads.get(groupId))!.metadata.isDeleted,
      isFalse,
    );

    final nested = failure(
      await h.ledger.accounts.createSubAccount(
        CreateSubAccount(
          parentId: reordered.first.id,
          child: _child(
            '非法三层子账户',
            currency: 'CNY',
            type: AccountType.cash,
            nature: AccountNature.asset,
          ),
        ),
      ),
    );
    expect(nested, isA<ValidationFailure>());

    final mismatch = failure(
      await h.ledger.accounts.createSubAccount(
        CreateSubAccount(
          parentId: groupId,
          child: _child(
            '类别不一致',
            currency: 'CNY',
            type: AccountType.bank,
            nature: AccountNature.asset,
          ),
        ),
      ),
    );
    expect(mismatch, isA<ValidationFailure>());

    final typeChange = failure(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: groupId,
          expectedRevision: Revision(
            (await h.ledger.accountReads.get(groupId))!.metadata.revision,
          ),
          details: _copyDetails(group.details, accountType: AccountType.bank),
        ),
      ),
    );
    expect(typeChange, isA<ValidationFailure>());

    for (final child in reordered) {
      final current = (await h.ledger.accountReads.get(child.id))!;
      success(
        await h.ledger.accounts.delete(
          child.id,
          Revision(current.metadata.revision),
        ),
      );
    }
    final afterClear = await h.ledger.accounts.inspectDelete(groupId);
    expect(afterClear.childAccounts, 0);
    expect(afterClear.canDelete, isTrue);
    final currentGroup = (await h.ledger.accountReads.get(groupId))!;
    success(
      await h.ledger.accounts.delete(
        groupId,
        Revision(currentGroup.metadata.revision),
      ),
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.account(groupId)))!.metadata.isDeleted,
      isTrue,
    );
    expect((await h.audit.auditAll()).isClean, isTrue);
  });

  test('group creation rolls back parent and prior children when a child insert fails', () async {
    final beforeAccounts = await h.ledger.count('accounts');
    final beforeTransactions = await h.ledger.count('transactions');
    final beforeProjections = await h.ledger.count(
      'account_balance_projections',
    );
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER p17_fail_child BEFORE INSERT ON accounts "
      "WHEN NEW.name = '回滚子账户' BEGIN SELECT RAISE(ABORT, 'injected failure'); END",
    );
    try {
      final result = await h.ledger.accounts.createGroup(
        CreateAccountGroup(
          details: const AccountDetails(name: '回滚组合', currencyCode: ''),
          subAccounts: [
            _child(
              '先写入子账户',
              currency: 'CNY',
              type: AccountType.cash,
              nature: AccountNature.asset,
            ),
            _child(
              '回滚子账户',
              currency: 'USD',
              type: AccountType.cash,
              nature: AccountNature.asset,
            ),
          ],
        ),
      );
      expect(failure(result), isA<StorageFailure>());
    } finally {
      await h.ledger.db.customStatement('DROP TRIGGER p17_fail_child');
    }
    expect(await h.ledger.count('accounts'), beforeAccounts);
    expect(await h.ledger.count('transactions'), beforeTransactions);
    expect(
      await h.ledger.count('account_balance_projections'),
      beforeProjections,
    );
    final rows = await h.ledger.db
        .customSelect(
          "SELECT id FROM accounts WHERE name IN ('回滚组合','先写入子账户','回滚子账户')",
        )
        .get();
    expect(rows, isEmpty);
  });

  test('parent accounts and hidden-parent children are rejected across transaction, template, reconciliation, migration and cleanup paths', () async {
    final groupId = await _createGroup(h.ledger);
    final hierarchy = await h.ledger.accountReads.loadHierarchy();
    final children = hierarchy.childrenOf(groupId);
    final cnyChild = children.singleWhere(
      (row) => row.details.currencyCode == 'CNY',
    );
    final expenseDetails = h.details(
      kind: TransactionKind.expense,
      source: 0,
      amount: 100,
      time: 20000,
    );
    final parentExpense = failure(
      await h.service.create(
        h.command(
          expenseDetails.copyWith(accountId: groupId, currencyCode: 'CNY'),
        ),
      ),
    );
    expect(parentExpense, isA<ValidationFailure>());
    final parentTransfer = failure(
      await h.service.create(
        h.command(
          h
              .details(kind: TransactionKind.transfer)
              .copyWith(counterAccountId: groupId),
        ),
      ),
    );
    expect(parentTransfer, isA<ValidationFailure>());

    final openingUpdate = failure(
      await h.ledger.accounts.updateOpening(
        UpdateOpening(
          accountId: groupId,
          expectedRevision: Revision(1),
          amountMinor: 100,
        ),
      ),
    );
    expect(openingUpdate, isA<ValidationFailure>());

    final parentOpening = failure(
      await h.service.create(
        h.command(
          h
              .details(kind: TransactionKind.opening, time: 16000)
              .copyWith(accountId: groupId, currencyCode: 'CNY'),
        ),
      ),
    );
    expect(parentOpening, isA<ValidationFailure>());

    final calendar = LedgerCalendar('Asia/Shanghai');
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 9,
      minute: 0,
      startDate: LocalDate(2026, 6, 1),
    );
    final scheduledRule = TemplateDetails(
      name: '非法父计划',
      templateKind: TemplateKind.scheduled,
      transactionKind: TransactionKind.expense,
      accountId: groupId,
      currencyCode: 'CNY',
      amountMinor: 100,
      categoryId: h.categories[TransactionKind.expense]!,
      scheduleEnabled: true,
      scheduleRule: rule,
      scheduleTimezone: 'Asia/Shanghai',
      startsAt: calendar.startOfDate(rule.startDate),
    );
    final parentTemplate = failure(
      await h.ledger.templateService.create(CreateTemplate(scheduledRule)),
    );
    expect(parentTemplate, isA<ValidationFailure>());

    final statement = failure(
      await h.ledger.reconciliation.statement(
        AccountStatementQuery(accountId: groupId),
      ),
    );
    expect(statement, isA<ValidationFailure>());
    final advance = failure(
      await h.ledger.reconciliation.advance(
        AdvanceAccountReconciliation(
          accountId: groupId,
          expectedRevision: Revision(1),
          reconciledUntilAt: 15000,
        ),
      ),
    );
    expect(advance, isA<ValidationFailure>());

    await expectLater(
      h.ledger.accounts.inspectMigration(groupId, h.accounts[0]),
      throwsA(isA<ValidationFailure>()),
    );
    await expectLater(
      h.ledger.accounts.inspectMigration(h.accounts[0], groupId),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      failure(
        await h.ledger.accounts.migrateTransactions(
          MigrateAccountTransactions(
            sourceAccountId: groupId,
            targetAccountId: h.accounts[0],
            expectedSourceRevision: Revision(1),
            expectedTargetRevision: Revision(1),
            expectedTransactionRevisions: const {},
          ),
        ),
      ),
      isA<ValidationFailure>(),
    );
    await expectLater(
      h.ledger.accounts.inspectClear(groupId),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      failure(
        await h.ledger.accounts.clearTransactions(
          ClearAccountTransactions(
            accountId: groupId,
            expectedAccountRevision: Revision(1),
            expectedTransactionRevisions: const {},
          ),
        ),
      ),
      isA<ValidationFailure>(),
    );

    final validChildTransaction = h.command(
      expenseDetails.copyWith(
        accountId: cnyChild.id,
        currencyCode: cnyChild.details.currencyCode,
      ),
    );
    final txId = success(await h.service.create(validChildTransaction)).id;
    final currentGroup = (await h.ledger.accountReads.get(groupId))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: groupId,
          expectedRevision: Revision(currentGroup.metadata.revision),
          details: _copyDetails(currentGroup.details, isHidden: true),
        ),
      ),
    );
    final afterHide = await h.ledger.accountReads.get(cnyChild.id);
    expect(afterHide!.details.isHidden, isFalse);
    expect(afterHide.details.includeInStatistics, isTrue);
    expect(
      (await h.queries.watchAccounts(AccountQuery(ids: {cnyChild.id})).first),
      isEmpty,
    );
    expect(
      (await h.queries
              .watchAccounts(
                AccountQuery(ids: {cnyChild.id}, includeHidden: true),
              )
              .first)
          .single
          .account
          .id,
      cnyChild.id,
    );
    final hiddenNew = failure(
      await h.service.create(
        h.command(
          expenseDetails.copyWith(
            accountId: cnyChild.id,
            currencyCode: cnyChild.details.currencyCode,
            occurredAt: 20001,
          ),
        ),
      ),
    );
    expect(hiddenNew, isA<ValidationFailure>());
    success(
      await h.service.update(
        txId,
        Revision(1),
        validChildTransaction.details.copyWith(note: '历史隐藏引用仍可编辑'),
      ),
    );
    final hiddenTemplate = failure(
      await h.ledger.templateService.create(
        CreateTemplate(
          TemplateDetails(
            name: '隐藏父级下新模板',
            templateKind: TemplateKind.normal,
            transactionKind: TransactionKind.expense,
            accountId: cnyChild.id,
            currencyCode: cnyChild.details.currencyCode,
            amountMinor: 100,
            categoryId: h.categories[TransactionKind.expense]!,
          ),
        ),
      ),
    );
    expect(hiddenTemplate, isA<ValidationFailure>());
    await expectLater(
      h.ledger.accounts.inspectMigration(h.accounts[0], cnyChild.id),
      throwsA(isA<ValidationFailure>()),
    );
    expect((await h.audit.auditAll()).isClean, isTrue);

    final hidden = (await h.ledger.accountReads.get(groupId))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: groupId,
          expectedRevision: Revision(hidden.metadata.revision),
          details: _copyDetails(hidden.details, isHidden: false),
        ),
      ),
    );
    expect(
      (await h.queries.watchAccounts(AccountQuery(ids: {cnyChild.id})).first)
          .single
          .account
          .id,
      cnyChild.id,
    );
  });

  test('multi-currency group balance aggregates original currencies, missing quotes and statistics flags independently', () async {
    final report = ReportHarness();
    await report.initialize();
    addTearDown(report.ledger.close);
    await report.rate(base: 'USD', quote: 'CNY', decimal: '7.5', time: 1000);
    final groupId = await _createGroup(report.ledger);
    var hierarchy = await report.ledger.accountReads.loadHierarchy();
    final group = hierarchy.byId(groupId)!;
    final children = hierarchy.childrenOf(groupId);
    final cnyChild = children.singleWhere(
      (row) => row.details.currencyCode == 'CNY',
    );
    final usdChild = children.singleWhere(
      (row) => row.details.currencyCode == 'USD',
    );
    final completeQuotes = await report.valuation.loadSnapshot('CNY', 2000);
    var summary = summarizeAccountGroupBalance(
      hierarchy: hierarchy,
      group: group,
      valuation: report.valuation,
      quotes: completeQuotes,
    );
    expect(summary.liveChildCount, 2);
    expect(summary.statisticsChildCount, 2);
    expect(summary.byOriginalCurrency, {
      'CNY': BigInt.from(10000),
      'USD': BigInt.from(2000),
    });
    expect(summary.valued.isComplete, isTrue);
    expect(summary.valued.knownSubtotalMinor, BigInt.from(25000));

    success(
      await report.ledger.accounts.update(
        UpdateAccount(
          id: cnyChild.id,
          expectedRevision: Revision(cnyChild.metadata.revision),
          details: _copyDetails(cnyChild.details, includeInStatistics: false),
        ),
      ),
    );
    final groupNow = (await report.ledger.accountReads.get(groupId))!;
    success(
      await report.ledger.accounts.update(
        UpdateAccount(
          id: groupId,
          expectedRevision: Revision(groupNow.metadata.revision),
          details: _copyDetails(groupNow.details, isHidden: true),
        ),
      ),
    );
    hierarchy = await report.ledger.accountReads.loadHierarchy();
    final childAfter = hierarchy.byId(cnyChild.id)!;
    expect(childAfter.details.isHidden, isFalse);
    expect(childAfter.details.includeInStatistics, isFalse);
    expect(hierarchy.isEffectivelyHidden(childAfter), isTrue);
    expect(hierarchy.isEffectivelyHidden(hierarchy.byId(usdChild.id)!), isTrue);
    summary = summarizeAccountGroupBalance(
      hierarchy: hierarchy,
      group: hierarchy.byId(groupId)!,
      valuation: report.valuation,
      quotes: completeQuotes,
    );
    expect(summary.liveChildCount, 2);
    expect(summary.statisticsChildCount, 1);
    expect(summary.valued.knownSubtotalMinor, BigInt.from(25000));
    expect(summary.byOriginalCurrency['CNY'], BigInt.from(10000));
    expect(summary.byOriginalCurrency['USD'], BigInt.from(2000));

    final missingQuotes = await report.valuation.loadSnapshot('CNY', 500);
    final missing = summarizeAccountGroupBalance(
      hierarchy: hierarchy,
      group: hierarchy.byId(groupId)!,
      valuation: report.valuation,
      quotes: missingQuotes,
    );
    expect(missing.valued.isComplete, isFalse);
    expect(missing.valued.knownSubtotalMinor, BigInt.from(10000));
    expect(missing.valued.unconverted, hasLength(1));
    expect(missing.valued.unconverted.single.currency, 'USD');
    expect(missing.valued.unconverted.single.amountMinor, BigInt.from(2000));
    expect(missing.valued.unconverted.single.itemIds, {usdChild.id});
  });

  test(
    'import mapping rejects a group parent and accepts a live child account',
    () async {
      final importer = ImportHarness();
      await importer.initialize();
      addTearDown(importer.dispose);
      final groupId = await _createGroup(
        importer.ledger,
        name: '组合父',
        children: [
          _child(
            '组合子',
            currency: 'CNY',
            type: AccountType.cash,
            nature: AccountNature.asset,
          ),
        ],
      );
      final child = (await importer.ledger.uow.run((tx) => tx.accounts()))
          .singleWhere((row) => row.parentId == groupId);
      final category = await importer.createCategoryPath('日常', '餐饮');
      final csv = [
        ezBookkeepingCsvHeader.join(','),
        [
          '2026-06-01 12:00:00',
          '+08:00',
          'Expense',
          '日常',
          '餐饮',
          '组合父',
          'CNY',
          '10.00',
          '',
          '',
          '',
          '',
          '',
          '导入组合测试',
        ].map(_csvField).join(','),
      ].join('\n');
      final document = await importer.parseText('group-import.csv', csv);
      final suggestion = success(
        await importer.importer.suggestMapping(document),
      );
      final baseMapping = suggestion.mapping.copyWith(
        categoryMappings: {
          ...suggestion.mapping.categoryMappings,
          ImportScenarioKey.category(ImportRowKind.expense, '日常', '餐饮'):
              category,
        },
      );
      final accountKey = ImportScenarioKey.account('组合父', 'CNY');
      final parentReport = success(
        await importer.importer.preflight(
          document,
          baseMapping.copyWith(accountMappings: {accountKey: groupId}),
        ),
      );
      expect(parentReport.canCommit, isFalse);
      expect(
        parentReport.rows
            .expand((row) => row.issues)
            .map((issue) => issue.code),
        contains('account_not_leaf'),
      );
      expect(parentReport.summary.blocked, 1);

      final childMapping = baseMapping.copyWith(
        accountMappings: {accountKey: child.id},
      );
      final parentNow = (await importer.ledger.accountReads.get(groupId))!;
      success(
        await importer.ledger.accounts.update(
          UpdateAccount(
            id: groupId,
            expectedRevision: Revision(parentNow.metadata.revision),
            details: _copyDetails(parentNow.details, isHidden: true),
          ),
        ),
      );
      final hiddenReport = success(
        await importer.importer.preflight(document, childMapping),
      );
      expect(hiddenReport.canCommit, isFalse);
      expect(
        hiddenReport.rows
            .expand((row) => row.issues)
            .map((issue) => issue.code),
        contains('account_hidden'),
      );
      final hiddenParent = (await importer.ledger.accountReads.get(groupId))!;
      success(
        await importer.ledger.accounts.update(
          UpdateAccount(
            id: groupId,
            expectedRevision: Revision(hiddenParent.metadata.revision),
            details: _copyDetails(hiddenParent.details, isHidden: false),
          ),
        ),
      );
      final childReport = success(
        await importer.importer.preflight(document, childMapping),
      );
      expect(childReport.canCommit, isTrue);
      expect(childReport.summary.readyCreate, 1);
      final committed = success(
        await importer.importer.commit(
          ImportCommitCommand(
            document: document,
            mapping: childMapping,
            expectedPlanToken: childReport.planToken,
            batchId: importer.ledger.ids.generate().value,
          ),
        ),
      );
      expect(committed.createdTransactionIds, hasLength(1));
      final created = (await importer.ledger.uow.run(
        (tx) => tx.transaction(committed.createdTransactionIds.single),
      ))!;
      expect(created.details.accountId, child.id);
      expect(
        (await BalanceProjectionService(
          importer.ledger.uow,
        ).auditAll()).isClean,
        isTrue,
      );
    },
  );

  for (final corruption in [
    'third level leaf',
    'orphan parent',
    'group transaction',
    'group opening',
    'group projection',
  ]) {
    test('streaming audit detects $corruption corruption', () async {
      final groupId = await _createGroup(h.ledger);
      final hierarchy = await h.ledger.accountReads.loadHierarchy();
      final child = hierarchy.childrenOf(groupId).first;
      final baseline = await auditLedger(LedgerDao(h.ledger.db), pageSize: 1);
      expect(baseline.isClean, isTrue);

      switch (corruption) {
        case 'third level leaf':
          await h.ledger.db.customStatement(
            'INSERT INTO accounts(id,name,name_key,parent_id,account_type,nature,currency_code,created_at,updated_at) '
            "VALUES (?, '三层叶子', '三层叶子', ?, 'cash', 'asset', 'CNY', 1, 1)",
            [h.ledger.ids.generate().value, child.id],
          );
        case 'orphan parent':
          await h.ledger.db.customStatement('PRAGMA foreign_keys = OFF');
          try {
            await h.ledger.db.customStatement(
              'INSERT INTO accounts(id,name,name_key,parent_id,account_type,nature,currency_code,created_at,updated_at) '
              "VALUES (?, '孤儿账户', '孤儿账户', ?, 'cash', 'asset', 'CNY', 1, 1)",
              [h.ledger.ids.generate().value, h.ledger.ids.generate().value],
            );
          } finally {
            await h.ledger.db.customStatement('PRAGMA foreign_keys = ON');
          }
        case 'group transaction':
          await h.ledger.db.customStatement('PRAGMA foreign_keys = OFF');
          try {
            await h.ledger.db.customStatement(
              'INSERT INTO transactions(id,kind,account_id,currency_code,amount_minor,category_id,occurred_at,utc_offset_minutes,creation_hash,created_at,updated_at) '
              "VALUES (?, 'expense', ?, 'CNY', 100, ?, 20000, 480, ?, 1, 1)",
              [
                h.ledger.ids.generate().value,
                groupId,
                h.categories[TransactionKind.expense]!,
                'a' * 64,
              ],
            );
          } finally {
            await h.ledger.db.customStatement('PRAGMA foreign_keys = ON');
          }
        case 'group opening':
          await h.ledger.db.customStatement('PRAGMA foreign_keys = OFF');
          try {
            await h.ledger.db.customStatement(
              'INSERT INTO transactions(id,kind,account_id,currency_code,amount_minor,occurred_at,utc_offset_minutes,creation_hash,created_at,updated_at) '
              "VALUES (?, 'opening', ?, 'CNY', 0, 20000, 480, ?, 1, 1)",
              [h.ledger.ids.generate().value, groupId, 'b' * 64],
            );
          } finally {
            await h.ledger.db.customStatement('PRAGMA foreign_keys = ON');
          }
        case 'group projection':
          await h.ledger.db.customStatement(
            'INSERT INTO account_balance_projections(account_id,balance_minor,calculated_at) VALUES (?, 123, 1)',
            [groupId],
          );
      }

      final streamed = await auditLedger(LedgerDao(h.ledger.db), pageSize: 1);
      expect(streamed.isClean, isFalse);
      expect(streamed.issues, isNotEmpty);
      final snapshot = await h.ledger.uow.run((tx) => tx.auditSnapshot());
      expect(auditSnapshot(snapshot).isClean, isFalse);
      if (corruption == 'group projection') {
        expect(streamed.factsValid, isTrue);
        expect(
          streamed.issues.map((issue) => issue.code),
          contains('extra_projection'),
        );
        final rebuilt = success(await h.audit.rebuildAll());
        expect(rebuilt.isClean, isTrue);
        expect(await h.ledger.uow.run((tx) => tx.projection(groupId)), isNull);
      } else {
        expect(streamed.factsValid, isFalse);
      }
    });
  }
}

String _csvField(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
