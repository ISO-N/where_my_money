import '../../core/time/ledger_calendar.dart';
import '../value_objects/revision.dart';
import '../value_objects/schedule_rule.dart';
import 'logical_transaction.dart';

typedef TemplateId = String;
typedef OccurrenceId = String;

enum TemplateKind { normal, scheduled }

enum OccurrenceStatus { pending, applied, skipped, failed, cancelled }

final class TemplateDetails {
  const TemplateDetails({
    required this.name,
    required this.templateKind,
    required this.transactionKind,
    required this.accountId,
    required this.currencyCode,
    required this.amountMinor,
    this.counterAccountId,
    this.counterCurrencyCode,
    this.counterAmountMinor,
    required this.categoryId,
    this.note = '',
    this.sortOrder = 0,
    this.isHidden = false,
    this.scheduleEnabled = false,
    this.scheduleRule,
    this.scheduleTimezone,
    this.startsAt,
    this.endsAt,
    this.ruleVersion = 1,
    this.scannedThroughLocalDate,
  });

  final String name;
  final TemplateKind templateKind;
  final TransactionKind transactionKind;
  final String accountId;
  final String currencyCode;
  final int amountMinor;
  final String? counterAccountId;
  final String? counterCurrencyCode;
  final int? counterAmountMinor;
  final String categoryId;
  final String note;
  final int sortOrder;
  final bool isHidden;
  final bool scheduleEnabled;
  final ScheduleRule? scheduleRule;
  final String? scheduleTimezone;
  final int? startsAt;
  final int? endsAt;
  final int ruleVersion;
  final LocalDate? scannedThroughLocalDate;

  Set<String> get accountIds => {accountId, ?counterAccountId};

  TemplateDetails copyWith({
    String? name,
    TransactionKind? transactionKind,
    String? accountId,
    String? currencyCode,
    int? amountMinor,
    String? counterAccountId,
    bool clearCounterAccountId = false,
    String? counterCurrencyCode,
    bool clearCounterCurrencyCode = false,
    int? counterAmountMinor,
    bool clearCounterAmountMinor = false,
    String? categoryId,
    String? note,
    int? sortOrder,
    bool? isHidden,
    bool? scheduleEnabled,
    ScheduleRule? scheduleRule,
    String? scheduleTimezone,
    int? startsAt,
    int? endsAt,
    bool clearEndsAt = false,
    int? ruleVersion,
    LocalDate? scannedThroughLocalDate,
    bool clearScannedThroughLocalDate = false,
  }) => TemplateDetails(
    name: name ?? this.name,
    templateKind: templateKind,
    transactionKind: transactionKind ?? this.transactionKind,
    accountId: accountId ?? this.accountId,
    currencyCode: currencyCode ?? this.currencyCode,
    amountMinor: amountMinor ?? this.amountMinor,
    counterAccountId: clearCounterAccountId
        ? null
        : counterAccountId ?? this.counterAccountId,
    counterCurrencyCode: clearCounterCurrencyCode
        ? null
        : counterCurrencyCode ?? this.counterCurrencyCode,
    counterAmountMinor: clearCounterAmountMinor
        ? null
        : counterAmountMinor ?? this.counterAmountMinor,
    categoryId: categoryId ?? this.categoryId,
    note: note ?? this.note,
    sortOrder: sortOrder ?? this.sortOrder,
    isHidden: isHidden ?? this.isHidden,
    scheduleEnabled: scheduleEnabled ?? this.scheduleEnabled,
    scheduleRule: scheduleRule ?? this.scheduleRule,
    scheduleTimezone: scheduleTimezone ?? this.scheduleTimezone,
    startsAt: startsAt ?? this.startsAt,
    endsAt: clearEndsAt ? null : endsAt ?? this.endsAt,
    ruleVersion: ruleVersion ?? this.ruleVersion,
    scannedThroughLocalDate: clearScannedThroughLocalDate
        ? null
        : scannedThroughLocalDate ?? this.scannedThroughLocalDate,
  );
}

final class Template {
  const Template({required this.metadata, required this.details});

  final RowMetadata metadata;
  final TemplateDetails details;
  TemplateId get id => metadata.id;
}

final class OccurrenceDetails {
  const OccurrenceDetails({
    required this.templateId,
    required this.scheduledLocalDate,
    this.slotKey = 'main',
    required this.scheduledAt,
    required this.timezoneName,
    required this.ruleVersion,
    this.status = OccurrenceStatus.pending,
    this.attemptCount = 0,
    this.lastErrorCode,
  });

  final String templateId;
  final LocalDate scheduledLocalDate;
  final String slotKey;
  final int scheduledAt;
  final String timezoneName;
  final int ruleVersion;
  final OccurrenceStatus status;
  final int attemptCount;
  final String? lastErrorCode;
}

final class Occurrence {
  const Occurrence({required this.metadata, required this.details});

  final RowMetadata metadata;
  final OccurrenceDetails details;
  OccurrenceId get id => metadata.id;
  String get semanticKey =>
      '${details.templateId}|${details.scheduledLocalDate}|${details.slotKey}';
}

final class ScheduledForecastEntry {
  const ScheduledForecastEntry({
    required this.template,
    required this.localDate,
    required this.scheduledAt,
    required this.skipped,
    this.reasonCode,
  });

  final Template template;
  final LocalDate localDate;
  final int scheduledAt;
  final bool skipped;
  final String? reasonCode;
}
