import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/models/media_file.dart';
import '../../domain/models/transaction_attachment.dart';
import '../../domain/models/transaction_draft.dart';
import '../../domain/repositories/transaction_draft_repository.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'media_reference_store.dart';

/// SQLite backed draft slots.
///
/// The payload holds every form field; images stay relational so a draft can
/// restore retained files without decoding an old payload format. Each save is
/// one write transaction that replaces the whole snapshot of its slot.
class DriftTransactionDraftRepository implements TransactionDraftRepository {
  DriftTransactionDraftRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
    MediaReferenceStore? references,
  }) : references = references ?? MediaReferenceStore(database: database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;
  final MediaReferenceStore references;

  static const int _maxImagesPerItem = kMaxTransactionAttachments;

  @override
  Future<TransactionDraft?> find(DraftSlot slot) async {
    final row = await (database.select(
      database.transactionDrafts,
    )..where((table) => table.slotKey.equals(slot.key))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    final payload = _decodePayload(row);
    if (payload == null) {
      return null;
    }
    return TransactionDraft(
      id: row.id,
      slot: slot,
      payloadVersion: row.payloadVersion,
      payload: payload,
      updatedAtMs: row.updatedAtMs,
      attachments: await _attachmentsOf(row.id),
    );
  }

  @override
  Future<TransactionDraft> save(
    DraftSlot slot,
    TransactionDraftPayload payload, {
    List<DraftImages> images = const <DraftImages>[],
  }) async {
    for (final imageSet in images) {
      if (imageSet.selections.length > _maxImagesPerItem) {
        throw LedgerFailure.validation(
          '每个待提交项最多 $_maxImagesPerItem 张图片',
          fieldErrors: <String, String>{'attachments': '最多 $_maxImagesPerItem 张图片'},
        );
      }
    }
    final json = jsonEncode(payload.toJson());
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final existing = await (database.select(
          database.transactionDrafts,
        )..where((table) => table.slotKey.equals(slot.key))).getSingleOrNull();

        final int draftId;
        if (existing == null) {
          draftId = await database
              .into(database.transactionDrafts)
              .insert(
                TransactionDraftsCompanion.insert(
                  slotKey: slot.key,
                  payloadVersion: kDraftPayloadVersion,
                  payloadJson: json,
                  updatedAtMs: now,
                ),
              );
        } else {
          draftId = existing.id;
          await (database.update(
            database.transactionDrafts,
          )..where((table) => table.id.equals(draftId))).write(
            TransactionDraftsCompanion(
              payloadVersion: const Value<int>(kDraftPayloadVersion),
              payloadJson: Value<String>(json),
              updatedAtMs: Value<int>(now),
            ),
          );
        }

        await _replaceAttachments(draftId, images, now: now);
        final stored = await find(slot);
        if (stored == null) {
          throw LedgerFailure.notFound('草稿不存在');
        }
        return stored;
      });
    });
  }

  @override
  Future<void> delete(DraftSlot slot) {
    return writeQueue.run(
      () => database.transaction(
        () => (database.delete(
          database.transactionDrafts,
        )..where((table) => table.slotKey.equals(slot.key))).go(),
      ),
    );
  }

  /// Registers new files and rewrites every draft image link.
  Future<void> _replaceAttachments(
    int draftId,
    List<DraftImages> images, {
    required int now,
  }) async {
    final published = <PublishedMediaFile>[
      for (final imageSet in images)
        for (final selection in imageSet.selections)
          if (selection.published != null) selection.published!,
    ];
    final registeredByPath = <String, int>{};
    if (published.isNotEmpty) {
      for (final media in await references.registerPublishedFiles(
        published,
        now: now,
      )) {
        registeredByPath[media.relativePath] = media.id;
      }
    }

    await (database.delete(
      database.draftAttachments,
    )..where((table) => table.draftId.equals(draftId))).go();

    for (final imageSet in images) {
      var sortOrder = 0;
      final seen = <int>{};
      for (final selection in imageSet.selections) {
        final mediaId =
            selection.mediaId ??
            registeredByPath[selection.published?.relativePath];
        if (mediaId == null || !seen.add(mediaId)) {
          continue;
        }
        await database
            .into(database.draftAttachments)
            .insert(
              DraftAttachmentsCompanion.insert(
                draftId: draftId,
                draftItemKey: Value<String>(imageSet.itemKey),
                mediaFileId: mediaId,
                sortOrder: sortOrder,
              ),
            );
        sortOrder++;
      }
    }
  }

  /// Saved images of one draft, grouped by draft item key.
  Future<Map<String, List<DraftAttachment>>> _attachmentsOf(int draftId) async {
    final rows = await database
        .customSelect(
          'SELECT d.draft_item_key, d.media_file_id, d.sort_order, '
          'm.relative_path, m.mime_type '
          'FROM draft_attachments d '
          'JOIN media_files m ON m.id = d.media_file_id '
          'WHERE d.draft_id = ? '
          'ORDER BY d.draft_item_key, d.sort_order, d.media_file_id',
          variables: <Variable<Object>>[Variable<int>(draftId)],
        )
        .get();
    final grouped = <String, List<DraftAttachment>>{};
    for (final row in rows) {
      grouped
          .putIfAbsent(
            row.read<String>('draft_item_key'),
            () => <DraftAttachment>[],
          )
          .add(
            DraftAttachment(
              mediaId: row.read<int>('media_file_id'),
              relativePath: row.read<String>('relative_path'),
              mimeType: row.read<String>('mime_type'),
              sortOrder: row.read<int>('sort_order'),
            ),
          );
    }
    return grouped;
  }

  /// Decodes a stored payload, or null when the version or shape is unknown.
  TransactionDraftPayload? _decodePayload(TransactionDraftRow row) {
    if (row.payloadVersion != kDraftPayloadVersion) {
      return null;
    }
    try {
      final decoded = jsonDecode(row.payloadJson);
      if (decoded is! Map<String, Object?>) {
        return null;
      }
      return TransactionDraftPayload.fromJson(decoded);
    } on FormatException {
      return null;
    }
  }
}
