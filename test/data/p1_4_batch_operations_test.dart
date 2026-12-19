import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/template.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';
import 'package:where_my_money/domain/value_objects/tag_commands.dart';
import 'package:where_my_money/domain/value_objects/template_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_batch_commands.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

Map<String, Revision> _revisions(Iterable<LogicalTransaction> rows) => {
  for (final row in rows) row.id: Revision(row.metadata.revision),
};

void main() {
  late AccountingHarness h;
  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());

  test(
    'batch category update handles income expense and transfer categories',
    () async {
      final newExpenseRoot = await h.ledger.createCategory(
        '新支出',
        kind: CategoryKind.expense,
      );
      final newExpense = await h.ledger.createCategory(
        '批量支出',
        kind: CategoryKind.expense,
        parent: newExpenseRoot,
      );
      final newTransferRoot = await h.ledger.createCategory(
        '新转账',
        kind: CategoryKind.transfer,
      );
      final newTransfer = await h.ledger.createCategory(
        '批量转账',
        kind: CategoryKind.transfer,
        parent: newTransferRoot,
      );
      final expenses = <LogicalTransaction>[];
      for (var i = 0; i < 2; i++) {
        final command = h.command(
          h.details(kind: TransactionKind.expense, amount: 100 + i),
        );
        success(await h.service.create(command));
        expenses.add(await h.read(command.id));
      }
      final transfers = <LogicalTransaction>[];
      for (var i = 0; i < 2; i++) {
        final command = h.command(
          h.details(
            kind: TransactionKind.transfer,
            source: 0,
            target: 2,
            amount: 500 + i,
            counterAmount: 500 + i,
          ),
        );
        success(await h.service.create(command));
        transfers.add(await h.read(command.id));
      }
      final expenseResult = success(
        await h.service.batchUpdateCategory(
          BatchUpdateTransactionsCategory(
            expectedRevisions: _revisions(expenses),
            categoryId: newExpense,
          ),
        ),
      );
      expect(expenseResult.changedTransactionCount, 2);
      final transferResult = success(
        await h.service.batchUpdateCategory(
          BatchUpdateTransactionsCategory(
            expectedRevisions: _revisions(transfers),
            categoryId: newTransfer,
          ),
        ),
      );
      expect(transferResult.changedTransactionCount, 2);
      for (final row in expenses) {
        final updated = await h.read(row.id);
        expect(updated.details.categoryId, newExpense);
        expect(updated.metadata.revision, 2);
        expect(updated.creationHash, row.creationHash);
        expect(updated.metadata.updatedAt, greaterThan(row.metadata.updatedAt));
      }
      for (final row in transfers) {
        final updated = await h.read(row.id);
        expect(updated.details.categoryId, newTransfer);
        expect(updated.metadata.revision, 2);
      }
      await h.expectReferenceBalances();
    },
  );

  test(
    'batch add remove tags are idempotent and hidden tag additions are blocked',
    () async {
      final visible = await h.ledger.createTag('可见');
      final hidden = await h.ledger.createTag('隐藏');
      final first = h.command(h.details(note: '一'), tagIds: {hidden});
      final second = h.command(h.details(note: '二'));
      success(await h.service.create(first));
      success(await h.service.create(second));
      final rows = [await h.read(first.id), await h.read(second.id)];
      final tag = (await h.ledger.tagReads.get(hidden))!;
      success(
        await h.ledger.tags.setHidden(
          SetTagHidden(
            id: hidden,
            expectedRevision: Revision(tag.metadata.revision),
            hidden: true,
          ),
        ),
      );

      final blocked = failure(
        await h.service.batchAddTags(
          BatchAddTransactionsTags(
            expectedRevisions: _revisions(rows),
            tagIds: {visible, hidden},
          ),
        ),
      );
      expect(blocked, isA<ValidationFailure>());
      expect(blocked.field, 'tag');
      expect(await h.ledger.uow.run((tx) => tx.transactionTagIds(first.id)), [
        hidden,
      ]);

      final added = success(
        await h.service.batchAddTags(
          BatchAddTransactionsTags(
            expectedRevisions: _revisions(rows),
            tagIds: {visible},
          ),
        ),
      );
      expect(added.changedTransactionCount, 2);
      expect(added.changedRelationCount, 2);
      final afterAdd = [await h.read(first.id), await h.read(second.id)];
      expect(afterAdd.map((row) => row.metadata.revision), [2, 2]);
      final repeated = success(
        await h.service.batchAddTags(
          BatchAddTransactionsTags(
            expectedRevisions: _revisions(afterAdd),
            tagIds: {visible},
          ),
        ),
      );
      expect(repeated.changedTransactionCount, 0);
      expect(repeated.changedRelationCount, 0);
      expect((await h.read(first.id)).metadata.revision, 2);

      final removed = success(
        await h.service.batchRemoveTags(
          BatchRemoveTransactionsTags(
            expectedRevisions: _revisions(afterAdd),
            tagIds: {hidden, visible},
          ),
        ),
      );
      expect(removed.changedTransactionCount, 2);
      expect(removed.changedRelationCount, 3);
      expect(
        await h.ledger.uow.run((tx) => tx.transactionTagIds(first.id)),
        isEmpty,
      );
      expect(
        await h.ledger.uow.run((tx) => tx.transactionTagIds(second.id)),
        isEmpty,
      );
      final afterRemove = [await h.read(first.id), await h.read(second.id)];
      final noOp = success(
        await h.service.batchRemoveTags(
          BatchRemoveTransactionsTags(
            expectedRevisions: _revisions(afterRemove),
            tagIds: {hidden, visible},
          ),
        ),
      );
      expect(noOp.changedTransactionCount, 0);
      expect(noOp.changedRelationCount, 0);
      await h.expectReferenceBalances();
    },
  );

  test('batch delete reverses transfer counterpart cancels occurrence and cleans relations', () async {
    h.ledger.clock.nowMs = DateTime.utc(2026, 6, 15, 12).millisecondsSinceEpoch;
    await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai');
    final tagId = await h.ledger.createTag('待清理');
    final transfer = h.command(
      h.details(
        kind: TransactionKind.transfer,
        source: 0,
        target: 2,
        amount: 1000,
        counterAmount: 1000,
        time: 1700000000000,
      ),
      tagIds: {tagId},
    );
    success(await h.service.create(transfer));
    expect(await h.balances(), [99000, 20000, 1000, 0]);

    final calendar = LedgerCalendar('Asia/Shanghai');
    final rule = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 9,
      minute: 0,
      startDate: LocalDate(2026, 6, 15),
    );
    success(
      await h.ledger.templateService.create(
        CreateTemplate(
          TemplateDetails(
            name: '批量删除计划',
            templateKind: TemplateKind.scheduled,
            transactionKind: TransactionKind.expense,
            accountId: h.accounts[0],
            currencyCode: 'CNY',
            amountMinor: 2500,
            categoryId: h.categories[TransactionKind.expense]!,
            scheduleEnabled: true,
            scheduleRule: rule,
            scheduleTimezone: 'Asia/Shanghai',
            startsAt: calendar.startOfDate(rule.startDate),
          ),
        ),
      ),
    );
    final scan = success(await h.ledger.scheduleService.scanDue());
    expect(scan.applied, 1);
    final occurrence = (await h.ledger.uow.run((tx) => tx.occurrences()))
        .single;
    final scheduled = (await h.ledger.uow.run(
      (tx) => tx.transactionByOccurrence(occurrence.id),
    ))!;
    expect(scheduled.metadata.revision, 1);

    final result = success(
      await h.service.batchDelete(
        BatchDeleteTransactions(
          expectedRevisions: _revisions([await h.read(transfer.id), scheduled]),
        ),
      ),
    );
    expect(result.changedTransactionCount, 2);
    expect(result.changedRelationCount, 1);
    expect(result.cancelledOccurrenceCount, 1);
    expect(await h.balances(), [100000, 20000, 0, 0]);
    expect((await h.read(transfer.id)).metadata.isDeleted, isTrue);
    expect(
      await h.ledger.uow.run((tx) => tx.transactionTagRelations(transfer.id)),
      isEmpty,
    );
    final cancelled = (await h.ledger.uow.run(
      (tx) => tx.occurrence(occurrence.id),
    ))!;
    expect(cancelled.details.status, OccurrenceStatus.cancelled);
    expect(cancelled.details.lastErrorCode, 'transaction_deleted');
    await h.expectReferenceBalances();
  });

  test('batch validation failures and stale CAS roll back the entire operation', () async {
    final first = h.command(h.details(note: 'first'));
    final second = h.command(h.details(note: 'second'));
    success(await h.service.create(first));
    success(await h.service.create(second));
    final beforeFirst = await h.read(first.id);
    final beforeSecond = await h.read(second.id);

    final opening = (await h.ledger.uow.run(
      (tx) => tx.opening(h.accounts[0]),
    ))!;
    final invalidBatch = failure(
      await h.service.batchDelete(
        BatchDeleteTransactions(
          expectedRevisions: {
            first.id: Revision(beforeFirst.metadata.revision),
            opening.metadata.id: Revision(opening.metadata.revision),
          },
        ),
      ),
    );
    expect(invalidBatch, isA<ValidationFailure>());
    expect((await h.read(first.id)).metadata.isDeleted, isFalse);

    success(
      await h.service.update(
        second.id,
        Revision(1),
        h.details(note: 'changed'),
      ),
    );
    final stale = await h.service.batchUpdateCategory(
      BatchUpdateTransactionsCategory(
        expectedRevisions: {
          first.id: Revision(beforeFirst.metadata.revision),
          second.id: Revision(beforeSecond.metadata.revision),
        },
        categoryId: h.categories[TransactionKind.expense]!,
      ),
    );
    expect(failure(stale), isA<RevisionConflict>());
    expect(
      (await h.read(first.id)).details.categoryId,
      beforeFirst.details.categoryId,
    );
    expect((await h.read(first.id)).metadata.revision, 1);

    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_second_delete BEFORE UPDATE ON transactions WHEN OLD.id = '${second.id}' AND NEW.deleted_at IS NOT NULL BEGIN SELECT RAISE(ABORT, 'injected batch failure'); END",
    );
    final midFailure = failure(
      await h.service.batchDelete(
        BatchDeleteTransactions(
          expectedRevisions: _revisions([
            await h.read(first.id),
            await h.read(second.id),
          ]),
        ),
      ),
    );
    expect(midFailure, isA<StorageFailure>());
    expect((await h.read(first.id)).metadata.isDeleted, isFalse);
    expect((await h.read(second.id)).metadata.isDeleted, isFalse);
    expect(await h.balances(), [100200, 20000, 0, 0]);
    await h.ledger.db.customStatement('DROP TRIGGER fail_second_delete');
    await h.expectReferenceBalances();
  });
}
