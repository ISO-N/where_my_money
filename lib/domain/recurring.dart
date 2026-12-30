import 'account.dart';
import 'entry_template.dart';
import 'journal.dart';
import 'presets.dart';
import 'rates.dart';
import 'receipt.dart';

enum RecurringMode {
  automatic('自动入账'),
  confirmation('到期确认');

  const RecurringMode(this.label);
  final String label;
}

const _millisecondsPerDay = 86400000;
final _maxEpochDay = _epochDay(DateTime.utc(9999, 12, 31));

DateTime _calendarDate(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

bool _validDate(int year, int month, int day) {
  if (year < 1 || year > 9999 || month < 1 || month > 12 || day < 1) {
    return false;
  }
  final date = DateTime.utc(year, month, day);
  return date.year == year && date.month == month && date.day == day;
}

int _daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

int _epochDay(DateTime date) =>
    _calendarDate(date).millisecondsSinceEpoch ~/ _millisecondsPerDay;

DateTime _dateFromEpochDay(int day) =>
    DateTime.fromMillisecondsSinceEpoch(day * _millisecondsPerDay, isUtc: true);

/// A calendar recurrence. Occurrences are computed from local dates and never
/// shifted by the device timezone or daylight-saving transitions.
sealed class RecurringFrequency {
  const RecurringFrequency();

  bool get isValid;
  String get validationError;

  void validate() {
    if (!isValid) throw FormatException(validationError);
  }
}

final class RecurringDaily extends RecurringFrequency {
  const RecurringDaily();

  @override
  bool get isValid => true;
  @override
  String get validationError => '请选择有效的重复周期';

  @override
  bool operator ==(Object other) => other is RecurringDaily;
  @override
  int get hashCode => 1;
}

/// Occurs on the start date and then every [intervalDays] calendar dates.
final class RecurringEveryNDays extends RecurringFrequency {
  const RecurringEveryNDays(this.intervalDays);

  final int intervalDays;

  @override
  bool get isValid => intervalDays > 0;
  @override
  String get validationError => '间隔天数必须大于零';

  @override
  bool operator ==(Object other) =>
      other is RecurringEveryNDays && intervalDays == other.intervalDays;
  @override
  int get hashCode => Object.hash(2, intervalDays);
}

/// Weekdays use Dart's convention: Monday is 1 and Sunday is 7.
final class RecurringWeekly extends RecurringFrequency {
  RecurringWeekly(Iterable<int> weekdays)
    : weekdays = List.unmodifiable(weekdays.toSet().toList()..sort());

  final List<int> weekdays;

  @override
  bool get isValid =>
      weekdays.isNotEmpty && weekdays.every((day) => day >= 1 && day <= 7);
  @override
  String get validationError => '请至少选择一个有效星期';

  @override
  bool operator ==(Object other) =>
      other is RecurringWeekly && _sameInts(weekdays, other.weekdays);
  @override
  int get hashCode => Object.hash(3, Object.hashAll(weekdays));
}

/// Explicitly distinguishes a calendar day of month from "N days from month end".
sealed class MonthlyDay {
  const MonthlyDay();

  bool get isValid;
  int? dayFor(int year, int month);
}

final class MonthlyDayOfMonth extends MonthlyDay {
  const MonthlyDayOfMonth(this.day);

  final int day;

  @override
  bool get isValid => day >= 1 && day <= 31;
  @override
  int? dayFor(int year, int month) =>
      day <= _daysInMonth(year, month) ? day : null;

  @override
  bool operator ==(Object other) =>
      other is MonthlyDayOfMonth && other.day == day;
  @override
  int get hashCode => Object.hash(4, day);
  @override
  String toString() => 'MonthlyDayOfMonth($day)';
}

/// Counts backward from the month end; 1 is the last day.
final class MonthlyLastDayOfMonth extends MonthlyDay {
  const MonthlyLastDayOfMonth([this.ordinal = 1]);

  final int ordinal;

  @override
  bool get isValid => ordinal >= 1 && ordinal <= 31;
  @override
  int? dayFor(int year, int month) {
    final day = _daysInMonth(year, month) - ordinal + 1;
    return day >= 1 ? day : null;
  }

  @override
  bool operator ==(Object other) =>
      other is MonthlyLastDayOfMonth && other.ordinal == ordinal;
  @override
  int get hashCode => Object.hash(5, ordinal);
  @override
  String toString() => 'MonthlyLastDayOfMonth($ordinal)';
}

/// A fixed day such as 31 skips shorter months. A month-end option follows
/// each month's actual last day and never rolls over into the next month.
final class RecurringMonthly extends RecurringFrequency {
  RecurringMonthly(Iterable<MonthlyDay> days)
    : days = List.unmodifiable(days.toSet().toList()..sort(_compareMonthly));

  final List<MonthlyDay> days;

  @override
  bool get isValid => days.isNotEmpty && days.every((day) => day.isValid);
  @override
  String get validationError => '请至少选择一个有效的每月日期';

  @override
  bool operator ==(Object other) {
    if (other is! RecurringMonthly || days.length != other.days.length) {
      return false;
    }
    for (var i = 0; i < days.length; i++) {
      if (days[i] != other.days[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(6, Object.hashAll(days));
}

/// Yearly month/day entries skip invalid combinations such as February 30 or
/// February 29 in a common year.
final class RecurringYearly extends RecurringFrequency {
  RecurringYearly(Iterable<({int month, int day})> dates)
    : dates = List.unmodifiable(dates.toSet().toList()..sort(_compareDates));

  final List<({int month, int day})> dates;

  @override
  bool get isValid =>
      dates.isNotEmpty &&
      dates.every(
        (date) =>
            date.month >= 1 &&
            date.month <= 12 &&
            date.day >= 1 &&
            date.day <= (date.month == 2 ? 29 : _daysInMonth(2000, date.month)),
      );
  @override
  String get validationError => '请至少选择一个有效的每年日期';

  @override
  bool operator ==(Object other) {
    if (other is! RecurringYearly || dates.length != other.dates.length) {
      return false;
    }
    for (var i = 0; i < dates.length; i++) {
      if (dates[i].month != other.dates[i].month ||
          dates[i].day != other.dates[i].day) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    7,
    Object.hashAll([for (final date in dates) (date.month, date.day)]),
  );
}

bool _sameInts(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

int _compareMonthly(MonthlyDay a, MonthlyDay b) {
  if (a is MonthlyDayOfMonth && b is MonthlyDayOfMonth) {
    return a.day.compareTo(b.day);
  }
  if (a is MonthlyLastDayOfMonth && b is MonthlyLastDayOfMonth) {
    return a.ordinal.compareTo(b.ordinal);
  }
  return a is MonthlyDayOfMonth ? -1 : 1;
}

int _compareDates(({int day, int month}) a, ({int day, int month}) b) {
  final monthOrder = a.month.compareTo(b.month);
  return monthOrder == 0 ? a.day.compareTo(b.day) : monthOrder;
}

final class RecurringRule {
  RecurringRule({
    required String id,
    this.version = 0,
    required String name,
    required this.template,
    this.enabled = true,
    this.mode = RecurringMode.confirmation,
    required DateTime startDate,
    DateTime? endDate,
    required this.atMinutes,
    required this.utcOffsetMinutes,
    required this.frequency,
  }) : id = id.trim(),
       name = name.trim(),
       startDate = _calendarDate(startDate),
       endDate = endDate == null ? null : _calendarDate(endDate);

  final String id;
  final int version;
  final String name;

  /// A durable template snapshot. It is independent from any manual template
  /// row; deleting a manual template must not alter this rule.
  final EntryTemplate template;
  final bool enabled;
  final RecurringMode mode;

  /// Local calendar dates, stored as UTC-midnight date markers without implying
  /// a UTC offset. Only year, month and day participate in scheduling.
  final DateTime startDate;
  final DateTime? endDate;

  /// Minutes after local midnight, from 00:00 through 23:59.
  final int atMinutes;

  /// Fixed UTC offset in minutes, from -12:00 through +14:00.
  final int utcOffsetMinutes;
  final RecurringFrequency frequency;

  bool get isPaused => !enabled;
  bool get isActive => enabled && scheduleErrors().isEmpty;

  RecurringRule copyWith({
    int? version,
    String? name,
    EntryTemplate? template,
    bool? enabled,
    RecurringMode? mode,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    int? atMinutes,
    int? utcOffsetMinutes,
    RecurringFrequency? frequency,
  }) => RecurringRule(
    id: id,
    version: version ?? this.version,
    name: name ?? this.name,
    template: template ?? this.template,
    enabled: enabled ?? this.enabled,
    mode: mode ?? this.mode,
    startDate: startDate ?? this.startDate,
    endDate: clearEndDate ? null : endDate ?? this.endDate,
    atMinutes: atMinutes ?? this.atMinutes,
    utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
    frequency: frequency ?? this.frequency,
  );

  List<String> scheduleErrors() {
    final errors = <String>[];
    if (id.isEmpty) errors.add('请填写周期规则标识');
    if (version < 0) errors.add('规则版本不能为负数');
    if (name.isEmpty) errors.add('请填写周期规则名称');
    if (!frequency.isValid) errors.add(frequency.validationError);
    if (atMinutes < 0 || atMinutes >= 24 * 60) {
      errors.add('计划时刻应在当天 00:00 至 23:59 之间');
    }
    if (utcOffsetMinutes < -720 || utcOffsetMinutes > 840) {
      errors.add('UTC 偏移应在 -12:00 至 +14:00 之间');
    }
    if (startDate.year < 1 || startDate.year > 9999) {
      errors.add('请选择有效的开始日期');
    }
    if (endDate != null &&
        (endDate!.year < 1 ||
            endDate!.year > 9999 ||
            endDate!.isBefore(startDate))) {
      errors.add('结束日期不能早于开始日期');
    }
    return List.unmodifiable(errors);
  }

  void validateSyntax() {
    final errors = scheduleErrors();
    if (errors.isNotEmpty) throw FormatException(errors.first);
  }

  /// Validates the schedule and fixed account/ledger references. Confirmation
  /// rules may retain blank amounts and incomplete draft items; automatic rules
  /// must be able to build an [Entry] that passes [Entry.validate].
  void validate(Map<String, Account> accounts, List<Ledger> books) {
    validateSyntax();
    _requireFixedTargets(template);
    template.validate(accounts, books);
    if (mode == RecurringMode.automatic) {
      _buildEntryFromOccurrence(
        rule: this,
        plannedTime: _plannedUtc(startDate),
        accounts: accounts,
        fx: const {},
        id: null,
        requireOccurrence: false,
      );
    }
  }

  bool occursOn(DateTime localDate) {
    validateSyntax();
    final date = _calendarDate(localDate);
    if (date.isBefore(startDate) || endDate != null && date.isAfter(endDate!)) {
      return false;
    }
    return switch (frequency) {
      RecurringDaily() => true,
      RecurringEveryNDays(:final intervalDays) =>
        (_epochDay(date) - _epochDay(startDate)) % intervalDays == 0,
      RecurringWeekly(:final weekdays) => weekdays.contains(date.weekday),
      RecurringMonthly(:final days) => days.any(
        (day) => day.dayFor(date.year, date.month) == date.day,
      ),
      RecurringYearly(:final dates) => dates.any(
        (entry) => entry.month == date.month && entry.day == date.day,
      ),
    };
  }

  /// Converts a local calendar date and fixed offset into its UTC instant.
  DateTime plannedUtc(DateTime localDate) {
    validateSyntax();
    return _plannedUtc(_calendarDate(localDate));
  }

  DateTime _plannedUtc(DateTime localDate) => DateTime.utc(
    localDate.year,
    localDate.month,
    localDate.day,
    atMinutes ~/ 60,
    atMinutes % 60,
  ).subtract(Duration(minutes: utcOffsetMinutes));

  Entry buildEntry({
    required DateTime plannedTime,
    required Map<String, Account> accounts,
    List<Ledger>? books,
    Map<String, Quote> fx = const {},
    String? id,
  }) => buildEntryFromOccurrence(
    rule: this,
    plannedTime: plannedTime,
    accounts: accounts,
    books: books,
    fx: fx,
    id: id,
  );
}

void _requireFixedTargets(EntryTemplate template) {
  if (template.book == null) {
    throw const FormatException('周期规则必须指定固定账本');
  }
  if (template.payments.isEmpty) {
    throw const FormatException('周期规则必须指定固定账户');
  }
}

/// Deterministic schedule over Gregorian local dates. All range endpoints are
/// calendar dates; only their year, month and day are used.
class RecurringSchedule {
  RecurringSchedule(this.rule);

  final RecurringRule rule;

  /// Lazily yields occurrences between two local calendar dates. Both date
  /// boundaries are inclusive unless explicitly excluded. The start/end dates
  /// saved on [rule] also apply.
  Iterable<RecurringOccurrence> between(
    DateTime from,
    DateTime to, {
    bool includeStart = true,
    bool includeEnd = true,
  }) sync* {
    rule.validateSyntax();
    if (!rule.enabled) return;

    final requestedStart = _calendarDate(from);
    final requestedEnd = _calendarDate(to);
    if (requestedEnd.isBefore(requestedStart)) return;

    var first = rule.startDate.isAfter(requestedStart)
        ? rule.startDate
        : requestedStart;
    final last = rule.endDate != null && rule.endDate!.isBefore(requestedEnd)
        ? rule.endDate!
        : requestedEnd;

    if (!includeStart && first.isAtSameMomentAs(requestedStart)) {
      final days = _epochDay(first) + 1;
      if (days > _maxEpochDay) return;
      first = _dateFromEpochDay(days);
    }
    var upper = last;
    if (!includeEnd && upper.isAtSameMomentAs(requestedEnd)) {
      final days = _epochDay(upper) - 1;
      if (days < _epochDay(rule.startDate)) return;
      upper = _dateFromEpochDay(days);
    }
    if (first.isAfter(upper)) return;

    switch (rule.frequency) {
      case RecurringDaily():
        yield* _daily(first, upper);
      case RecurringEveryNDays(:final intervalDays):
        yield* _everyNDays(first, upper, intervalDays);
      case RecurringWeekly(:final weekdays):
        yield* _weekly(first, upper, weekdays);
      case RecurringMonthly(:final days):
        yield* _monthly(first, upper, days);
      case RecurringYearly(:final dates):
        yield* _yearly(first, upper, dates);
    }
  }

  /// Returns at most [limit] occurrences whose planned UTC instant is due at
  /// [now]. Pass the previous page's [RecurringOccurrencePage.nextAfter] to
  /// continue without scanning earlier history. A `complete` value of false
  /// means at least one more due occurrence exists and callers must continue.
  RecurringOccurrencePage dueThrough(
    DateTime now, {
    DateTime? after,
    int limit = 100,
  }) {
    if (limit <= 0) throw const FormatException('分页大小必须大于零');
    rule.validateSyntax();
    if (!rule.enabled) {
      return RecurringOccurrencePage(const [], complete: true);
    }

    final nowUtc = now.toUtc();
    final localNow = nowUtc.add(Duration(minutes: rule.utcOffsetMinutes));
    final today = _calendarDate(localNow);
    var scanFrom = rule.startDate;
    final afterUtc = after?.toUtc();
    if (afterUtc != null) {
      final localAfter = afterUtc.add(Duration(minutes: rule.utcOffsetMinutes));
      final afterDate = _calendarDate(localAfter);
      if (afterDate.isAfter(scanFrom)) scanFrom = afterDate;
    }

    final result = <RecurringOccurrence>[];
    for (final occurrence in between(scanFrom, today)) {
      if (occurrence.plannedTime.isAfter(nowUtc)) continue;
      if (afterUtc != null && !occurrence.plannedTime.isAfter(afterUtc)) {
        continue;
      }
      if (result.length == limit) {
        return RecurringOccurrencePage(result, complete: false);
      }
      result.add(occurrence);
    }
    return RecurringOccurrencePage(result, complete: true);
  }

  Iterable<RecurringOccurrence> _daily(DateTime first, DateTime last) sync* {
    var day = _epochDay(first);
    final end = _epochDay(last);
    while (day <= end) {
      yield _occurrence(_dateFromEpochDay(day));
      day++;
    }
  }

  Iterable<RecurringOccurrence> _everyNDays(
    DateTime first,
    DateTime last,
    int intervalDays,
  ) sync* {
    final anchor = _epochDay(rule.startDate);
    final firstDay = _epochDay(first);
    final end = _epochDay(last);
    final delta = firstDay - anchor;
    final periods = delta <= 0 ? 0 : (delta + intervalDays - 1) ~/ intervalDays;
    if (periods > 0 && intervalDays > (_maxEpochDay - anchor) ~/ periods) {
      return;
    }
    var day = anchor + periods * intervalDays;
    while (day <= end) {
      yield _occurrence(_dateFromEpochDay(day));
      if (intervalDays > end - day) break;
      day += intervalDays;
    }
  }

  Iterable<RecurringOccurrence> _weekly(
    DateTime first,
    DateTime last,
    List<int> weekdays,
  ) sync* {
    final firstDay = _epochDay(first);
    final end = _epochDay(last);
    var weekStart = firstDay - (first.weekday - 1);
    while (weekStart <= end) {
      for (final weekday in weekdays) {
        final day = weekStart + weekday - 1;
        if (day >= firstDay && day <= end) {
          yield _occurrence(_dateFromEpochDay(day));
        }
      }
      if (weekStart > end - 7) break;
      weekStart += 7;
    }
  }

  Iterable<RecurringOccurrence> _monthly(
    DateTime first,
    DateTime last,
    List<MonthlyDay> days,
  ) sync* {
    final firstDay = _epochDay(first);
    final end = _epochDay(last);
    var year = first.year;
    var month = first.month;
    while (year < last.year || year == last.year && month <= last.month) {
      final dates = <int>{};
      for (final option in days) {
        final day = option.dayFor(year, month);
        if (day != null) dates.add(day);
      }
      final sorted = dates.toList()..sort();
      for (final day in sorted) {
        final epochDay = _epochDay(DateTime.utc(year, month, day));
        if (epochDay >= firstDay && epochDay <= end) {
          yield _occurrence(DateTime.utc(year, month, day));
        }
      }
      if (month == 12) {
        year++;
        month = 1;
      } else {
        month++;
      }
    }
  }

  Iterable<RecurringOccurrence> _yearly(
    DateTime first,
    DateTime last,
    List<({int day, int month})> dates,
  ) sync* {
    final firstDay = _epochDay(first);
    final end = _epochDay(last);
    for (var year = first.year; year <= last.year; year++) {
      for (final date in dates) {
        if (!_validDate(year, date.month, date.day)) continue;
        final day = DateTime.utc(year, date.month, date.day);
        final epochDay = _epochDay(day);
        if (epochDay >= firstDay && epochDay <= end) {
          yield _occurrence(day);
        }
      }
    }
  }

  RecurringOccurrence _occurrence(DateTime localDate) =>
      RecurringOccurrence._unchecked(
        rule,
        localDate,
        rule._plannedUtc(localDate),
      );
}

class RecurringOccurrencePage {
  RecurringOccurrencePage(
    Iterable<RecurringOccurrence> occurrences, {
    required this.complete,
  }) : occurrences = List.unmodifiable(occurrences);

  final List<RecurringOccurrence> occurrences;
  final bool complete;

  /// The last scheduled UTC instant in this page, suitable for the next
  /// [RecurringSchedule.dueThrough] call after the page is handled successfully.
  DateTime? get nextAfter =>
      occurrences.isEmpty ? null : occurrences.last.plannedTime;
}

final class RecurringOccurrence {
  RecurringOccurrence._unchecked(this.rule, this.localDate, this.plannedTime)
    : key = _occurrenceKey(rule.id, plannedTime);

  factory RecurringOccurrence.fromRule(RecurringRule rule, DateTime localDate) {
    final date = _calendarDate(localDate);
    if (!rule.occursOn(date)) {
      throw const FormatException('计划日期不属于该周期规则');
    }
    return RecurringOccurrence._unchecked(rule, date, rule.plannedUtc(date));
  }

  final RecurringRule rule;

  /// The rule's local calendar date (stored as a UTC-midnight marker).
  final DateTime localDate;

  /// The scheduled UTC instant, computed from fixed offset without DST shifts.
  final DateTime plannedTime;

  /// Stable identity for persistence, retry and future sync de-duplication.
  final String key;
  String get ruleId => rule.id;
  RecurringMode get mode => rule.mode;
  bool get awaitsConfirmation => mode == RecurringMode.confirmation;

  Entry buildEntry({
    required Map<String, Account> accounts,
    List<Ledger>? books,
    Map<String, Quote> fx = const {},
    String? id,
  }) => buildEntryFromOccurrence(
    rule: rule,
    plannedTime: plannedTime,
    accounts: accounts,
    books: books,
    fx: fx,
    id: id,
  );
}

/// `ruleId@plannedUtcMilliseconds` is deterministic across restarts and does
/// not depend on the device timezone.
String occurrenceKey(String ruleId, DateTime plannedTime) =>
    _occurrenceKey(ruleId, plannedTime.toUtc());

String _occurrenceKey(String ruleId, DateTime plannedUtc) {
  if (ruleId.isEmpty) throw const FormatException('周期规则标识不能为空');
  return '$ruleId@${plannedUtc.millisecondsSinceEpoch}';
}

enum RecurringOccurrenceStatus { pending, posted, failed, skipped }

/// Small persistence-ready state for one scheduled occurrence. The unique
/// [key] prevents duplicate entries after retry, restart or future sync.
class RecurringOccurrenceState {
  RecurringOccurrenceState({
    required this.key,
    required this.ruleId,
    required DateTime plannedTime,
    required this.status,
    this.entryId,
    this.error,
  }) : plannedTime = plannedTime.toUtc();

  factory RecurringOccurrenceState.pending(RecurringOccurrence occurrence) {
    if (!occurrence.awaitsConfirmation) {
      throw const FormatException('只有到期确认规则会生成待确认期次');
    }
    return RecurringOccurrenceState(
      key: occurrence.key,
      ruleId: occurrence.ruleId,
      plannedTime: occurrence.plannedTime,
      status: RecurringOccurrenceStatus.pending,
    );
  }

  factory RecurringOccurrenceState.posted(
    RecurringOccurrence occurrence, {
    required String entryId,
  }) => RecurringOccurrenceState(
    key: occurrence.key,
    ruleId: occurrence.ruleId,
    plannedTime: occurrence.plannedTime,
    status: RecurringOccurrenceStatus.posted,
    entryId: entryId,
  );

  factory RecurringOccurrenceState.failed(
    RecurringOccurrence occurrence, {
    String? error,
  }) {
    if (occurrence.mode != RecurringMode.automatic) {
      throw const FormatException('只有自动入账期次会记录入账失败');
    }
    return RecurringOccurrenceState(
      key: occurrence.key,
      ruleId: occurrence.ruleId,
      plannedTime: occurrence.plannedTime,
      status: RecurringOccurrenceStatus.failed,
      error: error,
    );
  }

  final String key;
  final String ruleId;
  final DateTime plannedTime;
  final RecurringOccurrenceStatus status;
  final String? entryId;
  final String? error;

  bool get retryable => status == RecurringOccurrenceStatus.failed;

  void validate() {
    if (key != occurrenceKey(ruleId, plannedTime)) {
      throw const FormatException('周期期次键与计划时间不符');
    }
    switch (status) {
      case RecurringOccurrenceStatus.pending:
      case RecurringOccurrenceStatus.skipped:
        if (entryId != null || error != null) {
          throw const FormatException('待确认期次不应关联交易或错误');
        }
      case RecurringOccurrenceStatus.failed:
        if (entryId != null) {
          throw const FormatException('失败的期次不应关联交易');
        }
      case RecurringOccurrenceStatus.posted:
        if (entryId == null || entryId!.trim().isEmpty || error != null) {
          throw const FormatException('已入账期次必须关联交易');
        }
    }
  }
}

class RecurringTask {
  const RecurringTask(this.occurrence, this.state);
  final RecurringOccurrence occurrence;
  final RecurringOccurrenceState state;
  String get key => state.key;
  RecurringRule get rule => occurrence.rule;
  bool get needsAction =>
      state.status == RecurringOccurrenceStatus.pending ||
      state.status == RecurringOccurrenceStatus.failed;
}

/// Builds a normal, postable [Entry] from a rule occurrence. Callers provide
/// any exchange-rate snapshot to save with it; an empty [fx] map preserves the
/// original currency and lets later reporting mark missing conversion rates.
Entry buildEntryFromOccurrence({
  required RecurringRule rule,
  required DateTime plannedTime,
  required Map<String, Account> accounts,
  List<Ledger>? books,
  Map<String, Quote> fx = const {},
  String? id,
}) {
  rule.validateSyntax();
  _requireFixedTargets(rule.template);
  if (books != null) rule.template.validate(accounts, books);
  return _buildEntryFromOccurrence(
    rule: rule,
    plannedTime: plannedTime,
    accounts: accounts,
    fx: fx,
    id: id,
    requireOccurrence: true,
  );
}

Entry _buildEntryFromOccurrence({
  required RecurringRule rule,
  required DateTime plannedTime,
  required Map<String, Account> accounts,
  required Map<String, Quote> fx,
  required String? id,
  required bool requireOccurrence,
}) {
  final template = rule.template;
  final book = template.book;
  if (book == null) throw const FormatException('周期规则必须指定固定账本');
  if (template.payments.isEmpty) {
    throw const FormatException('周期规则必须指定固定账户');
  }
  final total = template.total;
  if (total == null || total <= 0) {
    throw const FormatException('周期规则缺少有效金额');
  }

  final planned = plannedTime.toUtc();
  final local = planned.add(Duration(minutes: rule.utcOffsetMinutes));
  final localDate = _calendarDate(local);
  if (!planned.isAtSameMomentAs(rule._plannedUtc(localDate))) {
    throw const FormatException('计划时间与规则的固定时区和时刻不符');
  }
  if (requireOccurrence && !rule.occursOn(localDate)) {
    throw const FormatException('计划时间不属于该周期规则');
  }

  final items = template.items.isEmpty
      ? [
          Item(
            template.title.isNotEmpty
                ? template.title
                : template.category.label,
            total,
            1000,
            book,
            template.category,
          ),
        ]
      : [for (final item in template.items) item];
  for (final item in items) {
    if (item.needsInput || !item.validFor(template.type)) {
      throw const FormatException('周期规则明细未填写完整或无效');
    }
  }
  if (!ReceiptTotals(items, total).valid) {
    throw const FormatException('周期规则明细合计与整单金额不符');
  }

  final movements = <Movement>[];
  if (template.type == CategoryType.transfer) {
    if (template.payments.length != 2) {
      throw const FormatException('自动转账周期规则需要两个有效账户');
    }
    final source = accounts[template.payments[0].account];
    final destination = accounts[template.payments[1].account];
    if (source == null || destination == null) {
      throw const FormatException('周期规则引用了无效账户');
    }
    if (source.code != template.code) {
      throw const FormatException('周期规则转出账户币种应与交易币种一致');
    }
    final destinationActual = destination.code == template.code
        ? total
        : template.payments[1].actual;
    if (destinationActual == null || destinationActual <= 0) {
      throw const FormatException('请填写转入账户的实际到账金额');
    }
    movements
      ..add(Movement(template.payments[0].account, -total, total))
      ..add(Movement(template.payments[1].account, destinationActual, total));
  } else {
    final incoming = template.type == CategoryType.income;
    for (final payment in template.payments) {
      final account = accounts[payment.account];
      if (account == null) {
        throw const FormatException('周期规则引用了无效账户');
      }
      final settled = template.payments.length == 1 ? total : payment.settled;
      if (settled == null || settled <= 0) {
        throw const FormatException('请填写各账户的收付金额');
      }
      final actual = account.code == template.code ? settled : payment.actual;
      if (actual == null || actual <= 0) {
        throw const FormatException('请填写外币账户的实际收付金额');
      }
      movements.add(
        Movement(payment.account, incoming ? actual : -actual, settled),
      );
    }
  }

  final entry = Entry(
    id: id ?? occurrenceKey(rule.id, planned),
    type: template.type,
    time: planned,
    offset: rule.utcOffsetMinutes,
    code: template.code,
    total: total,
    title: template.title,
    note: template.note,
    movements: movements,
    items: items,
    fx: fx,
  );
  entry.validate(accounts);
  return entry;
}
