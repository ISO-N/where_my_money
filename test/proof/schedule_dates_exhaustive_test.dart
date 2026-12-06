import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/services/scheduled_date_calculator.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/test_ledger.dart';

/// E23/E24: the nominal date enumerator is exhaustively checked over every
/// month of 2020..2040 and every monthly option, and DST gap/overlap
/// resolution is pinned for the two shapes a zone can produce.
void main() {
  setUpAll(ensureTimeZonesInitialized);

  final start = DateTime.utc(2000, 1, 1);

  ScheduledPlanDefinition definition(
    ScheduledRule rule, {
    String zone = 'Asia/Shanghai',
    DateTime? end,
  }) {
    return ScheduledPlanDefinition(
      timezoneId: zone,
      startDate: start,
      endDate: end,
      minuteOfDay: 9 * 60,
      rule: rule,
    );
  }

  List<DateTime> monthDates(ScheduledPlanDefinition plan, int year, int month) {
    return ScheduledDateCalculator.nominalDates(
      definition: plan,
      from: DateTime.utc(year, month, 1),
      to: DateTime.utc(year, month + 1, 0),
    );
  }

  int daysIn(int year, int month) => DateTime.utc(year, month + 1, 0).day;

  test('every monthly option matches the independent calendar', () {
    final options = <MonthDayOption>[
      const MonthDayOption.fixedDay(1),
      const MonthDayOption.fixedDay(28),
      const MonthDayOption.fixedDay(29),
      const MonthDayOption.fixedDay(30),
      const MonthDayOption.fixedDay(31),
      const MonthDayOption.monthEnd(),
      const MonthDayOption.secondLastDay(),
      const MonthDayOption.thirdLastDay(),
    ];
    final all = definition(
      ScheduledRule(
        frequency: ScheduledFrequency.monthly,
        monthDays: options.toSet(),
      ),
    );
    for (var year = 2020; year <= 2040; year++) {
      for (var month = 1; month <= 12; month++) {
        final length = daysIn(year, month);
        final expected = <DateTime>{
          for (var day = 1; day <= length; day++)
            if (options.any(
              (option) => option.daysIn(year, month).contains(day),
            ))
              DateTime.utc(year, month, day),
        }.toList()..sort();
        final actual = monthDates(all, year, month);
        expect(actual, expected, reason: 'all options $year-$month');
        expect(
          actual.toSet().length,
          actual.length,
          reason: 'duplicates in $year-$month',
        );

        for (final option in options) {
          final single = definition(
            ScheduledRule(
              frequency: ScheduledFrequency.monthly,
              monthDays: <MonthDayOption>{option},
            ),
          );
          final expectedSingle = <DateTime>[
            for (final day in option.daysIn(year, month))
              if (day >= 1 && day <= length) DateTime.utc(year, month, day),
          ];
          expect(
            monthDates(single, year, month),
            expectedSingle,
            reason: '$option $year-$month',
          );
        }
      }
    }
  });

  test('a leap day runs only in leap years', () {
    final plan = definition(
      const ScheduledRule(
        frequency: ScheduledFrequency.yearly,
        yearlyDate: YearlyDate(2, 29),
      ),
    );
    for (var year = 2020; year <= 2040; year++) {
      final dates = ScheduledDateCalculator.nominalDates(
        definition: plan,
        from: DateTime.utc(year, 1, 1),
        to: DateTime.utc(year, 12, 31),
      );
      final isLeap = daysIn(year, 2) == 29;
      expect(
        dates,
        isLeap ? <DateTime>[DateTime.utc(year, 2, 29)] : isEmpty,
        reason: 'leap day $year',
      );
    }
  });

  test('daily and interval rules cover exactly their natural days', () {
    final daily = definition(
      const ScheduledRule(frequency: ScheduledFrequency.daily),
    );
    final interval = definition(
      const ScheduledRule(
        frequency: ScheduledFrequency.everyNDays,
        intervalDays: 3,
      ),
    );
    for (var month = 1; month <= 12; month++) {
      final length = daysIn(2026, month);
      expect(
        monthDates(daily, 2026, month).length,
        length,
        reason: 'daily 2026-$month',
      );
      final dates = monthDates(interval, 2026, month);
      for (final date in dates) {
        expect(
          date.difference(start).inDays % 3,
          0,
          reason: 'interval alignment ${date.toIso8601String()}',
        );
      }
      // The count is the number of aligned days inside the month.
      var expected = 0;
      for (var day = 1; day <= length; day++) {
        if (DateTime.utc(2026, month, day).difference(start).inDays % 3 == 0) {
          expected++;
        }
      }
      expect(dates.length, expected, reason: 'interval 2026-$month');
    }
  });

  test('weekly rules match every selected ISO weekday', () {
    for (var weekday = 1; weekday <= 7; weekday++) {
      final plan = definition(
        ScheduledRule(
          frequency: ScheduledFrequency.weekly,
          weekdays: <int>{weekday},
        ),
      );
      final dates = monthDates(plan, 2026, 9);
      for (final date in dates) {
        expect(date.weekday, weekday);
      }
      final expected = <DateTime>[
        for (var day = 1; day <= daysIn(2026, 9); day++)
          if (DateTime.utc(2026, 9, day).weekday == weekday)
            DateTime.utc(2026, 9, day),
      ];
      expect(dates, expected);
    }
  });

  test('DST gaps move forward and overlaps pick the earlier instant', () {
    final timeService = LedgerTimeService(timeSource: _FixedNow());
    // 2026-03-08 02:30 does not exist in New York.
    final gap = timeService.resolveScheduledMoment(
      nominalDate: DateTime.utc(2026, 3, 8),
      minuteOfDay: 2 * 60 + 30,
      timezoneId: 'America/New_York',
    );
    expect(gap.nominalDate, DateTime.utc(2026, 3, 8));
    // The first valid instant after the skipped wall clock is 03:00 EDT.
    expect(
      gap.occurredAtMs,
      DateTime.utc(2026, 3, 8, 7).millisecondsSinceEpoch,
    );

    // 2026-11-01 01:30 happens twice; the earlier (EDT, -4) instant wins.
    final overlap = timeService.resolveScheduledMoment(
      nominalDate: DateTime.utc(2026, 11, 1),
      minuteOfDay: 1 * 60 + 30,
      timezoneId: 'America/New_York',
    );
    expect(
      overlap.occurredAtMs,
      DateTime.utc(2026, 11, 1, 5, 30).millisecondsSinceEpoch,
    );
  });
}

class _FixedNow implements TimeSource {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 1, 1);

  @override
  String deviceTimeZoneId() => 'Asia/Shanghai';
}
