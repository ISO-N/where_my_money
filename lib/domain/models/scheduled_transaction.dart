import 'ledger_time.dart';
import 'transaction_kind.dart';
import 'transaction_template.dart';

/// Recurrence rule kind of one scheduled plan.
enum ScheduledFrequency {
  daily('daily', '每日'),
  weekly('weekly', '每周'),
  monthly('monthly', '每月'),
  yearly('yearly', '每年'),
  everyNDays('every_n_days', '每 N 天');

  const ScheduledFrequency(this.code, this.label);

  final String code;
  final String label;

  static ScheduledFrequency? fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) {
        return value;
      }
    }
    return null;
  }

  bool get usesWeekdays => this == ScheduledFrequency.weekly;
  bool get usesMonthDays => this == ScheduledFrequency.monthly;
  bool get usesYearlyDate => this == ScheduledFrequency.yearly;
  bool get usesIntervalDays => this == ScheduledFrequency.everyNDays;
}

/// One selectable day of a monthly rule.
///
/// A fixed day stays between 1 and 28 so every month can match it; the month end
/// and the last two days are counted backwards from the real length of the
/// month, which is why they are stored as their own options instead of numbers.
sealed class MonthDayOption {
  const MonthDayOption();

  const factory MonthDayOption.fixedDay(int day) = FixedMonthDay;
  const factory MonthDayOption.monthEnd() = MonthEndDay;
  const factory MonthDayOption.secondLastDay() = SecondLastMonthDay;
  const factory MonthDayOption.thirdLastDay() = ThirdLastMonthDay;

  /// Stable value stored in `scheduled_plan_rule_values`.
  int get storedValue;

  String get label;

  /// Reads a stored value, rejecting values the rules do not allow.
  static MonthDayOption? fromStoredValue(int value) {
    if (value >= 1 && value <= 28) {
      return MonthDayOption.fixedDay(value);
    }
    return switch (value) {
      29 => const MonthDayOption.monthEnd(),
      30 => const MonthDayOption.secondLastDay(),
      31 => const MonthDayOption.thirdLastDay(),
      _ => null,
    };
  }

  /// Days this option selects inside [year] and [month].
  Set<int> daysIn(int year, int month) {
    final length = daysInMonth(year, month);
    return switch (this) {
      FixedMonthDay(:final day) => <int>{day},
      MonthEndDay() => <int>{length},
      SecondLastMonthDay() => <int>{length - 1},
      ThirdLastMonthDay() => <int>{length - 2},
    };
  }
}

final class FixedMonthDay extends MonthDayOption {
  const FixedMonthDay(this.day);

  final int day;

  @override
  int get storedValue => day;

  @override
  String get label => '$day 日';

  @override
  bool operator ==(Object other) =>
      other is FixedMonthDay && other.day == day;

  @override
  int get hashCode => day.hashCode;
}

final class MonthEndDay extends MonthDayOption {
  const MonthEndDay();

  @override
  int get storedValue => 29;

  @override
  String get label => '月末';

  @override
  bool operator ==(Object other) => other is MonthEndDay;

  @override
  int get hashCode => 29.hashCode;
}

final class SecondLastMonthDay extends MonthDayOption {
  const SecondLastMonthDay();

  @override
  int get storedValue => 30;

  @override
  String get label => '倒数第 2 日';

  @override
  bool operator ==(Object other) => other is SecondLastMonthDay;

  @override
  int get hashCode => 30.hashCode;
}

final class ThirdLastMonthDay extends MonthDayOption {
  const ThirdLastMonthDay();

  @override
  int get storedValue => 31;

  @override
  String get label => '倒数第 3 日';

  @override
  bool operator ==(Object other) => other is ThirdLastMonthDay;

  @override
  int get hashCode => 31.hashCode;
}

/// One month and day of a yearly rule.
///
/// February 29 is allowed even though it only matches in leap years, matching
/// the product rule "only leap years match 29 February".
class YearlyDate {
  const YearlyDate(this.month, this.day);

  final int month;
  final int day;

  /// Stable value stored in `scheduled_plan_rule_values` (`month * 100 + day`).
  int get storedValue => month * 100 + day;

  String get label => '$month 月 $day 日';

  static YearlyDate? fromStoredValue(int value) {
    final month = value ~/ 100;
    final day = value % 100;
    if (month < 1 || month > 12 || day < 1) {
      return null;
    }
    // Any month accepts the last day it can have in a leap year.
    if (day > daysInMonth(2000, month)) {
      return null;
    }
    return YearlyDate(month, day);
  }

  @override
  bool operator ==(Object other) =>
      other is YearlyDate && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(month, day);
}

/// Complete recurrence rule of one plan.
class ScheduledRule {
  const ScheduledRule({
    required this.frequency,
    this.weekdays = const <int>{},
    this.monthDays = const <MonthDayOption>{},
    this.yearlyDate,
    this.intervalDays,
  });

  final ScheduledFrequency frequency;

  /// ISO weekdays, 1 Monday to 7 Sunday, of a weekly rule.
  final Set<int> weekdays;

  /// Selected monthly options, always at least one for a monthly rule.
  final Set<MonthDayOption> monthDays;

  final YearlyDate? yearlyDate;

  /// Positive day interval of an `everyNDays` rule.
  final int? intervalDays;

  /// Rule values that do not apply to [frequency] are dropped.
  Set<int> get storedValues {
    return switch (frequency) {
      ScheduledFrequency.weekly => <int>{
        for (final day in weekdays)
          if (day >= 1 && day <= 7) day,
      },
      ScheduledFrequency.monthly => <int>{
        for (final option in monthDays) option.storedValue,
      },
      ScheduledFrequency.yearly => <int>{
        if (yearlyDate != null) yearlyDate!.storedValue,
      },
      ScheduledFrequency.daily ||
      ScheduledFrequency.everyNDays => const <int>{},
    };
  }

  @override
  bool operator ==(Object other) {
    if (other is! ScheduledRule || other.frequency != frequency) {
      return false;
    }
    return other.storedValues.length == storedValues.length &&
        other.storedValues.containsAll(storedValues) &&
        other.intervalDays == intervalDays;
  }

  @override
  int get hashCode =>
      Object.hash(frequency, intervalDays, Object.hashAllUnordered(storedValues));
}

/// Everything a plan needs to turn its rule into nominal dates and moments.
class ScheduledPlanDefinition {
  const ScheduledPlanDefinition({
    required this.timezoneId,
    required this.startDate,
    required this.endDate,
    required this.minuteOfDay,
    required this.rule,
  });

  final String timezoneId;

  /// Inclusive first nominal day, as a UTC date-only value.
  final DateTime startDate;

  /// Inclusive last nominal day, null when the plan never ends.
  final DateTime? endDate;

  /// Wall clock time of day in [timezoneId], minutes from local midnight.
  final int minuteOfDay;

  final ScheduledRule rule;

  int get startDateMs => startDate.millisecondsSinceEpoch;

  bool containsDate(DateTime date) {
    if (date.isBefore(startDate)) {
      return false;
    }
    final end = endDate;
    return end == null || !date.isAfter(end);
  }
}

/// A plan together with the persisted scan cursor and lifecycle flags.
class ScheduledPlan {
  const ScheduledPlan({
    required this.id,
    required this.templateId,
    required this.definition,
    required this.paused,
    required this.nextScanFromMs,
    required this.deletedAtMs,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final int id;

  /// Template holding the transaction fields, null after a soft delete.
  final int? templateId;
  final ScheduledPlanDefinition definition;
  final bool paused;

  /// Inclusive UTC boundary the next scan starts from.
  final int nextScanFromMs;
  final int? deletedAtMs;
  final int createdAtMs;
  final int updatedAtMs;

  bool get isDeleted => deletedAtMs != null;

  /// Whether this plan may still post automatically.
  bool get isActive => !isDeleted && !paused && templateId != null;

  ScheduledPlan copyWith({
    int? templateId,
    bool clearTemplate = false,
    ScheduledPlanDefinition? definition,
    bool? paused,
    int? nextScanFromMs,
    int? deletedAtMs,
    int? updatedAtMs,
  }) {
    return ScheduledPlan(
      id: id,
      templateId: clearTemplate ? null : (templateId ?? this.templateId),
      definition: definition ?? this.definition,
      paused: paused ?? this.paused,
      nextScanFromMs: nextScanFromMs ?? this.nextScanFromMs,
      deletedAtMs: deletedAtMs ?? this.deletedAtMs,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

/// State of one persisted occurrence.
enum ScheduledOccurrenceStatus {
  pending('pending', '待处理'),
  posted('posted', '已入账'),
  skipped('skipped', '已跳过'),
  cancelled('cancelled', '已取消');

  const ScheduledOccurrenceStatus(this.code, this.label);

  final String code;
  final String label;

  static ScheduledOccurrenceStatus? fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) {
        return value;
      }
    }
    return null;
  }
}

/// Why a due occurrence was skipped instead of posted.
enum ScheduledSkipReason {
  planPaused('plan_paused', '计划已暂停'),
  autoPostDisabled('auto_post_disabled', '自动入账已关闭');

  const ScheduledSkipReason(this.code, this.label);

  final String code;
  final String label;

  static ScheduledSkipReason? fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) {
        return value;
      }
    }
    return null;
  }
}

/// Field a posting failure points at, so the correction form can locate it.
enum ScheduledFailureField {
  sourceAccount('sourceAccount', '来源账户'),
  destinationAccount('destinationAccount', '转入账户'),
  amount('amount', '金额'),
  destinationAmount('destinationAmount', '转入金额'),
  category('category', '分类'),
  tags('tags', '标签'),
  plan('plan', '计划'),
  occurrence('occurrence', '期次');

  const ScheduledFailureField(this.code, this.label);

  final String code;
  final String label;

  static ScheduledFailureField? fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) {
        return value;
      }
    }
    return null;
  }
}

/// Stable codes of the reasons one occurrence cannot be posted.
enum ScheduledPostingFailureCode {
  sourceAccountMissing('source_account_missing', '来源账户已删除'),
  sourceAccountHidden('source_account_hidden', '来源账户已隐藏'),
  sourceAccountCurrencyChanged(
    'source_account_currency_changed',
    '来源账户币种已变化',
  ),
  destinationAccountMissing('destination_account_missing', '转入账户已删除'),
  destinationAccountHidden('destination_account_hidden', '转入账户已隐藏'),
  destinationAccountCurrencyChanged(
    'destination_account_currency_changed',
    '转入账户币种已变化',
  ),
  categoryMissing('category_missing', '分类已删除'),
  categoryHidden('category_hidden', '分类已隐藏'),
  categoryKindChanged('category_kind_changed', '分类类型与计划不符'),
  tagMissing('tag_missing', '标签已删除'),
  tagHidden('tag_hidden', '标签已隐藏'),
  tagCountExceeded('tag_count_exceeded', '标签数量超出上限'),
  planPaused('plan_paused', '计划已暂停'),
  autoPostDisabled('auto_post_disabled', '自动入账已关闭'),
  planDeleted('plan_deleted', '计划已删除'),
  occurrenceNotDue('occurrence_not_due', '期次尚未到期'),
  occurrenceNotPending('occurrence_not_pending', '期次已处理'),
  snapshotInvalid('snapshot_invalid', '期次内容无法入账'),
  planMissing('plan_missing', '计划不存在'),
  templateMissing('template_missing', '计划模板已不存在'),
  storageUnavailable('storage_unavailable', '本地存储暂不可写');

  const ScheduledPostingFailureCode(this.code, this.label);

  final String code;
  final String label;

  ScheduledFailureField get field {
    return switch (this) {
      ScheduledPostingFailureCode.sourceAccountMissing ||
      ScheduledPostingFailureCode.sourceAccountHidden ||
      ScheduledPostingFailureCode.sourceAccountCurrencyChanged =>
        ScheduledFailureField.sourceAccount,
      ScheduledPostingFailureCode.destinationAccountMissing ||
      ScheduledPostingFailureCode.destinationAccountHidden ||
      ScheduledPostingFailureCode.destinationAccountCurrencyChanged =>
        ScheduledFailureField.destinationAccount,
      ScheduledPostingFailureCode.categoryMissing ||
      ScheduledPostingFailureCode.categoryHidden ||
      ScheduledPostingFailureCode.categoryKindChanged =>
        ScheduledFailureField.category,
      ScheduledPostingFailureCode.tagMissing ||
      ScheduledPostingFailureCode.tagHidden ||
      ScheduledPostingFailureCode.tagCountExceeded =>
        ScheduledFailureField.tags,
      ScheduledPostingFailureCode.planPaused ||
      ScheduledPostingFailureCode.autoPostDisabled ||
      ScheduledPostingFailureCode.planDeleted ||
      ScheduledPostingFailureCode.planMissing ||
      ScheduledPostingFailureCode.templateMissing =>
        ScheduledFailureField.plan,
      ScheduledPostingFailureCode.occurrenceNotDue ||
      ScheduledPostingFailureCode.occurrenceNotPending ||
      ScheduledPostingFailureCode.storageUnavailable =>
        ScheduledFailureField.occurrence,
      ScheduledPostingFailureCode.snapshotInvalid =>
        ScheduledFailureField.amount,
    };
  }

  bool get isRetryable =>
      this != ScheduledPostingFailureCode.storageUnavailable;

  static ScheduledPostingFailureCode? fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) {
        return value;
      }
    }
    return null;
  }
}

/// Immutable transaction fields captured when one occurrence becomes due.
///
/// The snapshot keeps plain values, never references: a later deletion or
/// currency change of the referenced rows must not rewrite or block this record,
/// and posting re-checks every reference against the current ledger instead.
class ScheduledOccurrenceSnapshot {
  const ScheduledOccurrenceSnapshot({
    required this.planName,
    required this.kind,
    required this.sourceAccountId,
    required this.amountMinor,
    required this.currencyCode,
    required this.destinationAccountId,
    required this.destinationAmountMinor,
    required this.destinationCurrencyCode,
    required this.categoryId,
    required this.tagIds,
    required this.note,
  });

  final String planName;
  final TransactionKind kind;
  final int sourceAccountId;
  final int amountMinor;

  /// Source side currency the amount was captured with; posting rejects an
  /// account whose currency no longer matches instead of reinterpreting it.
  final String currencyCode;
  final int? destinationAccountId;
  final int? destinationAmountMinor;
  final String? destinationCurrencyCode;
  final int? categoryId;
  final Set<int> tagIds;
  final String note;

  bool get isTransfer => kind == TransactionKind.transfer;
}

/// One persisted occurrence with its snapshot and last posting failure.
class ScheduledOccurrence {
  const ScheduledOccurrence({
    required this.id,
    required this.planId,
    required this.nominalDate,
    required this.timezoneId,
    required this.occurredAtMs,
    required this.actualLocalDate,
    required this.utcOffsetMinutes,
    required this.status,
    required this.skipReason,
    required this.transactionId,
    required this.snapshot,
    required this.failureCode,
    required this.failureField,
    required this.failureMessage,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final int id;
  final int planId;

  /// Nominal day of the rule, the de-duplication identity.
  final DateTime nominalDate;
  final String timezoneId;
  final int occurredAtMs;

  /// Local calendar day of [occurredAtMs] in [timezoneId].
  final String actualLocalDate;
  final int utcOffsetMinutes;
  final ScheduledOccurrenceStatus status;
  final ScheduledSkipReason? skipReason;

  /// Still existing transaction of a posted occurrence, null when deleted.
  final int? transactionId;
  final ScheduledOccurrenceSnapshot snapshot;
  final ScheduledPostingFailureCode? failureCode;
  final ScheduledFailureField? failureField;
  final String? failureMessage;
  final int createdAtMs;
  final int updatedAtMs;

  String get nominalDateKey => formatLocalDate(nominalDate);

  bool get isPending => status == ScheduledOccurrenceStatus.pending;
  bool get hasFailure => failureCode != null;

  LedgerTime get occurredAt => LedgerTime(
    occurredAtMs: occurredAtMs,
    timezoneId: timezoneId,
    utcOffsetMinutes: utcOffsetMinutes,
    localWall: parseLocalDate(actualLocalDate),
  );
}

/// Calendar entry: a persisted occurrence or a predicted future one.
///
/// Predictions carry no identity yet: nothing is stored until the occurrence is
/// due, so the calendar can render future dates without writing ledger data.
class ScheduledCalendarEntry {
  const ScheduledCalendarEntry({
    required this.planId,
    required this.planName,
    required this.nominalDate,
    required this.timezoneId,
    required this.localTimeLabel,
    required this.occurredAtMs,
    required this.actualLocalDate,
    required this.kind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.amountMinor,
    required this.currencyCode,
    required this.destinationAmountMinor,
    required this.destinationCurrencyCode,
    required this.status,
    required this.persistedOccurrenceId,
    required this.transactionId,
    required this.failureCode,
  });

  final int planId;
  final String planName;
  final DateTime nominalDate;
  final String timezoneId;
  final String localTimeLabel;
  final int occurredAtMs;
  final String actualLocalDate;
  final TransactionKind kind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int amountMinor;
  final String currencyCode;
  final int? destinationAmountMinor;
  final String? destinationCurrencyCode;

  /// Null status means a predicted future occurrence, not yet due.
  final ScheduledOccurrenceStatus? status;
  final int? persistedOccurrenceId;

  /// Still existing transaction of a posted occurrence, null otherwise.
  final int? transactionId;
  final ScheduledPostingFailureCode? failureCode;

  bool get isPredicted => status == null;

  String get nominalDateKey => formatLocalDate(nominalDate);
}

/// Days in [month] of [year], counting February in leap years.
int daysInMonth(int year, int month) {
  return DateTime.utc(year, month + 1, 0).day;
}

/// Whether [year] has 29 February.
bool isLeapYear(int year) =>
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;

/// Readable origin of one automatically posted transaction.
///
/// It is derived from the still persisted occurrence, so editing the
/// transaction or migrating its account never loses which plan and which
/// nominal day produced it.
class ScheduledTransactionSource {
  const ScheduledTransactionSource({
    required this.occurrenceId,
    required this.planId,
    required this.planName,
    required this.nominalDate,
    required this.status,
  });

  final int occurrenceId;
  final int planId;
  final String planName;

  /// Nominal day of the rule when this row was generated.
  final DateTime nominalDate;
  final ScheduledOccurrenceStatus status;

  String get nominalDateLabel => formatLocalDate(nominalDate);
}

/// Resolved instant of one nominal occurrence date.
///
/// [nominalDate] stays the identity even when the zone skips that whole day, so
/// two different nominal days that resolve to the same instant remain separate
/// occurrences. [actualLocalDate] is the calendar day of the instant the ledger
/// records and reconciles by.
class ScheduledMomentResolution {
  const ScheduledMomentResolution({
    required this.nominalDate,
    required this.occurredAtMs,
    required this.timezoneId,
    required this.utcOffsetMinutes,
    required this.actualLocalDate,
  });

  final DateTime nominalDate;
  final int occurredAtMs;
  final String timezoneId;
  final int utcOffsetMinutes;
  final String actualLocalDate;

  /// Recorded ledger time of this occurrence.
  LedgerTime get occurredAt => LedgerTime(
    occurredAtMs: occurredAtMs,
    timezoneId: timezoneId,
    utcOffsetMinutes: utcOffsetMinutes,
    localWall: parseLocalDate(actualLocalDate),
  );
}


/// Everything one plan save submits.
///
/// The transaction fields travel as a [TransactionTemplateDraft], exactly like
/// an ordinary template save, so the same field, currency review and tag rules
/// apply. The rule fields are the raw selections: the repository validates them
/// inside its write transaction and stores only the values the chosen frequency
/// uses.
class ScheduledPlanInput {
  const ScheduledPlanInput({
    required this.template,
    required this.timezoneId,
    required this.startDate,
    required this.endDate,
    required this.minuteOfDay,
    required this.frequency,
    this.weekdays = const <int>{},
    this.monthDays = const <MonthDayOption>{},
    this.yearlyDate,
    this.intervalDays,
    this.paused = false,
  });

  final TransactionTemplateDraft template;
  final String timezoneId;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? minuteOfDay;
  final ScheduledFrequency? frequency;
  final Set<int> weekdays;
  final Set<MonthDayOption> monthDays;
  final YearlyDate? yearlyDate;
  final int? intervalDays;
  final bool paused;
}

/// One live plan together with the current view of its owning template.
///
/// A soft deleted plan has no template and is not listed this way; its history is
/// read from the persisted occurrences instead.
class ScheduledPlanView {
  const ScheduledPlanView({required this.plan, required this.template});

  final ScheduledPlan plan;
  final TransactionTemplateView template;

  String get name => template.template.name;

  bool get isPaused => plan.paused;

  bool get hasUnavailableReference => template.hasUnavailableReference;

  TransactionTemplate get templateFields => template.template;

  List<TemplateTag> get tags => template.tags;
}
