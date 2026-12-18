import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/value_objects/schedule_rule.dart';

void main() {
  test(
    'daily, weekly, monthly, yearly and every-N rules enumerate local dates',
    () {
      final daily = ScheduleRule(
        frequency: ScheduleFrequency.daily,
        hour: 9,
        minute: 0,
        startDate: LocalDate(2026, 1, 30),
        endDate: LocalDate(2026, 2, 2),
      );
      expect(daily.datesInRange(LocalDate(2026, 1, 1), LocalDate(2026, 2, 5)), [
        LocalDate(2026, 1, 30),
        LocalDate(2026, 1, 31),
        LocalDate(2026, 2, 1),
        LocalDate(2026, 2, 2),
      ]);

      final weekly = ScheduleRule(
        frequency: ScheduleFrequency.weekly,
        hour: 8,
        minute: 30,
        weekdays: {1, 5},
        startDate: LocalDate(2026, 1, 1),
        endDate: LocalDate(2026, 1, 18),
      );
      expect(
        weekly.datesInRange(LocalDate(2026, 1, 1), LocalDate(2026, 1, 31)),
        [
          LocalDate(2026, 1, 2),
          LocalDate(2026, 1, 5),
          LocalDate(2026, 1, 9),
          LocalDate(2026, 1, 12),
          LocalDate(2026, 1, 16),
        ],
      );

      final monthly = ScheduleRule(
        frequency: ScheduleFrequency.monthly,
        hour: 20,
        minute: 15,
        monthDays: {15, -1},
        startDate: LocalDate(2024, 1, 1),
        endDate: LocalDate(2024, 4, 30),
      );
      expect(
        monthly.datesInRange(LocalDate(2024, 1, 1), LocalDate(2024, 12, 31)),
        [
          LocalDate(2024, 1, 15),
          LocalDate(2024, 1, 31),
          LocalDate(2024, 2, 15),
          LocalDate(2024, 2, 29),
          LocalDate(2024, 3, 15),
          LocalDate(2024, 3, 31),
          LocalDate(2024, 4, 15),
          LocalDate(2024, 4, 30),
        ],
      );

      final yearly = ScheduleRule(
        frequency: ScheduleFrequency.yearly,
        hour: 0,
        minute: 0,
        yearlyDates: {YearMonthDay(2, 29), YearMonthDay(12, 31)},
        monthEndPolicy: ScheduleMonthEndPolicy.lastDay,
        startDate: LocalDate(2023, 1, 1),
        endDate: LocalDate(2025, 12, 31),
      );
      expect(
        yearly.datesInRange(LocalDate(2023, 1, 1), LocalDate(2025, 12, 31)),
        [
          LocalDate(2023, 2, 28),
          LocalDate(2023, 12, 31),
          LocalDate(2024, 2, 29),
          LocalDate(2024, 12, 31),
          LocalDate(2025, 2, 28),
          LocalDate(2025, 12, 31),
        ],
      );

      final everyThree = ScheduleRule(
        frequency: ScheduleFrequency.everyNDays,
        hour: 10,
        minute: 0,
        intervalDays: 3,
        startDate: LocalDate(2024, 3, 8),
        endDate: LocalDate(2024, 3, 20),
      );
      expect(
        everyThree.datesInRange(LocalDate(2024, 3, 1), LocalDate(2024, 3, 31)),
        [
          LocalDate(2024, 3, 8),
          LocalDate(2024, 3, 11),
          LocalDate(2024, 3, 14),
          LocalDate(2024, 3, 17),
          LocalDate(2024, 3, 20),
        ],
      );
    },
  );

  test('month end policy clamps or skips short months and leap days', () {
    final clamped = ScheduleRule(
      frequency: ScheduleFrequency.monthly,
      hour: 9,
      minute: 0,
      monthDays: {31},
      monthEndPolicy: ScheduleMonthEndPolicy.lastDay,
      startDate: LocalDate(2024, 1, 1),
      endDate: LocalDate(2024, 4, 30),
    );
    expect(
      clamped.datesInRange(LocalDate(2024, 1, 1), LocalDate(2024, 12, 31)),
      [
        LocalDate(2024, 1, 31),
        LocalDate(2024, 2, 29),
        LocalDate(2024, 3, 31),
        LocalDate(2024, 4, 30),
      ],
    );

    final skipped = ScheduleRule(
      frequency: ScheduleFrequency.monthly,
      hour: 9,
      minute: 0,
      monthDays: {31},
      monthEndPolicy: ScheduleMonthEndPolicy.skip,
      startDate: LocalDate(2024, 1, 1),
      endDate: LocalDate(2024, 4, 30),
    );
    expect(
      skipped.datesInRange(LocalDate(2024, 1, 1), LocalDate(2024, 12, 31)),
      [LocalDate(2024, 1, 31), LocalDate(2024, 3, 31)],
    );

    final leapYearly = ScheduleRule(
      frequency: ScheduleFrequency.yearly,
      hour: 9,
      minute: 0,
      yearlyDates: {YearMonthDay(2, 29)},
      monthEndPolicy: ScheduleMonthEndPolicy.skip,
      startDate: LocalDate(2024, 1, 1),
      endDate: LocalDate(2028, 12, 31),
    );
    expect(
      leapYearly.datesInRange(LocalDate(2024, 1, 1), LocalDate(2028, 12, 31)),
      [LocalDate(2024, 2, 29), LocalDate(2028, 2, 29)],
    );
  });

  test('DST gaps move forward on the same local day and folds choose earlier instant', () {
    final gap = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 2,
      minute: 30,
      startDate: LocalDate(2024, 3, 10),
      endDate: LocalDate(2024, 3, 10),
    ).resolve(LocalDate(2024, 3, 10), 'America/New_York');
    expect(gap.skipped, isFalse);
    expect(gap.adjusted, isTrue);
    expect(
      gap.scheduledAtMs,
      DateTime.utc(2024, 3, 10, 7, 30).millisecondsSinceEpoch,
    );

    final fold = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 1,
      minute: 30,
      startDate: LocalDate(2024, 11, 3),
      endDate: LocalDate(2024, 11, 3),
    ).resolve(LocalDate(2024, 11, 3), 'America/New_York');
    expect(fold.skipped, isFalse);
    expect(
      fold.scheduledAtMs,
      DateTime.utc(2024, 11, 3, 5, 30).millisecondsSinceEpoch,
    );

    final wholeDay = ScheduleRule(
      frequency: ScheduleFrequency.daily,
      hour: 9,
      minute: 0,
      startDate: LocalDate(2011, 12, 30),
      endDate: LocalDate(2011, 12, 30),
    ).resolve(LocalDate(2011, 12, 30), 'Pacific/Apia');
    expect(wholeDay.skipped, isTrue);
    expect(wholeDay.reasonCode, 'nonexistent_local_day');
  });

  test(
    'every-N local days and daily recurrence use calendar dates across DST',
    () {
      final daily = ScheduleRule(
        frequency: ScheduleFrequency.daily,
        hour: 9,
        minute: 0,
        startDate: LocalDate(2024, 3, 9),
        endDate: LocalDate(2024, 3, 11),
      );
      final before = daily.resolve(LocalDate(2024, 3, 9), 'America/New_York');
      final transition = daily.resolve(
        LocalDate(2024, 3, 10),
        'America/New_York',
      );
      final after = daily.resolve(LocalDate(2024, 3, 11), 'America/New_York');
      expect(
        transition.scheduledAtMs - before.scheduledAtMs,
        const Duration(hours: 23).inMilliseconds,
      );
      expect(
        after.scheduledAtMs - transition.scheduledAtMs,
        const Duration(hours: 24).inMilliseconds,
      );

      final everyTwo = ScheduleRule(
        frequency: ScheduleFrequency.everyNDays,
        hour: 9,
        minute: 0,
        intervalDays: 2,
        startDate: LocalDate(2024, 3, 8),
        endDate: LocalDate(2024, 3, 14),
      );
      expect(
        everyTwo.datesInRange(LocalDate(2024, 3, 1), LocalDate(2024, 3, 31)),
        [
          LocalDate(2024, 3, 8),
          LocalDate(2024, 3, 10),
          LocalDate(2024, 3, 12),
          LocalDate(2024, 3, 14),
        ],
      );
    },
  );

  test(
    'canonical rule JSON round-trips and legacy minimal JSON is readable',
    () {
      final rule = ScheduleRule(
        frequency: ScheduleFrequency.monthly,
        hour: 18,
        minute: 45,
        monthDays: {1, 31},
        monthEndPolicy: ScheduleMonthEndPolicy.lastDay,
        backfillPolicy: ScheduleBackfillPolicy.fromCreation,
        startDate: LocalDate(2026, 1, 1),
        endDate: LocalDate(2026, 12, 31),
      );
      final decoded = ScheduleRule.decode(
        rule.encode(),
        timezone: 'Asia/Shanghai',
        startsAtMs: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
        endsAtMs: DateTime.utc(
          2026,
          12,
          31,
          15,
          59,
          59,
          999,
        ).millisecondsSinceEpoch,
      );
      expect(decoded.encode(), rule.encode());
      expect(decoded.toJson()['monthEndPolicy'], 'lastDay');
      expect(decoded.toJson()['backfillPolicy'], 'fromCreation');

      final legacy = ScheduleRule.decode(
        '{"version":1,"frequency":"monthly","day":1}',
        timezone: 'Asia/Shanghai',
        startsAtMs: 1000,
      );
      expect(legacy.frequency, ScheduleFrequency.monthly);
      expect(legacy.monthDays, {1});
      expect(legacy.startDate, LocalDate(1970, 1, 1));
    },
  );
}
