import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/use_cases/scheduled_transaction_scheduler.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

Future<int> transactionCount(TestLedger ledger) async {
  final row = await ledger.database
      .customSelect('SELECT COUNT(*) AS c FROM transactions')
      .getSingle();
  return row.read<int>('c');
}

void main() {
  test('one run scans and posts from the state the ledger is in', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 3, 4);
    await ledger.store.scheduler.runOnce();
    expect(await transactionCount(ledger), 3);
  });

  test('concurrent triggers merge into the run already in flight', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 10, 4);
    final first = ledger.store.scheduler.runOnce();
    final second = ledger.store.scheduler.runOnce();
    expect(identical(first, second), isTrue);
    await first;
    expect(await transactionCount(ledger), 10);
    // A later trigger runs again instead of joining the finished future.
    await ledger.store.scheduler.runOnce();
    expect(await transactionCount(ledger), 10);
  });

  test('returning to the foreground fills the offline gap', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduler.runOnce();
    expect(await transactionCount(ledger), 1);
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 5, 4);
    await ledger.store.scheduler.runOnce();
    expect(await transactionCount(ledger), 5);
    final skipped = await ledger.database
        .customSelect(
          "SELECT COUNT(*) AS c FROM scheduled_occurrences WHERE status = 'skipped'",
        )
        .getSingle();
    expect(skipped.read<int>('c'), 0);
  });

  test('the foreground timer only triggers a re-check, never a background wake',
      () async {
    // 08:00 Shanghai: the 09:00 occurrence is not due yet.
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 0));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    final scheduler = ScheduledTransactionScheduler(
      repository: ledger.store.scheduledOccurrences,
      timeSource: ledger.timeSource,
      longestWait: const Duration(milliseconds: 10),
    );
    addTearDown(scheduler.dispose);
    await scheduler.refreshTimer();
    expect(scheduler.hasTimer, isTrue);
    // The timer caps its wait, so a clock change is noticed again; nothing is
    // posted before the occurrence is actually due.
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(await transactionCount(ledger), 0);

    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 1, 2);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(await transactionCount(ledger), 1);
    scheduler.dispose();
    expect(scheduler.hasTimer, isFalse);
  });

  test('no plan means no timer and an empty run', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    await ledger.store.scheduler.runOnce();
    expect(ledger.store.scheduler.hasTimer, isFalse);
    expect(await transactionCount(ledger), 0);
  });

  test('a failing pass keeps the ledger usable and retries on the next trigger',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.database.customStatement(
      'CREATE TRIGGER fail_scan BEFORE INSERT ON scheduled_occurrences '
      "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
    );
    Object? reported;
    final scheduler = ScheduledTransactionScheduler(
      repository: ledger.store.scheduledOccurrences,
      timeSource: ledger.timeSource,
      onFailure: (Object error) => reported = error,
    );
    addTearDown(scheduler.dispose);
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 3, 4);
    await scheduler.runOnce();
    expect(reported, isNotNull);
    expect(await transactionCount(ledger), 0);
    await ledger.database.customStatement('DROP TRIGGER fail_scan');
    await scheduler.runOnce();
    expect(await transactionCount(ledger), 3);
  });

  test('a paused plan still records history while skipping posting', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 1, 4);
    await ledger.store.scheduler.runOnce();
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 2, 1);
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 4, 4);
    await ledger.store.scheduler.runOnce();
    expect(await transactionCount(ledger), 1);
    final states = await ledger.database
        .customSelect(
          'SELECT scheduled_local_date, status FROM scheduled_occurrences '
          'ORDER BY scheduled_local_date',
        )
        .get();
    expect(<String>[
      for (final row in states)
        '${row.read<String>('scheduled_local_date')}:'
            '${row.read<String>('status')}',
    ], <String>[
      '2026-01-01:posted',
      '2026-01-02:skipped',
      '2026-01-03:skipped',
      '2026-01-04:skipped',
    ]);
  });
}
