import 'package:drift/drift.dart';

import '../../domain/models/template_dependency.dart';
import '../../domain/models/transaction_template.dart';
import '../database/app_database.dart';

/// Structured template references used by delete checks and currency locking.
///
/// The queries run inside the caller's transaction and include hidden templates
/// as well as templates owned by paused, ended or deleted-but-retained plans:
/// a plan reference blocks a deletion exactly like an ordinary template one.
/// They never enter the write queue, so an account, category or tag write can
/// reuse them while it owns the queue slot.
class TemplateReferenceStore {
  TemplateReferenceStore(this.database);

  final AppDatabase database;

  /// Default number of detailed entries returned per dependency.
  static const int defaultSampleSize = 20;

  /// Templates referencing any of [accountIds] on either side.
  Future<TemplateDependency> forAccounts(
    List<int> accountIds, {
    int limit = defaultSampleSize,
  }) async {
    final ids = <int>{...accountIds.where((id) => id > 0)}.toList();
    if (ids.isEmpty) {
      return const TemplateDependency();
    }
    final placeholders = _placeholders(ids.length);
    final variables = <Variable<Object>>[
      for (final id in ids) Variable<int>(id),
      for (final id in ids) Variable<int>(id),
    ];
    final total = await database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_templates '
          'WHERE source_account_id IN ($placeholders) '
          'OR destination_account_id IN ($placeholders)',
          variables: variables,
        )
        .getSingle();
    final rows = await database
        .customSelect(
          'SELECT t.id, t.name, t.hidden, t.source_account_id, '
          't.destination_account_id, p.id AS plan_id '
          'FROM transaction_templates t '
          'LEFT JOIN scheduled_plans p ON p.template_id = t.id '
          'WHERE t.source_account_id IN ($placeholders) '
          'OR t.destination_account_id IN ($placeholders) '
          'ORDER BY t.sort_order, t.id LIMIT ?',
          variables: <Variable<Object>>[...variables, Variable<int>(limit)],
        )
        .get();
    final referenced = ids.toSet();
    return TemplateDependency(
      totalCount: total.read<int>('c'),
      items: <TemplateDependencyItem>[
        for (final row in rows)
          TemplateDependencyItem(
            templateId: row.read<int>('id'),
            name: row.read<String>('name'),
            hidden: row.read<int>('hidden') == 1,
            planId: row.readNullable<int>('plan_id'),
            roles: <TemplateReferenceRole>{
              if (referenced.contains(row.read<int>('source_account_id')))
                TemplateReferenceRole.sourceAccount,
              if (row.readNullable<int>('destination_account_id') != null &&
                  referenced.contains(
                    row.readNullable<int>('destination_account_id')!,
                  ))
                TemplateReferenceRole.destinationAccount,
            },
          ),
      ],
    );
  }

  /// Templates classifying with [categoryId] directly.
  Future<TemplateDependency> forCategory(
    int categoryId, {
    int limit = defaultSampleSize,
  }) async {
    final total = await database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_templates '
          'WHERE category_id = ?',
          variables: <Variable<int>>[Variable<int>(categoryId)],
        )
        .getSingle();
    final rows = await database
        .customSelect(
          'SELECT t.id, t.name, t.hidden, p.id AS plan_id '
          'FROM transaction_templates t '
          'LEFT JOIN scheduled_plans p ON p.template_id = t.id '
          'WHERE t.category_id = ? ORDER BY t.sort_order, t.id LIMIT ?',
          variables: <Variable<Object>>[
            Variable<int>(categoryId),
            Variable<int>(limit),
          ],
        )
        .get();
    return TemplateDependency(
      totalCount: total.read<int>('c'),
      items: <TemplateDependencyItem>[
        for (final row in rows)
          TemplateDependencyItem(
            templateId: row.read<int>('id'),
            name: row.read<String>('name'),
            hidden: row.read<int>('hidden') == 1,
            planId: row.readNullable<int>('plan_id'),
            roles: const <TemplateReferenceRole>{
              TemplateReferenceRole.category,
            },
          ),
      ],
    );
  }

  /// Templates whose final tag set contains [tagId].
  Future<TemplateDependency> forTag(
    int tagId, {
    int limit = defaultSampleSize,
  }) async {
    final total = await database
        .customSelect(
          'SELECT COUNT(*) AS c FROM template_tags WHERE tag_id = ?',
          variables: <Variable<int>>[Variable<int>(tagId)],
        )
        .getSingle();
    final rows = await database
        .customSelect(
          'SELECT t.id, t.name, t.hidden, p.id AS plan_id '
          'FROM template_tags tt '
          'JOIN transaction_templates t ON t.id = tt.template_id '
          'LEFT JOIN scheduled_plans p ON p.template_id = t.id '
          'WHERE tt.tag_id = ? ORDER BY t.sort_order, t.id LIMIT ?',
          variables: <Variable<Object>>[
            Variable<int>(tagId),
            Variable<int>(limit),
          ],
        )
        .get();
    return TemplateDependency(
      totalCount: total.read<int>('c'),
      items: <TemplateDependencyItem>[
        for (final row in rows)
          TemplateDependencyItem(
            templateId: row.read<int>('id'),
            name: row.read<String>('name'),
            hidden: row.read<int>('hidden') == 1,
            planId: row.readNullable<int>('plan_id'),
            roles: const <TemplateReferenceRole>{TemplateReferenceRole.tag},
          ),
      ],
    );
  }

  static String _placeholders(int count) =>
      List<String>.filled(count, '?').join(', ');
}
