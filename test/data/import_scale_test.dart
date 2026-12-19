import 'dart:io';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/balance_audit.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/ports/ledger_audit_reader.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';

import '../support/import_harness.dart';
import '../support/ledger_harness.dart';

const _bankName = '招商银行(1234)';
const _walletName = '微信零钱';
const _timezoneText = '+08:00';
const _scaleTagNames = [
  '日常',
  '标签A',
  '标签B',
  '标签C',
  '收入',
  '转账',
  '退款',
  '核对',
  '手续费',
];
const _scaleHeader = [
  'Time',
  'Timezone',
  'Type',
  'Category',
  'Sub Category',
  'Account',
  'Account Currency',
  'Amount',
  'Account2',
  'Account2 Currency',
  'Account2 Amount',
  'Geographic Location',
  'Tags',
  'Description',
];

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late ImportHarness h;

  setUp(() async {
    h = ImportHarness();
    await h.initialize();
  });

  tearDown(() => h.dispose());

  test('2,000-row mixed pipeline parses, preflights, commits and streams a clean audit', () async {
    await _runFullImport(h, rowCount: 2000);
  });

  test('10,000-row mixed pipeline completes under the hard limit and streams a clean audit', () async {
    await _runFullImport(h, rowCount: 10000);
  });

  test(
    '10,001 logical transactions are rejected during parse before any write',
    () async {
      final seed = await _seedScaleLedger(h);
      final sample = _buildScaleSample(rows: 10001, seed: seed);
      final filePath = await h.writeText('scale-over-limit.csv', sample.text);
      final rejected = await h.importer.parseFile(
        privateFilePath: filePath,
        displayName: 'scale-over-limit.csv',
      );
      final error = failure(rejected);
      expect(error, isA<ImportLimitExceeded>());
      expect(error.field, 'logicalRows');
      expect(await h.ledger.count('transactions'), 2);
      expect(await h.ledger.count('import_batches'), 0);
    },
  );

  test('10,000-row commit fails at row 8,000 and rolls back facts, tags, links, batch and projections', () async {
    final seed = await _seedScaleLedger(h);
    final sample = _buildScaleSample(rows: 10000, seed: seed);
    final filePath = await h.writeText('scale-rollback.csv', sample.text);
    final document = success(
      await h.importer.parseFile(
        privateFilePath: filePath,
        displayName: 'scale-rollback.csv',
      ),
    );
    final mapping = success(await h.importer.suggestMapping(document)).mapping
        .copyWith(timezoneConfirmed: true);
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.canCommit, isTrue);

    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_scale_8000 BEFORE INSERT ON transactions "
      "WHEN NEW.note = 'mix-8000' "
      "BEGIN SELECT RAISE(ABORT, 'injected scale failure at 8000'); END",
    );
    final failed = await h.importer.commit(
      ImportCommitCommand(
        document: document,
        mapping: mapping,
        expectedPlanToken: report.planToken,
        batchId: h.ledger.ids.generate().value,
      ),
    );
    final error = failure(failed);
    expect(error, isA<StorageFailure>());
    expect(error.cause?.toString(), contains('injected scale failure at 8000'));
    await h.ledger.db.customStatement('DROP TRIGGER temp.fail_scale_8000');

    expect(await h.ledger.count('accounts'), 2);
    expect(await h.ledger.count('tags'), _scaleTagNames.length);
    expect(await h.ledger.count('transactions'), 2);
    expect(await h.ledger.count('transaction_tags'), 0);
    expect(await h.ledger.count('transaction_import_links'), 0);
    expect(await h.ledger.count('import_batches'), 0);
    await _expectBaselineProjections(h, seed);
    expect((await _streamingAudit(h)).isClean, isTrue);

    await h.ledger.createTag('故障后仍可写入');
    expect(await h.ledger.count('tags'), _scaleTagNames.length + 1);
    expect((await _streamingAudit(h)).isClean, isTrue);
  });

  test('10,000-row batch UUID replay is idempotent and whole-batch revert restores zero balances', () async {
    final seed = await _seedScaleLedger(
      h,
      bankOpeningMinor: 0,
      walletOpeningMinor: 0,
    );
    final sample = _buildScaleSample(rows: 10000, seed: seed);
    final filePath = await h.writeText('scale-revert.csv', sample.text);
    final document = success(
      await h.importer.parseFile(
        privateFilePath: filePath,
        displayName: 'scale-revert.csv',
      ),
    );
    final mapping = success(await h.importer.suggestMapping(document)).mapping
        .copyWith(timezoneConfirmed: true);
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.canCommit, isTrue);
    final batchId = h.ledger.ids.generate().value;
    final command = ImportCommitCommand(
      document: document,
      mapping: mapping,
      expectedPlanToken: report.planToken,
      batchId: batchId,
    );
    final committed = success(await h.importer.commit(command));
    expect(committed.alreadyCommitted, isFalse);
    expect(committed.createdTransactionIds, hasLength(10000));
    expect(committed.batch.createdTransactionCount, 10000);
    await _expectCommittedScaleLedger(
      h,
      sample: sample,
      expectedTransactions: 10002,
      verifyAudit: false,
    );

    final replay = success(await h.importer.commit(command));
    expect(replay.alreadyCommitted, isTrue);
    expect(replay.batch.id, batchId);
    expect(
      replay.createdTransactionIds.toSet(),
      committed.createdTransactionIds.toSet(),
    );
    await _expectCommittedScaleLedger(
      h,
      sample: sample,
      expectedTransactions: 10002,
      verifyAudit: false,
    );

    final previewWatch = Stopwatch()..start();
    final preview = success(await h.importer.previewRevert(batchId));
    previewWatch.stop();
    expect(preview.canRevert, isTrue);
    expect(preview.expectedTransactionRevisions, hasLength(10000));

    final revertWatch = Stopwatch()..start();
    final reverted = success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: batchId,
          expectedBatchRevision: preview.batch.metadata.revision,
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      ),
    );
    revertWatch.stop();
    expect(reverted.batch.status, ImportBatchStatus.reverted);
    expect(reverted.revertedTransactionIds, hasLength(10000));
    expect(reverted.removedLinkCount, 10000);
    expect(reverted.alreadyReverted, isFalse);

    expect(await h.ledger.count('transactions'), 10002);
    expect(await _liveCount(h, 'transactions'), 2);
    expect(await _liveCount(h, 'transaction_import_links'), 0);
    expect(await _liveCount(h, 'transaction_tags'), 0);
    expect(await h.ledger.count('transaction_import_links'), 10000);
    expect(await h.ledger.count('transaction_tags'), sample.tagLinks);
    expect(await h.ledger.count('import_batches'), 1);
    final batch = (await h.ledger.uow.run((tx) => tx.importBatch(batchId)))!;
    expect(batch.status, ImportBatchStatus.reverted);
    expect(batch.metadata.deletedAt, isNull);
    await _expectBaselineProjections(h, seed);

    final auditWatch = Stopwatch()..start();
    final audit = await _streamingAudit(h);
    auditWatch.stop();
    expect(audit.isClean, isTrue);
    // ignore: avoid_print
    print(
      'P1-5C_REVERT rows=10000 '
      'previewMs=${_milliseconds(previewWatch)} '
      'revertMs=${_milliseconds(revertWatch)} '
      'auditMs=${_milliseconds(auditWatch)}',
    );
  });
}

Future<void> _runFullImport(ImportHarness h, {required int rowCount}) async {
  final seed = await _seedScaleLedger(h);
  final sample = _buildScaleSample(rows: rowCount, seed: seed);
  final fileName = 'scale-$rowCount.csv';
  final filePath = await h.writeText(fileName, sample.text);
  final rssBeforeParse = ProcessInfo.currentRss;

  final parseWatch = Stopwatch()..start();
  final document = success(
    await h.importer.parseFile(
      privateFilePath: filePath,
      displayName: fileName,
    ),
  );
  parseWatch.stop();
  expect(document.rows, hasLength(rowCount));

  final suggestWatch = Stopwatch()..start();
  final suggestion = success(await h.importer.suggestMapping(document));
  suggestWatch.stop();
  final mapping = suggestion.mapping.copyWith(timezoneConfirmed: true);

  final preflightWatch = Stopwatch()..start();
  final report = success(await h.importer.preflight(document, mapping));
  preflightWatch.stop();
  expect(
    report.canCommit,
    isTrue,
    reason: report.rows
        .where((row) => row.action != ImportRowAction.readyCreate)
        .take(3)
        .map((row) => '${row.rowKey}:${row.action}:${row.issues}')
        .join('; '),
  );
  expect(report.summary.sourceRows, rowCount);
  expect(report.summary.readyCreate, rowCount);
  expect(report.summary.logicalEffects, rowCount);
  expect(report.summary.blocked, 0);
  expect(report.summary.needsDecision, 0);
  expect(report.summary.excluded, 0);
  expect(report.summary.definiteDuplicates, 0);

  final batchId = h.ledger.ids.generate().value;
  final commitWatch = Stopwatch()..start();
  final committed = success(
    await h.importer.commit(
      ImportCommitCommand(
        document: document,
        mapping: mapping,
        expectedPlanToken: report.planToken,
        batchId: batchId,
      ),
    ),
  );
  commitWatch.stop();
  expect(committed.alreadyCommitted, isFalse);
  expect(committed.createdTransactionIds, hasLength(rowCount));
  expect(committed.linkedTransactionIds, isEmpty);
  expect(committed.batch.createdTransactionCount, rowCount);
  expect(committed.batch.emittedTransactionCount, rowCount);

  final rssBeforeAudit = ProcessInfo.currentRss;
  final auditWatch = Stopwatch()..start();
  final readerBox = <_CountingAuditReader>[];
  final audit = await h.ledger.uow.run((tx) async {
    final reader = _CountingAuditReader(tx);
    readerBox.add(reader);
    return auditLedger(reader, pageSize: ledgerAuditPageSize);
  });
  auditWatch.stop();
  final auditReader = readerBox.single;
  final rssAfterAudit = ProcessInfo.currentRss;
  expect(audit.isClean, isTrue);
  final expectedPages =
      3 + 2 * ((rowCount + 2 + ledgerAuditPageSize - 1) ~/ ledgerAuditPageSize);
  expect(auditReader.pages, expectedPages);
  expect(auditReader.maxRowsPerPage, lessThanOrEqualTo(ledgerAuditPageSize));
  expect(auditReader.totalTransactionRowsRead, 2 * (rowCount + 2));

  await _expectCommittedScaleLedger(
    h,
    sample: sample,
    expectedTransactions: rowCount + 2,
    verifyAudit: false,
  );
  // ignore: avoid_print
  print(
    'P1-5C_SCALE rows=$rowCount '
    'parseMs=${_milliseconds(parseWatch)} '
    'suggestMs=${_milliseconds(suggestWatch)} '
    'preflightMs=${_milliseconds(preflightWatch)} '
    'commitMs=${_milliseconds(commitWatch)} '
    'auditMs=${_milliseconds(auditWatch)} '
    'auditPages=${auditReader.pages} '
    'maxRowsPerPage=${auditReader.maxRowsPerPage} '
    'txRowsRead=${auditReader.totalTransactionRowsRead} '
    'rssBeforeParseMb=${_megabytes(rssBeforeParse)} '
    'rssBeforeAuditMb=${_megabytes(rssBeforeAudit)} '
    'rssAfterAuditMb=${_megabytes(rssAfterAudit)}',
  );
}

Future<_ScaleSeed> _seedScaleLedger(
  ImportHarness h, {
  int bankOpeningMinor = 10000000,
  int walletOpeningMinor = 5000000,
}) async {
  final bankId = await h.ledger.createAccount(
    name: _bankName,
    currency: 'CNY',
    amount: bankOpeningMinor,
    openingTime: 1000,
  );
  final walletId = await h.ledger.createAccount(
    name: _walletName,
    currency: 'CNY',
    amount: walletOpeningMinor,
    openingTime: 1000,
  );
  final daily = await h.ledger.createCategory('日常');
  await h.ledger.createCategory('餐饮', parent: daily);
  await h.ledger.createCategory('购物', parent: daily);
  await h.ledger.createCategory('退款', parent: daily);
  final fee = await h.ledger.createCategory('手续费');
  final feeService = await h.ledger.createCategory('服务费', parent: fee);
  final income = await h.ledger.createCategory('收入', kind: CategoryKind.income);
  await h.ledger.createCategory(
    '工资',
    kind: CategoryKind.income,
    parent: income,
  );
  await h.ledger.createCategory(
    '奖金',
    kind: CategoryKind.income,
    parent: income,
  );
  final transfer = await h.ledger.createCategory(
    '转账',
    kind: CategoryKind.transfer,
  );
  await h.ledger.createCategory(
    '内部转账',
    kind: CategoryKind.transfer,
    parent: transfer,
  );
  for (final name in _scaleTagNames) {
    await h.ledger.createTag(name);
  }
  return _ScaleSeed(
    bankId: bankId,
    walletId: walletId,
    bankOpeningMinor: bankOpeningMinor,
    walletOpeningMinor: walletOpeningMinor,
    feeCategoryId: feeService,
  );
}

_ScaleSample _buildScaleSample({required int rows, required _ScaleSeed seed}) {
  final lines = <String>[_csvRow(_scaleHeader)];
  var bank = BigInt.from(seed.bankOpeningMinor);
  var wallet = BigInt.from(seed.walletOpeningMinor);
  var incomeCount = 0;
  var expenseCount = 0;
  var transferCount = 0;
  var refundCount = 0;
  var feeCount = 0;
  var tagLinks = 0;

  for (var index = 1; index <= rows; index++) {
    final slot = (index - 1) % 20;
    final amountMinor = 100 + ((index * 37) % 9900);
    var signedMinor = amountMinor;
    late String type;
    late String category;
    late String subCategory;
    late String account;
    var counterAccount = '';
    var counterCurrency = '';
    var counterAmount = '';
    late String tags;

    if (slot <= 7 || slot == 19) {
      type = 'Expense';
      category = '日常';
      subCategory = slot == 19
          ? '购物'
          : index.isEven
          ? '餐饮'
          : '购物';
      final useBank = slot == 19 || index.isEven;
      account = useBank ? _bankName : _walletName;
      tags = slot == 19 ? '日常;标签C' : '日常;标签A';
      expenseCount++;
      tagLinks += 2;
      if (useBank) {
        bank -= BigInt.from(signedMinor);
      } else {
        wallet -= BigInt.from(signedMinor);
      }
    } else if (slot <= 11) {
      type = 'Income';
      category = '收入';
      subCategory = slot.isEven ? '工资' : '奖金';
      account = _bankName;
      tags = '收入;标签B';
      incomeCount++;
      tagLinks += 2;
      bank += BigInt.from(signedMinor);
    } else if (slot <= 14) {
      type = 'Transfer';
      category = '转账';
      subCategory = '内部转账';
      final bankToWallet = slot != 14;
      account = bankToWallet ? _bankName : _walletName;
      counterAccount = bankToWallet ? _walletName : _bankName;
      counterCurrency = 'CNY';
      counterAmount = _formatMinor(amountMinor);
      tags = '转账';
      transferCount++;
      tagLinks++;
      if (bankToWallet) {
        bank -= BigInt.from(signedMinor);
        wallet += BigInt.from(signedMinor);
      } else {
        wallet -= BigInt.from(signedMinor);
        bank += BigInt.from(signedMinor);
      }
    } else if (slot <= 16) {
      type = 'Expense';
      category = '日常';
      subCategory = '退款';
      final useBank = slot == 15;
      account = useBank ? _bankName : _walletName;
      signedMinor = -amountMinor;
      tags = '退款;核对';
      refundCount++;
      tagLinks += 2;
      if (useBank) {
        bank -= BigInt.from(signedMinor);
      } else {
        wallet -= BigInt.from(signedMinor);
      }
    } else {
      type = 'Expense';
      category = '手续费';
      subCategory = '服务费';
      account = _bankName;
      tags = '手续费';
      feeCount++;
      tagLinks++;
      bank -= BigInt.from(signedMinor);
    }

    lines.add(
      _csvRow([
        _wallTime(index),
        _timezoneText,
        type,
        category,
        subCategory,
        account,
        'CNY',
        _formatMinor(signedMinor),
        counterAccount,
        counterCurrency,
        counterAmount,
        '',
        tags,
        'mix-$index',
      ]),
    );
  }

  return _ScaleSample(
    text: '${lines.join('\r\n')}\r\n',
    expectedBalances: {seed.bankId: bank, seed.walletId: wallet},
    incomeCount: incomeCount,
    expenseCount: expenseCount,
    transferCount: transferCount,
    refundCount: refundCount,
    feeCount: feeCount,
    tagLinks: tagLinks,
    feeCategoryId: seed.feeCategoryId,
  );
}

Future<void> _expectCommittedScaleLedger(
  ImportHarness h, {
  required _ScaleSample sample,
  required int expectedTransactions,
  bool verifyAudit = true,
}) async {
  expect(await h.ledger.count('transactions'), expectedTransactions);
  expect(
    await h.ledger.count('transaction_import_links'),
    expectedTransactions - 2,
  );
  expect(await h.ledger.count('transaction_tags'), sample.tagLinks);
  expect(await h.ledger.count('import_batches'), 1);
  expect(await _kindCount(h, 'income'), sample.incomeCount);
  expect(await _kindCount(h, 'transfer'), sample.transferCount);
  final expectedExpense =
      sample.expenseCount + sample.refundCount + sample.feeCount;
  expect(await _kindCount(h, 'expense'), expectedExpense);
  final liveExpense = await _kindCount(h, 'expense', liveOnly: true);
  expect(liveExpense, expectedExpense);
  expect(await _negativeExpenseCount(h), sample.refundCount);
  expect(await _feeCount(h, sample.feeCategoryId), sample.feeCount);
  final projections = await h.ledger.uow.run(
    (tx) async => {
      for (final entry in sample.expectedBalances.entries)
        entry.key: BigInt.from((await tx.projection(entry.key))!.balanceMinor),
    },
  );
  expect(projections, sample.expectedBalances);
  if (verifyAudit) {
    expect((await _streamingAudit(h)).isClean, isTrue);
  }
}

Future<void> _expectBaselineProjections(
  ImportHarness h,
  _ScaleSeed seed,
) async {
  final bank = await h.ledger.uow.run(
    (tx) async => (await tx.projection(seed.bankId))!.balanceMinor,
  );
  final wallet = await h.ledger.uow.run(
    (tx) async => (await tx.projection(seed.walletId))!.balanceMinor,
  );
  expect(bank, seed.bankOpeningMinor);
  expect(wallet, seed.walletOpeningMinor);
}

Future<BalanceAudit> _streamingAudit(ImportHarness h) =>
    h.ledger.uow.run((tx) => auditLedger(tx, pageSize: ledgerAuditPageSize));

Future<int> _liveCount(ImportHarness h, String table) async {
  final row = await h.ledger.db
      .customSelect('SELECT COUNT(*) AS n FROM $table WHERE deleted_at IS NULL')
      .getSingle();
  return row.read<int>('n');
}

Future<int> _kindCount(
  ImportHarness h,
  String kind, {
  bool liveOnly = true,
}) async {
  final row = await h.ledger.db
      .customSelect(
        'SELECT COUNT(*) AS n FROM transactions '
        "${liveOnly ? 'WHERE deleted_at IS NULL AND ' : 'WHERE '}kind = ?",
        variables: [Variable(kind)],
      )
      .getSingle();
  return row.read<int>('n');
}

Future<int> _negativeExpenseCount(ImportHarness h) async {
  final row = await h.ledger.db
      .customSelect(
        'SELECT COUNT(*) AS n FROM transactions '
        "WHERE deleted_at IS NULL AND kind = 'expense' AND amount_minor < 0",
      )
      .getSingle();
  return row.read<int>('n');
}

Future<int> _feeCount(ImportHarness h, String feeCategoryId) async {
  final row = await h.ledger.db
      .customSelect(
        'SELECT COUNT(*) AS n FROM transactions '
        "WHERE deleted_at IS NULL AND kind = 'expense' AND category_id = ?",
        variables: [Variable(feeCategoryId)],
      )
      .getSingle();
  return row.read<int>('n');
}

String _wallTime(int secondOffset) {
  final value = DateTime.utc(2026, 1, 1).add(Duration(seconds: secondOffset));
  String two(int part) => part.toString().padLeft(2, '0');
  return '${value.year.toString().padLeft(4, '0')}-'
      '${two(value.month)}-${two(value.day)} '
      '${two(value.hour)}:${two(value.minute)}:${two(value.second)}';
}

String _formatMinor(int minor) {
  final absolute = minor.abs();
  final units = absolute ~/ 100;
  final cents = (absolute % 100).toString().padLeft(2, '0');
  return '${minor < 0 ? '-' : ''}$units.$cents';
}

String _csvRow(Iterable<String> cells) => cells.map(_csvCell).join(',');

String _csvCell(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _milliseconds(Stopwatch watch) =>
    (watch.elapsedMicroseconds / 1000).toStringAsFixed(1);

String _megabytes(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

final class _ScaleSeed {
  const _ScaleSeed({
    required this.bankId,
    required this.walletId,
    required this.bankOpeningMinor,
    required this.walletOpeningMinor,
    required this.feeCategoryId,
  });

  final String bankId;
  final String walletId;
  final int bankOpeningMinor;
  final int walletOpeningMinor;
  final String feeCategoryId;
}

final class _ScaleSample {
  const _ScaleSample({
    required this.text,
    required this.expectedBalances,
    required this.incomeCount,
    required this.expenseCount,
    required this.transferCount,
    required this.refundCount,
    required this.feeCount,
    required this.tagLinks,
    required this.feeCategoryId,
  });

  final String text;
  final Map<String, BigInt> expectedBalances;
  final int incomeCount;
  final int expenseCount;
  final int transferCount;
  final int refundCount;
  final int feeCount;
  final int tagLinks;
  final String feeCategoryId;
}

final class _CountingAuditReader implements LedgerAuditPageReader {
  _CountingAuditReader(this.delegate);

  final LedgerAuditPageReader delegate;
  int pages = 0;
  int maxRowsPerPage = 0;
  int totalTransactionRowsRead = 0;

  @override
  Future<List<AuditIssue>> auditIntegrityIssues() =>
      delegate.auditIntegrityIssues();

  @override
  Future<LedgerAuditPage> auditPage(
    LedgerAuditCursor cursor, {
    required int limit,
  }) async {
    final page = await delegate.auditPage(cursor, limit: limit);
    pages++;
    final totalRows =
        page.accounts.length +
        page.categories.length +
        page.tags.length +
        page.transactions.length +
        page.projections.length;
    if (totalRows > maxRowsPerPage) maxRowsPerPage = totalRows;
    totalTransactionRowsRead += page.transactions.length;
    return page;
  }
}
