import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/export/csv_exporter.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/import_format_parser.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/import_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late ImportHarness h;

  setUp(() async {
    h = ImportHarness();
    await h.initialize();
  });

  tearDown(() => h.dispose());

  test('same file with identical no-ID purchases imports both once and then skips both', () async {
    await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 1000);
    await h.createCategoryPath('日常', '餐饮');
    final csv = _ezCsv([
      _ezExpenseRow(
        time: '2026-06-01 12:00:00',
        account: '现金',
        amount: '10.00',
        parent: '日常',
        child: '餐饮',
        note: '同一笔消费',
      ),
      _ezExpenseRow(
        time: '2026-06-01 12:00:00',
        account: '现金',
        amount: '10.00',
        parent: '日常',
        child: '餐饮',
        note: '同一笔消费',
      ),
    ]);
    final document = await h.parseText('same-minute.csv', csv);
    final suggestion = success(await h.importer.suggestMapping(document));
    final first = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    expect(first.summary.readyCreate, 2);
    expect(first.summary.definiteDuplicates, 0);

    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: suggestion.mapping,
          expectedPlanToken: first.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(2));
    expect(committed.alreadyCommitted, isFalse);
    expect(await h.ledger.count('transactions'), 3);
    expect(await h.ledger.count('transaction_import_links'), 2);
    final links = await h.ledger.db
        .customSelect(
          'SELECT source_identity_hash FROM transaction_import_links ORDER BY id',
        )
        .get();
    expect(
      links.map((row) => row.read<String>('source_identity_hash')).toSet(),
      hasLength(2),
    );

    final second = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    expect(second.summary.definiteDuplicates, 2);
    expect(second.summary.needsDecision, 0);
    final skippedCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: suggestion.mapping,
          expectedPlanToken: second.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(skippedCommit.createdTransactionIds, isEmpty);
    expect(skippedCommit.skippedSourceRows, 2);
    expect(await h.ledger.count('transactions'), 3);
    expect(await h.ledger.count('transaction_import_links'), 2);
  });

  test('WMM CSV v1 export imports into a matching ledger with fresh IDs, one-row transfer and opening exclusion', () async {
    final source = LedgerHarness();
    final target = ImportHarness();
    await target.initialize();
    addTearDown(() async {
      await source.close();
      await target.dispose();
    });
    success(await source.settings.set('ledger.timezone', 'Asia/Shanghai'));
    final sourceCny = await source.createAccount(
      name: '人民币账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 4000,
    );
    final sourceUsd = await source.createAccount(
      name: '美元账户',
      currency: 'USD',
      amount: 20000,
      openingTime: 4000,
    );
    final sourceExpenseParent = await source.createCategory('日常');
    final sourceExpense = await source.createCategory(
      '餐饮',
      parent: sourceExpenseParent,
    );
    final sourceIncomeParent = await source.createCategory(
      '收入',
      kind: CategoryKind.income,
    );
    final sourceIncome = await source.createCategory(
      '工资',
      kind: CategoryKind.income,
      parent: sourceIncomeParent,
    );
    final sourceTransferParent = await source.createCategory(
      '转账',
      kind: CategoryKind.transfer,
    );
    final sourceTransfer = await source.createCategory(
      '换汇',
      kind: CategoryKind.transfer,
      parent: sourceTransferParent,
    );
    final tagId = await source.createTag('旅行');
    final service = TransactionService(source.uow, ids: source.ids);
    final expenseTime = DateTime.utc(2026, 6, 1, 4).millisecondsSinceEpoch;
    final expense = success(
      await service.create(
        CreateTransaction(
          id: source.ids.generate().value,
          tagIds: {tagId},
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: sourceCny,
            currencyCode: 'CNY',
            amountMinor: 12345,
            categoryId: sourceExpense,
            occurredAt: expenseTime,
            utcOffsetMinutes: 480,
            note: '=SUM(A1:A2)',
          ),
        ),
      ),
    );
    final income = success(
      await service.create(
        CreateTransaction(
          id: source.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.income,
            accountId: sourceUsd,
            currencyCode: 'USD',
            amountMinor: 5000,
            categoryId: sourceIncome,
            occurredAt: expenseTime + 60000,
            utcOffsetMinutes: 480,
            note: '工资',
          ),
        ),
      ),
    );
    final transfer = success(
      await service.create(
        CreateTransaction(
          id: source.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.transfer,
            accountId: sourceCny,
            currencyCode: 'CNY',
            amountMinor: 50000,
            counterAccountId: sourceUsd,
            counterCurrencyCode: 'USD',
            counterAmountMinor: 7000,
            categoryId: sourceTransfer,
            occurredAt: expenseTime + 120000,
            utcOffsetMinutes: 480,
            note: '换汇',
          ),
        ),
      ),
    );
    final exportDir = await Directory.systemTemp.createTemp('wmm_csv_export_');
    addTearDown(() async {
      if (await exportDir.exists()) await exportDir.delete(recursive: true);
    });
    final file = File(p.join(exportDir.path, 'wmm-v1.csv'));
    final exporter = CsvExporter(
      createTempDirectory: () => exportDir.createTemp('tmp-'),
    );
    final snapshot = await exporter.readSnapshot(
      source.db,
      generatedAtMs: source.clock.nowMs,
    );
    await exporter.write(snapshot: snapshot, target: file);

    await target.ledger.createAccount(
      name: '人民币账户',
      currency: 'CNY',
      openingTime: 4000,
    );
    await target.ledger.createAccount(
      name: '美元账户',
      currency: 'USD',
      openingTime: 4000,
    );
    await target.createCategoryPath('日常', '餐饮');
    await target.createCategoryPath('收入', '工资', kind: CategoryKind.income);
    await target.createCategoryPath('转账', '换汇', kind: CategoryKind.transfer);
    final document = success(
      await target.importer.parseFile(
        privateFilePath: file.path,
        displayName: 'wmm-v1.csv',
      ),
    );
    expect(document.format, ImportSourceFormat.wmmCsvV1);
    final suggestion = success(await target.importer.suggestMapping(document));
    final preflight = success(
      await target.importer.preflight(document, suggestion.mapping),
    );
    expect(preflight.summary.excluded, 2);
    expect(preflight.summary.readyCreate, 3);
    final openingKeys = document.rows
        .where((row) => row.kind == ImportRowKind.opening)
        .map((row) => row.rowKey)
        .toSet();
    expect(
      preflight.rows
          .where((row) => openingKeys.contains(row.rowKey))
          .map((row) => row.sourceSummary),
      everyElement(contains('不导入')),
    );
    final result = success(
      await target.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: suggestion.mapping,
          expectedPlanToken: preflight.planToken,
          batchId: target.ledger.ids.generate().value,
        ),
      ),
    );
    expect(result.createdTransactionIds, hasLength(3));
    expect(await target.ledger.count('transactions'), 5);
    final imported = await target.ledger.uow.run((tx) => tx.auditSnapshot());
    final ordinary = imported.transactions
        .where((row) => row.details.kind != TransactionKind.opening)
        .toList();
    expect(ordinary, hasLength(3));
    expect(
      ordinary.where((row) => row.details.kind == TransactionKind.transfer),
      hasLength(1),
    );
    expect(
      ordinary
          .where((row) => row.details.kind == TransactionKind.expense)
          .single
          .details
          .note,
      '=SUM(A1:A2)',
    );
    expect(
      ordinary.map((row) => row.id),
      isNot(containsAll([expense.id, income.id, transfer.id])),
    );
  });

  test('weak candidate requires decision; stillImport creates and linkExisting only adds a source link', () async {
    final accountId = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
    );
    final categoryId = await h.createCategoryPath('日常', '餐饮');
    final manualId = success(
      await TransactionService(h.ledger.uow).create(
        CreateTransaction(
          id: h.ledger.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: accountId,
            currencyCode: 'CNY',
            amountMinor: 2000,
            categoryId: categoryId,
            occurredAt: DateTime.utc(
              2026,
              6,
              1,
              4,
              0,
              25,
            ).millisecondsSinceEpoch,
            utcOffsetMinutes: 480,
            note: '手工记账',
          ),
        ),
      ),
    ).id;
    final firstDocument = await h.parseText(
      'weak-a.csv',
      _ezCsv([
        _ezExpenseRow(
          time: '2026-06-01 12:00:00',
          account: '现金',
          amount: '20.00',
          parent: '日常',
          child: '餐饮',
          note: '账单来源 A',
        ),
      ]),
    );
    final firstSuggestion = success(
      await h.importer.suggestMapping(firstDocument),
    );
    final pending = success(
      await h.importer.preflight(firstDocument, firstSuggestion.mapping),
    );
    expect(pending.summary.needsDecision, 1);
    final pendingRow = pending.rows.single;
    expect(pendingRow.action, ImportRowAction.needsDecision);
    expect(pendingRow.candidates.map((candidate) => candidate.transactionId), [
      manualId,
    ]);

    final stillMapping = firstSuggestion.mapping.copyWith(
      duplicateDecisions: {
        pendingRow.rowKey: const ImportDuplicateDecision.stillImport(),
      },
    );
    final stillReady = success(
      await h.importer.preflight(firstDocument, stillMapping),
    );
    expect(stillReady.rows.single.action, ImportRowAction.readyCreate);
    success(
      await h.importer.commit(
        ImportCommitCommand(
          document: firstDocument,
          mapping: stillMapping,
          expectedPlanToken: stillReady.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(await h.ledger.count('transactions'), 3);

    final secondDocument = await h.parseText(
      'weak-b.csv',
      _ezCsv([
        _ezExpenseRow(
          time: '2026-06-01 12:00:00',
          account: '现金',
          amount: '20.00',
          parent: '日常',
          child: '餐饮',
          note: '账单来源 B',
        ),
      ]),
    );
    final secondSuggestion = success(
      await h.importer.suggestMapping(secondDocument),
    );
    final secondPending = success(
      await h.importer.preflight(secondDocument, secondSuggestion.mapping),
    );
    final candidate = secondPending.rows.single.candidates.firstWhere(
      (item) => item.transactionId == manualId,
    );
    final linkMapping = secondSuggestion.mapping.copyWith(
      duplicateDecisions: {
        secondPending.rows.single.rowKey: ImportDuplicateDecision.linkExisting(
          existingTransactionId: candidate.transactionId,
          expectedRevision: candidate.revision,
        ),
      },
    );
    final readyLink = success(
      await h.importer.preflight(secondDocument, linkMapping),
    );
    expect(readyLink.rows.single.action, ImportRowAction.readyLink);
    final linked = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: secondDocument,
          mapping: linkMapping,
          expectedPlanToken: readyLink.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(linked.createdTransactionIds, isEmpty);
    expect(linked.linkedTransactionIds, [manualId]);
    expect(await h.ledger.count('transactions'), 3);
    final link = (await h.ledger.uow.run(
      (tx) => tx.importLinksForTransaction(manualId),
    )).single;
    expect(link.createdTransaction, isFalse);
  });

  test('preflight drift rejects the batch and an injected mid-commit failure rolls back every write', () async {
    await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 1000);
    final rootCategory = await h.ledger.createCategory('日常');
    await h.ledger.createCategory('餐饮', parent: rootCategory);
    await h.ledger.createCategory('交通', parent: rootCategory);
    final document = await h.parseText(
      'drift.csv',
      _ezCsv([
        _ezExpenseRow(
          time: '2026-06-01 12:00:00',
          account: '现金',
          amount: '10.00',
          parent: '日常',
          child: '餐饮',
          note: 'ok',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final initial = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    success(await h.ledger.settings.set('edit_scope', 'today_or_later'));
    final driftResult = await h.importer.commit(
      ImportCommitCommand(
        document: document,
        mapping: suggestion.mapping,
        expectedPlanToken: initial.planToken,
        batchId: h.ledger.ids.generate().value,
      ),
    );
    expect(failure(driftResult), isA<ImportPreviewStale>());
    expect(await h.ledger.count('transactions'), 1);
    expect(await h.ledger.count('import_batches'), 0);
    expect(await h.ledger.count('transaction_import_links'), 0);
    final scopeSetting = (await h.ledger.settings.get('edit_scope'))!;
    success(
      await h.ledger.settings.set(
        'edit_scope',
        'all',
        expectedRevision: Revision(scopeSetting.metadata.revision),
      ),
    );

    final injectionDocument = await h.parseText(
      'inject.csv',
      _ezCsv([
        _ezExpenseRow(
          time: '2026-06-02 12:00:00',
          account: '新现金',
          amount: '10.00',
          parent: '日常',
          child: '新分类',
          tags: '新标签',
          note: 'first',
        ),
        _ezExpenseRow(
          time: '2026-06-02 13:00:00',
          account: '新现金',
          amount: '20.00',
          parent: '日常',
          child: '新分类',
          tags: '新标签',
          note: 'FAIL',
        ),
      ]),
    );
    final injectionSuggestion = success(
      await h.importer.suggestMapping(injectionDocument),
    );
    final accountKey = ImportScenarioKey.account('新现金', 'CNY');
    final categoryKey = ImportScenarioKey.category(
      ImportRowKind.expense,
      '日常',
      '新分类',
    );
    final tagKey = ImportScenarioKey.tag('新标签');
    final parentCategory = (await h.ledger.categoryReads.list()).singleWhere(
      (category) => category.details.level == 1,
    );
    final mapping = injectionSuggestion.mapping.copyWith(
      accountMappings: {...injectionSuggestion.mapping.accountMappings}
        ..remove(accountKey),
      newAccounts: {
        accountKey: ImportNewAccountSpec(
          key: accountKey,
          name: '新现金',
          currencyCode: 'CNY',
          accountType: ImportAccountType.cash,
          nature: ImportAccountNature.asset,
          openingOccurredAt: 1000,
          openingAmountMinor: 0,
          openingUtcOffsetMinutes: 480,
        ),
      },
      categoryMappings: {...injectionSuggestion.mapping.categoryMappings}
        ..remove(categoryKey),
      newCategories: {
        categoryKey: ImportNewCategorySpec(
          key: categoryKey,
          name: '新分类',
          kind: CategoryKind.expense,
          parentId: parentCategory.id,
        ),
      },
      tagMappings: {...injectionSuggestion.mapping.tagMappings}..remove(tagKey),
      newTags: {tagKey: '新标签'},
    );
    final ready = success(
      await h.importer.preflight(injectionDocument, mapping),
    );
    expect(ready.canCommit, isTrue);
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_import BEFORE INSERT ON transactions "
      "WHEN NEW.note = 'FAIL' BEGIN SELECT RAISE(ABORT, 'injected import failure'); END",
    );
    final injected = await h.importer.commit(
      ImportCommitCommand(
        document: injectionDocument,
        mapping: mapping,
        expectedPlanToken: ready.planToken,
        batchId: h.ledger.ids.generate().value,
      ),
    );
    expect(failure(injected), isA<StorageFailure>());
    await h.ledger.db.customStatement('DROP TRIGGER temp.fail_import');
    expect(await h.ledger.count('transactions'), 1);
    expect(await h.ledger.count('accounts'), 1);
    expect(await h.ledger.count('transaction_categories'), 3);
    expect(await h.ledger.count('tags'), 0);
    expect(await h.ledger.count('transaction_tags'), 0);
    expect(await h.ledger.count('transaction_import_links'), 0);
    expect(await h.ledger.count('import_batches'), 0);
    final onlyAccountId = (await h.ledger.accountReads.list()).single.id;
    final projection = await h.ledger.uow.run(
      (tx) => tx.projection(onlyAccountId),
    );
    expect(projection!.balanceMinor, 1000);

    final retried = success(
      await h.importer.preflight(injectionDocument, mapping),
    );
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: injectionDocument,
          mapping: mapping,
          expectedPlanToken: retried.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(2));
    expect(await h.ledger.count('transactions'), 4);
  });

  test('account revision and balance projection drift after preflight require re-preflight', () async {
    final accountId = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
    );
    final categoryId = await h.createCategoryPath('日常', '餐饮');
    final document = await h.parseText(
      'account-drift.csv',
      _ezCsv([
        _ezExpenseRow(
          time: '2026-06-01 12:00:00',
          account: '现金',
          amount: '10.00',
          parent: '日常',
          child: '餐饮',
          note: '账户漂移',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final first = success(
      await h.importer.preflight(document, suggestion.mapping),
    );

    final account = (await h.ledger.uow.run((tx) => tx.account(accountId)))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: accountId,
          expectedRevision: Revision(account.metadata.revision),
          details: AccountDetails(
            name: '现金账户',
            currencyCode: account.details.currencyCode,
            accountType: account.details.accountType,
            nature: account.details.nature,
            iconKey: account.details.iconKey,
            colorArgb: account.details.colorArgb,
            sortOrder: account.details.sortOrder,
            isHidden: account.details.isHidden,
            includeInStatistics: account.details.includeInStatistics,
            note: account.details.note,
          ),
        ),
      ),
    );
    final renamedAttempt = await h.importer.commit(
      ImportCommitCommand(
        document: document,
        mapping: suggestion.mapping,
        expectedPlanToken: first.planToken,
        batchId: h.ledger.ids.generate().value,
      ),
    );
    expect(failure(renamedAttempt), isA<ImportPreviewStale>());
    expect(await h.ledger.count('transactions'), 1);
    expect(await h.ledger.count('import_batches'), 0);

    final second = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    success(
      await TransactionService(h.ledger.uow).create(
        CreateTransaction(
          id: h.ledger.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: accountId,
            currencyCode: 'CNY',
            amountMinor: 2000,
            categoryId: categoryId,
            occurredAt: DateTime.utc(2026, 6, 2, 4).millisecondsSinceEpoch,
            utcOffsetMinutes: 480,
            note: '并发手工交易',
          ),
        ),
      ),
    );
    final projectionAttempt = await h.importer.commit(
      ImportCommitCommand(
        document: document,
        mapping: suggestion.mapping,
        expectedPlanToken: second.planToken,
        batchId: h.ledger.ids.generate().value,
      ),
    );
    expect(failure(projectionAttempt), isA<ImportPreviewStale>());
    expect(await h.ledger.count('transactions'), 2);
    expect(await h.ledger.count('import_batches'), 0);

    final third = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: suggestion.mapping,
          expectedPlanToken: third.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(1));
    expect(await h.ledger.count('transactions'), 3);
    expect(await h.ledger.count('import_batches'), 1);
  });

  test(
    'same batch UUID is idempotent and conflicting reuse is rejected',
    () async {
      await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 1000);
      await h.createCategoryPath('日常', '餐饮');
      final document = await h.parseText(
        'idempotent.csv',
        _ezCsv([
          _ezExpenseRow(
            time: '2026-06-01 12:00:00',
            account: '现金',
            amount: '10.00',
            parent: '日常',
            child: '餐饮',
            note: '一次提交',
          ),
        ]),
      );
      final suggestion = success(await h.importer.suggestMapping(document));
      final preflight = success(
        await h.importer.preflight(document, suggestion.mapping),
      );
      final batchId = h.ledger.ids.generate().value;
      final command = ImportCommitCommand(
        document: document,
        mapping: suggestion.mapping,
        expectedPlanToken: preflight.planToken,
        batchId: batchId,
      );
      final first = success(await h.importer.commit(command));
      final second = success(await h.importer.commit(command));
      expect(first.alreadyCommitted, isFalse);
      expect(second.alreadyCommitted, isTrue);
      expect(second.createdTransactionIds, first.createdTransactionIds);
      expect(await h.ledger.count('transactions'), 2);
      expect(await h.ledger.count('import_batches'), 1);
      expect(await h.ledger.count('transaction_import_links'), 1);

      final other = await h.parseText(
        'idempotent-other.csv',
        _ezCsv([
          _ezExpenseRow(
            time: '2026-06-02 12:00:00',
            account: '现金',
            amount: '11.00',
            parent: '日常',
            child: '餐饮',
            note: '另一文件',
          ),
        ]),
      );
      final conflict = await h.importer.commit(
        ImportCommitCommand(
          document: other,
          mapping: suggestion.mapping,
          expectedPlanToken: preflight.planToken,
          batchId: batchId,
        ),
      );
      expect(failure(conflict), isA<IdempotencyConflict>());
    },
  );
}

String _ezCsv(List<List<String>> rows) => [
  ezBookkeepingCsvHeader.join(','),
  ...rows.map((row) => row.map(_csvField).join(',')),
].join('\n');

List<String> _ezExpenseRow({
  required String time,
  required String account,
  required String amount,
  required String parent,
  required String child,
  required String note,
  String tags = '',
}) => [
  time,
  '+08:00',
  'Expense',
  parent,
  child,
  account,
  'CNY',
  amount,
  '',
  '',
  '',
  '',
  tags,
  note,
];

String _csvField(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
