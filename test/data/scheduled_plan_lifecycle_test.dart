import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

Future<List<String>> dayStates(TestLedger ledger, int planId) async {
  final rows = await ledger.database
      .customSelect(
        'SELECT scheduled_local_date, status FROM scheduled_occurrences '
        'WHERE plan_id = ? ORDER BY scheduled_local_date',
        variables: <Variable<Object>>[Variable<int>(planId)],
      )
      .get();
  return <String>[
    for (final row in rows)
      '${row.read<String>('scheduled_local_date')}:'
          '${row.read<String>('status')}',
  ];
}

Future<List<String>> snapshots(TestLedger ledger, int planId) async {
  final rows = await ledger.database
      .customSelect(
        'SELECT scheduled_local_date, amount_minor, actual_occurred_at_ms '
        'FROM scheduled_occurrences WHERE plan_id = ? '
        'ORDER BY scheduled_local_date',
        variables: <Variable<Object>>[Variable<int>(planId)],
      )
      .get();
  return <String>[
    for (final row in rows)
      '${row.read<String>('scheduled_local_date')}:'
          '${row.read<int>('amount_minor')}:'
          '${row.read<int>('actual_occurred_at_ms')}',
  ];
}

void main() {
  test('an occurrence due exactly at the pause instant follows the new state',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    // Pause exactly when the 3 January 09:00 occurrence becomes due.
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 3, 1);
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 3, 12, 0),
    );
    expect(await dayStates(ledger, planId), <String>[
      '2026-01-01:pending',
      '2026-01-02:pending',
      '2026-01-03:skipped',
    ]);
  });

  test('resuming skips the paused days and keeps earlier pending rows',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 3, 1);
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 5, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 6, 4);
    await ledger.store.scheduledPlans.setPlanPaused(planId, false);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 7, 12, 0),
    );
    expect(await dayStates(ledger, planId), <String>[
      '2026-01-01:pending',
      '2026-01-02:pending',
      '2026-01-03:skipped',
      '2026-01-04:skipped',
      '2026-01-05:skipped',
      // The 6 January 09:00 occurrence is before the resume instant, so it is
      // still part of the paused period.
      '2026-01-06:skipped',
      '2026-01-07:pending',
    ]);
    // Earlier pending rows stay postable after the resume.
    final posted = await ledger.store.scheduledOccurrences.postDue(
      nowMs: shanghaiMs(2026, 1, 7, 12, 0),
    );
    expect(posted.postedCount, 3);
  });

  test('disabling and enabling the global switch keeps pending rows', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 1, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 2, 1);
    await ledger.store.settings.saveAutoPostScheduledTransactions(false);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 3, 12, 0),
    );
    // Nothing posts while the switch is off.
    final blocked = await ledger.store.scheduledOccurrences.postDue(
      nowMs: shanghaiMs(2026, 1, 3, 12, 0),
    );
    expect(blocked.postedCount, 0);
    expect(await dayStates(ledger, planId), <String>[
      '2026-01-01:pending',
      '2026-01-02:skipped',
      '2026-01-03:skipped',
    ]);
    await ledger.store.settings.saveAutoPostScheduledTransactions(true);
    final resumed = await ledger.store.scheduledOccurrences.postDue(
      nowMs: shanghaiMs(2026, 1, 3, 12, 0),
    );
    expect(resumed.postedCount, 1);
  });

  test('editing a plan only changes dates after the switch instant', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    final before = await snapshots(ledger, planId);
    expect(before, hasLength(2));

    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 3, 4);
    await ledger.store.scheduledPlans.updatePlan(
      planId,
      fixture.expensePlan(
        frequency: ScheduledFrequency.daily,
        amountMinor: 200000,
        minuteOfDay: 10 * 60,
      ),
    );
    // The 3 January occurrence was already due under the old rule and keeps the
    // old snapshot even though the plan now says 10:00 / 200000.
    final afterEdit = await snapshots(ledger, planId);
    expect(afterEdit.sublist(0, 2), before);
    expect(afterEdit, hasLength(3));
    expect(afterEdit.last, '2026-01-03:120000:${shanghaiMs(2026, 1, 3, 9, 0)}');

    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 4, 12, 0),
    );
    final after = await snapshots(ledger, planId);
    expect(after.last, '2026-01-04:200000:${shanghaiMs(2026, 1, 4, 10, 0)}');
  });

  test('a clock rollback after an edit never rewrites processed occurrences',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 5, 12, 0),
    );
    final before = await snapshots(ledger, planId);
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 3, 4);
    await ledger.store.scheduledPlans.updatePlan(
      planId,
      fixture.expensePlan(
        frequency: ScheduledFrequency.daily,
        amountMinor: 200000,
      ),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 3, 12, 0),
    );
    expect(await snapshots(ledger, planId), before);
  });

  test('deleting a plan cancels pending rows and keeps posted and skipped ones',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 1, 12, 0),
    );
    await ledger.store.scheduledOccurrences.postDue(
      nowMs: shanghaiMs(2026, 1, 1, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 2, 1);
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 3, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 4, 4);
    await ledger.store.scheduledPlans.deletePlan(planId);

    expect(await dayStates(ledger, planId), <String>[
      '2026-01-01:posted',
      '2026-01-02:skipped',
      '2026-01-03:skipped',
      // Due under the paused state right before the delete instant.
      '2026-01-04:skipped',
    ]);
    // The plan keeps its identity but stops being live and loses its template.
    final planRow = await ledger.database
        .customSelect(
          'SELECT template_id, deleted_at_ms FROM scheduled_plans WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(planId)],
        )
        .getSingle();
    expect(planRow.readNullable<int>('template_id'), isNull);
    expect(planRow.readNullable<int>('deleted_at_ms'), isNotNull);
    expect(await ledger.store.scheduledPlans.loadPlans(), isEmpty);
    final templates = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_templates')
        .getSingle();
    expect(templates.read<int>('c'), 0);
    final links = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM template_tags')
        .getSingle();
    expect(links.read<int>('c'), 0);
    // Posted history and its transaction stay readable.
    final transactions = await ledger.database
        .customSelect(
          'SELECT id, schedule_occurrence_id FROM transactions',
        )
        .get();
    expect(transactions, hasLength(1));
    expect(
      transactions.single.readNullable<int>('schedule_occurrence_id'),
      isNotNull,
    );
    // Posted and skipped history stays visible; only rule predictions stop, so
    // the month keeps the four persisted days and nothing else.
    final month = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 1, 1),
      nowMs: shanghaiMs(2026, 1, 4, 12, 0),
    );
    expect(
      <int>[for (final day in month.entriesByDay.keys) day]..sort(),
      <int>[1, 2, 3, 4],
    );
    expect(
      <String>[
        for (final entries in month.entriesByDay.values)
          for (final entry in entries)
            if (entry.persistedOccurrenceId == null)
              entry.nominalDate.toIso8601String(),
      ],
      isEmpty,
    );
  });

  test('a failed delete keeps the complete original plan state', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 3, 12, 0),
    );
    await ledger.database.customStatement(
      'CREATE TRIGGER fail_template_delete BEFORE DELETE ON transaction_templates '
      "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
    );
    await expectLater(
      ledger.store.scheduledPlans.deletePlan(planId),
      throwsA(anything),
    );
    final planRow = await ledger.database
        .customSelect(
          'SELECT template_id, deleted_at_ms FROM scheduled_plans WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(planId)],
        )
        .getSingle();
    expect(planRow.readNullable<int>('template_id'), isNotNull);
    expect(planRow.readNullable<int>('deleted_at_ms'), isNull);
    expect(await dayStates(ledger, planId), <String>[
      '2026-01-01:pending',
      '2026-01-02:pending',
      '2026-01-03:pending',
    ]);
  });

  test('a hidden plan template keeps posting automatically', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    await ledger.store.scheduledPlans.setPlanTemplateHidden(planId, true);
    final view = await ledger.store.scheduledPlans.findPlan(planId);
    expect(view!.template.template.hidden, isTrue);
    // Hidden plans are not offered by the manual picker.
    expect(
      await ledger.store.templates.loadTemplates(includeHidden: false),
      isEmpty,
    );
    final now = shanghaiMs(2026, 1, 2, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    final result = await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    expect(result.postedCount, 2);
  });
}
