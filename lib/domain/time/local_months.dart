/// Calendar arithmetic over local dates.
///
/// Month lengths and month bounds are one rule: statistics periods, the
/// overview plan, account statement days and scheduled plans all read them
/// here instead of re-deriving the same `DateTime.utc(year, month + 1, 0)`.
library;

/// Days in [month] of [year], counting February in leap years.
int daysInMonth(int year, int month) {
  return DateTime.utc(year, month + 1, 0).day;
}

/// Inclusive first and last day of [month] in [year].
({DateTime first, DateTime last}) monthBounds(int year, int month) {
  return (
    first: DateTime.utc(year, month, 1),
    last: DateTime.utc(year, month, daysInMonth(year, month)),
  );
}

/// Inclusive bounds of a [months] long sequence ending in the month of [today].
({DateTime first, DateTime last}) trailingMonthBounds({
  required DateTime today,
  required int months,
}) {
  final bounds = monthBounds(today.year, today.month);
  return (
    first: DateTime.utc(today.year, today.month - (months - 1), 1),
    last: bounds.last,
  );
}
