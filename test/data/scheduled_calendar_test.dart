import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';

import '../support/scheduled_fixtures.dart';
import '../support/test_ledger.dart';

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

void main() {
  test('groups each plan on its own zone and nominal day', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 15, 2));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(name: '上海房租'),
    );
    await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(
        name: '纽约订阅',
        timezoneId: 'America/New_York',
      ),
    );
    final month = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 2, 1),
      nowMs: shanghaiMs(2026, 1, 15, 12, 0),
    );
    final firstDay = month.entriesOn(1);
    expect(firstDay, hasLength(2));
    final byName = <String, ScheduledCalendarEntry>{
      for (final entry in firstDay) entry.planName: entry,
    };
    expect(byName['上海房租']!.localTimeLabel, '09:00');
    expect(
      byName['上海房租']!.occurredAtMs,
      shanghaiMs(2026, 2, 1, 9, 0),
    );
    // 09:00 New York is 14:00 UTC in February.
    expect(
      byName['纽约订阅']!.occurredAtMs,
      DateTime.utc(2026, 2, 1, 14).millisecondsSinceEpoch,
    );
    expect(byName['纽约订阅']!.timezoneId, 'America/New_York');
    expect(byName['上海房租']!.isPredicted, isTrue);
  });

  test('switching months keeps every future rule date and state', () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 1, 12, 0),
    );
    await ledger.store.scheduledPlans.createPlan(fixture.expensePlan());

    final march = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 3, 1),
      nowMs: shanghaiMs(2026, 1, 1, 12, 0),
    );
    expect(march.entriesOn(1), hasLength(1));
    final april = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 4, 1),
      nowMs: shanghaiMs(2026, 1, 1, 12, 0),
    );
    expect(april.entriesOn(1), hasLength(1));
    expect(april.entriesOn(2), isEmpty);
  });

  test('shows posted, pending, skipped and cancelled history', () async {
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
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 3, 1);
    await ledger.store.scheduledPlans.setPlanPaused(planId, true);
    await ledger.store.scheduledOccurrences.scan(
      nowMs: shanghaiMs(2026, 1, 4, 12, 0),
    );
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 5, 4);
    await ledger.store.scheduledPlans.deletePlan(planId);

    final month = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 1, 1),
      nowMs: shanghaiMs(2026, 1, 5, 12, 0),
    );
    expect(month.entriesOn(1).single.status, ScheduledOccurrenceStatus.posted);
    expect(
      month.entriesOn(1).single.transactionId,
      isNotNull,
    );
    expect(month.entriesOn(3).single.status, ScheduledOccurrenceStatus.skipped);
    expect(
      month.entriesOn(4).single.status,
      ScheduledOccurrenceStatus.skipped,
    );
    // A cancelled plan history still renders; its future predictions are gone.
    expect(month.entriesOn(4).single.planName, '每月房租');
    expect(month.entriesByDay.keys.every((day) => day <= 5), isTrue);
    // No future prediction survives the soft delete.
    expect(month.entriesOn(6), isEmpty);
  });

  test('a persisted snapshot wins and never follows later template edits',
      () async {
    final ledger = await openTestLedger(nowUtc: DateTime.utc(2026, 1, 1, 1));
    addTearDown(ledger.close);
    final fixture = await ScheduledFixture.create(ledger);
    final planId = await ledger.store.scheduledPlans.createPlan(
      fixture.expensePlan(frequency: ScheduledFrequency.daily),
    );
    final now = shanghaiMs(2026, 1, 2, 12, 0);
    await ledger.store.scheduledOccurrences.scan(nowMs: now);
    await ledger.store.scheduledOccurrences.postDue(nowMs: now);
    // Edit the plan: only future rule dates follow the new amount.
    ledger.timeSource.currentUtc = DateTime.utc(2026, 1, 2, 4);
    await ledger.store.scheduledPlans.updatePlan(
      planId,
      fixture.expensePlan(
        frequency: ScheduledFrequency.daily,
        amountMinor: 300000,
      ),
    );
    final month = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 1, 1),
      nowMs: shanghaiMs(2026, 1, 2, 12, 0),
    );
    expect(month.entriesOn(1).single.amountMinor, 120000);
    expect(month.entriesOn(2).single.amountMinor, 120000);
    expect(month.entriesOn(3).single.amountMinor, 300000);
    expect(month.entriesOn(3).single.status, isNull);
    // Each plan and nominal day appears once even with a prediction.
    expect(month.entriesOn(2), hasLength(1));
  });

  test('a deleted transaction still shows posted without a link', () async {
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
    final before = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 1, 1),
      nowMs: now,
    );
    expect(before.entriesOn(1).single.transactionId, transactionId);
    await ledger.store.transactions.deleteTransaction(transactionId);
    final after = await ledger.store.scheduledCalendar.loadMonth(
      month: DateTime.utc(2026, 1, 1),
      nowMs: now,
    );
    final entry = after.entriesOn(1).single;
    expect(entry.status, ScheduledOccurrenceStatus.posted);
    expect(entry.transactionId, isNull);
  });
}
