/// A moment in time together with the wall clock and zone it was recorded in.
///
/// The ledger persists [occurredAtMs], [timezoneId], [utcOffsetMinutes] and
/// [localDate]. Everything the UI shows about a saved transaction is derived
/// from these values, so a later device time zone change never rewrites
/// history.
class LedgerTime {
  LedgerTime({
    required this.occurredAtMs,
    required this.timezoneId,
    required this.utcOffsetMinutes,
    required this.localWall,
  }) : localDate = _formatDate(localWall);

  /// UTC Unix milliseconds of the recorded instant.
  final int occurredAtMs;

  /// IANA zone identifier the user selected when saving.
  final String timezoneId;

  /// Offset of [timezoneId] at [occurredAtMs], in minutes east of UTC.
  final int utcOffsetMinutes;

  /// Wall clock components represented as a UTC `DateTime` so formatting never
  /// depends on the device zone.
  final DateTime localWall;

  /// Fixed width `YYYY-MM-DD` local date.
  final String localDate;

  String get localTimeLabel =>
      '${_twoDigits(localWall.hour)}:${_twoDigits(localWall.minute)}';

  String get localDateTimeLabel => '$localDate $localTimeLabel';

  String get offsetLabel {
    final sign = utcOffsetMinutes < 0 ? '-' : '+';
    final absolute = utcOffsetMinutes.abs();
    return '$sign${_twoDigits(absolute ~/ 60)}:${_twoDigits(absolute % 60)}';
  }

  static String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${_twoDigits(value.month)}-${_twoDigits(value.day)}';

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}

/// Parses a fixed width `YYYY-MM-DD` local date into calendar components.
DateTime parseLocalDate(String value) {
  final parts = value.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid local date: $value');
  }
  return DateTime.utc(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Formats calendar components as `YYYY-MM-DD`.
String formatLocalDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
