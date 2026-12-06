import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/services/scheduled_date_calculator.dart';
import 'package:where_my_money/domain/services/scheduled_transaction_rules.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/test_ledger.dart';

/// Builds one plan definition with sensible defaults.
ScheduledPlanDefinition definition({
  required ScheduledRule rule,
  DateTime? start,
  DateTime? end,
  String timezoneId = 'Asia/Shanghai',
  int minuteOfDay = 9 * 60,
}) {
  return ScheduledPlanDefinition(
    timezoneId: timezoneId,
    startDate: start ?? DateTime.utc(2026, 1, 1),
    endDate: end,
    minuteOfDay: minuteOfDay,
    rule: rule,
  );
}

List<String> keysOf(List<DateTime> dates) => <String>[
  for (final date in dates) '${date.year}-${date.month}-${date.day}',
];

void main() {
  setUpAll(ensureTimeZonesInitialized);

  group('nominal date enumeration', () {
    test('daily matches every day inside the inclusive range', () {
      final dates = ScheduledDateCalculator.nominalDates(
        definition: definition(
          rule: const ScheduledRule(frequency: ScheduledFrequency.daily),
          start: DateTime.utc(2026, 6, 1),
          end: DateTime.utc(2026, 6, 4),
        ),
        from: DateTime.utc(2026, 5, 30),
        to: DateTime.utc(2026, 6, 6),
      );
      expect(keysOf(dates), <String>['2026-6-1', '2026-6-2', '2026-6-3', '2026-6-4']);
    });

    test('weekly matches only the selected ISO weekdays', () {
      final dates = ScheduledDateCalculator.nominalDates(
        definition: definition(
          rule: const ScheduledRule(
            frequency: ScheduledFrequency.weekly,
            weekdays: <int>{1, 5},
          ),
          start: DateTime.utc(2026, 6, 1),
        ),
        from: DateTime.utc(2026, 6, 1),
        to: DateTime.utc(2026, 6, 14),
      );
      expect(keysOf(dates), <String>[
        '2026-6-1',
        '2026-6-5',
        '2026-6-8',
        '2026-6-12',
      ]);
    });

    test('every N days counts calendar days from the start date', () {
      final dates = ScheduledDateCalculator.nominalDates(
        definition: definition(
          rule: const ScheduledRule(
            frequency: ScheduledFrequency.everyNDays,
            intervalDays: 3,
          ),
          start: DateTime.utc(2026, 6, 2),
        ),
        from: DateTime.utc(2026, 6, 1),
        to: DateTime.utc(2026, 6, 12),
      );
      expect(keysOf(dates), <String>[
        '2026-6-2',
        '2026-6-5',
        '2026-6-8',
        '2026-6-11',
      ]);
    });

    test('monthly uses the real length of each month', () {
      ScheduledPlanDefinition monthly(Set<MonthDayOption> options) {
        return definition(
          rule: ScheduledRule(
            frequency: ScheduledFrequency.monthly,
            monthDays: options,
          ),
          start: DateTime.utc(2026, 1, 1),
        );
      }

      final monthEnd = ScheduledDateCalculator.nominalDates(
        definition: monthly(<MonthDayOption>{const MonthDayOption.monthEnd()}),
        from: DateTime.utc(2026, 1, 1),
        to: DateTime.utc(2026, 4, 30),
      );
      expect(keysOf(monthEnd), <String>[
        '2026-1-31',
        '2026-2-28',
        '2026-3-31',
        '2026-4-30',
      ]);

      final backThree = ScheduledDateCalculator.nominalDates(
        definition: monthly(<MonthDayOption>{
          const MonthDayOption.secondLastDay(),
          const MonthDayOption.thirdLastDay(),
        }),
        from: DateTime.utc(2028, 1, 1),
        to: DateTime.utc(2028, 2, 29),
      );
      expect(keysOf(backThree), <String>[
        '2028-1-29',
        '2028-1-30',
        '2028-2-27',
        '2028-2-28',
      ]);
    });

    test('merges two monthly options that hit the same day', () {
      final dates = ScheduledDateCalculator.nominalDates(
        definition: definition(
          rule: ScheduledRule(
            frequency: ScheduledFrequency.monthly,
            monthDays: <MonthDayOption>{
              const MonthDayOption.fixedDay(28),
              const MonthDayOption.secondLastDay(),
            },
          ),
          start: DateTime.utc(2028, 1, 1),
        ),
        from: DateTime.utc(2028, 2, 1),
        to: DateTime.utc(2028, 2, 29),
      );
      // 2028 is a leap year, so the fixed 28th and the second last day are the
      // same date and must produce exactly one occurrence.
      expect(keysOf(dates), <String>['2028-2-28']);
    });

    test('yearly matches 29 February only in leap years', () {
      final dates = ScheduledDateCalculator.nominalDates(
        definition: definition(
          rule: const ScheduledRule(
            frequency: ScheduledFrequency.yearly,
            yearlyDate: YearlyDate(2, 29),
          ),
          start: DateTime.utc(2026, 1, 1),
        ),
        from: DateTime.utc(2026, 1, 1),
        to: DateTime.utc(2029, 12, 31),
      );
      expect(keysOf(dates), <String>['2028-2-29']);
    });

    test('keeps the start and end day inclusive and ignores the rest', () {
      final dates = ScheduledDateCalculator.nominalDates(
        definition: definition(
          rule: const ScheduledRule(frequency: ScheduledFrequency.daily),
          start: DateTime.utc(2026, 6, 1),
          end: DateTime.utc(2026, 6, 3),
        ),
        from: DateTime.utc(2026, 6, 1),
        to: DateTime.utc(2026, 6, 3),
      );
      expect(dates, hasLength(3));
      expect(keysOf(dates).first, '2026-6-1');
      expect(keysOf(dates).last, '2026-6-3');

      final empty = ScheduledDateCalculator.nominalDates(
        definition: definition(
          rule: const ScheduledRule(frequency: ScheduledFrequency.daily),
          start: DateTime.utc(2026, 6, 1),
          end: DateTime.utc(2026, 6, 3),
        ),
        from: DateTime.utc(2026, 6, 4),
        to: DateTime.utc(2026, 6, 10),
      );
      expect(empty, isEmpty);
    });

    test('finds the next nominal date for the due timer', () {
      final plan = definition(
        rule: ScheduledRule(
          frequency: ScheduledFrequency.monthly,
          monthDays: <MonthDayOption>{const MonthDayOption.fixedDay(10)},
        ),
        start: DateTime.utc(2026, 1, 1),
      );
      final next = ScheduledDateCalculator.nominalDateOnOrAfter(
        definition: plan,
        from: DateTime.utc(2026, 6, 11),
      );
      expect(next, DateTime.utc(2026, 7, 10));

      final ended = ScheduledDateCalculator.nominalDateOnOrAfter(
        definition: definition(
          rule: const ScheduledRule(frequency: ScheduledFrequency.daily),
          start: DateTime.utc(2026, 1, 1),
          end: DateTime.utc(2026, 1, 5),
        ),
        from: DateTime.utc(2026, 2, 1),
      );
      expect(ended, isNull);
    });
  });

  group('plan zone wall clock resolution', () {
    late LedgerTimeService timeService;

    setUp(() {
      timeService = LedgerTimeService(timeSource: FixedTimeSource());
    });

    test('resolves an ordinary wall clock in the plan zone', () {
      final resolved = timeService.resolveScheduledMoment(
        nominalDate: DateTime.utc(2026, 6, 1),
        minuteOfDay: 9 * 60 + 30,
        timezoneId: 'Asia/Shanghai',
      );
      expect(
        resolved.occurredAtMs,
        DateTime.utc(2026, 6, 1, 1, 30).millisecondsSinceEpoch,
      );
      expect(resolved.utcOffsetMinutes, 480);
      expect(resolved.actualLocalDate, '2026-06-01');
      expect(resolved.nominalDate, DateTime.utc(2026, 6, 1));
      expect(resolved.occurredAt.localDate, '2026-06-01');
    });

    test('moves a missing daylight saving wall clock to the first valid moment',
        () {
      // New York skips 02:00 to 03:00 on 8 March 2026.
      final resolved = timeService.resolveScheduledMoment(
        nominalDate: DateTime.utc(2026, 3, 8),
        minuteOfDay: 2 * 60 + 30,
        timezoneId: 'America/New_York',
      );
      expect(
        resolved.occurredAtMs,
        DateTime.utc(2026, 3, 8, 7).millisecondsSinceEpoch,
      );
      final local = timeService.wallClockAt(
        instantMs: resolved.occurredAtMs,
        timezoneId: 'America/New_York',
      );
      expect(local.localDate, '2026-03-08');
      expect(local.localTimeLabel, '03:00');
      expect(resolved.utcOffsetMinutes, -240);
    });

    test('takes the earlier instant of a repeated wall clock', () {
      // New York repeats 01:00 to 02:00 on 1 November 2026.
      final resolved = timeService.resolveScheduledMoment(
        nominalDate: DateTime.utc(2026, 11, 1),
        minuteOfDay: 1 * 60 + 30,
        timezoneId: 'America/New_York',
      );
      expect(
        resolved.occurredAtMs,
        DateTime.utc(2026, 11, 1, 5, 30).millisecondsSinceEpoch,
      );
      expect(resolved.utcOffsetMinutes, -240);
      final local = timeService.wallClockAt(
        instantMs: resolved.occurredAtMs,
        timezoneId: 'America/New_York',
      );
      expect(local.localTimeLabel, '01:30');
    });

    test('runs on the next valid date when the whole local date is skipped',
        () {
      // Samoa skipped 30 December 2011 when it moved across the date line.
      final resolved = timeService.resolveScheduledMoment(
        nominalDate: DateTime.utc(2011, 12, 30),
        minuteOfDay: 9 * 60,
        timezoneId: 'Pacific/Apia',
      );
      expect(resolved.actualLocalDate, '2011-12-31');
      expect(
        resolved.occurredAtMs,
        DateTime.utc(2011, 12, 30, 10).millisecondsSinceEpoch,
      );
      // The nominal day keeps identifying this occurrence.
      expect(resolved.nominalDate, DateTime.utc(2011, 12, 30));

      // The next nominal day stays a separate occurrence even when the two
      // resolved instants are close.
      final nextDay = timeService.resolveScheduledMoment(
        nominalDate: DateTime.utc(2011, 12, 31),
        minuteOfDay: 9 * 60,
        timezoneId: 'Pacific/Apia',
      );
      expect(nextDay.nominalDate, DateTime.utc(2011, 12, 31));
      expect(nextDay.occurredAtMs, isNot(resolved.occurredAtMs));
    });

    test('uses the plan zone, not the device zone', () {
      final shanghai = LedgerTimeService(
        timeSource: FixedTimeSource(deviceZoneId: 'America/New_York'),
      );
      final first = timeService.resolveScheduledMoment(
        nominalDate: DateTime.utc(2026, 6, 1),
        minuteOfDay: 9 * 60,
        timezoneId: 'Asia/Shanghai',
      );
      final second = shanghai.resolveScheduledMoment(
        nominalDate: DateTime.utc(2026, 6, 1),
        minuteOfDay: 9 * 60,
        timezoneId: 'Asia/Shanghai',
      );
      expect(second.occurredAtMs, first.occurredAtMs);
      expect(second.actualLocalDate, '2026-06-01');
    });
  });

  test('describes the rule of a plan for the detail page', () {
    final rule = ScheduledTransactionRules.ruleFor(
      frequency: ScheduledFrequency.monthly,
      weekdays: const <int>{},
      monthDays: <MonthDayOption>{
        const MonthDayOption.monthEnd(),
        MonthDayOption.fixedDay(1),
      },
      yearlyDate: null,
      intervalDays: null,
    );
    expect(ScheduledTransactionRules.describeRule(rule), '每月 1 日、月末');
  });
}
