import 'package:timezone/timezone.dart' as tz;

import '../models/account_reconciliation.dart';
import '../models/ledger_failure.dart';
import '../models/ledger_time.dart';
import '../models/scheduled_transaction.dart';

/// Injectable source of the current instant and the device zone.
abstract interface class TimeSource {
  /// Current instant expressed in UTC.
  DateTime nowUtc();

  /// IANA time zone identifier reported by the platform.
  String deviceTimeZoneId();
}

/// Converts wall clock input into recorded ledger times and back.
///
/// All conversions use the bundled IANA database. A missing local time is
/// moved forward to the first valid moment (DST gaps) and an ambiguous local
/// time resolves to the earlier instant, matching the product rules.
class LedgerTimeService {
  LedgerTimeService({required this.timeSource});

  final TimeSource timeSource;

  /// Time zone the new transaction form starts with.
  LedgerTime deviceNow() {
    final instantMs = timeSource.nowUtc().millisecondsSinceEpoch;
    final location = _location(timeSource.deviceTimeZoneId());
    return _fromTz(
      tz.TZDateTime.fromMillisecondsSinceEpoch(location, instantMs),
    );
  }

  /// Resolves user chosen wall clock components in [timezoneId].
  LedgerTime resolveLocal({
    required DateTime wall,
    required String timezoneId,
  }) {
    final location = _location(timezoneId);
    final resolved = tz.TZDateTime(
      location,
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
    );
    return _fromTz(resolved);
  }

  /// First valid moment of [date] in [timezoneId].
  ///
  /// Used for opening balances. A skipped calendar day resolves to the first
  /// moment of the next valid day.
  LedgerTime startOfDay({required DateTime date, required String timezoneId}) {
    final location = _location(timezoneId);
    final resolved = tz.TZDateTime(location, date.year, date.month, date.day);
    return _fromTz(resolved);
  }

  /// Canonical zone identifier for a platform or user supplied value.
  String normalizeZoneId(String timezoneId) => _location(timezoneId).name;

  /// Canonical zone identifier, or null when [timezoneId] is not identifiable.
  ///
  /// Unlike [_location] this never falls back to UTC: explicit reconciliation
  /// input must be rejected instead of silently reconciled in another zone.
  String? tryNormalizeZoneId(String timezoneId) {
    final raw = timezoneId.trim();
    if (raw.isEmpty) {
      return null;
    }
    if (raw == 'UTC') {
      return tz.UTC.name;
    }
    try {
      return tz.getLocation(raw).name;
    } on tz.LocationNotFoundException {
      return _fixedOffsetLocation(raw)?.name;
    }
  }

  /// All bundled IANA zones, sorted for selection.
  List<String> get availableTimeZoneIds {
    final ids = tz.timeZoneDatabase.locations.keys.toList()..sort();
    return ids;
  }

  /// Resolves the user's reconciliation range strictly.
  ///
  /// A missing or non-existing calendar date, an inverted range and an unknown
  /// zone each fail with a located validation error, so the page can keep the
  /// input and point at the field. The boundaries are the first valid moment of
  /// the start day and the first valid moment after the last day: daylight
  /// saving, skipped days and repeated midnights are handled by the calendar.
  ReconciliationRange resolveReconciliationRange({
    required String startDate,
    required String endDate,
    required String timezoneId,
  }) {
    final start = _parseStrictDate(startDate);
    final end = _parseStrictDate(endDate);
    final zone = tryNormalizeZoneId(timezoneId);
    final errors = <String, String>{
      if (start == null) 'startDate': '请输入核对起始日',
      if (end == null) 'endDate': '请输入核对截止日',
      if (zone == null) 'timezone': '请选择可识别的时区',
    };
    if (errors.isNotEmpty) {
      throw LedgerFailure.validation('请检查核对日期与时区', fieldErrors: errors);
    }
    if (start!.isAfter(end!)) {
      throw LedgerFailure.validation(
        '核对起始日不能晚于截止日',
        fieldErrors: <String, String>{
          'startDate': '起始日不能晚于截止日',
          'endDate': '截止日不能早于起始日',
        },
      );
    }
    final location = _location(zone!);
    return ReconciliationRange(
      startDate: start,
      endDate: end,
      timezoneId: location.name,
      startAtMs: firstMomentOfDayMs(location: location, date: start),
      endExclusiveMs: firstMomentOfDayMs(
        location: location,
        date: DateTime.utc(end.year, end.month, end.day + 1),
      ),
    );
  }

  /// Resolves the wall clock of one nominal scheduled date in its plan zone.
  ///
  /// The plan zone decides the calendar meaning, never the device zone and never
  /// a fixed 24 hour step:
  /// - a wall clock skipped by a daylight saving change moves to the first
  ///   valid instant at or after it, e.g. 02:30 becomes 03:00;
  /// - a repeated wall clock takes the earlier occurrence;
  /// - a whole skipped local date resolves to the first moment of the next
  ///   valid date, while [ScheduledMomentResolution.nominalDate] keeps the
  ///   original date as the occurrence identity.
  ScheduledMomentResolution resolveScheduledMoment({
    required DateTime nominalDate,
    required int minuteOfDay,
    required String timezoneId,
  }) {
    final location = _location(timezoneId);
    final date = DateTime.utc(
      nominalDate.year,
      nominalDate.month,
      nominalDate.day,
    );
    final dayStartMs = firstMomentOfDayMs(location: location, date: date);
    final dayStartLocal = tz.TZDateTime.fromMillisecondsSinceEpoch(
      location,
      dayStartMs,
    );
    if (!_isSameDate(dayStartLocal, date)) {
      // The whole local date does not exist in this zone. Run on the first
      // moment of the next valid date and keep the nominal date as identity.
      final next = DateTime.utc(date.year, date.month, date.day + 1);
      return _scheduledResolutionAt(
        location: location,
        nominalDate: date,
        instantMs: firstMomentOfDayMs(location: location, date: next),
      );
    }

    const dayMs = Duration.millisecondsPerDay;
    final hour = minuteOfDay ~/ 60;
    final minute = minuteOfDay % 60;
    final wallMs = DateTime.utc(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    ).millisecondsSinceEpoch;
    final offsets = <int>{
      for (final probe in <int>[wallMs - dayMs, wallMs, wallMs + dayMs])
        tz.TZDateTime.fromMillisecondsSinceEpoch(
          location,
          probe,
        ).timeZoneOffset.inMilliseconds,
    };
    final candidates = <int>{
      for (final offset in offsets) wallMs - offset,
    }.toList()..sort();
    for (final candidate in candidates) {
      if (_localWallMsAt(location, candidate) == wallMs) {
        // An exact local match; the earliest candidate wins for a repeated
        // wall clock such as 01:30 after a fall back change.
        return _scheduledResolutionAt(
          location: location,
          nominalDate: date,
          instantMs: candidate,
        );
      }
    }

    // The wall clock falls in a gap. Find the first instant whose local wall is
    // after the requested one, then narrow to the exact transition moment.
    int? lower;
    int? upper;
    for (final candidate in candidates) {
      if (_localWallMsAt(location, candidate) > wallMs) {
        upper = candidate;
        break;
      }
      lower = candidate;
    }
    if (upper == null) {
      // No candidate moved forward, which only happens for a damaged zone: use
      // the calendar normalization so a real instant is always recorded.
      return _scheduledResolutionAt(
        location: location,
        nominalDate: date,
        instantMs: tz.TZDateTime(
          location,
          date.year,
          date.month,
          date.day,
          hour,
          minute,
        ).millisecondsSinceEpoch,
      );
    }
    if (lower == null) {
      return _scheduledResolutionAt(
        location: location,
        nominalDate: date,
        instantMs: upper,
      );
    }
    var low = lower;
    var high = upper;
    while (high - low > 1) {
      final middle = low + (high - low) ~/ 2;
      if (_localWallMsAt(location, middle) < wallMs) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return _scheduledResolutionAt(
      location: location,
      nominalDate: date,
      instantMs: high,
    );
  }

  /// First valid instant of [date] in [location], in UTC milliseconds.
  ///
  /// A repeated midnight resolves to the earliest occurrence and a skipped one
  /// resolves to the first moment after it, which is the next valid local time.
  int firstMomentOfDayMs({
    required tz.Location location,
    required DateTime date,
  }) {
    final wallMs = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).millisecondsSinceEpoch;
    const dayMs = Duration.millisecondsPerDay;
    final offsets = <int>{
      for (final probe in <int>[wallMs - dayMs, wallMs, wallMs + dayMs])
        tz.TZDateTime.fromMillisecondsSinceEpoch(
          location,
          probe,
        ).timeZoneOffset.inMilliseconds,
    };
    int? earliest;
    for (final offset in offsets) {
      final candidate = wallMs - offset;
      if (_isExactDayStart(location, candidate, date) &&
          (earliest == null || candidate < earliest)) {
        earliest = candidate;
      }
    }
    if (earliest != null) {
      return earliest;
    }
    // Midnight does not exist in this zone on that date; the calendar
    // normalises to the first valid moment after the nominal start.
    return tz.TZDateTime(
      location,
      date.year,
      date.month,
      date.day,
    ).millisecondsSinceEpoch;
  }

  /// Renders [instantMs] in [timezoneId] as a ledger style wall clock.
  ///
  /// Used only for display. The recorded values of a transaction are never
  /// rewritten to the reconciliation zone.
  LedgerTime wallClockAt({required int instantMs, required String timezoneId}) {
    final location = _location(timezoneId);
    return _fromTz(tz.TZDateTime.fromMillisecondsSinceEpoch(location, instantMs));
  }

  /// Local wall clock of [instantMs] expressed as naive UTC milliseconds.
  static int _localWallMsAt(tz.Location location, int instantMs) {
    final local = tz.TZDateTime.fromMillisecondsSinceEpoch(location, instantMs);
    return DateTime.utc(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
      local.second,
      local.millisecond,
    ).millisecondsSinceEpoch;
  }

  static bool _isSameDate(tz.TZDateTime value, DateTime date) =>
      value.year == date.year &&
      value.month == date.month &&
      value.day == date.day;

  ScheduledMomentResolution _scheduledResolutionAt({
    required tz.Location location,
    required DateTime nominalDate,
    required int instantMs,
  }) {
    final local = tz.TZDateTime.fromMillisecondsSinceEpoch(location, instantMs);
    return ScheduledMomentResolution(
      nominalDate: nominalDate,
      occurredAtMs: instantMs,
      timezoneId: location.name,
      utcOffsetMinutes: local.timeZoneOffset.inMinutes,
      actualLocalDate: formatLocalDate(
        DateTime.utc(local.year, local.month, local.day),
      ),
    );
  }

  static bool _isExactDayStart(
    tz.Location location,
    int instantMs,
    DateTime date,
  ) {
    final local = tz.TZDateTime.fromMillisecondsSinceEpoch(location, instantMs);
    return local.year == date.year &&
        local.month == date.month &&
        local.day == date.day &&
        local.hour == 0 &&
        local.minute == 0 &&
        local.second == 0 &&
        local.millisecond == 0;
  }

  static DateTime? _parseStrictDate(String value) {
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})$',
    ).firstMatch(value.trim());
    if (match == null) {
      return null;
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (year < 1 || year > 9999) {
      return null;
    }
    final parsed = DateTime.utc(year, month, day);
    // DateTime normalises 2026-02-30 into March; explicit input must not.
    if (parsed.year != year ||
        parsed.month != month ||
        parsed.day != day) {
      return null;
    }
    return parsed;
  }

  LedgerTime _fromTz(tz.TZDateTime value) {
    return LedgerTime(
      occurredAtMs: value.millisecondsSinceEpoch,
      timezoneId: value.location.name,
      utcOffsetMinutes: value.timeZoneOffset.inMinutes,
      localWall: DateTime.utc(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
        value.second,
      ),
    );
  }

  tz.Location _location(String timezoneId) {
    final raw = timezoneId.trim();
    if (raw.isNotEmpty) {
      if (raw == 'UTC') {
        return tz.UTC;
      }
      try {
        return tz.getLocation(raw);
      } on tz.LocationNotFoundException {
        final fixed = _fixedOffsetLocation(raw);
        if (fixed != null) {
          return fixed;
        }
      }
    }
    return tz.UTC;
  }

  /// Handles platform values such as `GMT+08:00` or `UTC+0530` that are not
  /// IANA identifiers.
  tz.Location? _fixedOffsetLocation(String value) {
    final match = RegExp(r'^(?:GMT|UTC)([+-])(\d{1,2}):?(\d{2})?$')
        .firstMatch(value);
    if (match == null) {
      return null;
    }
    final sign = match.group(1) == '-' ? -1 : 1;
    final hours = int.parse(match.group(2)!);
    final minutes = int.tryParse(match.group(3) ?? '') ?? 0;
    if (hours > 14 || minutes > 59) {
      return null;
    }
    final totalMinutes = sign * (hours * 60 + minutes);
    return tz.Location(value, const <int>[], const <int>[], <tz.TimeZone>[
      tz.TimeZone(
        Duration(minutes: totalMinutes),
        isDst: false,
        abbreviation: value,
      ),
    ]);
  }
}
