import 'package:timezone/data/latest.dart' as data;
import 'package:timezone/timezone.dart' as tz;

import '../errors/app_failure.dart';

final class LocalDate implements Comparable<LocalDate> {
  factory LocalDate(int year, int month, int day) {
    final normalized = DateTime.utc(year, month, day);
    if (year < 1 ||
        year > 9999 ||
        normalized.year != year ||
        normalized.month != month ||
        normalized.day != day) {
      throw const ValidationFailure('Invalid local date.', field: 'date');
    }
    return LocalDate._(year, month, day);
  }
  const LocalDate._(this.year, this.month, this.day);
  final int year;
  final int month;
  final int day;

  LocalDate get next {
    final date = DateTime.utc(year, month, day + 1);
    return LocalDate(date.year, date.month, date.day);
  }

  @override
  int compareTo(LocalDate other) => DateTime.utc(
    year,
    month,
    day,
  ).compareTo(DateTime.utc(other.year, other.month, other.day));

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

final class UtcDateRange {
  const UtcDateRange(this.startInclusiveMs, this.endExclusiveMs);
  final int startInclusiveMs;
  final int endExclusiveMs;
}

/// Uses IANA calendar dates; a day may span 23, 24, 25, or even zero hours.
final class LedgerCalendar {
  LedgerCalendar(String timezoneName)
    : location = validateTimezone(timezoneName);

  static bool _initialized = false;
  static tz.Location validateTimezone(String name) {
    if (!_initialized) {
      data.initializeTimeZones();
      _initialized = true;
    }
    if (name.isEmpty || !tz.timeZoneDatabase.locations.containsKey(name)) {
      throw const ValidationFailure(
        'Unknown IANA timezone.',
        field: 'timezone',
      );
    }
    return tz.getLocation(name);
  }

  final tz.Location location;
  String get timezoneName => location.name;

  LocalDate localDateAt(int unixMs) {
    final local = tz.TZDateTime.fromMillisecondsSinceEpoch(location, unixMs);
    return LocalDate(local.year, local.month, local.day);
  }

  int offsetMinutesAt(int unixMs) => tz.TZDateTime.fromMillisecondsSinceEpoch(
    location,
    unixMs,
  ).timeZoneOffset.inMinutes;

  int startOfDate(LocalDate date) => tz.TZDateTime(
    location,
    date.year,
    date.month,
    date.day,
  ).millisecondsSinceEpoch;

  UtcDateRange day(LocalDate date) =>
      UtcDateRange(startOfDate(date), startOfDate(date.next));

  UtcDateRange month(int year, int month) {
    final start = LocalDate(year, month, 1);
    final end = month == 12
        ? LocalDate(year + 1, 1, 1)
        : LocalDate(year, month + 1, 1);
    return between(start, end);
  }

  UtcDateRange between(LocalDate start, LocalDate endExclusive) {
    if (start.compareTo(endExclusive) > 0) {
      throw const ValidationFailure('Date range is reversed.', field: 'date');
    }
    return UtcDateRange(startOfDate(start), startOfDate(endExclusive));
  }
}
