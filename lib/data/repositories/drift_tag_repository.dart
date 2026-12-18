import 'package:drift/drift.dart' show Variable;

import '../../domain/entities/tag.dart';
import '../../domain/repositories/tag_repository.dart';
import '../local/app_database.dart' show AppDatabase;
import '../local/dao/ledger_dao.dart';

final class DriftTagRepository implements TagRepository {
  DriftTagRepository(this.database) : _dao = LedgerDao(database);

  final AppDatabase database;
  final LedgerDao _dao;

  @override
  Future<Tag?> get(String id) async {
    final value = await _dao.tag(id);
    return value?.metadata.isDeleted == false ? value : null;
  }

  @override
  Future<List<Tag>> list() => _dao.tags();

  @override
  Stream<List<Tag>> watch() => database
      .customSelect(
        'SELECT * FROM tags WHERE deleted_at IS NULL ORDER BY sort_order, id',
        readsFrom: {database.tags},
      )
      .watch()
      .map((rows) => rows.map(readTag).toList());

  @override
  Stream<Set<String>> watchTransactionTagIds(String transactionId) => database
      .customSelect(
        'SELECT r.tag_id FROM transaction_tags r '
        'JOIN tags g ON g.id = r.tag_id '
        'WHERE r.transaction_id = ? AND r.deleted_at IS NULL '
        'AND g.deleted_at IS NULL ORDER BY r.tag_id',
        variables: [Variable<String>(transactionId)],
        readsFrom: {database.transactionTags, database.tags},
      )
      .watch()
      .map((rows) => {for (final row in rows) row.read<String>('tag_id')});

  @override
  Stream<Set<String>> watchTemplateTagIds(String templateId) => database
      .customSelect(
        'SELECT r.tag_id FROM template_tags r '
        'JOIN tags g ON g.id = r.tag_id '
        'WHERE r.template_id = ? AND r.deleted_at IS NULL '
        'AND g.deleted_at IS NULL ORDER BY r.tag_id',
        variables: [Variable<String>(templateId)],
        readsFrom: {database.templateTags, database.tags},
      )
      .watch()
      .map((rows) => {for (final row in rows) row.read<String>('tag_id')});
}
