import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

void main() {
  test('a posted transaction carries its plan origin and nominal day', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    final now = shanghaiMs(2026, 1, 1, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    await ledger.store.scheduledOccurrences.postDue(nowMs: now);

    final row = await ledger.database
        .customSelect(
          'SELECT id FROM transactions ORDER BY id LIMIT 1',
        )
        .getSingle();
    final transactionId = row.read<int>('id');
    final item = await ledger.store.transactions.findTransaction(transactionId);
    expect(item, isNotNull);
    expect(item!.record.scheduleOccurrenceId, isNotNull);
    expect(item.record.isAutomatic, isTrue);

    final source = await ledger.store.scheduledOccurrences
        .loadTransactionSource(transactionId);
    expect(source, isNotNull);
    expect(source!.planName, '每月房租');
    expect(source.nominalDateLabel, '2026-01-01');
    expect(source.status, ScheduledOccurrenceStatus.posted);
  });

  test('editing an automatic transaction keeps its plan origin', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(fixture.expensePlan());
    final now = shanghaiMs(2026, 1, 1, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    final transactionId = (await ledger.database
            .customSelect('SELECT id FROM transactions LIMIT 1')
            .getSingle())
        .read<int>('id');
    final record = await ledger.store.transactions.findTransaction(
      transactionId,
    );

    await ledger.store.transactions.updateTransaction(
      transactionId,
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: fixture.sourceAccountId,
        destinationAccountId: null,
        amountMinor: 55500,
        destinationAmountMinor: null,
        categoryId: fixture.categoryId,
        occurredAt: record!.record.occurredAt,
        note: '改过的备注',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    final updated = await ledger.store.transactions.findTransaction(
      transactionId,
    );
    expect(updated!.record.amountMinor, 55500);
    expect(updated.record.note, '改过的备注');
    expect(updated.record.scheduleOccurrenceId, record.record.scheduleOccurrenceId);
    final source = await ledger.store.scheduledOccurrences
        .loadTransactionSource(transactionId);
    expect(source, isNotNull);
    expect(source!.nominalDateLabel, '2026-01-01');
  });

  test('deleting the transaction keeps the occurrence posted and re-postable off',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(fixture.expensePlan());
    final now = shanghaiMs(2026, 1, 1, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    final transactionId = (await ledger.database
            .customSelect('SELECT id FROM transactions LIMIT 1')
            .getSingle())
        .read<int>('id');
    await ledger.store.transactions.deleteTransaction(transactionId);
    final states = await ledger.database
        .customSelect('SELECT status FROM scheduled_occurrences')
        .get();
    expect(<String>[
      for (final row in states) row.read<String>('status'),
    ], <String>['posted']);
    // The occurrence stays posted and cannot be posted again.
    final again = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(again.postedCount, 0);
    // The calendar still shows the posted history without a link.
    final month = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 1, 1),
      nowMs: now,
    );
    final entry = month.entriesOn(1).single;
    expect(entry.status, ScheduledOccurrenceStatus.posted);
    expect(entry.transactionId, isNull);
  });

  test('account migration keeps the same transaction identity and origin',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(fixture.expensePlan());
    final now = shanghaiMs(2026, 1, 1, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    final transactionId = (await ledger.database
            .customSelect('SELECT id FROM transactions LIMIT 1')
            .getSingle())
        .read<int>('id');
    final preview = await ledger.store.migration.preview(
      sourceAccountId: fixture.sourceAccountId,
      targetAccountId: fixture.savingsAccountId,
    );
    await ledger.store.migration.commit(preview.confirmation);
    final migrated = await ledger.database
        .customSelect(
          'SELECT id, source_account_id, schedule_occurrence_id '
          'FROM transactions WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(transactionId)],
        )
        .getSingle();
    expect(migrated.read<int>('source_account_id'), fixture.savingsAccountId);
    expect(migrated.readNullable<int>('schedule_occurrence_id'), isNotNull);
    final source = await ledger.store.scheduledOccurrences
        .loadTransactionSource(transactionId);
    expect(source, isNotNull);
  });
}
