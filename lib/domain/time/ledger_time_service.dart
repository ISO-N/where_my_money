import 'package:timezone/timezone.dart' as tz;

import '../models/ledger_time.dart';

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

  /// All bundled IANA zones, sorted for selection.
  List<String> get availableTimeZoneIds {
    final ids = tz.timeZoneDatabase.locations.keys.toList()..sort();
    return ids;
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
