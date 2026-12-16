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
  templateTags('template_tags');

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

  void _validateFields(BusinessTable table, Map<String, Object?> fields) {
    final allowed = _table(table).$columns
        .map((column) => column.$name)
        .toSet();
    if (fields.keys.any(
      (key) => _metadata.contains(key) || !allowed.contains(key),
    )) {
      throw const ValidationFailure('Unknown or immutable mutation field.');
    }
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

  Future<void> update(
    BusinessTable table,
    String id,
    Revision expected,
    Map<String, Object?> fields,
    MutationStamp stamp, {
    bool deleted = false,
  }) async {
    ensureActive();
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
}
