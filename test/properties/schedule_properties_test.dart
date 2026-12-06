import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';

import '../support/property.dart';
import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

/// E25/E26/E28/B3: repeated scans post one transaction per nominal day, a
/// paused or deleted plan stops predicting without rewriting history, and a
/// clock rollback never posts twice.
void main() {
  setUpAll(ensureTimeZonesInitialized);

  Future<int> transactionCount(TestLedger ledger) async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    return row.read<int>('c');
  }

  Future<List<String>> postedNominalDates(TestLedger ledger) async {
    final rows = await ledger.database
        .customSelect(
          "SELECT scheduled_local_date FROM scheduled_occurrences "
          "WHERE status = 'posted' ORDER BY scheduled_local_date",
        )
        .get();
    return <String>[
      for (final row in rows) row.read<String>('scheduled_local_date'),
    ];
  }

  test(
    'one nominal day posts at most once no matter how often we scan',
    () async {
      final ledger = await openTestLedger(
        nowUtc: DateTime.utc(2026, 12, 9, 12),
      );
      addTearDown(ledger.close);
      final fixture = await ScheduledFixture.create(ledger);
      await ledger.store.scheduledPlans.createPlan(
        fixture.expensePlan(
          startDate: '2026-12-10',
          monthDays: <MonthDayOption>{const MonthDayOption.fixedDay(10)},
        ),
      );

      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 9, 12);
      await ledger.store.scheduler.runOnce();
      expect(await transactionCount(ledger), 0);

      ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 10, 4);
      for (var run = 0; run < 5; run++) {
        await ledger.store.scheduler.runOnce();
      }
      expect(await transactionCount(ledger), 1);
      expect(await postedNominalDates(ledger), <String>['2026-12-10']);

      // A later day adds exactly one more, never a duplicate of the first.
      ledger.timeSource.currentUtc = DateTime.utc(2027, 1, 10, 4);
      for (var run = 0; run < 3; run++) {
        await ledger.store.scheduler.runOnce();
      }
      expect(await postedNominalDates(ledger), <String>[
        '2026-12-10',
        '2027-01-10',
      ]);
    },
  );

  test('a daily plan posts each natural day exactly once', () async {
    await checkProperty<int>(
      description: 'day count equals posted occurrence count',
      examples: 6,
      generate: (random) => 1 + random.nextInt(4),
      expectHolds: (days) async {
        final ledger = await openTestLedger(
          nowUtc: DateTime.utc(2026, 11, 30, 12),
        );
        try {
          final fixture = await ScheduledFixture.create(ledger);
          await ledger.store.scheduledPlans.createPlan(
            fixture.expensePlan(
              startDate: '2026-12-01',
              frequency: ScheduledFrequency.daily,
            ),
          );
          for (var day = 1; day <= days; day++) {
            ledger.timeSource.currentUtc = DateTime.utc(2026, 12, day, 4);
            await ledger.store.scheduler.runOnce();
            await ledger.store.scheduler.runOnce();
          }
          final posted = await postedNominalDates(ledger);
          expect(posted.length, days);
          expect(posted.toSet().length, days);
          expect(await transactionCount(ledger), days);
          expect(
            await ledger.database
                .customSelect('PRAGMA foreign_key_check')
                .get(),
            isEmpty,
          );
        } finally {
          await ledger.close();
        }
      },
    );
  });

  test('pausing skips due days and resuming continues', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 11, 30, 12));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        startDate: '2026-12-01',
        frequency: ScheduledFrequency.daily,
        paused: true,
      ),
    );

    ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 2, 4);
    await ledger.store.scheduler.runOnce();
    expect(await transactionCount(ledger), 0);
    final skipped = await ledger.database
        .customSelect(
          "SELECT COUNT(*) AS c FROM scheduled_occurrences "
          "WHERE status = 'skipped'",
        )
        .getSingle();
    expect(skipped.read<int>('c'), greaterThan(0));

    // Days that came due while paused stay skipped; the resume schedules the
    // following days only (E26).
    await ledger.store.scheduledPlans.setPlanPaused(planId, false);
    ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 3, 4);
    await ledger.store.scheduler.runOnce();
    expect(await postedNominalDates(ledger), <String>['2026-12-03']);
  });

  test('deleting a plan keeps posted history and stops predictions', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 11, 30, 12));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        startDate: '2026-12-01',
        frequency: ScheduledFrequency.daily,
      ),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 1, 4);
    await ledger.store.scheduler.runOnce();
    expect(await postedNominalDates(ledger), <String>['2026-12-01']);

    await ledger.store.scheduledPlans.deletePlan(planId);
    expect(await transactionCount(ledger), 1, reason: 'posted row survives');

    final month = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 12, 1),
      nowMs: DateTime.utc(2026, 12, 20).millisecondsSinceEpoch,
    );
    final persisted = <String>[
      for (final entries in month.entriesByDay.values)
        for (final entry in entries)
          if (entry.persistedOccurrenceId != null)
            entry.nominalDate.toIso8601String().substring(0, 10),
    ];
    expect(persisted, contains('2026-12-01'));
    final predicted = <String>[
      for (final entries in month.entriesByDay.values)
        for (final entry in entries)
          if (entry.persistedOccurrenceId == null)
            entry.nominalDate.toIso8601String().substring(0, 10),
    ];
    expect(predicted, isEmpty);
  });

  test('a clock rollback neither re-posts nor misses the next day', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 11, 30, 12));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        startDate: '2026-12-01',
        frequency: ScheduledFrequency.daily,
      ),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 1, 4);
    await ledger.store.scheduler.runOnce();
    ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 2, 4);
    await ledger.store.scheduler.runOnce();
    expect(await postedNominalDates(ledger), <String>[
      '2026-12-01',
      '2026-12-02',
    ]);

    // Device clock moves back two days: nothing is posted twice.
    ledger.timeSource.currentUtc = DateTime.utc(2026, 11, 30, 4);
    await ledger.store.scheduler.runOnce();
    await ledger.store.scheduler.runOnce();
    expect(await postedNominalDates(ledger), <String>[
      '2026-12-01',
      '2026-12-02',
    ]);

    // Returning to the real date continues from the saved progress.
    ledger.timeSource.currentUtc = DateTime.utc(2026, 12, 3, 4);
    await ledger.store.scheduler.runOnce();
    expect(await postedNominalDates(ledger), <String>[
      '2026-12-01',
      '2026-12-02',
      '2026-12-03',
    ]);
  });
}
