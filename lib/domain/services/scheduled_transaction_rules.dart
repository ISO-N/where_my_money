import '../models/scheduled_transaction.dart';
import '../time/local_months.dart';

/// Side effect free validation of a plan's recurrence rule and date range.
///
/// It returns located field errors instead of throwing, so the plan form can keep
/// the user's input and point at the offending field. Everything that needs the
/// bundled time zone database (whether a zone exists, which instant a wall clock
/// resolves to) stays in `LedgerTimeService`; the caller passes the normalized
/// zone here.
abstract final class ScheduledTransactionRules {
  /// Field key of the frequency selector.
  static const String frequencyField = 'frequency';

  /// Field key of the start day.
  static const String startDateField = 'startDate';

  /// Field key of the optional end day.
  static const String endDateField = 'endDate';

  /// Field key of the local time of day.
  static const String timeField = 'time';

  /// Field key of the plan zone.
  static const String timezoneField = 'timezone';

  /// Field key of the selected weekdays.
  static const String weekdaysField = 'weekdays';

  /// Field key of the selected monthly days.
  static const String monthDaysField = 'monthDays';

  /// Field key of the yearly month and day.
  static const String yearlyDateField = 'yearlyDate';

  /// Field key of the every-N-days interval.
  static const String intervalDaysField = 'intervalDays';

  /// Validates one complete definition.
  ///
  /// [normalizedTimezoneId] is the canonical zone identifier, or null when the
  /// entered zone is unknown. Rule values that do not belong to [frequency] are
  /// ignored by design: switching frequency keeps the previously selected values
  /// so switching back does not lose them.
  static Map<String, String> validateDefinition({
    required ScheduledFrequency? frequency,
    required String timezoneId,
    required String? normalizedTimezoneId,
    required DateTime? startDate,
    required DateTime? endDate,
    required int? minuteOfDay,
    required Set<int> weekdays,
    required Set<MonthDayOption> monthDays,
    required YearlyDate? yearlyDate,
    required int? intervalDays,
  }) {
    final errors = <String, String>{};
    if (timezoneId.trim().isEmpty) {
      errors[timezoneField] = '请选择计划时区';
    } else if (normalizedTimezoneId == null) {
      errors[timezoneField] = '请选择可识别的时区';
    }
    if (frequency == null) {
      errors[frequencyField] = '请选择重复频率';
    }
    if (startDate == null) {
      errors[startDateField] = '请选择开始日期';
    }
    if (endDate != null && startDate != null && endDate.isBefore(startDate)) {
      errors[startDateField] = '开始日期不能晚于结束日期';
      errors[endDateField] = '结束日期不能早于开始日期';
    }
    if (minuteOfDay == null || minuteOfDay < 0 || minuteOfDay > 1439) {
      errors[timeField] = '请选择有效的入账时间';
    }
    if (frequency == ScheduledFrequency.weekly) {
      if (weekdays.isEmpty) {
        errors[weekdaysField] = '请选择每周重复的星期';
      } else if (weekdays.any((day) => day < 1 || day > 7)) {
        errors[weekdaysField] = '星期取值不合法';
      }
    }
    if (frequency == ScheduledFrequency.monthly) {
      if (monthDays.isEmpty) {
        errors[monthDaysField] = '请选择每月重复的日期';
      } else if (!monthDays.every(_isValidMonthDay)) {
        errors[monthDaysField] = '每月日期取值不合法';
      }
    }
    if (frequency == ScheduledFrequency.yearly) {
      final yearlyValue = yearlyDate;
      if (yearlyValue == null) {
        errors[yearlyDateField] = '请选择每年的重复日期';
      } else if (!_isValidYearlyDate(yearlyValue)) {
        errors[yearlyDateField] = '请选择合法的月和日';
      }
    }
    if (frequency == ScheduledFrequency.everyNDays) {
      if (intervalDays == null || intervalDays <= 0) {
        errors[intervalDaysField] = '每 N 天需要填写正整数天数';
      }
    }
    return errors;
  }

  /// Builds the domain rule of a validated definition.
  ///
  /// Values that do not apply to [frequency] are cleared, so a stored rule never
  /// carries a weekday of a monthly plan.
  static ScheduledRule ruleFor({
    required ScheduledFrequency frequency,
    required Set<int> weekdays,
    required Set<MonthDayOption> monthDays,
    required YearlyDate? yearlyDate,
    required int? intervalDays,
  }) {
    return switch (frequency) {
      ScheduledFrequency.daily => const ScheduledRule(
        frequency: ScheduledFrequency.daily,
      ),
      ScheduledFrequency.everyNDays => ScheduledRule(
        frequency: ScheduledFrequency.everyNDays,
        intervalDays: intervalDays,
      ),
      ScheduledFrequency.weekly => ScheduledRule(
        frequency: ScheduledFrequency.weekly,
        weekdays: weekdays,
      ),
      ScheduledFrequency.monthly => ScheduledRule(
        frequency: ScheduledFrequency.monthly,
        monthDays: monthDays,
      ),
      ScheduledFrequency.yearly => ScheduledRule(
        frequency: ScheduledFrequency.yearly,
        yearlyDate: yearlyDate,
      ),
    };
  }

  /// Rebuilds a stored rule from `scheduled_plan_rule_values`.
  ///
  /// Unknown stored values are dropped rather than guessed, so a damaged row can
  /// never invent a different schedule. The returned rule is null when the plan
  /// rule cannot match any date at all.
  static ScheduledRule? ruleFromStoredValues({
    required String? frequencyCode,
    required Iterable<int> storedValues,
    required int? intervalDays,
  }) {
    final frequency = ScheduledFrequency.fromCode(frequencyCode);
    if (frequency == null) {
      return null;
    }
    final values = storedValues.toSet();
    return switch (frequency) {
      ScheduledFrequency.daily => const ScheduledRule(
        frequency: ScheduledFrequency.daily,
      ),
      ScheduledFrequency.everyNDays =>
        intervalDays == null || intervalDays <= 0
            ? null
            : ScheduledRule(
                frequency: ScheduledFrequency.everyNDays,
                intervalDays: intervalDays,
              ),
      ScheduledFrequency.weekly => ScheduledRule(
        frequency: ScheduledFrequency.weekly,
        weekdays: <int>{
          for (final value in values)
            if (value >= 1 && value <= 7) value,
        },
      ),
      ScheduledFrequency.monthly => ScheduledRule(
        frequency: ScheduledFrequency.monthly,
        monthDays: <MonthDayOption>{
          for (final value in values)
            if (MonthDayOption.fromStoredValue(value) != null)
              MonthDayOption.fromStoredValue(value)!,
        },
      ),
      ScheduledFrequency.yearly => ScheduledRule(
        frequency: ScheduledFrequency.yearly,
        yearlyDate: YearlyDate.fromStoredValue(
          values.isEmpty ? 0 : values.first,
        ),
      ),
    };
  }

  /// Human readable summary of one stored rule.
  static String describeRule(ScheduledRule rule) {
    return switch (rule.frequency) {
      ScheduledFrequency.daily => '每日',
      ScheduledFrequency.everyNDays => '每 ${rule.intervalDays} 天',
      ScheduledFrequency.weekly =>
        '每周 '
            '${(rule.weekdays.toList()..sort()).map(weekdayLabel).join('、')}',
      ScheduledFrequency.monthly =>
        '每月 '
            '${(rule.monthDays.toList()..sort(_compareMonthDays)).map((option) => option.label).join('、')}',
      ScheduledFrequency.yearly => '每年 ${rule.yearlyDate?.label ?? ''}',
    };
  }

  /// ISO weekday label, 1 Monday to 7 Sunday.
  static String weekdayLabel(int weekday) {
    const labels = <String>['一', '二', '三', '四', '五', '六', '日'];
    if (weekday < 1 || weekday > 7) {
      return '$weekday';
    }
    return labels[weekday - 1];
  }

  /// `HH:mm` label of one minute of day.
  static String timeLabel(int? minuteOfDay) {
    if (minuteOfDay == null || minuteOfDay < 0 || minuteOfDay > 1439) {
      return '';
    }
    final hour = (minuteOfDay ~/ 60).toString().padLeft(2, '0');
    final minute = (minuteOfDay % 60).toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static bool _isValidMonthDay(MonthDayOption option) {
    return switch (option) {
      FixedMonthDay(:final day) => day >= 1 && day <= 28,
      MonthEndDay() => true,
      SecondLastMonthDay() => true,
      ThirdLastMonthDay() => true,
    };
  }

  static bool _isValidYearlyDate(YearlyDate value) {
    if (value.month < 1 || value.month > 12) {
      return false;
    }
    // 29 February is valid even though only leap years match it.
    return value.day >= 1 && value.day <= daysInMonth(2000, value.month);
  }

  static int _compareMonthDays(MonthDayOption a, MonthDayOption b) =>
      a.storedValue.compareTo(b.storedValue);
}
