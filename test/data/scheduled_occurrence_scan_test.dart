import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

/// UTC instant of a Shanghai wall clock.
int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

Future<List<String>> nominalDays(TestLedger ledger, {int? planId}) async {
  final rows = await ledger.database
      .customSelect(
        'SELECT scheduled_local_date, status FROM scheduled_occurrences '
        '${planId == null ? '' : 'WHERE plan_id = ?'} '
        'ORDER BY scheduled_local_date',
        variables: <Variable<Object>>[
          if (planId != null) Variable<int>(planId),
        ],
      )
      .get();
  return <String>[
    for (final row in rows)
      '${row.read<String>('scheduled_local_date')}:'
          '${row.read<String>('status')}',
  ];
}

void main() {
  test('first scan starts at the enable instant and includes it onward', () async {
    final ledger = await openTestLedger(
      nowUtc: DateTime.utc(2026, 1, 15, 2),
    );
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    // Enabled at 10:00 Shanghai on the 15th; the 09:00 rule of that day is in
    // the past and must not be backfilled.
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        frequency: ScheduledFrequency.daily,
        minuteOfDay: 9 * 60,
      ),
    );
    expect(planId, greaterThan(0));

    final result = await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 17, 11, 0),
    );
    expect(result.createdCount, 2);
    expect(await nominalDays(ledger, planId: planId), <String>[
      '2026-01-16:pending',
      '2026-01-17:pending',
    ]);
  });

  test('a plan that ends still fills the due dates inside its range', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(endDate: '2026-03-31'),
    );
    // Opened long after the end day: the valid in-range dates are still filled.
    final result = await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 6, 1, 12, 0),
    );
    expect(result.createdCount, 3);
    expect(await nominalDays(ledger, planId: planId), <String>[
      '2026-01-01:pending',
      '2026-02-01:pending',
      '2026-03-01:pending',
    ]);
  });

  test('repeated scans never duplicate a nominal day', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    final now = shanghaiMs(2026, 1, 5, 12, 0);
    final first = await ledger.store.scheduledOccurrences.scan(nowMs: now);
    final second = await ledger.store.scheduledOccurrences.scan(nowMs: now);
    expect(first.createdCount, 5);
    expect(second.createdCount, 0);
    expect(await nominalDays(ledger, planId: planId), hasLength(5));
  });

  test('a paused plan records skipped occurrences while paused', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 2, 5);
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 4, 12, 0),
    );
    final rows = await nominalDays(ledger, planId: planId);
    expect(rows, <String>[
      '2026-01-01:pending',
      '2026-01-02:pending',
      '2026-01-03:skipped',
      '2026-01-04:skipped',
    ]);
    final reasons = await ledger.database
        .customSelect(
          'SELECT skip_reason FROM scheduled_occurrences '
          "WHERE status = 'skipped' ORDER BY scheduled_local_date",
        )
        .get();
    expect(<String?>[
      for (final row in reasons) row.readNullable<String>('skip_reason'),
    ], <String?>['plan_paused', 'plan_paused']);
  });

  test('a disabled global switch records skipped occurrences', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.settings.saveAutoPostScheduledTransactions(false);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    expect(await nominalDays(ledger, planId: planId), <String>[
      '2026-01-01:skipped',
      '2026-01-02:skipped',
    ]);
    final reason = await ledger.database
        .customSelect('SELECT skip_reason FROM scheduled_occurrences LIMIT 1')
        .getSingle();
    expect(reason.readNullable<String>('skip_reason'), 'auto_post_disabled');
  });

  test('a failed batch keeps the cursor and writes nothing', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    final cursorBefore = await _cursorOf(ledger, planId);
    await ledger.database.customStatement(
      'CREATE TRIGGER fail_jan_second BEFORE INSERT ON scheduled_occurrences '
      "WHEN NEW.scheduled_local_date = '2026-01-02' "
      "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
    );
    await expectLater(
      ledger.store.scheduledOccurrences.scan(
        nowMs: shanghaiMs(2026, 1, 5, 12, 0),
      ),
      throwsA(anything),
    );
    expect(await nominalDays(ledger, planId: planId), isEmpty);
    expect(await _cursorOf(ledger, planId), cursorBefore);

    await ledger.database.customStatement('DROP TRIGGER fail_jan_second');
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 5, 12, 0),
    );
    expect(await nominalDays(ledger, planId: planId), hasLength(5));
  });

  test('a long offline range advances in bounded batches without gaps', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    // 100 days spans four batches of 31 days.
    final result = await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 4, 10, 12, 0),
    );
    expect(result.createdCount, 100);
    final days = await nominalDays(ledger, planId: planId);
    expect(days, hasLength(100));
    expect(days.first, '2026-01-01:pending');
    expect(days.last, '2026-04-10:pending');
    // Every calendar day appears exactly once.
    expect(days.toSet(), hasLength(100));
  });

  test('a clock rollback never rewinds the cursor', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 5, 12, 0),
    );
    final cursor = await _cursorOf(ledger, planId);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    expect(await _cursorOf(ledger, planId), cursor);
    expect(await nominalDays(ledger, planId: planId), hasLength(5));
  });

  test('the next due instant comes from the same rule and zone', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(),
    );
    final next = await ledger.store.scheduledOccurrences.nextDueAtMs(
      afterMs: shanghaiMs(2026, 1, 1, 12, 0),
    );
    expect(next, shanghaiMs(2026, 2, 1, 9, 0));
  });

  test('plan rules survive a save and reload every supported shape', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final weeklyId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        name: '每周',
        frequency: ScheduledFrequency.weekly,
        weekdays: <int>{1, 5},
      ),
    );
    final monthlyId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        name: '每月',
        monthDays: <MonthDayOption>{
          const MonthDayOption.monthEnd(),
          const MonthDayOption.thirdLastDay(),
        },
      ),
    );
    final yearlyId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        name: '每年',
        frequency: ScheduledFrequency.yearly,
        yearlyDate: const YearlyDate(2, 29),
      ),
    );
    final intervalId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        name: '每 N 天',
        frequency: ScheduledFrequency.everyNDays,
        intervalDays: 10,
      ),
    );
    final views = await ledger.store.scheduledPlans.loadPlans();
    final byId = <int, ScheduledPlanView>{
      for (final view in views) view.plan.id: view,
    };
    expect(byId[weeklyId]!.plan.definition.rule.weekdays, <int>{1, 5});
    expect(
      byId[monthlyId]!.plan.definition.rule.monthDays,
      <MonthDayOption>{
        const MonthDayOption.monthEnd(),
        const MonthDayOption.thirdLastDay(),
      },
    );
    expect(
      byId[yearlyId]!.plan.definition.rule.yearlyDate,
      const YearlyDate(2, 29),
    );
    expect(byId[intervalId]!.plan.definition.rule.intervalDays, 10);
    // Plan templates are never ordinary templates.
    expect(await ledger.store.templates.loadTemplates(), isEmpty);
  });
}

Future<int> _cursorOf(TestLedger ledger, int planId) async {
  final row = await ledger.database
      .customSelect(
        'SELECT next_scan_from_ms FROM scheduled_plans WHERE id = ?',
        variables: <Variable<Object>>[Variable<int>(planId)],
      )
      .getSingle();
  return row.read<int>('next_scan_from_ms');
}
