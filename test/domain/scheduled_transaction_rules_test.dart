import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/services/scheduled_transaction_rules.dart';

void main() {
  group('plan definition validation', () {
    Map<String, String> validate({
      ScheduledFrequency? frequency = ScheduledFrequency.daily,
      String timezoneId = 'Asia/Shanghai',
      String? normalizedTimezoneId = 'Asia/Shanghai',
      DateTime? startDate,
      DateTime? endDate,
      int? minuteOfDay = 540,
      Set<int> weekdays = const <int>{},
      Set<MonthDayOption> monthDays = const <MonthDayOption>{},
      YearlyDate? yearlyDate,
      int? intervalDays,
    }) {
      return ScheduledTransactionRules.validateDefinition(
        frequency: frequency,
        timezoneId: timezoneId,
        normalizedTimezoneId: normalizedTimezoneId,
        startDate: startDate ?? DateTime.utc(2026, 6, 1),
        endDate: endDate,
        minuteOfDay: minuteOfDay,
        weekdays: weekdays,
        monthDays: monthDays,
        yearlyDate: yearlyDate,
        intervalDays: intervalDays,
      );
    }

    test('accepts a complete daily definition', () {
      expect(validate(), isEmpty);
    });

    test('requires a frequency', () {
      final errors = validate(frequency: null);
      expect(errors.keys, contains(ScheduledTransactionRules.frequencyField));
    });

    test('requires a recognizable time zone', () {
      expect(
        validate(timezoneId: '').keys,
        contains(ScheduledTransactionRules.timezoneField),
      );
      expect(
        validate(normalizedTimezoneId: null)
            .containsKey(ScheduledTransactionRules.timezoneField),
        isTrue,
      );
    });

    test('rejects a missing start day and an inverted range', () {
      final missing = ScheduledTransactionRules.validateDefinition(
        frequency: ScheduledFrequency.daily,
        timezoneId: 'UTC',
        normalizedTimezoneId: 'UTC',
        startDate: null,
        endDate: null,
        minuteOfDay: 0,
        weekdays: const <int>{},
        monthDays: const <MonthDayOption>{},
        yearlyDate: null,
        intervalDays: null,
      );
      expect(missing.keys, contains(ScheduledTransactionRules.startDateField));

      final inverted = validate(
        startDate: DateTime.utc(2026, 6, 10),
        endDate: DateTime.utc(2026, 6, 9),
      );
      expect(
        inverted.keys,
        containsAll(<String>[
          ScheduledTransactionRules.startDateField,
          ScheduledTransactionRules.endDateField,
        ]),
      );
    });

    test('rejects an invalid local time', () {
      for (final minute in <int>[-1, 1440]) {
        expect(
          validate(minuteOfDay: minute)
              .containsKey(ScheduledTransactionRules.timeField),
          isTrue,
        );
      }
      expect(validate(minuteOfDay: null), isNotEmpty);
    });

    test('requires selected weekdays for a weekly rule', () {
      expect(
        validate(frequency: ScheduledFrequency.weekly).keys,
        contains(ScheduledTransactionRules.weekdaysField),
      );
      expect(
        validate(
          frequency: ScheduledFrequency.weekly,
          weekdays: <int>{0},
        ).containsKey(ScheduledTransactionRules.weekdaysField),
        isTrue,
      );
      expect(
        validate(
          frequency: ScheduledFrequency.weekly,
          weekdays: <int>{1, 7},
        ),
        isEmpty,
      );
    });

    test('requires valid monthly options', () {
      expect(
        validate(frequency: ScheduledFrequency.monthly).keys,
        contains(ScheduledTransactionRules.monthDaysField),
      );
      // Fixed days are limited to 1 to 28; the month end has its own option.
      expect(
        validate(
          frequency: ScheduledFrequency.monthly,
          monthDays: <MonthDayOption>{MonthDayOption.fixedDay(29)},
        ).containsKey(ScheduledTransactionRules.monthDaysField),
        isTrue,
      );
      expect(
        validate(
          frequency: ScheduledFrequency.monthly,
          monthDays: <MonthDayOption>{
            MonthDayOption.fixedDay(1),
            MonthDayOption.monthEnd(),
            MonthDayOption.secondLastDay(),
            MonthDayOption.thirdLastDay(),
          },
        ),
        isEmpty,
      );
    });

    test('validates the yearly month and day including 29 February', () {
      expect(
        validate(
          frequency: ScheduledFrequency.yearly,
        ).containsKey(ScheduledTransactionRules.yearlyDateField),
        isTrue,
      );
      expect(
        validate(
          frequency: ScheduledFrequency.yearly,
          yearlyDate: const YearlyDate(2, 30),
        ).containsKey(ScheduledTransactionRules.yearlyDateField),
        isTrue,
      );
      expect(
        validate(
          frequency: ScheduledFrequency.yearly,
          yearlyDate: const YearlyDate(13, 1),
        ).containsKey(ScheduledTransactionRules.yearlyDateField),
        isTrue,
      );
      expect(
        validate(
          frequency: ScheduledFrequency.yearly,
          yearlyDate: const YearlyDate(2, 29),
        ),
        isEmpty,
      );
    });

    test('requires a positive interval for the every N days rule', () {
      for (final interval in <int?>[null, 0, -3]) {
        expect(
          validate(
            frequency: ScheduledFrequency.everyNDays,
            intervalDays: interval,
          ).keys,
          contains(ScheduledTransactionRules.intervalDaysField),
        );
      }
      expect(
        validate(
          frequency: ScheduledFrequency.everyNDays,
          intervalDays: 10,
        ),
        isEmpty,
      );
    });

    test('ignores rule values that do not apply to the chosen frequency', () {
      expect(
        validate(
          weekdays: const <int>{8},
          monthDays: <MonthDayOption>{MonthDayOption.fixedDay(30)},
        ),
        isEmpty,
      );
    });
  });

  group('rule construction', () {
    test('stores only the values of the chosen frequency', () {
      final weekly = ScheduledTransactionRules.ruleFor(
        frequency: ScheduledFrequency.weekly,
        weekdays: <int>{1, 3, 5},
        monthDays: <MonthDayOption>{MonthDayOption.monthEnd()},
        yearlyDate: const YearlyDate(2, 29),
        intervalDays: 7,
      );
      expect(weekly.storedValues, <int>{1, 3, 5});
      expect(weekly.intervalDays, isNull);

      final monthly = ScheduledTransactionRules.ruleFor(
        frequency: ScheduledFrequency.monthly,
        weekdays: <int>{1},
        monthDays: <MonthDayOption>{
          MonthDayOption.fixedDay(1),
          MonthDayOption.monthEnd(),
          MonthDayOption.secondLastDay(),
          MonthDayOption.thirdLastDay(),
        },
        yearlyDate: null,
        intervalDays: null,
      );
      expect(monthly.storedValues, <int>{1, 29, 30, 31});

      final yearly = ScheduledTransactionRules.ruleFor(
        frequency: ScheduledFrequency.yearly,
        weekdays: const <int>{},
        monthDays: const <MonthDayOption>{},
        yearlyDate: const YearlyDate(2, 29),
        intervalDays: null,
      );
      expect(yearly.storedValues, <int>{229});
    });

    test('rebuilds a stored rule and drops unknown values', () {
      final monthly = ScheduledTransactionRules.ruleFromStoredValues(
        frequencyCode: 'monthly',
        storedValues: <int>[1, 29, 30, 31, 7, 99],
        intervalDays: null,
      );
      expect(monthly, isNotNull);
      expect(monthly!.frequency, ScheduledFrequency.monthly);
      expect(monthly.storedValues, <int>{1, 29, 30, 31, 7});

      final weekly = ScheduledTransactionRules.ruleFromStoredValues(
        frequencyCode: 'weekly',
        storedValues: <int>[0, 1, 8],
        intervalDays: null,
      );
      expect(weekly!.storedValues, <int>{1});

      expect(
        ScheduledTransactionRules.ruleFromStoredValues(
          frequencyCode: 'every_n_days',
          storedValues: const <int>[],
          intervalDays: 0,
        ),
        isNull,
      );
      expect(
        ScheduledTransactionRules.ruleFromStoredValues(
          frequencyCode: 'hourly',
          storedValues: const <int>[],
          intervalDays: null,
        ),
        isNull,
      );
    });

    test('describes a rule for the plan detail', () {
      expect(
        ScheduledTransactionRules.describeRule(
          const ScheduledRule(frequency: ScheduledFrequency.daily),
        ),
        '每日',
      );
      expect(
        ScheduledTransactionRules.describeRule(
          ScheduledTransactionRules.ruleFor(
            frequency: ScheduledFrequency.weekly,
            weekdays: <int>{1, 7},
            monthDays: const <MonthDayOption>{},
            yearlyDate: null,
            intervalDays: null,
          ),
        ),
        '每周 一、日',
      );
      expect(
        ScheduledTransactionRules.describeRule(
          ScheduledTransactionRules.ruleFor(
            frequency: ScheduledFrequency.everyNDays,
            weekdays: const <int>{},
            monthDays: const <MonthDayOption>{},
            yearlyDate: null,
            intervalDays: 14,
          ),
        ),
        '每 14 天',
      );
      expect(ScheduledTransactionRules.timeLabel(8 * 60 + 5), '08:05');
      expect(ScheduledTransactionRules.timeLabel(null), '');
    });

    test('month day options map to stable stored values', () {
      expect(MonthDayOption.fixedDay(1).storedValue, 1);
      expect(MonthDayOption.fixedDay(28).storedValue, 28);
      expect(const MonthDayOption.monthEnd().storedValue, 29);
      expect(const MonthDayOption.secondLastDay().storedValue, 30);
      expect(const MonthDayOption.thirdLastDay().storedValue, 31);
      expect(MonthDayOption.fromStoredValue(0), isNull);
      expect(MonthDayOption.fromStoredValue(32), isNull);
      expect(
        MonthDayOption.fromStoredValue(29),
        const MonthDayOption.monthEnd(),
      );
    });
  });
}
