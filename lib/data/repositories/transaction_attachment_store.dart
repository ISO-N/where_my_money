import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/models/media_file.dart';
import '../../domain/models/transaction_attachment.dart';
import '../database/app_database.dart';
import 'media_reference_store.dart';

/// Attachment reads and reference replacement shared by every transaction
/// write path.
///
/// Like [TransactionWriteStore] these helpers never enter the write queue and
/// never open a transaction: the caller already owns one, and must reuse it so
/// the transaction row, its tags, its images and the account effects commit or
/// roll back together.
class TransactionAttachmentStore {
  TransactionAttachmentStore({
    required this.database,
    MediaReferenceStore? references,
  }) : references = references ?? MediaReferenceStore(database: database);

  final AppDatabase database;
  final MediaReferenceStore references;

  /// Replaces the complete ordered image set of [transactionId].
  ///
  /// New files are registered first, so their registry rows and the links are
  /// written in the caller's transaction. Removed links are deleted; their
  /// files stay until cleanup proves no transaction, draft or icon needs them.
  Future<void> replace(
    int transactionId,
    List<AttachmentSelection> selections, {
    required int now,
  }) async {
    if (selections.length > kMaxTransactionAttachments) {
      throw LedgerFailure.validation(
        '每笔流水最多 $kMaxTransactionAttachments 张图片',
        fieldErrors: <String, String>{
          'attachments': '最多 $kMaxTransactionAttachments 张图片',
        },
      );
    }

    // Register every new file first so ids exist, then keep the exact order the
    // caller asked for instead of appending new images after saved ones.
    final published = <PublishedMediaFile>[
      for (final selection in selections)
        if (selection.published != null) selection.published!,
    ];
    final registeredByPath = <String, int>{};
    if (published.isNotEmpty) {
      final registered = await references.registerPublishedFiles(
        published,
        now: now,
      );
      for (final media in registered) {
        registeredByPath[media.relativePath] = media.id;
      }
    }

    final ordered = <int>[];
    for (final selection in selections) {
      final existingId = selection.mediaId;
      final mediaId =
          existingId ?? registeredByPath[selection.published!.relativePath]!;
      if (ordered.contains(mediaId)) {
        continue;
      }
      ordered.add(mediaId);
    }

    // Referenced existing ids must still be registered.
    final existingIds = <int>{
      for (final selection in selections)
        if (selection.mediaId != null) selection.mediaId!,
    };
    if (existingIds.isNotEmpty) {
      final found = await references.mediaByIds(existingIds);
      for (final id in existingIds) {
        if (!found.containsKey(id)) {
          throw LedgerFailure.notFound('图片不存在');
        }
      }
    }

    await (database.delete(
      database.transactionAttachments,
    )..where((table) => table.transactionId.equals(transactionId))).go();

    var sortOrder = 0;
    for (final mediaId in ordered) {
      await database
          .into(database.transactionAttachments)
          .insert(
            TransactionAttachmentsCompanion.insert(
              transactionId: transactionId,
              mediaFileId: mediaId,
              sortOrder: sortOrder,
            ),
          );
      sortOrder++;
    }
  }

  /// Saved images of several transactions, ordered for rendering.
  Future<Map<int, List<TransactionAttachment>>> byTransaction(
    Iterable<int> transactionIds,
  ) async {
    final unique = <int>{...transactionIds}.toList();
    final result = <int, List<TransactionAttachment>>{
      for (final id in unique) id: <TransactionAttachment>[],
    };
    if (unique.isEmpty) {
      return result;
    }
    final rows = await database
        .customSelect(
          'SELECT a.transaction_id, a.media_file_id, a.sort_order, '
          'm.relative_path, m.mime_type '
          'FROM transaction_attachments a '
          'JOIN media_files m ON m.id = a.media_file_id '
          'WHERE a.transaction_id IN '
          '(${List<String>.filled(unique.length, '?').join(', ')}) '
          'ORDER BY a.transaction_id, a.sort_order, a.media_file_id',
          variables: <Variable<Object>>[
            for (final id in unique) Variable<int>(id),
          ],
        )
        .get();
    for (final row in rows) {
      final transactionId = row.read<int>('transaction_id');
      result[transactionId]?.add(
        TransactionAttachment(
          mediaId: row.read<int>('media_file_id'),
          relativePath: row.read<String>('relative_path'),
          mimeType: row.read<String>('mime_type'),
          sortOrder: row.read<int>('sort_order'),
        ),
      );
    }
    return result;
  }

  /// Every relative path referenced by a transaction attachment.
  Future<Set<String>> referencedPaths() async {
    final rows = await database
        .customSelect(
          'SELECT DISTINCT m.relative_path FROM transaction_attachments a '
          'JOIN media_files m ON m.id = a.media_file_id',
        )
        .get();
    return <String>{
      for (final row in rows) row.read<String>('relative_path'),
    };
  }
}
