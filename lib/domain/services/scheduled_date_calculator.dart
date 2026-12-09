import '../models/scheduled_transaction.dart';
import '../time/local_months.dart';

/// Turns a plan rule into the nominal calendar dates it matches.
///
/// This is the single enumerator behind both the month calendar and the due
/// scan, so a date the user sees is exactly the date that later becomes an
/// occurrence. It works on calendar dates only: resolving a date to an instant
/// in the plan zone is a separate concern of `LedgerTimeService`, and nothing
/// here advances by a fixed 24 hours or by the device zone.
abstract final class ScheduledDateCalculator {
  /// Every nominal date of [definition] inside the closed range `[from, to]`,
  /// further bounded by the plan's own start and end day.
  ///
  /// Results are unique and sorted ascending. A date matched by several monthly
  /// options appears once, which is what "同一计划同一名义日合并" requires.
  static List<DateTime> nominalDates({
    required ScheduledPlanDefinition definition,
    required DateTime from,
    required DateTime to,
  }) {
    final range = _clippedRange(definition, from, to);
    if (range == null) {
      return const <DateTime>[];
    }
    final (first, last) = range;
    final rule = definition.rule;
    return switch (rule.frequency) {
      ScheduledFrequency.daily => _dayStep(first, last, 1),
      ScheduledFrequency.everyNDays => _everyNDays(
        definition: definition,
        rule: rule,
        first: first,
        last: last,
      ),
      ScheduledFrequency.weekly => _weekdays(rule, first, last),
      ScheduledFrequency.monthly => _monthly(rule, first, last),
      ScheduledFrequency.yearly => _yearly(rule, first, last),
    };
  }

  /// First nominal date at or after [from], or null when the plan already
  /// ended. Used to refresh the foreground due timer.
  static DateTime? nominalDateOnOrAfter({
    required ScheduledPlanDefinition definition,
    required DateTime from,
  }) {
    final end = definition.endDate;
    // Searching a whole year forward is enough to cross any gap in the rule
    // (the longest gap between matches of a valid rule is under a year).
    var cursor = from.isBefore(definition.startDate)
        ? definition.startDate
        : from;
    for (var attempt = 0; attempt < 3; attempt++) {
      final searchEnd = DateTime.utc(cursor.year + 1, cursor.month, cursor.day);
      final clipped = end == null
          ? searchEnd
          : (searchEnd.isAfter(end) ? end : searchEnd);
      if (clipped.isBefore(cursor)) {
        return null;
      }
      final dates = nominalDates(
        definition: definition,
        from: cursor,
        to: clipped,
      );
      if (dates.isNotEmpty) {
        return dates.first;
      }
      if (end != null && !clipped.isBefore(end)) {
        return null;
      }
      cursor = DateTime.utc(clipped.year, clipped.month, clipped.day + 1);
      final limit = end;
      if (limit != null && cursor.isAfter(limit)) {
        return null;
      }
    }
    return null;
  }

  static (DateTime, DateTime)? _clippedRange(
    ScheduledPlanDefinition definition,
    DateTime from,
    DateTime to,
  ) {
    var first = _dateOnly(from);
    var last = _dateOnly(to);
    if (first.isBefore(definition.startDate)) {
      first = definition.startDate;
    }
    final end = definition.endDate;
    if (end != null && last.isAfter(end)) {
      last = end;
    }
    if (first.isAfter(last)) {
      return null;
    }
    return (first, last);
  }

  static List<DateTime> _dayStep(DateTime first, DateTime last, int stepDays) {
    final dates = <DateTime>[];
    var cursor = first;
    while (!cursor.isAfter(last)) {
      dates.add(cursor);
      cursor = _addDays(cursor, stepDays);
    }
    return dates;
  }

  static List<DateTime> _everyNDays({
    required ScheduledPlanDefinition definition,
    required ScheduledRule rule,
    required DateTime first,
    required DateTime last,
  }) {
    final interval = rule.intervalDays;
    if (interval == null || interval <= 0) {
      return const <DateTime>[];
    }
    // The interval is counted in calendar days from the plan start, so a
    // daylight saving change never shifts which dates match.
    final offset = _daysBetween(definition.startDate, first);
    final remainder = offset % interval;
    final firstMatch = remainder == 0
        ? first
        : _addDays(first, interval - remainder);
    if (firstMatch.isAfter(last)) {
      return const <DateTime>[];
    }
    return _dayStep(firstMatch, last, interval);
  }

  static List<DateTime> _weekdays(
    ScheduledRule rule,
    DateTime first,
    DateTime last,
  ) {
    final weekdays = rule.weekdays;
    if (weekdays.isEmpty) {
      return const <DateTime>[];
    }
    final dates = <DateTime>[];
    var cursor = first;
    while (!cursor.isAfter(last)) {
      if (weekdays.contains(cursor.weekday)) {
        dates.add(cursor);
      }
      cursor = _addDays(cursor, 1);
    }
    return dates;
  }

  static List<DateTime> _monthly(
    ScheduledRule rule,
    DateTime first,
    DateTime last,
  ) {
    final options = rule.monthDays;
    if (options.isEmpty) {
      return const <DateTime>[];
    }
    final dates = <DateTime>[];
    var year = first.year;
    var month = first.month;
    while (year < last.year || (year == last.year && month <= last.month)) {
      final days = <int>{
        for (final option in options) ...option.daysIn(year, month),
      };
      for (final day in days.toList()..sort()) {
        final candidate = DateTime.utc(year, month, day);
        if (candidate.isBefore(first) || candidate.isAfter(last)) {
          continue;
        }
        dates.add(candidate);
      }
      month++;
      if (month > 12) {
        month = 1;
        year++;
      }
    }
    dates.sort();
    return dates;
  }

  static List<DateTime> _yearly(
    ScheduledRule rule,
    DateTime first,
    DateTime last,
  ) {
    final yearly = rule.yearlyDate;
    if (yearly == null) {
      return const <DateTime>[];
    }
    final dates = <DateTime>[];
    for (var year = first.year; year <= last.year; year++) {
      // 29 February matches only in leap years, which daysInMonth encodes.
      if (yearly.day > daysInMonth(year, yearly.month)) {
        continue;
      }
      final candidate = DateTime.utc(year, yearly.month, yearly.day);
      if (candidate.isBefore(first) || candidate.isAfter(last)) {
        continue;
      }
      dates.add(candidate);
    }
    return dates;
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  static DateTime _addDays(DateTime value, int days) =>
      DateTime.utc(value.year, value.month, value.day + days);

  static int _daysBetween(DateTime start, DateTime end) {
    final startMs = _dateOnly(start).millisecondsSinceEpoch;
    final endMs = _dateOnly(end).millisecondsSinceEpoch;
    return (endMs - startMs) ~/ Duration.millisecondsPerDay;
  }
}
