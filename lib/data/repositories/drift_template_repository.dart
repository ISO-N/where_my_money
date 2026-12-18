import 'package:drift/drift.dart' show Variable;

import '../../domain/entities/template.dart';
import '../../domain/repositories/template_repository.dart';
import '../local/app_database.dart' show AppDatabase;
import '../local/dao/ledger_dao.dart';

final class DriftTemplateRepository implements TemplateRepository {
  DriftTemplateRepository(this.database) : _dao = LedgerDao(database);

  final AppDatabase database;
  final LedgerDao _dao;

  @override
  Future<Template?> get(String id) async {
    final value = await _dao.template(id);
    return value?.metadata.isDeleted == false ? value : null;
  }

  @override
  Stream<List<Template>> watch({TemplateKind? kind}) => database
      .customSelect(
        'SELECT * FROM templates WHERE deleted_at IS NULL '
        '${kind == null ? '' : 'AND template_kind = ? '}'
        'ORDER BY template_kind, sort_order, id',
        variables: [if (kind != null) Variable<String>(kind.name)],
        readsFrom: {database.templates},
      )
      .watch()
      .map((rows) => rows.map(readTemplate).toList());

  @override
  Stream<List<Occurrence>> watchOccurrences({
    String? templateId,
    OccurrenceStatus? status,
    int limit = 200,
  }) => database
      .customSelect(
        'SELECT * FROM scheduled_occurrences WHERE deleted_at IS NULL '
        '${templateId == null ? '' : 'AND template_id = ? '}'
        '${status == null ? '' : 'AND status = ? '}'
        'ORDER BY scheduled_at DESC, id DESC LIMIT ?',
        variables: [
          if (templateId != null) Variable<String>(templateId),
          if (status != null) Variable<String>(status.name),
          Variable<int>(limit),
        ],
        readsFrom: {database.scheduledOccurrences, database.templates},
      )
      .watch()
      .map((rows) => rows.map(readOccurrence).toList());
}
