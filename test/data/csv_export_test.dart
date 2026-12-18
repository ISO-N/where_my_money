import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/data/export/csv_exporter.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

final class _CsvSnapshotGate extends QueryInterceptor {
  bool enabled = false;
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    if (enabled &&
        statement.startsWith('SELECT value_json FROM app_settings')) {
      enabled = false;
      entered.complete();
      await release.future;
    }
    return rows;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BackupHarness h;
  setUp(() async {
    h = BackupHarness();
    await h.initialize();
  });
  tearDown(() => h.dispose());

  test('CSV v1 has 21 columns, one row per logical transfer, opening kinds, exact amounts, optional BOM and formula guards', () async {
    final specialAccount = success(
      await h.ledger.accounts.create(
        const CreateAccountWithOpening(
          details: AccountDetails(name: '=危险账户', currencyCode: 'CNY'),
          occurredAt: 4000,
          openingAmountMinor: -12345,
          utcOffsetMinutes: 480,
        ),
      ),
    );
    await h.ledger.db.customStatement(
      'UPDATE transactions SET hide_amount = 1 WHERE id = ?',
      [h.liveTransaction],
    );
    final target = await h.emptyCsvTarget('full.csv');
    final result = await h.backup.exportCsv(target: target, includeBom: true);
    expect(result.rowCount, 6);
    expect(result.filtered, isFalse);
    expect(result.includeBom, isTrue);
    expect(result.containsHiddenAmounts, isTrue);
    final bytes = await target.readAsBytes();
    expect(bytes.take(3).toList(), [0xef, 0xbb, 0xbf]);
    final rows = _parseCsv(utf8.decode(bytes.skip(3).toList()));
    expect(rows.first, csvV1Header);
    expect(rows.first.length, 21);
    expect(rows.length, 7);

    final byId = {
      for (final row in rows.skip(1))
        row[csvV1Header.indexOf('transaction_id')]: row,
    };
    final transfer = byId.values.singleWhere(
      (row) => row[csvV1Header.indexOf('kind')] == 'transfer',
    );
    expect(transfer[csvV1Header.indexOf('amount_minor')], '50000');
    expect(transfer[csvV1Header.indexOf('amount')], '500.00');
    expect(transfer[csvV1Header.indexOf('counter_amount_minor')], '7000');
    expect(transfer[csvV1Header.indexOf('counter_amount')], '70.00');
    expect(transfer[csvV1Header.indexOf('counter_account_name')], '美元账户');
    expect(rows.skip(1).where((row) => row[2] == 'transfer'), hasLength(1));
    final hidden = byId[h.liveTransaction]!;
    expect(hidden[csvV1Header.indexOf('amount_minor')], '12345');
    expect(hidden[csvV1Header.indexOf('amount')], '123.45');

    final negativeOpening = rows.singleWhere(
      (row) =>
          row[csvV1Header.indexOf('account_id')] == specialAccount &&
          row[csvV1Header.indexOf('kind')] == 'opening',
    );
    expect(negativeOpening[csvV1Header.indexOf('amount_minor')], '-12345');
    expect(negativeOpening[csvV1Header.indexOf('amount')], '-123.45');
    expect(negativeOpening[csvV1Header.indexOf('account_name')], "'=危险账户");
    expect(negativeOpening[csvV1Header.indexOf('category_path')], isEmpty);
    expect(negativeOpening[csvV1Header.indexOf('schema_version')], '1');
  });

  test('RFC 4180 parsing round-trips Chinese commas quotes newlines and protects leading formula characters only in text columns', () async {
    final formula = success(
      await TransactionService(h.ledger.uow).create(
        CreateTransaction(
          id: h.ledger.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: h.cnyAccount,
            currencyCode: 'CNY',
            amountMinor: 777,
            categoryId: h.expenseCategory,
            occurredAt: h.ledger.clock.nowMs - 60,
            utcOffsetMinutes: 480,
            note: '  =HYPERLINK("https://example.invalid","点击")',
          ),
        ),
      ),
    );
    final target = await h.emptyCsvTarget('escape.csv');
    await h.backup.exportCsv(target: target);
    final bytes = (await target.readAsBytes()).toList();
    if (bytes.take(3).toList().join(',') == '239,187,191') {
      fail('Default CSV export unexpectedly contains a BOM.');
    }
    final rows = _parseCsv(utf8.decode(bytes));
    final byId = {
      for (final row in rows.skip(1))
        row[csvV1Header.indexOf('transaction_id')]: row,
    };
    expect(
      byId[h.liveTransaction]![csvV1Header.indexOf('note')],
      '工资, "六月"\n=SUM(1,2)',
    );
    final negative = byId.values.singleWhere(
      (row) => row[csvV1Header.indexOf('note')] == "'-负号备注",
    );
    expect(negative[csvV1Header.indexOf('note')], "'-负号备注");
    expect(
      byId[formula.id]![csvV1Header.indexOf('note')],
      "'  =HYPERLINK(\"https://example.invalid\",\"点击\")",
    );
    expect(byId[formula.id]![csvV1Header.indexOf('amount')], '7.77');
    expect(byId[formula.id]![csvV1Header.indexOf('amount_minor')], '777');
  });

  test('a unified TransactionQuery controls export scope while limit and cursor remain paging-only', () async {
    final service = TransactionService(h.ledger.uow);
    final matching = <String>[];
    for (final amount in [1500, 2500]) {
      final created = success(
        await service.create(
          CreateTransaction(
            id: h.ledger.ids.generate().value,
            details: TransactionDetails(
              kind: TransactionKind.expense,
              accountId: h.cnyAccount,
              currencyCode: 'CNY',
              amountMinor: amount,
              categoryId: h.expenseCategory,
              occurredAt: h.ledger.clock.nowMs - amount ~/ 10,
              utcOffsetMinutes: 480,
              note: '筛选匹配 $amount',
            ),
          ),
        ),
      );
      matching.add(created.id);
    }
    final query = TransactionQuery(
      timezone: 'Asia/Shanghai',
      startDate: LocalDate(2026, 6, 1),
      endDateExclusive: LocalDate(2026, 7, 1),
      kinds: {TransactionKind.expense},
      accountIds: {h.cnyAccount},
      categoryIds: {h.expenseCategory},
      amount: OriginalAmountRange(
        currencyCode: 'CNY',
        minMinor: 1000,
        maxMinor: 3000,
      ),
      noteKeyword: '筛选匹配',
      cursor: TransactionCursor(
        h.ledger.clock.nowMs + 100000,
        h.ledger.ids.generate().value,
      ),
      limit: 1,
    );
    final target = await h.emptyCsvTarget('filtered.csv');
    final result = await h.backup.exportCsv(target: target, query: query);
    expect(result.filtered, isTrue);
    expect(result.rowCount, 2);
    final rows = _parseCsv(await target.readAsString());
    final ids = [
      for (final row in rows.skip(1))
        row[csvV1Header.indexOf('transaction_id')],
    ];
    expect(ids.toSet(), matching.toSet());
    expect(
      rows
          .skip(1)
          .every((row) => row[csvV1Header.indexOf('kind')] == 'expense'),
      isTrue,
    );
  });

  test('CSV export holds one queue-backed read snapshot and excludes a later queued update', () async {
    await h.dispose();
    final gate = _CsvSnapshotGate();
    h = BackupHarness(
      database: AppDatabase(NativeDatabase.memory().interceptWith(gate)),
    );
    await h.initialize();
    final target = File('${h.workspace.path}/snapshot.csv');
    gate.enabled = true;
    final exportFuture = h.backup.exportCsv(target: target);
    await gate.entered.future.timeout(const Duration(seconds: 5));
    var changed = false;
    final updateFuture = h.ledger.uow
        .run((tx) async {
          final old = (await tx.transaction(h.liveTransaction))!;
          final details = TransactionDetails(
            kind: old.details.kind,
            accountId: old.details.accountId,
            currencyCode: old.details.currencyCode,
            amountMinor: old.details.amountMinor,
            categoryId: old.details.categoryId,
            occurredAt: old.details.occurredAt,
            utcOffsetMinutes: old.details.utcOffsetMinutes,
            note: 'CSV 并发修改',
          );
          await tx.updateTransaction(
            old,
            details,
            Revision(old.metadata.revision),
            tx.prepareMutation([old.metadata]),
          );
        })
        .then((_) => changed = true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(changed, isFalse);
    gate.release.complete();
    await exportFuture;
    await updateFuture;
    final rows = _parseCsv(await target.readAsString());
    final exported = rows.singleWhere(
      (row) => row[csvV1Header.indexOf('transaction_id')] == h.liveTransaction,
    );
    expect(exported[csvV1Header.indexOf('note')], '工资, "六月"\n=SUM(1,2)');
    final current = await h.ledger.uow.run(
      (tx) => tx.transaction(h.liveTransaction),
    );
    expect(current!.details.note, 'CSV 并发修改');
  });

  test('CSV is rejected as a full backup and validation never touches the target database', () async {
    final csv = await h.emptyCsvTarget('not-backup.csv');
    await h.backup.exportCsv(target: csv);
    final target = LedgerHarness();
    addTearDown(target.close);
    await expectLater(
      BackupService(
        target.uow,
        createTempDirectory: () => h.workspace.createTemp('csv-validate-'),
      ).validateBackup(csv),
      throwsA(isA<BackupIncompatible>()),
    );
    expect(await target.bootstrap.isEmpty(), isTrue);
  });

  test('CSV destination failure deletes the private temporary file and produces no success result', () async {
    final failing = BackupService(
      h.ledger.uow,
      createTempDirectory: () => h.workspace.createTemp('csv-fail-'),
      destinationWriter: (_, _) async {
        throw const StorageFailure('Simulated CSV destination failure.');
      },
    );
    final target = File('${h.workspace.path}/failed.csv');
    await expectLater(
      failing.exportCsv(target: target),
      throwsA(isA<StorageFailure>()),
    );
    expect(await target.exists(), isFalse);
    expect(
      await h.workspace
          .list()
          .where((entry) => entry.path.contains('csv-fail-'))
          .toList(),
      isEmpty,
    );
  });

  test(
    'an empty filtered set still writes the 21-column UTF-8 header only',
    () async {
      final target = await h.emptyCsvTarget('header.csv');
      final result = await h.backup.exportCsv(
        target: target,
        query: TransactionQuery(matchNone: true),
      );
      expect(result.rowCount, 0);
      final rows = _parseCsv(await target.readAsString());
      expect(rows, [csvV1Header]);
    },
  );
}

List<List<String>> _parseCsv(String input) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var index = 0;
  while (index < input.length) {
    final char = input[index];
    if (quoted) {
      if (char == '"') {
        if (index + 1 < input.length && input[index + 1] == '"') {
          field.write('"');
          index += 2;
          continue;
        }
        quoted = false;
      } else {
        field.write(char);
      }
      index++;
      continue;
    }
    if (char == '"') {
      quoted = true;
      index++;
    } else if (char == ',') {
      row.add(field.toString());
      field.clear();
      index++;
    } else if (char == '\r' &&
        index + 1 < input.length &&
        input[index + 1] == '\n') {
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
      index += 2;
    } else {
      field.write(char);
      index++;
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  expect(quoted, isFalse);
  return rows;
}
