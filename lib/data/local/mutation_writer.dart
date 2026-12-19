import 'package:drift/drift.dart';

import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/clock.dart';
import '../../domain/value_objects/ledger_validation.dart';
import '../../domain/value_objects/revision.dart';
import 'app_database.dart';
import 'dao/ledger_dao.dart';

enum BusinessTable {
  accounts('accounts'),
  categories('transaction_categories'),
  rates('exchange_rates'),
  settings('app_settings'),
  tags('tags'),
  templates('templates'),
  occurrences('scheduled_occurrences'),
  transactions('transactions'),
  transactionTags('transaction_tags'),
  templateTags('template_tags'),
  importPresets('import_presets'),
  importBatches('import_batches'),
  transactionImportLinks('transaction_import_links'),
  transactionAttachments('transaction_attachments');

  const BusinessTable(this.sqlName);
  final String sqlName;
}

/// The one metadata/CAS path for every business table. Always used inside a UoW.
final class MutationWriter {
  MutationWriter(this.db, this.clock, this.ensureActive);
  final AppDatabase db;
  final Clock clock;
  final void Function() ensureActive;
  static const _metadata = {
    'id',
    'created_at',
    'updated_at',
    'deleted_at',
    'revision',
  };

  MutationStamp prepare(Iterable<RowMetadata> existing) {
    ensureActive();
    var time = BigInt.from(clock.nowMs);
    if (time.isNegative) {
      throw const ValidationFailure(
        'Clock must be nonnegative.',
        field: 'clock',
      );
    }
    for (final row in existing) {
      if (row.revision == maxInt64 || row.updatedAt == maxInt64) {
        throw const IntegrityFailure('Timestamp or revision range exhausted.');
      }
      final next = BigInt.from(row.updatedAt) + BigInt.one;
      if (next > time) time = next;
    }
    if (time > BigInt.from(maxInt64)) {
      throw const IntegrityFailure('Timestamp overflow.');
    }
    return MutationStamp(time.toInt());
  }

  TableInfo<Table, dynamic> _table(BusinessTable table) => db.allTables
      .singleWhere((value) => value.actualTableName == table.sqlName);

  void _validateFieldsAgainst(
    Set<String> allowed,
    Map<String, Object?> fields,
  ) {
    if (fields.keys.any(
      (key) => _metadata.contains(key) || !allowed.contains(key),
    )) {
      throw const ValidationFailure('Unknown or immutable mutation field.');
    }
  }

  void _validateFields(BusinessTable table, Map<String, Object?> fields) {
    _validateFieldsAgainst(
      _table(table).$columns.map((column) => column.$name).toSet(),
      fields,
    );
  }

  Future<RowMetadata?> metadata(BusinessTable table, String id) async {
    ensureActive();
    final rows = await db
        .customSelect(
          'SELECT id, created_at, updated_at, deleted_at, revision FROM "${table.sqlName}" WHERE id = ?',
          variables: [Variable(id)],
        )
        .get();
    return rows.isEmpty ? null : readMetadata(rows.single);
  }

  Future<void> insert(
    BusinessTable table,
    String id,
    Map<String, Object?> fields,
    MutationStamp stamp,
  ) async {
    ensureActive();
    UuidV7.parse(id);
    _validateFields(table, fields);
    if (table == BusinessTable.transactionAttachments &&
        fields['purged_at'] != null) {
      throw const ValidationFailure(
        'A newly inserted attachment cannot already be purged.',
        field: 'purged_at',
      );
    }
    if (stamp.timeMs < 0) {
      throw const IntegrityFailure('Invalid mutation time.');
    }
    final row = {
      ...fields,
      'id': id,
      'created_at': stamp.timeMs,
      'updated_at': stamp.timeMs,
      'deleted_at': null,
      'revision': 1,
    };
    final names = row.keys.map((key) => '"$key"').join(',');
    final placeholders = List.filled(row.length, '?').join(',');
    await db.customInsert(
      'INSERT INTO "${table.sqlName}" ($names) VALUES ($placeholders)',
      variables: row.values.map((value) => Variable(value)).toList(),
      updates: {_table(table)},
    );
  }

  Future<void> insertMany(
    BusinessTable table,
    Iterable<({String id, Map<String, Object?> fields})> entries,
    MutationStamp stamp,
  ) async {
    ensureActive();
    if (stamp.timeMs < 0) {
      throw const IntegrityFailure('Invalid mutation time.');
    }
    final tableInfo = _table(table);
    final allowed = tableInfo.$columns.map((column) => column.$name).toSet();
    final rows = <Map<String, Object?>>[];
    final seenIds = <String>{};
    for (final entry in entries) {
      UuidV7.parse(entry.id);
      if (!seenIds.add(entry.id)) {
        throw const ValidationFailure('Batch insert contains a duplicate ID.');
      }
      _validateFieldsAgainst(allowed, entry.fields);
      if (table == BusinessTable.transactionAttachments &&
          entry.fields['purged_at'] != null) {
        throw const ValidationFailure(
          'A newly inserted attachment cannot already be purged.',
          field: 'purged_at',
        );
      }
      rows.add({
        ...entry.fields,
        'id': entry.id,
        'created_at': stamp.timeMs,
        'updated_at': stamp.timeMs,
        'deleted_at': null,
        'revision': 1,
      });
    }
    if (rows.isEmpty) return;
    final names = rows.first.keys.map((key) => '"$key"').join(',');
    final placeholders = List.filled(rows.first.length, '?').join(',');
    final sql =
        'INSERT INTO "${table.sqlName}" ($names) VALUES ($placeholders)';
    await db.batch((batch) {
      for (final row in rows) {
        batch.customStatement(sql, row.values.toList());
      }
    });
    db.markTablesUpdated([tableInfo]);
  }

  Future<void> tombstoneMany(
    BusinessTable table,
    Iterable<RowMetadata> rows,
    MutationStamp stamp,
  ) async {
    ensureActive();
    if (table == BusinessTable.importBatches) {
      throw const ValidationFailure(
        'Import batches cannot be deleted; mark them reverted instead.',
        field: 'status',
      );
    }
    if (stamp.timeMs < 0) {
      throw const IntegrityFailure('Invalid mutation time.');
    }
    final entries = rows.toList();
    if (entries.isEmpty) return;
    final seenIds = <String>{};
    for (final row in entries) {
      UuidV7.parse(row.id);
      if (!seenIds.add(row.id)) {
        throw const ValidationFailure(
          'Batch tombstone contains a duplicate ID.',
        );
      }
      if (row.isDeleted) {
        throw const RevisionConflict(
          'CAS row is missing, changed, or deleted.',
        );
      }
      if (row.revision == maxInt64 ||
          row.updatedAt == maxInt64 ||
          stamp.timeMs <= row.updatedAt) {
        throw const IntegrityFailure(
          'Mutation metadata is exhausted or not monotonic.',
        );
      }
    }
    final tableInfo = _table(table);
    final sql =
        'UPDATE "${table.sqlName}" '
        'SET updated_at = ?, revision = ?, deleted_at = ? '
        'WHERE id = ? AND revision = ? AND deleted_at IS NULL';
    await db.batch((batch) {
      for (final row in entries) {
        batch.customStatement(sql, [
          stamp.timeMs,
          row.revision + 1,
          stamp.timeMs,
          row.id,
          row.revision,
        ]);
      }
    });
    const chunkSize = 400;
    for (var offset = 0; offset < entries.length; offset += chunkSize) {
      final end = offset + chunkSize < entries.length
          ? offset + chunkSize
          : entries.length;
      final chunk = entries.sublist(offset, end);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final stored = await db
          .customSelect(
            'SELECT id, revision, updated_at, deleted_at '
            'FROM "${table.sqlName}" WHERE id IN ($placeholders)',
            variables: chunk.map((row) => Variable(row.id)).toList(),
          )
          .get();
      final storedById = {
        for (final row in stored) row.read<String>('id'): row,
      };
      if (storedById.length != chunk.length) {
        throw const RevisionConflict(
          'CAS tombstone batch could not verify every row.',
        );
      }
      for (final expected in chunk) {
        final actual = storedById[expected.id]!;
        if (actual.read<int>('revision') != expected.revision + 1 ||
            actual.read<int>('updated_at') != stamp.timeMs ||
            actual.readNullable<int>('deleted_at') != stamp.timeMs) {
          throw const RevisionConflict(
            'CAS tombstone batch changed an unexpected row.',
          );
        }
      }
    }
    db.markTablesUpdated([tableInfo]);
  }

  Future<void> update(
    BusinessTable table,
    String id,
    Revision expected,
    Map<String, Object?> fields,
    MutationStamp stamp, {
    bool deleted = false,
  }) async {
    ensureActive();
    if (deleted && table == BusinessTable.importBatches) {
      throw const ValidationFailure(
        'Import batches cannot be deleted; mark them reverted instead.',
        field: 'status',
      );
    }
    if (table == BusinessTable.importBatches &&
        fields.containsKey('status') &&
        fields['status'] != 'reverted') {
      throw const ValidationFailure(
        'Import batch status can only advance to reverted.',
        field: 'status',
      );
    }
    if (table == BusinessTable.transactionAttachments &&
        fields.containsKey('purged_at')) {
      throw const ValidationFailure(
        'Attachment purge metadata must use the dedicated tombstone operation.',
        field: 'purged_at',
      );
    }
    _validateFields(table, fields);
    final current = await metadata(table, id);
    if (current == null ||
        current.isDeleted ||
        current.revision != expected.value) {
      throw const RevisionConflict('CAS row is missing, changed, or deleted.');
    }
    if (current.revision == maxInt64 ||
        current.updatedAt == maxInt64 ||
        stamp.timeMs <= current.updatedAt) {
      throw const IntegrityFailure(
        'Mutation metadata is exhausted or not monotonic.',
      );
    }
    final values = {
      ...fields,
      'updated_at': stamp.timeMs,
      'revision': current.revision + 1,
      if (deleted) 'deleted_at': stamp.timeMs,
    };
    final assignments = values.keys.map((key) => '"$key" = ?').join(',');
    final count = await db.customUpdate(
      'UPDATE "${table.sqlName}" SET $assignments WHERE id = ? AND revision = ? AND deleted_at IS NULL',
      variables: [
        ...values.values.map((value) => Variable(value)),
        Variable(id),
        Variable(expected.value),
      ],
      updates: {_table(table)},
    );
    if (count != 1) {
      throw const RevisionConflict('CAS must change exactly one live row.');
    }
  }

  /// Explicit tombstone-only maintenance operation for attachment blob purge.
  ///
  /// This cannot update a live row and is intentionally separate from [update]
  /// so it cannot become a generic way to mutate soft-deleted business rows.
  Future<void> purgeAttachment(
    String id,
    Revision expected,
    MutationStamp stamp,
  ) async {
    ensureActive();
    UuidV7.parse(id);
    final rows = await db
        .customSelect(
          'SELECT deleted_at, purged_at, updated_at, revision '
          'FROM transaction_attachments WHERE id = ?',
          variables: [Variable(id)],
        )
        .get();
    if (rows.isEmpty) {
      throw const RevisionConflict('Attachment tombstone is missing.');
    }
    final row = rows.single;
    final deletedAt = row.readNullable<int>('deleted_at');
    final purgedAt = row.readNullable<int>('purged_at');
    final updatedAt = row.read<int>('updated_at');
    final revision = row.read<int>('revision');
    if (deletedAt == null) {
      throw const ValidationFailure(
        'Only soft-deleted attachments can be purged.',
        field: 'deleted_at',
      );
    }
    if (purgedAt != null || revision != expected.value) {
      throw const RevisionConflict(
        'Attachment purge CAS row is missing, changed, or already purged.',
      );
    }
    if (revision == maxInt64 ||
        updatedAt == maxInt64 ||
        stamp.timeMs <= updatedAt ||
        stamp.timeMs < deletedAt) {
      throw const IntegrityFailure(
        'Attachment purge metadata is exhausted or not monotonic.',
      );
    }
    final count = await db.customUpdate(
      'UPDATE transaction_attachments '
      'SET purged_at = ?, updated_at = ?, revision = ? '
      'WHERE id = ? AND revision = ? AND deleted_at IS NOT NULL '
      'AND purged_at IS NULL',
      variables: [
        Variable(stamp.timeMs),
        Variable(stamp.timeMs),
        Variable(revision + 1),
        Variable(id),
        Variable(expected.value),
      ],
      updates: {_table(BusinessTable.transactionAttachments)},
    );
    if (count != 1) {
      throw const RevisionConflict(
        'Attachment purge CAS must change exactly one tombstone.',
      );
    }
  }
}
