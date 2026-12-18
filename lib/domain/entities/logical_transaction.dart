import '../value_objects/revision.dart';

typedef TransactionId = String;

enum TransactionKind { opening, income, expense, transfer }

/// Integer original-currency facts. This object never contains a quoted FX rate.
final class TransactionDetails {
  const TransactionDetails({
    required this.kind,
    required this.accountId,
    required this.currencyCode,
    required this.amountMinor,
    required this.occurredAt,
    this.utcOffsetMinutes = 0,
    this.counterAccountId,
    this.counterCurrencyCode,
    this.counterAmountMinor,
    this.categoryId,
    this.note = '',
    this.hideAmount = false,
    this.scheduledOccurrenceId,
  });
  final TransactionKind kind;
  final String accountId;
  final String currencyCode;
  final int amountMinor;
  final String? counterAccountId;
  final String? counterCurrencyCode;
  final int? counterAmountMinor;
  final String? categoryId;
  final int occurredAt;
  final int utcOffsetMinutes;
  final String note;
  final bool hideAmount;
  final String? scheduledOccurrenceId;
  Set<String> get accountIds => {accountId, ?counterAccountId};

  TransactionDetails copyWith({
    TransactionKind? kind,
    String? accountId,
    String? currencyCode,
    int? amountMinor,
    String? counterAccountId,
    String? counterCurrencyCode,
    int? counterAmountMinor,
    String? categoryId,
    int? occurredAt,
    int? utcOffsetMinutes,
    String? note,
    bool? hideAmount,
    String? scheduledOccurrenceId,
  }) => TransactionDetails(
    kind: kind ?? this.kind,
    accountId: accountId ?? this.accountId,
    currencyCode: currencyCode ?? this.currencyCode,
    amountMinor: amountMinor ?? this.amountMinor,
    counterAccountId: counterAccountId ?? this.counterAccountId,
    counterCurrencyCode: counterCurrencyCode ?? this.counterCurrencyCode,
    counterAmountMinor: counterAmountMinor ?? this.counterAmountMinor,
    categoryId: categoryId ?? this.categoryId,
    occurredAt: occurredAt ?? this.occurredAt,
    utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
    note: note ?? this.note,
    hideAmount: hideAmount ?? this.hideAmount,
    scheduledOccurrenceId: scheduledOccurrenceId ?? this.scheduledOccurrenceId,
  );
}

final class LogicalTransaction {
  const LogicalTransaction({
    required this.metadata,
    required this.details,
    required this.creationHash,
  });
  final RowMetadata metadata;
  final TransactionDetails details;
  final String creationHash;
  String get id => metadata.id;
}

enum MutationStatus {
  created,
  updated,
  deleted,
  alreadyApplied,
  alreadyDeleted,
}

final class MutationReceipt {
  const MutationReceipt(
    this.id,
    this.revision,
    this.status, {
    this.isDeleted = false,
  });
  final String id;
  final int revision;
  final MutationStatus status;
  final bool isDeleted;
}
