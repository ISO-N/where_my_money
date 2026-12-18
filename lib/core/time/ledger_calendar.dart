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

  LocalDate get next => addDays(1);
  LocalDate get previous => addDays(-1);

  LocalDate addDays(int days) {
    final date = DateTime.utc(year, month, day + days);
    return LocalDate(date.year, date.month, date.day);
  }

  int daysSince(LocalDate other) => DateTime.utc(
    year,
    month,
    day,
  ).difference(DateTime.utc(other.year, other.month, other.day)).inDays;

  int get weekday => DateTime.utc(year, month, day).weekday;

  @override
  int compareTo(LocalDate other) => DateTime.utc(
    year,
    month,
    day,
  ).compareTo(DateTime.utc(other.year, other.month, other.day));

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

final class ResolvedLocalTime {
  const ResolvedLocalTime({
    required this.scheduledAtMs,
    required this.skipped,
    required this.adjusted,
  });

  final int scheduledAtMs;
  final bool skipped;
  final bool adjusted;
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

  /// Resolves a wall-clock time in this IANA zone.
  ///
  /// Nonexistent times move to the next valid time on the same local day;
  /// repeated times select the earlier instant. If the whole local day is
  /// skipped by a timezone transition, [ResolvedLocalTime.skipped] is true and
  /// a stable UTC-midnight placeholder is returned for occurrence identity.
  ResolvedLocalTime resolveLocalDateTime(
    LocalDate date,
    int hour,
    int minute,
  ) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw const ValidationFailure(
        'Invalid local time.',
        field: 'time',
      );
    }
    final direct = tz.TZDateTime(
      location,
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
    if (direct.year != date.year ||
        direct.month != date.month ||
        direct.day != date.day) {
      return ResolvedLocalTime(
        scheduledAtMs: DateTime.utc(
          date.year,
          date.month,
          date.day,
        ).millisecondsSinceEpoch,
        skipped: true,
        adjusted: true,
      );
    }
    final requested = tz.TZDateTime.utc(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    ).millisecondsSinceEpoch;
    final offsets = <int>{direct.timeZoneOffset.inMilliseconds};
    for (final days in const [-3, -1, 0, 1, 3]) {
      final sample = tz.TZDateTime.fromMillisecondsSinceEpoch(
        location,
        direct.millisecondsSinceEpoch + days * Duration.millisecondsPerDay,
      );
      offsets.add(sample.timeZoneOffset.inMilliseconds);
    }
    int? earliest;
    for (final offset in offsets) {
      final candidate = requested - offset;
      final local = tz.TZDateTime.fromMillisecondsSinceEpoch(location, candidate);
      if (local.year == date.year &&
          local.month == date.month &&
          local.day == date.day &&
          local.hour == hour &&
          local.minute == minute &&
          local.timeZoneOffset.inMilliseconds == offset &&
          (earliest == null || candidate < earliest)) {
        earliest = candidate;
      }
    }
    return ResolvedLocalTime(
      scheduledAtMs: earliest ?? direct.millisecondsSinceEpoch,
      skipped: false,
      adjusted:
          direct.hour != hour ||
          direct.minute != minute ||
          (earliest != null && earliest != direct.millisecondsSinceEpoch),
    );
  }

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
