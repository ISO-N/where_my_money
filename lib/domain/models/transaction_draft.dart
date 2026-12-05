import 'transaction_attachment.dart';
import 'transaction_kind.dart';

/// Current version of the serialized draft payload.
///
/// A draft is only restored when its stored version matches exactly. Older or
/// unknown versions are ignored instead of being reinterpreted, so a partially
/// understood payload can never change a form.
const int kDraftPayloadVersion = 1;

/// Quiet period before an edited form is snapshotted.
///
/// Long enough to coalesce typing bursts, short enough that a killed process
/// loses little input.
const Duration kDraftAutoSaveDelay = Duration(milliseconds: 400);

/// Which logical form a draft belongs to.
enum DraftSlotKind {
  /// The "记一笔" form for a brand new transaction.
  newTransaction,

  /// Editing one already saved transaction.
  edit,

  /// Batch entry with its pending items.
  batch,
}

/// Logical identity of one draft.
///
/// Slots are durable strings (`new`, `edit:<id>`, `batch`) so a restart resumes
/// the same form without storing any UI state.
class DraftSlot {
  const DraftSlot._(this.key, this.kind, this.transactionId);

  /// The brand new transaction form.
  static const DraftSlot newTransaction = DraftSlot._(
    'new',
    DraftSlotKind.newTransaction,
    null,
  );

  /// The batch entry list.
  static const DraftSlot batch = DraftSlot._(
    'batch',
    DraftSlotKind.batch,
    null,
  );

  /// The edit form of [transactionId].
  factory DraftSlot.edit(int transactionId) => DraftSlot._(
    'edit:$transactionId',
    DraftSlotKind.edit,
    transactionId,
  );

  /// Parses a stored slot key; unknown keys return null.
  static DraftSlot? parse(String key) {
    if (key == 'new') {
      return newTransaction;
    }
    if (key == 'batch') {
      return batch;
    }
    if (key.startsWith('edit:')) {
      final id = int.tryParse(key.substring('edit:'.length));
      return id == null ? null : DraftSlot.edit(id);
    }
    return null;
  }

  /// Durable slot key.
  final String key;
  final DraftSlotKind kind;

  /// Edited transaction for [DraftSlotKind.edit], otherwise null.
  final int? transactionId;

  @override
  bool operator ==(Object other) => other is DraftSlot && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'DraftSlot($key)';
}

/// Serialized form fields of one draft.
///
/// Amounts and the adjustment target stay as the text the user typed so a
/// restored form is byte for byte what was left, even when the value is not a
/// complete number yet.
class DraftFormPayload {
  const DraftFormPayload({
    this.kind = TransactionKind.expense,
    this.amountText = '',
    this.destinationAmountText = '',
    this.targetText = '',
    this.sourceAccountId,
    this.destinationAccountId,
    this.categoryId,
    this.tagIds = const <int>{},
    this.note = '',
    this.dateText = '',
    this.timeText = '',
    this.timezoneId,
    this.sourceCurrencyCode,
    this.sourceCurrencyMinorDigits,
    this.destinationCurrencyCode,
    this.destinationCurrencyMinorDigits,
  });

  final TransactionKind kind;
  final String amountText;
  final String destinationAmountText;
  final String targetText;
  final int? sourceAccountId;
  final int? destinationAccountId;
  final int? categoryId;
  final Set<int> tagIds;
  final String note;

  /// Date and time exactly as the form shows them, e.g. `2026-06-10` and
  /// `14:05`. Keeping the text means a restore never reinterprets the wall
  /// clock through the current device zone.
  final String dateText;
  final String timeText;

  /// Zone the user picked for this entry.
  final String? timezoneId;

  /// Reviewed currency snapshot, used to rebuild a batch item exactly.
  final String? sourceCurrencyCode;
  final int? sourceCurrencyMinorDigits;
  final String? destinationCurrencyCode;
  final int? destinationCurrencyMinorDigits;

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.code,
    'amountText': amountText,
    'destinationAmountText': destinationAmountText,
    'targetText': targetText,
    'sourceAccountId': sourceAccountId,
    'destinationAccountId': destinationAccountId,
    'categoryId': categoryId,
    'tagIds': tagIds.toList()..sort(),
    'note': note,
    'dateText': dateText,
    'timeText': timeText,
    'timezoneId': timezoneId,
    'sourceCurrencyCode': sourceCurrencyCode,
    'sourceCurrencyMinorDigits': sourceCurrencyMinorDigits,
    'destinationCurrencyCode': destinationCurrencyCode,
    'destinationCurrencyMinorDigits': destinationCurrencyMinorDigits,
  };

  /// Reads one form object; malformed fields fall back to safe defaults.
  factory DraftFormPayload.fromJson(Map<String, Object?> json) {
    return DraftFormPayload(
      kind:
          TransactionKind.fromCode(_string(json['kind']) ?? '') ??
          TransactionKind.expense,
      amountText: _string(json['amountText']) ?? '',
      destinationAmountText: _string(json['destinationAmountText']) ?? '',
      targetText: _string(json['targetText']) ?? '',
      sourceAccountId: _int(json['sourceAccountId']),
      destinationAccountId: _int(json['destinationAccountId']),
      categoryId: _int(json['categoryId']),
      tagIds: <int>{
        for (final value in _list(json['tagIds']))
          if (_int(value) != null) _int(value)!,
      },
      note: _string(json['note']) ?? '',
      dateText: _string(json['dateText']) ?? '',
      timeText: _string(json['timeText']) ?? '',
      timezoneId: _string(json['timezoneId']),
      sourceCurrencyCode: _string(json['sourceCurrencyCode']),
      sourceCurrencyMinorDigits: _int(json['sourceCurrencyMinorDigits']),
      destinationCurrencyCode: _string(json['destinationCurrencyCode']),
      destinationCurrencyMinorDigits: _int(
        json['destinationCurrencyMinorDigits'],
      ),
    );
  }
}

/// One pending batch item inside a batch draft.
class DraftBatchItemPayload {
  const DraftBatchItemPayload({
    required this.itemKey,
    required this.joinSequence,
    required this.form,
  });

  /// Stable batch local identity, reused by the restored list.
  final String itemKey;
  final int joinSequence;
  final DraftFormPayload form;

  Map<String, Object?> toJson() => <String, Object?>{
    'itemKey': itemKey,
    'joinSequence': joinSequence,
    'form': form.toJson(),
  };

  factory DraftBatchItemPayload.fromJson(Map<String, Object?> json) {
    return DraftBatchItemPayload(
      itemKey: _string(json['itemKey']) ?? '',
      joinSequence: _int(json['joinSequence']) ?? 0,
      form: DraftFormPayload.fromJson(_map(json['form'])),
    );
  }
}

/// Content of one draft slot.
///
/// Single entry and edit slots carry [form]; batch slots carry [items]. The
/// mode is derived from the slot, so the payload never contradicts it.
class TransactionDraftPayload {
  const TransactionDraftPayload.single(this.form)
    : items = const <DraftBatchItemPayload>[];

  const TransactionDraftPayload.batch(this.items) : form = null;

  final DraftFormPayload? form;
  final List<DraftBatchItemPayload> items;

  bool get isBatch => items.isNotEmpty || form == null;

  Map<String, Object?> toJson() => <String, Object?>{
    'form': form?.toJson(),
    'items': <Object?>[for (final item in items) item.toJson()],
  };

  factory TransactionDraftPayload.fromJson(Map<String, Object?> json) {
    final form = json['form'];
    if (form is Map<String, Object?>) {
      return TransactionDraftPayload.single(DraftFormPayload.fromJson(form));
    }
    return TransactionDraftPayload.batch(<DraftBatchItemPayload>[
      for (final item in _list(json['items']))
        DraftBatchItemPayload.fromJson(_map(item)),
    ]);
  }
}

/// One stored draft with its decoded payload and resolved image sets.
class TransactionDraft {
  const TransactionDraft({
    required this.id,
    required this.slot,
    required this.payloadVersion,
    required this.payload,
    required this.updatedAtMs,
    this.attachments = const <String, List<DraftAttachment>>{},
  });

  final int id;
  final DraftSlot slot;
  final int payloadVersion;
  final TransactionDraftPayload payload;
  final int updatedAtMs;

  /// Saved images per draft item key; single entry uses the empty key.
  final Map<String, List<DraftAttachment>> attachments;

  List<DraftAttachment> imagesFor(String itemKey) =>
      attachments[itemKey] ?? const <DraftAttachment>[];
}

/// One image a draft keeps, resolved from the media registry.
class DraftAttachment {
  const DraftAttachment({
    required this.mediaId,
    required this.relativePath,
    required this.mimeType,
    required this.sortOrder,
  });

  final int mediaId;
  final String relativePath;
  final String mimeType;
  final int sortOrder;
}

/// Final image set of one draft item, written in the draft's transaction.
class DraftImages {
  const DraftImages({this.itemKey = '', this.selections = const []});

  static const DraftImages none = DraftImages();

  /// Stable batch item key; empty for single entry and edit drafts.
  final String itemKey;

  /// Complete ordered selection; new files are registered by the repository.
  final List<AttachmentSelection> selections;
}

/// Null tolerant JSON helpers shared by the payload codecs.
String? _string(Object? value) => value is String ? value : null;

int? _int(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value);
  }
  return null;
}

Map<String, Object?> _map(Object? value) =>
    value is Map<String, Object?> ? value : const <String, Object?>{};

List<Object?> _list(Object? value) =>
    value is List<Object?> ? value : const <Object?>[];
