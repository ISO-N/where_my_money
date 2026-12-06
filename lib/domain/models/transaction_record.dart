import 'currency_review.dart';
import 'ledger_time.dart';
import 'tag.dart';
import 'transaction_attachment.dart';
import 'transaction_kind.dart';

/// A committed transaction row.
///
/// Transfers keep both sides on the same row: [amountMinor] belongs to
/// [sourceAccountId] and [destinationAmountMinor] to [destinationAccountId].
class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.kind,
    required this.sourceAccountId,
    required this.currencyCode,
    required this.amountMinor,
    required this.destinationAccountId,
    required this.destinationCurrencyCode,
    required this.destinationAmountMinor,
    required this.categoryId,
    required this.occurredAt,
    required this.note,
    required this.isOpeningBalance,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.scheduleOccurrenceId,
  });

  final int id;
  final TransactionKind kind;
  final int sourceAccountId;
  final String currencyCode;
  final int amountMinor;
  final int? destinationAccountId;
  final String? destinationCurrencyCode;
  final int? destinationAmountMinor;
  final int? categoryId;
  final LedgerTime occurredAt;
  final String note;
  final bool isOpeningBalance;
  final int createdAtMs;
  final int updatedAtMs;

  /// Occurrence that automatically produced this row, null for manual entries.
  ///
  /// The link survives editing, batch changes and account migration, so the
  /// detail page can always show the original plan and nominal day.
  final int? scheduleOccurrenceId;

  bool get isAutomatic => scheduleOccurrenceId != null;

  bool get isTransfer => kind == TransactionKind.transfer;

  String get localDate => occurredAt.localDate;

  /// Copy used by history batch actions, which replace one field at a time and
  /// must never overwrite a field another commit already changed.
  TransactionRecord copyWith({
    int? sourceAccountId,
    int? categoryId,
    bool clearCategory = false,
    int? destinationAccountId,
    bool clearDestination = false,
    int? updatedAtMs,
  }) {
    return TransactionRecord(
      id: id,
      kind: kind,
      sourceAccountId: sourceAccountId ?? this.sourceAccountId,
      currencyCode: currencyCode,
      amountMinor: amountMinor,
      destinationAccountId: clearDestination
          ? null
          : (destinationAccountId ?? this.destinationAccountId),
      destinationCurrencyCode: destinationCurrencyCode,
      destinationAmountMinor: destinationAmountMinor,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      occurredAt: occurredAt,
      note: note,
      isOpeningBalance: isOpeningBalance,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      scheduleOccurrenceId: scheduleOccurrenceId,
    );
  }
}

/// A transaction together with the names and icons needed to render it.
class TransactionListItem {
  const TransactionListItem({
    required this.record,
    required this.sourceAccountName,
    required this.destinationAccountName,
    required this.sourceAccountHidden,
    required this.destinationAccountHidden,
    required this.categoryName,
    required this.categoryColorRgb,
    required this.categoryIconKey,
    required this.categoryHidden,
    required this.tags,
    this.attachments = const <TransactionAttachment>[],
  });

  final TransactionRecord record;
  final String sourceAccountName;
  final String? destinationAccountName;
  final bool sourceAccountHidden;
  final bool destinationAccountHidden;
  final String? categoryName;
  final int? categoryColorRgb;
  final String? categoryIconKey;
  final bool categoryHidden;

  /// Tags of this transaction in management order.
  final List<TransactionTag> tags;

  /// Receipt images of this transaction in their saved order.
  final List<TransactionAttachment> attachments;

  bool get referencesHiddenObject =>
      sourceAccountHidden ||
      destinationAccountHidden ||
      categoryHidden ||
      tags.any((tag) => tag.hidden);
}

/// Input for creating or updating a single transaction.
///
/// Amounts are already converted to minor units and validated by the caller.
class TransactionInput {
  const TransactionInput({
    required this.kind,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.amountMinor,
    required this.destinationAmountMinor,
    required this.categoryId,
    required this.occurredAt,
    required this.note,
    required this.isOpeningBalance,
    required this.tagIds,
    this.attachments = const <AttachmentSelection>[],
    this.sourceCurrencyReview,
    this.destinationCurrencyReview,
  });

  final TransactionKind kind;
  final int sourceAccountId;
  final int? destinationAccountId;
  final int amountMinor;
  final int? destinationAmountMinor;
  final int? categoryId;
  final LedgerTime occurredAt;
  final String note;
  final bool isOpeningBalance;

  /// The complete final tag set of this transaction.
  ///
  /// Callers pass the intended set explicitly, including when editing, so an
  /// omitted value can never silently clear stored tags.
  final Set<int> tagIds;

  /// The complete final image set, in display order.
  ///
  /// Like [tagIds] the caller passes the whole set explicitly, so an omitted
  /// value can never silently clear saved images.
  final List<AttachmentSelection> attachments;

  /// Currency identity each amount side was reviewed with, when the form came
  /// from a template or a restored draft.
  ///
  /// The write transaction compares these with the latest accounts before
  /// creating the row. Callers that do not carry a snapshot stay compatible and
  /// keep the previous behaviour.
  final CurrencyReview? sourceCurrencyReview;
  final CurrencyReview? destinationCurrencyReview;

  TransactionInput copyWith({
    TransactionKind? kind,
    int? sourceAccountId,
    int? destinationAccountId,
    int? amountMinor,
    int? destinationAmountMinor,
    int? categoryId,
    LedgerTime? occurredAt,
    String? note,
    bool? isOpeningBalance,
    Set<int>? tagIds,
    List<AttachmentSelection>? attachments,
    CurrencyReview? sourceCurrencyReview,
    CurrencyReview? destinationCurrencyReview,
    bool clearDestination = false,
    bool clearCategory = false,
  }) {
    return TransactionInput(
      kind: kind ?? this.kind,
      sourceAccountId: sourceAccountId ?? this.sourceAccountId,
      destinationAccountId: clearDestination
          ? null
          : (destinationAccountId ?? this.destinationAccountId),
      amountMinor: amountMinor ?? this.amountMinor,
      destinationAmountMinor: clearDestination
          ? null
          : (destinationAmountMinor ?? this.destinationAmountMinor),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      occurredAt: occurredAt ?? this.occurredAt,
      note: note ?? this.note,
      isOpeningBalance: isOpeningBalance ?? this.isOpeningBalance,
      tagIds: tagIds ?? this.tagIds,
      attachments: attachments ?? this.attachments,
      sourceCurrencyReview: sourceCurrencyReview ?? this.sourceCurrencyReview,
      destinationCurrencyReview:
          destinationCurrencyReview ?? this.destinationCurrencyReview,
    );
  }
}

/// Cursor for stable time based pagination.
class TransactionCursor {
  const TransactionCursor({required this.occurredAtMs, required this.id});

  final int occurredAtMs;
  final int id;
}

/// One page of the transaction list.
class TransactionPage {
  const TransactionPage({
    required this.items,
    required this.nextCursor,
    required this.totalCount,
  });

  final List<TransactionListItem> items;
  final TransactionCursor? nextCursor;

  /// Total rows matching the filter, or null when not requested.
  final int? totalCount;

  bool get hasMore => nextCursor != null;
}
