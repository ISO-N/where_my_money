import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/local/dao/ledger_dao.dart';
import 'package:where_my_money/domain/entities/balance_audit.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/ports/ledger_audit_reader.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  late AccountingHarness h;

  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
  });

  tearDown(() => h.ledger.close());

  test('streaming audit matches snapshot audit for transfers, openings, refunds, tombstones and corrupt projections', () async {
    final transfer = success(
      await h.service.create(
        h.command(h.details(kind: TransactionKind.transfer, time: 30000)),
      ),
    );
    final refund = success(
      await h.service.create(
        h.command(
          h.details(
            kind: TransactionKind.expense,
            amount: -500,
            time: 40000,
            note: '购买退款',
          ),
        ),
      ),
    );
    final deleted = success(
      await h.service.create(
        h.command(
          h.details(kind: TransactionKind.income, amount: 800, time: 50000),
        ),
      ),
    );
    success(await h.service.delete(deleted.id, Revision(1)));
    expect(transfer.id, isNotEmpty);
    expect(refund.id, isNotEmpty);

    await h.ledger.db.customStatement(
      'UPDATE account_balance_projections SET balance_minor = balance_minor + 17 WHERE account_id = ?',
      [h.accounts[0]],
    );
    await h.ledger.db.customStatement(
      'DELETE FROM account_balance_projections WHERE account_id = ?',
      [h.accounts[2]],
    );

    final snapshot = await h.ledger.uow.run((tx) => tx.auditSnapshot());
    final legacy = auditSnapshot(snapshot);
    final streamed = await auditLedger(LedgerDao(h.ledger.db), pageSize: 1);
    final inTransaction = await h.audit.auditAll();
    final smallPages = await auditLedger(LedgerDao(h.ledger.db), pageSize: 2);

    expect(_issueKeys(smallPages), _issueKeys(legacy));
    expect(_issueKeys(streamed), _issueKeys(legacy));
    expect(_issueKeys(inTransaction), _issueKeys(legacy));
    expect(_accountRows(smallPages), _accountRows(legacy));
    expect(
      _issueCodes(legacy),
      containsAll(['balance_mismatch', 'missing_projection']),
    );
    expect(_issueCodes(legacy), isNot(contains('invalid_fact')));
  });

  test('audit pages use stable primary-key cursors and never exceed the requested bound', () async {
    for (var index = 0; index < 9; index++) {
      success(
        await h.service.create(
          h.command(
            h.details(
              kind: index.isEven
                  ? TransactionKind.expense
                  : TransactionKind.income,
              amount: 100 + index,
              time: 30000 + index,
            ),
          ),
        ),
      );
    }
    final dao = LedgerDao(h.ledger.db);
    final cursor = const LedgerAuditCursor(
      accountsDone: true,
      categoriesDone: true,
      tagsDone: true,
      projectionsDone: true,
    );
    final pageSizes = <int>[];
    final ids = <String>[];
    var current = cursor;
    while (true) {
      final page = await dao.auditPage(current, limit: 2);
      pageSizes.add(page.transactions.length);
      ids.addAll(page.transactions.map((row) => row.id));
      final next = page.next;
      if (next == null) break;
      expect(next.transactionAfterId, isNotNull);
      current = next;
    }
    expect(pageSizes, everyElement(lessThanOrEqualTo(2)));
    expect(pageSizes.fold<int>(0, (sum, value) => sum + value), 13);
    expect(ids, ids.toSet().toList()..sort());
    expect(ids, hasLength(13));

    final first = await dao.auditPage(LedgerAuditCursor.start, limit: 3);
    expect(first.accounts.length, lessThanOrEqualTo(3));
    expect(first.categories.length, lessThanOrEqualTo(3));
    expect(first.transactions.length, lessThanOrEqualTo(3));
    expect(first.projections.length, lessThanOrEqualTo(3));
  });

  test('unreadable transaction rows report exactly one issue in streaming and snapshot audits', () async {
    final created = success(
      await h.service.create(
        h.command(
          h.details(kind: TransactionKind.expense, amount: 123, time: 30000),
        ),
      ),
    );
    await h.ledger.db.customStatement('PRAGMA ignore_check_constraints = ON');
    await h.ledger.db.customStatement(
      "UPDATE transactions SET kind = 'corrupt' WHERE id = ?",
      [created.id],
    );
    await h.ledger.db.customStatement('PRAGMA ignore_check_constraints = OFF');

    final snapshot = await h.ledger.uow.run((tx) => tx.auditSnapshot());
    final legacy = auditSnapshot(snapshot);
    final streamed = await auditLedger(LedgerDao(h.ledger.db), pageSize: 1);

    expect(_issueKeys(streamed), _issueKeys(legacy));
    expect(
      _issueKeys(streamed)
          .where((issue) => issue.startsWith('unreadable_row|'))
          .length,
      1,
    );
  });
}

List<String> _issueKeys(BalanceAudit audit) => [
  for (final issue in audit.issues)
    [
      issue.code,
      issue.message,
      issue.accountId ?? '',
      issue.transactionId ?? '',
      issue.repairable,
    ].join('|'),
]..sort();

List<String> _issueCodes(BalanceAudit audit) =>
    [for (final issue in audit.issues) issue.code]..sort();

List<String> _accountRows(BalanceAudit audit) => [
  for (final row in audit.accounts)
    '${row.accountId}|${row.currencyCode}|${row.expected}|${row.actual}',
]..sort();
