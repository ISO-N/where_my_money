import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';

enum ScheduleFrequency { daily, weekly, monthly, yearly, everyNDays }

enum ScheduleMonthEndPolicy { skip, lastDay }

enum ScheduleBackfillPolicy { allDue, fromCreation }

final class YearMonthDay {
  const YearMonthDay(this.month, this.day);

  final int month;
  final int day;

  @override
  bool operator ==(Object other) =>
      other is YearMonthDay && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(month, day);

  @override
  String toString() => '$month-$day';
}

final class ScheduleResolution {
  const ScheduleResolution({
    required this.localDate,
    required this.scheduledAtMs,
    required this.skipped,
    required this.adjusted,
    this.reasonCode,
  });

  final LocalDate localDate;
  final int scheduledAtMs;
  final bool skipped;
  final bool adjusted;
  final String? reasonCode;
}

/// Versioned schedule rule persisted in `templates.schedule_rule_json`.
final class ScheduleRule {
  factory ScheduleRule({
    int version = 1,
    required ScheduleFrequency frequency,
    required int hour,
    required int minute,
    Set<int> weekdays = const {},
    Set<int> monthDays = const {},
    Set<YearMonthDay> yearlyDates = const {},
    int? intervalDays,
    ScheduleMonthEndPolicy monthEndPolicy = ScheduleMonthEndPolicy.skip,
    ScheduleBackfillPolicy backfillPolicy = ScheduleBackfillPolicy.allDue,
    required LocalDate startDate,
    LocalDate? endDate,
  }) {
    _validate(
      version: version,
      frequency: frequency,
      hour: hour,
      minute: minute,
      weekdays: weekdays,
      monthDays: monthDays,
      yearlyDates: yearlyDates,
      intervalDays: intervalDays,
      startDate: startDate,
      endDate: endDate,
    );
    return ScheduleRule._(
      version: version,
      frequency: frequency,
      hour: hour,
      minute: minute,
      weekdays: Set.unmodifiable(weekdays),
      monthDays: Set.unmodifiable(monthDays),
      yearlyDates: Set.unmodifiable(yearlyDates),
      intervalDays: intervalDays,
      monthEndPolicy: monthEndPolicy,
      backfillPolicy: backfillPolicy,
      startDate: startDate,
      endDate: endDate,
    );
  }

  const ScheduleRule._({
    required this.version,
    required this.frequency,
    required this.hour,
    required this.minute,
    required this.weekdays,
    required this.monthDays,
    required this.yearlyDates,
    required this.intervalDays,
    required this.monthEndPolicy,
    required this.backfillPolicy,
    required this.startDate,
    required this.endDate,
  });

  final int version;
  final ScheduleFrequency frequency;
  final int hour;
  final int minute;
  final Set<int> weekdays;
  final Set<int> monthDays;
  final Set<YearMonthDay> yearlyDates;
  final int? intervalDays;
  final ScheduleMonthEndPolicy monthEndPolicy;
  final ScheduleBackfillPolicy backfillPolicy;
  final LocalDate startDate;
  final LocalDate? endDate;

  Map<String, Object?> toJson() => {
    'version': version,
    'frequency': frequency.name,
    'hour': hour,
    'minute': minute,
    if (frequency == ScheduleFrequency.weekly)
      'weekdays': weekdays.toList()..sort(),
    if (frequency == ScheduleFrequency.monthly)
      'monthDays': monthDays.toList()..sort(),
    if (frequency == ScheduleFrequency.yearly)
      'yearlyDates': [
        for (final date in (yearlyDates.toList()
          ..sort((left, right) {
            final month = left.month.compareTo(right.month);
            return month != 0 ? month : left.day.compareTo(right.day);
          })))
          {'month': date.month, 'day': date.day},
      ],
    if (frequency == ScheduleFrequency.everyNDays)
      'intervalDays': intervalDays,
    'monthEndPolicy': monthEndPolicy.name,
    'startDate': startDate.toString(),
    'endDate': endDate?.toString(),
    'backfillPolicy': backfillPolicy.name,
  };

  String encode() => jsonEncode(toJson());

  static ScheduleRule decode(
    String source, {
    required String timezone,
    required int startsAtMs,
    int? endsAtMs,
  }) {
    final Map<Object?, Object?> raw;
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) {
        throw const FormatException('Schedule rule must be an object.');
      }
      raw = decoded;
    } on FormatException {
      throw ValidationFailure(
        'Schedule rule is not valid JSON.',
        field: 'scheduleRule',
      );
    }
    final calendar = LedgerCalendar(timezone);
    final fallbackStart = calendar.localDateAt(startsAtMs);
    final fallbackTime = tz.TZDateTime.fromMillisecondsSinceEpoch(
      calendar.location,
      startsAtMs,
    );
    final version = _optionalInt(raw, 'version') ?? 1;
    final frequencyName = _requiredString(raw, 'frequency');
    final frequency = ScheduleFrequency.values
        .where((value) => value.name == frequencyName)
        .firstOrNull;
    if (frequency == null) {
      throw const ValidationFailure(
        'Unsupported schedule frequency.',
        field: 'scheduleFrequency',
      );
    }
    final hour = _optionalInt(raw, 'hour') ?? fallbackTime.hour;
    final minute = _optionalInt(raw, 'minute') ?? fallbackTime.minute;
    final weekdays = _intSet(raw['weekdays']) ??
        (frequency == ScheduleFrequency.weekly
            ? {fallbackStart.weekday}
            : const {});
    final monthDays = _intSet(raw['monthDays']) ??
        (raw['day'] is int
            ? {raw['day']! as int}
            : frequency == ScheduleFrequency.monthly
            ? {fallbackStart.day}
            : const {});
    final yearlyDates = _yearDates(raw) ??
        (frequency == ScheduleFrequency.yearly
            ? {YearMonthDay(fallbackStart.month, fallbackStart.day)}
            : const {});
    final intervalDays =
        _optionalInt(raw, 'intervalDays') ??
        _optionalInt(raw, 'n') ??
        (frequency == ScheduleFrequency.everyNDays ? 1 : null);
    final policy = _enumValue(
      ScheduleMonthEndPolicy.values,
      _optionalString(raw, 'monthEndPolicy'),
      ScheduleMonthEndPolicy.skip,
      'scheduleRule',
    );
    final backfill = _enumValue(
      ScheduleBackfillPolicy.values,
      _optionalString(raw, 'backfillPolicy'),
      ScheduleBackfillPolicy.allDue,
      'scheduleRule',
    );
    final startDate = raw['startDate'] is String
        ? _parseDate(raw['startDate']! as String)
        : fallbackStart;
    final LocalDate? endDate;
    if (raw.containsKey('endDate')) {
      endDate = raw['endDate'] == null
          ? null
          : _parseDate(_requiredString(raw, 'endDate'));
    } else {
      endDate = endsAtMs == null ? null : calendar.localDateAt(endsAtMs);
    }
    return ScheduleRule(
      version: version,
      frequency: frequency,
      hour: hour,
      minute: minute,
      weekdays: weekdays,
      monthDays: monthDays,
      yearlyDates: yearlyDates,
      intervalDays: intervalDays,
      monthEndPolicy: policy,
      backfillPolicy: backfill,
      startDate: startDate,
      endDate: endDate,
    );
  }

  bool matches(LocalDate date) {
    if (date.compareTo(startDate) < 0 ||
        (endDate != null && date.compareTo(endDate!) > 0)) {
      return false;
    }
    return switch (frequency) {
      ScheduleFrequency.daily => true,
      ScheduleFrequency.weekly => weekdays.contains(date.weekday),
      ScheduleFrequency.monthly => resolvedMonthDays(
        date.year,
        date.month,
      ).contains(date.day),
      ScheduleFrequency.yearly => resolvedYearlyDays(date.year).contains(date),
      ScheduleFrequency.everyNDays =>
        date.daysSince(startDate) >= 0 &&
            date.daysSince(startDate) % intervalDays! == 0,
    };
  }

  List<LocalDate> datesInRange(LocalDate from, LocalDate to) {
    var start = from.compareTo(startDate) < 0 ? startDate : from;
    final effectiveEnd = endDate != null && endDate!.compareTo(to) < 0
        ? endDate!
        : to;
    if (start.compareTo(effectiveEnd) > 0) return const [];
    final result = <LocalDate>[];
    while (start.compareTo(effectiveEnd) <= 0) {
      if (matches(start)) result.add(start);
      start = start.next;
    }
    return result;
  }

  Set<int> resolvedMonthDays(int year, int month) {
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    final result = <int>{};
    for (final raw in monthDays) {
      final day = _resolveDay(raw, daysInMonth);
      if (day != null) result.add(day);
    }
    return result;
  }

  Set<LocalDate> resolvedYearlyDays(int year) {
    final result = <LocalDate>{};
    for (final value in yearlyDates) {
      final daysInMonth = DateTime.utc(year, value.month + 1, 0).day;
      final day = _resolveDay(value.day, daysInMonth);
      if (day != null) result.add(LocalDate(year, value.month, day));
    }
    return result;
  }

  ScheduleResolution resolve(
    LocalDate date,
    String timezoneName,
  ) {
    final resolved = LedgerCalendar(
      timezoneName,
    ).resolveLocalDateTime(date, hour, minute);
    return ScheduleResolution(
      localDate: date,
      scheduledAtMs: resolved.scheduledAtMs,
      skipped: resolved.skipped,
      adjusted: resolved.adjusted,
      reasonCode: resolved.skipped ? 'nonexistent_local_day' : null,
    );
  }

  int? _resolveDay(int raw, int daysInMonth) {
    if (raw < 0) {
      final day = daysInMonth + raw + 1;
      return day >= 1 && day <= daysInMonth ? day : null;
    }
    if (raw <= daysInMonth) return raw;
    return monthEndPolicy == ScheduleMonthEndPolicy.lastDay
        ? daysInMonth
        : null;
  }
}

void _validate({
  required int version,
  required ScheduleFrequency frequency,
  required int hour,
  required int minute,
  required Set<int> weekdays,
  required Set<int> monthDays,
  required Set<YearMonthDay> yearlyDates,
  required int? intervalDays,
  required LocalDate startDate,
  required LocalDate? endDate,
}) {
  if (version != 1) {
    throw const ValidationFailure(
      'Unsupported schedule rule version.',
      field: 'scheduleRule',
    );
  }
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    throw const ValidationFailure('Invalid schedule local time.', field: 'time');
  }
  switch (frequency) {
    case ScheduleFrequency.daily:
      break;
    case ScheduleFrequency.weekly:
      if (weekdays.isEmpty || weekdays.any((day) => day < 1 || day > 7)) {
        throw const ValidationFailure(
          'Weekly schedule needs weekdays from 1 to 7.',
          field: 'scheduleRule',
        );
      }
    case ScheduleFrequency.monthly:
      if (monthDays.isEmpty ||
          monthDays.any(
            (day) => day == 0 || day > 31 || day < -28,
          )) {
        throw const ValidationFailure(
          'Monthly schedule needs days 1..31 or -28..-1.',
          field: 'scheduleRule',
        );
      }
    case ScheduleFrequency.yearly:
      if (yearlyDates.isEmpty ||
          yearlyDates.any(
            (value) =>
                value.month < 1 ||
                value.month > 12 ||
                value.day < 1 ||
                value.day > 31,
          )) {
        throw const ValidationFailure(
          'Yearly schedule needs valid month/day pairs.',
          field: 'scheduleRule',
        );
      }
    case ScheduleFrequency.everyNDays:
      if (intervalDays == null || intervalDays < 1) {
        throw const ValidationFailure(
          'Every-N-days schedule needs a positive interval.',
          field: 'scheduleRule',
        );
      }
  }
  if (endDate != null && endDate.compareTo(startDate) < 0) {
    throw const ValidationFailure(
      'Schedule end date cannot be before start date.',
      field: 'scheduleRule',
    );
  }
}

int? _optionalInt(Map<Object?, Object?> value, String key) {
  final raw = value[key];
  if (raw == null) return null;
  if (raw is! int) {
    throw ValidationFailure(
      'Schedule field $key must be an integer.',
      field: 'scheduleRule',
    );
  }
  return raw;
}

String? _optionalString(Map<Object?, Object?> value, String key) {
  final raw = value[key];
  if (raw == null) return null;
  if (raw is! String) {
    throw ValidationFailure(
      'Schedule field $key must be a string.',
      field: 'scheduleRule',
    );
  }
  return raw;
}

String _requiredString(Map<Object?, Object?> value, String key) {
  final result = _optionalString(value, key);
  if (result == null) {
    throw ValidationFailure(
      'Schedule field $key is required.',
      field: 'scheduleRule',
    );
  }
  return result;
}

Set<int>? _intSet(Object? raw) {
  if (raw == null) return null;
  if (raw is! List || raw.any((value) => value is! int)) {
    throw const ValidationFailure(
      'Schedule day list must contain integers.',
      field: 'scheduleRule',
    );
  }
  return raw.cast<int>().toSet();
}

Set<YearMonthDay>? _yearDates(Map<Object?, Object?> raw) {
  final value = raw['yearlyDates'];
  if (value != null) {
    if (value is! List) {
      throw const ValidationFailure(
        'Yearly dates must be a list.',
        field: 'scheduleRule',
      );
    }
    return {
      for (final item in value)
        if (item is Map && item['month'] is int && item['day'] is int)
          YearMonthDay(item['month']! as int, item['day']! as int)
        else
          throw const ValidationFailure(
            'Yearly date needs integer month/day.',
            field: 'scheduleRule',
          ),
    };
  }
  if (raw['month'] is int && raw['day'] is int) {
    return {YearMonthDay(raw['month']! as int, raw['day']! as int)};
  }
  return null;
}

T _enumValue<T extends Enum>(
  List<T> values,
  String? name,
  T fallback,
  String field,
) {
  if (name == null) return fallback;
  final result = values.where((value) => value.name == name).firstOrNull;
  if (result == null) {
    throw ValidationFailure(
      'Unsupported $field value: $name.',
      field: field,
    );
  }
  return result;
}

LocalDate _parseDate(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) {
    throw const ValidationFailure(
      'Schedule date must use yyyy-MM-dd.',
      field: 'scheduleRule',
    );
  }
  return LocalDate(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}
