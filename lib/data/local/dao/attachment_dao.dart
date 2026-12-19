import 'package:drift/drift.dart';

import '../../../domain/entities/attachment.dart';
import '../../../domain/value_objects/revision.dart';
import '../app_database.dart';

Attachment readAttachment(QueryRow row) => Attachment(
  metadata: RowMetadata(
    id: row.read<String>('id'),
    createdAt: row.read<int>('created_at'),
    updatedAt: row.read<int>('updated_at'),
    deletedAt: row.readNullable<int>('deleted_at'),
    revision: row.read<int>('revision'),
  ),
  transactionId: row.read<String>('transaction_id'),
  originalName: row.read<String>('original_name'),
  mediaType: row.read<String>('media_type'),
  byteLength: row.read<int>('byte_length'),
  sha256: row.read<String>('sha256'),
  widthPx: row.read<int>('width_px'),
  heightPx: row.read<int>('height_px'),
  sortOrder: row.read<int>('sort_order'),
  purgedAt: row.readNullable<int>('purged_at'),
);

final class AttachmentDao {
  AttachmentDao(this.db, {void Function()? ensureActive})
    : _ensureActive = ensureActive ?? _noop;

  final AppDatabase db;
  final void Function() _ensureActive;
  static void _noop() {}

  Future<Attachment?> byId(String id) async {
    _ensureActive();
    final rows = await db
        .customSelect(
          'SELECT * FROM transaction_attachments WHERE id = ?',
          variables: [Variable(id)],
        )
        .get();
    return rows.isEmpty ? null : readAttachment(rows.single);
  }

  Future<List<Attachment>> list({
    String? transactionId,
    bool includeDeleted = false,
  }) async {
    _ensureActive();
    final where = <String>[];
    final variables = <Variable<Object>>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (transactionId != null) {
      where.add('transaction_id = ?');
      variables.add(Variable<String>(transactionId));
    }
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} ';
    final rows = await db
        .customSelect(
          'SELECT * FROM transaction_attachments $clause'
          'ORDER BY transaction_id, sort_order, id',
          variables: variables,
        )
        .get();
    return rows.map(readAttachment).toList();
  }

  Future<List<Attachment>> bySha256(String sha256) async {
    _ensureActive();
    final rows = await db
        .customSelect(
          'SELECT * FROM transaction_attachments '
          'WHERE sha256 = ? ORDER BY id',
          variables: [Variable(sha256)],
        )
        .get();
    return rows.map(readAttachment).toList();
  }

  Future<List<Attachment>> listForTransactions(
    Iterable<String> transactionIds, {
    bool includeDeleted = false,
  }) async {
    _ensureActive();
    final unique = transactionIds.toSet().toList();
    final result = <Attachment>[];
    const chunkSize = 400;
    for (var offset = 0; offset < unique.length; offset += chunkSize) {
      final end = offset + chunkSize < unique.length
          ? offset + chunkSize
          : unique.length;
      final chunk = unique.sublist(offset, end);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final where = includeDeleted ? 'WHERE' : 'WHERE deleted_at IS NULL AND';
      final rows = await db
          .customSelect(
            'SELECT * FROM transaction_attachments '
            '$where transaction_id IN ($placeholders) '
            'ORDER BY transaction_id, sort_order, id',
            variables: chunk.map((id) => Variable<String>(id)).toList(),
          )
          .get();
      result.addAll(rows.map(readAttachment));
    }
    return result;
  }
}
