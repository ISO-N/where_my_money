import 'package:timezone/timezone.dart' as tz;

import '../../core/time/ledger_calendar.dart';
import '../../domain/value_objects/positive_rational.dart';

const supportedDateFormats = <String>[
  'yyyy-MM-dd',
  'yyyy/MM/dd',
  'yyyy年MM月dd日',
  'MM/dd/yyyy',
  'dd/MM/yyyy',
];

String weekStartLabel(int day) => switch (day) {
  1 => '周一',
  2 => '周二',
  3 => '周三',
  4 => '周四',
  5 => '周五',
  6 => '周六',
  7 => '周日',
  _ => '周一',
};

LocalDate addDays(LocalDate date, int days) {
  final shifted = DateTime.utc(date.year, date.month, date.day + days);
  return LocalDate(shifted.year, shifted.month, shifted.day);
}

LocalDate previousDate(LocalDate date) => addDays(date, -1);

int isoWeekday(LocalDate date) =>
    DateTime.utc(date.year, date.month, date.day).weekday;

String weekdayLabel(LocalDate date) => switch (isoWeekday(date)) {
  1 => '周一',
  2 => '周二',
  3 => '周三',
  4 => '周四',
  5 => '周五',
  6 => '周六',
  _ => '周日',
};

LocalDate weekStart(LocalDate date, int weekStartsOn) =>
    addDays(date, -((isoWeekday(date) - weekStartsOn + 7) % 7));

({LocalDate start, LocalDate endInclusive}) weekRange(
  LocalDate date,
  int weekStartsOn,
) {
  final start = weekStart(date, weekStartsOn);
  return (start: start, endInclusive: addDays(start, 6));
}

String _groupDigits(BigInt magnitude) {
  final text = magnitude.toString();
  if (text.length <= 3) return text;
  final first = text.length % 3;
  final parts = <String>[];
  var index = 0;
  if (first != 0) {
    parts.add(text.substring(0, first));
    index = first;
  }
  while (index < text.length) {
    parts.add(text.substring(index, index + 3));
    index += 3;
  }
  return parts.join(',');
}

String formatMinor(BigInt value, {bool grouping = true}) {
  final magnitude = value.abs();
  final whole = magnitude ~/ BigInt.from(100);
  final fraction = (magnitude % BigInt.from(100)).toString().padLeft(2, '0');
  final wholeText = grouping ? _groupDigits(whole) : whole.toString();
  return '${value.isNegative ? '-' : ''}$wholeText.$fraction';
}

String formatMinorInt(int value, {bool grouping = true}) =>
    formatMinor(BigInt.from(value), grouping: grouping);

String formatDate(LocalDate date, {String pattern = 'yyyy-MM-dd'}) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return pattern
      .replaceAll('yyyy', year)
      .replaceAll('MM', month)
      .replaceAll('dd', day);
}

String formatYearMonth(int year, int month, {String pattern = 'yyyy-MM-dd'}) {
  final yearText = year.toString().padLeft(4, '0');
  final monthText = month.toString().padLeft(2, '0');
  return switch (pattern) {
    'yyyy/MM/dd' => '$yearText/$monthText',
    'yyyy年MM月dd日' => '$yearText年$monthText月',
    'MM/dd/yyyy' => '$monthText/$yearText',
    'dd/MM/yyyy' => '$monthText/$yearText',
    _ => '$yearText-$monthText',
  };
}

String formatLocalDateTime(
  int unixMs,
  String timezone, {
  String dateFormat = 'yyyy-MM-dd',
  bool includeSeconds = true,
  bool includeMilliseconds = false,
}) {
  final local = tz.TZDateTime.fromMillisecondsSinceEpoch(
    LedgerCalendar(timezone).location,
    unixMs,
  );
  final date = LocalDate(local.year, local.month, local.day);
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  final second = local.second.toString().padLeft(2, '0');
  final millis = local.millisecond.toString().padLeft(3, '0');
  final time = includeMilliseconds
      ? '$hour:$minute:$second.$millis'
      : includeSeconds
      ? '$hour:$minute:$second'
      : '$hour:$minute';
  return '${formatDate(date, pattern: dateFormat)} $time';
}

/// Exact decimal text when the reduced rational terminates, otherwise `n / d`.
String formatPositiveRational(PositiveRational ratio) {
  var denominator = ratio.denominator;
  var twos = 0;
  var fives = 0;
  while (denominator % 2 == 0) {
    denominator ~/= 2;
    twos++;
  }
  while (denominator % 5 == 0) {
    denominator ~/= 5;
    fives++;
  }
  if (denominator != 1) return '${ratio.numerator} / ${ratio.denominator}';
  final digits = twos > fives ? twos : fives;
  if (digits == 0) return ratio.numerator.toString();
  final scale = BigInt.from(10).pow(digits);
  final scaled =
      (BigInt.from(ratio.numerator) * scale) ~/ BigInt.from(ratio.denominator);
  final whole = scaled ~/ scale;
  var fraction = (scaled % scale).toString().padLeft(digits, '0');
  while (fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  return fraction.isEmpty ? whole.toString() : '$whole.$fraction';
}

String visibleMinor(
  BigInt value, {
  required bool hidden,
  bool grouping = true,
}) => hidden ? '••••' : formatMinor(value, grouping: grouping);

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KiB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MiB';
}
