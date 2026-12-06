import 'package:drift/drift.dart';

import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_template.dart';
import '../database/app_database.dart';

/// Display metadata of one referenced account, resolved in one query.
typedef AccountLabel = ({String name, bool hidden});

/// Display metadata of one referenced category, resolved in one query.
typedef CategoryLabel = ({
  String name,
  int colorRgb,
  String? iconKey,
  bool hidden,
});

/// Assembles template views, ordinary and plan owned alike.
///
/// Names, icons, hidden states and tags are always read from the latest rows on
/// the caller's snapshot, so a rename or a newly hidden reference is visible
/// without copying anything into the template. Plan ownership comes from the
/// unique `scheduled_plans.template_id` relation.
class TemplateViewReader {
  TemplateViewReader(this.database);

  final AppDatabase database;

  /// Views of [rows] in the given order.
  ///
  /// [planIdsByTemplate] maps a template id to the plan owning it; a template
  /// missing from the map is an ordinary template.
  Future<List<TransactionTemplateView>> viewsOf(
    List<TransactionTemplateRow> rows, {
    Map<int, int> planIdsByTemplate = const <int, int>{},
  }) async {
    if (rows.isEmpty) {
      return const <TransactionTemplateView>[];
    }
    final templateIds = <int>[for (final row in rows) row.id];
    final accountIds = <int>{
      for (final row in rows) row.sourceAccountId,
      for (final row in rows)
        if (row.destinationAccountId != null) row.destinationAccountId!,
    };
    final categoryIds = <int>{for (final row in rows) row.categoryId};
    final accounts = await accountLabels(accountIds.toList());
    final categories = await categoryLabels(categoryIds.toList());
    final tags = await tagsByTemplate(templateIds);
    return <TransactionTemplateView>[
      for (final row in rows)
        viewOf(
          row,
          accounts: accounts,
          categories: categories,
          tags: tags[row.id] ?? const <TemplateTag>[],
          planId: planIdsByTemplate[row.id],
        ),
    ];
  }

  TransactionTemplateView viewOf(
    TransactionTemplateRow row, {
    required Map<int, AccountLabel> accounts,
    required Map<int, CategoryLabel> categories,
    required List<TemplateTag> tags,
    int? planId,
  }) {
    final source = accounts[row.sourceAccountId];
    final destination = row.destinationAccountId == null
        ? null
        : accounts[row.destinationAccountId!];
    final category = categories[row.categoryId];
    return TransactionTemplateView(
      template: templateFromRow(row),
      planId: planId,
      sourceAccountName: source?.name ?? '已失效账户',
      sourceAccountHidden: source?.hidden ?? true,
      destinationAccountName: row.destinationAccountId == null
          ? null
          : (destination?.name ?? '已失效账户'),
      destinationAccountHidden:
          row.destinationAccountId != null && (destination?.hidden ?? true),
      categoryName: category?.name ?? '已失效分类',
      categoryColorRgb: category?.colorRgb,
      categoryIconKey: category?.iconKey,
      categoryHidden: category?.hidden ?? true,
      tags: tags,
    );
  }

  /// Domain template of one stored row.
  TransactionTemplate templateFromRow(TransactionTemplateRow row) {
    return TransactionTemplate(
      id: row.id,
      name: row.name,
      kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
      sourceAccountId: row.sourceAccountId,
      amountMinor: row.amountMinor,
      destinationAccountId: row.destinationAccountId,
      destinationAmountMinor: row.destinationAmountMinor,
      categoryId: row.categoryId,
      note: row.note,
      hidden: row.hidden,
      sortOrder: row.sortOrder,
    );
  }

  Future<Map<int, AccountLabel>> accountLabels(List<int> ids) async {
    if (ids.isEmpty) {
      return const <int, AccountLabel>{};
    }
    final rows = await database
        .customSelect(
          'SELECT a.id, a.name, (a.hidden = 1 OR COALESCE(g.hidden, 0) = 1) '
          'AS unavailable FROM accounts a '
          'LEFT JOIN account_groups g ON g.id = a.group_id '
          'WHERE a.id IN (${placeholders(ids.length)})',
          variables: <Variable<Object>>[
            for (final id in ids) Variable<int>(id),
          ],
        )
        .get();
    return <int, AccountLabel>{
      for (final row in rows)
        row.read<int>('id'): (
          name: row.read<String>('name'),
          hidden: row.read<int>('unavailable') == 1,
        ),
    };
  }

  Future<Map<int, CategoryLabel>> categoryLabels(List<int> ids) async {
    if (ids.isEmpty) {
      return const <int, CategoryLabel>{};
    }
    final rows = await database
        .customSelect(
          'SELECT c.id, c.name, c.color_rgb, c.builtin_icon_key, '
          '(c.hidden = 1 OR COALESCE(p.hidden, 0) = 1) AS unavailable '
          'FROM categories c '
          'LEFT JOIN categories p ON p.id = c.parent_id '
          'WHERE c.id IN (${placeholders(ids.length)})',
          variables: <Variable<Object>>[
            for (final id in ids) Variable<int>(id),
          ],
        )
        .get();
    return <int, CategoryLabel>{
      for (final row in rows)
        row.read<int>('id'): (
          name: row.read<String>('name'),
          colorRgb: row.read<int>('color_rgb'),
          iconKey: row.readNullable<String>('builtin_icon_key'),
          hidden: row.read<int>('unavailable') == 1,
        ),
    };
  }

  /// Tags of [templateIds] in management order, hidden ones included.
  Future<Map<int, List<TemplateTag>>> tagsByTemplate(
    List<int> templateIds,
  ) async {
    if (templateIds.isEmpty) {
      return const <int, List<TemplateTag>>{};
    }
    final rows = await database
        .customSelect(
          'SELECT tt.template_id, t.id, t.group_id, g.name AS group_name, '
          't.name, t.sort_order, t.hidden FROM template_tags tt '
          'JOIN tags t ON t.id = tt.tag_id '
          'JOIN tag_groups g ON g.id = t.group_id '
          'WHERE tt.template_id IN (${placeholders(templateIds.length)}) '
          'ORDER BY g.sort_order, g.id, t.sort_order, t.id',
          variables: <Variable<Object>>[
            for (final id in templateIds) Variable<int>(id),
          ],
        )
        .get();
    final result = <int, List<TemplateTag>>{};
    for (final row in rows) {
      result
          .putIfAbsent(row.read<int>('template_id'), () => <TemplateTag>[])
          .add(
            TemplateTag(
              id: row.read<int>('id'),
              groupId: row.read<int>('group_id'),
              groupName: row.read<String>('group_name'),
              name: row.read<String>('name'),
              sortOrder: row.read<int>('sort_order'),
              hidden: row.read<int>('hidden') == 1,
            ),
          );
    }
    return result;
  }

  /// Placeholder list for an `IN (...)` clause.
  static String placeholders(int count) =>
      List<String>.filled(count, '?').join(', ');
}
