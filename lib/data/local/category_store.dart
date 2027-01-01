import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/category_catalog.dart';
import '../../domain/receipt.dart';

typedef CategoryRow = Map<String, Object?>;

String categoryGroupId(String categoryId) => 'group/$categoryId';

String newCategoryId() => 'category/${const Uuid().v4()}';
String newCategoryGroupId() => 'group/${const Uuid().v4()}';

CategoryGroup _group(CategoryRow row) => CategoryGroup(
  id: row['id'] as String,
  kind: LineKind.values.byName(row['kind'] as String),
  label: row['label'] as String,
  iconId: row['icon'] as int,
  color: row['color'] as int,
  position: row['position'] as int,
  hidden: row['hidden'] == 1,
);

Category _category(CategoryRow row, Map<String, CategoryGroup> groups) {
  final groupId = row['group_id'] as String;
  final group = groups[groupId];
  if (group == null) {
    throw const FormatException('本地分类分组不完整，请从备份恢复后重试');
  }
  return Category.seeded(
    group.label,
    row['label'] as String,
    row['icon'] as int,
    id: row['id'] as String,
    groupId: groupId,
    position: row['position'] as int,
    hidden: row['hidden'] == 1,
    kind: LineKind.values.byName(row['kind'] as String),
    color: row['color'] as int,
    parentIconId: group.iconId,
    presetKey: row['preset_key'] as String?,
  );
}

LineKind _kindFor(String value) =>
    LineKind.values.where((kind) => kind.name == value).firstOrNull ??
    (throw const FormatException('本地分类类型无效，请从备份恢复后重试'));

Future<void> seedCategoryCatalog(
  Transaction db, {
  bool migrateExisting = false,
}) async {
  final existing = migrateExisting
      ? await db.query('categories', orderBy: 'rowid')
      : const <CategoryRow>[];
  final existingIds = {for (final row in existing) row['id'] as String};
  final existingGroups = migrateExisting
      ? await db.query('category_groups', orderBy: 'rowid')
      : const <CategoryRow>[];
  final groupIds = {for (final row in existingGroups) row['id'] as String};
  final batch = db.batch();
  var groupPosition = existingGroups.length;
  var categoryPosition = existing.length;

  final groupRows = <String, CategoryRow>{};
  final presetGroupPosition = <String, int>{};
  for (final category in Category.values) {
    final id = category.groupId!;
    presetGroupPosition.putIfAbsent(id, () => presetGroupPosition.length);
    groupRows.putIfAbsent(
      id,
      () => {
        'id': id,
        'kind': category.kind.name,
        'label': category.parent,
        'icon': category.parentIconId ?? category.iconId,
        'color': category.color,
        'position': presetGroupPosition[id],
        'hidden': 0,
      },
    );
  }
  for (final row in existing) {
    final groupId = row['group_id'] as String?;
    if (groupId != null && groupIds.contains(groupId)) continue;
    final kind = _kindFor(row['kind'] as String);
    final id =
        groupId ??
        Category.preset(row['id'] as String)?.groupId ??
        'legacy/${kind.name}/${row['parent']}';
    groupRows.putIfAbsent(
      id,
      () => {
        'id': id,
        'kind': kind.name,
        'label': row['parent'] as String,
        'icon': row['icon'] as int,
        'color': row['color'] as int,
        'position': groupPosition,
        'hidden': 0,
      },
    );
  }
  for (final row in groupRows.values) {
    if (groupIds.add(row['id'] as String)) {
      row['position'] = groupPosition++;
      batch.insert(
        'category_groups',
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  for (final category in Category.values) {
    if (existingIds.contains(category.id)) continue;
    batch.insert(
      'categories',
      _categoryRow(category, categoryPosition++),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    existingIds.add(category.id);
  }

  if (migrateExisting) {
    for (final row in existing) {
      final id = row['id'] as String;
      final kind = _kindFor(row['kind'] as String);
      final groupId =
          row['group_id'] as String? ??
          Category.preset(row['id'] as String)?.groupId ??
          'legacy/${kind.name}/${row['parent']}';
      if (!groupIds.contains(groupId)) continue;
      final group =
          groupRows[groupId] ??
          (existingGroups.firstWhere((g) => g['id'] == groupId));
      batch.update(
        'categories',
        {
          'group_id': groupId,
          'parent': group['label'] as String,
          'position': row['position'] as int? ?? categoryPosition++,
          'hidden': row['hidden'] as int? ?? 0,
          'preset_key': row['preset_key'] as String?,
        },
        where: 'id=?',
        whereArgs: [id],
      );
    }
  }

  final existingVisibility = migrateExisting
      ? await db.query('category_ledger_visibility')
      : const <CategoryRow>[];
  final visibilityKeys = {
    for (final row in existingVisibility) '${row['ledger']}/${row['category']}',
  };
  for (final row in _seedVisibility()) {
    if (visibilityKeys.add('${row['ledger']}/${row['category']}')) {
      batch.insert(
        'category_ledger_visibility',
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }
  await batch.commit(noResult: true);
}

Map<String, Object?> _categoryRow(Category category, int position) => {
  'id': category.id,
  'parent': category.parent,
  'label': category.label,
  'kind': category.kind.name,
  'color': category.color,
  'icon': category.iconId,
  'group_id': category.groupId ?? Category.categoryGroupId(category),
  'position': position,
  'hidden': category.hidden ? 1 : 0,
  'preset_key': category.presetKey,
};

List<Map<String, Object?>> _seedVisibility() => [
  for (final category in Category.values)
    for (final book in Ledger.values)
      if ((category.id == Category.travel.id ||
              category.id == Category.supplies.id) &&
          !(category == Category.travel
              ? book == Ledger.trip
              : book == Ledger.work))
        {'ledger': book.id, 'category': category.id},
];

Future<CategoryCatalog> readCategoryCatalog(DatabaseExecutor db) async {
  final groupRows = await db.query('category_groups', orderBy: 'position,id');
  final groups = <String, CategoryGroup>{};
  for (final row in groupRows) {
    final group = _group(row);
    groups[group.id] = group;
  }
  final visibility = <String, Set<String>>{};
  for (final row in await db.query('category_ledger_visibility')) {
    (visibility[row['ledger'] as String] ??= <String>{}).add(
      row['category'] as String,
    );
  }
  final categoryRows = await db.query('categories', orderBy: 'position,id');
  final categories = <Category>[];
  for (final row in categoryRows) {
    Category category;
    try {
      category = _category(row, groups);
    } on Object {
      final id = row['id'] as String;
      final kind = _kindFor(row['kind'] as String);
      final parent = row['parent'] as String;
      final group = groups.values
          .where((g) => g.kind == kind && g.label == parent)
          .firstOrNull;
      if (group == null) rethrow;
      category = Category.seeded(
        parent,
        row['label'] as String,
        row['icon'] as int,
        id: id,
        groupId: group.id,
        position: row['position'] as int? ?? 0,
        hidden: row['hidden'] == 1,
        kind: kind,
        color: row['color'] as int,
        parentIconId: group.iconId,
        presetKey: row['preset_key'] as String?,
      );
    }
    categories.add(category.copyWith(ledgerVisibility: visibility));
  }
  final groupVisibility = <String, Set<String>>{};
  final hasGroupVisibility = (await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type='table' AND name='category_group_ledger_visibility'",
  )).isNotEmpty;
  if (hasGroupVisibility) {
    for (final row in await db.query('category_group_ledger_visibility')) {
      (groupVisibility[row['ledger'] as String] ??= {}).add(
        row['category_group'] as String,
      );
    }
  }
  final catalog = CategoryCatalog(
    groups: groups.values,
    categories: categories,
    ledgerVisibility: visibility,
    groupLedgerVisibility: groupVisibility,
  );
  if (!catalog.valid) {
    throw const FormatException('本地分类资料不正确，请从备份恢复后重试');
  }
  return catalog;
}

/// Categories referenced by a category group (a two-level group is never
/// removable while its children remain).
Future<int> countGroupChildren(DatabaseExecutor db, String groupId) async =>
    (await db.rawQuery(
          'SELECT COUNT(*) AS count FROM categories WHERE group_id=?',
          [groupId],
        )).single['count']!
        as int;

Future<CategoryReferenceCounts> readCategoryReferences(
  DatabaseExecutor db,
  String categoryId,
) async => CategoryReferenceCounts(
  transactions:
      (await db.rawQuery(
            'SELECT COUNT(DISTINCT tx) AS count FROM line_item WHERE category=?',
            [categoryId],
          )).single['count']!
          as int,
  templates: await _countDistinctTemplateReferences(db, categoryId),
  recurring: await _countRecurringReferences(db, categoryId),
);

Future<int> _countRecurringReferences(
  DatabaseExecutor db,
  String categoryId,
) async {
  final ids = <String>{};
  for (final table in ['recurring_rule', 'recurring_occurrence']) {
    for (final row in await db.query(table, columns: ['snapshot'])) {
      final snapshot =
          jsonDecode(row['snapshot'] as String) as Map<String, dynamic>;
      final template = snapshot['template'] as Map<String, dynamic>;
      if (template['category'] == categoryId ||
          (template['items'] as List).any(
            (item) => item['category'] == categoryId,
          )) {
        ids.add(snapshot['id'] as String);
      }
    }
  }
  return ids.length;
}

Future<int> _countDistinctTemplateReferences(
  DatabaseExecutor db,
  String categoryId,
) async {
  final direct =
      (await db.rawQuery(
            'SELECT COUNT(*) AS count FROM entry_template WHERE category=?',
            [categoryId],
          )).single['count']!
          as int;
  final items =
      (await db.rawQuery(
            'SELECT COUNT(DISTINCT template) AS count FROM template_item WHERE category=?',
            [categoryId],
          )).single['count']!
          as int;
  // A template can reference the category in both its header and an item.
  if (direct == 0 || items == 0) return direct + items;
  final overlap =
      (await db.rawQuery(
            '''SELECT COUNT(*) AS count FROM entry_template t
       WHERE t.category=? AND EXISTS(
         SELECT 1 FROM template_item i
         WHERE i.template=t.id AND i.category=?
       )''',
            [categoryId, categoryId],
          )).single['count']!
          as int;
  return direct + items - overlap;
}

Future<Map<String, CategoryReferenceCounts>> readAllCategoryReferences(
  DatabaseExecutor db,
) async {
  final transactions = <String, int>{};
  for (final row in await db.rawQuery(
    'SELECT category, COUNT(DISTINCT tx) AS count FROM line_item GROUP BY category',
  )) {
    transactions[row['category']! as String] = row['count']! as int;
  }
  final templates = <String, Set<String>>{};
  for (final row in await db.query(
    'entry_template',
    columns: ['id', 'category'],
  )) {
    (templates[row['category']! as String] ??= {}).add(row['id']! as String);
  }
  for (final row in await db.query(
    'template_item',
    columns: ['template', 'category'],
  )) {
    (templates[row['category']! as String] ??= {}).add(
      row['template']! as String,
    );
  }
  final ids = {...transactions.keys, ...templates.keys};
  return {
    for (final id in ids)
      id: CategoryReferenceCounts(
        transactions: transactions[id] ?? 0,
        templates: templates[id]?.length ?? 0,
      ),
  };
}

Future<CategoryCatalog> addCategoryGroup(
  Transaction db,
  CategoryGroup group,
) async {
  if (group.label.trim().isEmpty) throw const FormatException('请填写一级分类名称');
  final exists = await db.query(
    'category_groups',
    columns: ['id'],
    where: 'id=?',
    whereArgs: [group.id],
    limit: 1,
  );
  if (exists.isNotEmpty) throw const FormatException('该分类组已存在');
  final duplicate = await db.query(
    'category_groups',
    columns: ['id'],
    where: 'kind=? AND label=?',
    whereArgs: [group.kind.name, group.label.trim()],
    limit: 1,
  );
  if (duplicate.isNotEmpty) throw const FormatException('同类型下已有同名一级分类');
  await db.insert('category_groups', {
    'id': group.id,
    'kind': group.kind.name,
    'label': group.label.trim(),
    'icon': group.iconId,
    'color': group.color,
    'position': group.position,
    'hidden': group.hidden ? 1 : 0,
  });
  await _verifyCatalog(db);
  return readCategoryCatalog(db);
}

Future<CategoryCatalog> updateCategoryGroup(
  Transaction db,
  CategoryGroup group,
) async {
  if (group.label.trim().isEmpty) throw const FormatException('请填写一级分类名称');
  final duplicate = await db.query(
    'category_groups',
    columns: ['id'],
    where: 'kind=? AND label=? AND id<>?',
    whereArgs: [group.kind.name, group.label.trim(), group.id],
    limit: 1,
  );
  if (duplicate.isNotEmpty) throw const FormatException('同类型下已有同名一级分类');
  final count = await db.update(
    'category_groups',
    {
      'label': group.label.trim(),
      'icon': group.iconId,
      'color': group.color,
      'position': group.position,
      'hidden': group.hidden ? 1 : 0,
    },
    where: 'id=?',
    whereArgs: [group.id],
  );
  if (count != 1) throw const FormatException('分类组不存在或已删除');
  await db.update(
    'categories',
    {'parent': group.label.trim()},
    where: 'group_id=?',
    whereArgs: [group.id],
  );
  // Historical entries use the stable category ID. The parent column is kept
  // aligned for older readers while all runtime reads resolve category_groups.
  await _verifyCatalog(db);
  return readCategoryCatalog(db);
}

Future<CategoryCatalog> addCategory(Transaction db, Category category) async {
  if (category.label.trim().isEmpty) throw const FormatException('请填写分类名称');
  final groupId = category.groupId;
  if (groupId == null) throw const FormatException('请选择一级分类');
  final groups = await db.query(
    'category_groups',
    where: 'id=?',
    whereArgs: [groupId],
    limit: 1,
  );
  if (groups.isEmpty ||
      _kindFor(groups.single['kind'] as String).categoryType != category.type) {
    throw const FormatException('二级分类必须放在同业务类型的一级分类下');
  }
  final exists = await db.query(
    'categories',
    columns: ['id'],
    where: 'id=?',
    whereArgs: [category.id],
    limit: 1,
  );
  if (exists.isNotEmpty) throw const FormatException('该分类已存在');
  final duplicate = await db.query(
    'categories',
    columns: ['id'],
    where: 'group_id=? AND label=?',
    whereArgs: [groupId, category.label.trim()],
    limit: 1,
  );
  if (duplicate.isNotEmpty) throw const FormatException('该一级分类下已有同名分类');
  await db.insert('categories', {
    'id': category.id,
    'parent': groups.single['label'] as String,
    'label': category.label.trim(),
    'kind': category.kind.name,
    'color': category.color,
    'icon': category.iconId,
    'group_id': groupId,
    'position': category.position,
    'hidden': category.hidden ? 1 : 0,
    'preset_key': null,
  });
  await _verifyCatalog(db);
  return readCategoryCatalog(db);
}

Future<CategoryCatalog> updateCategory(
  Transaction db,
  Category category,
) async {
  if (category.label.trim().isEmpty) throw const FormatException('请填写分类名称');
  final groupId = category.groupId;
  final groups = await db.query(
    'category_groups',
    where: 'id=?',
    whereArgs: [groupId],
    limit: 1,
  );
  if (groupId == null ||
      groups.isEmpty ||
      _kindFor(groups.single['kind'] as String).categoryType != category.type) {
    throw const FormatException('二级分类必须放在同业务类型的一级分类下');
  }
  final duplicate = await db.query(
    'categories',
    columns: ['id'],
    where: 'group_id=? AND label=? AND id<>?',
    whereArgs: [groupId, category.label.trim(), category.id],
    limit: 1,
  );
  if (duplicate.isNotEmpty) throw const FormatException('该一级分类下已有同名分类');
  final count = await db.update(
    'categories',
    {
      'parent': groups.single['label'] as String,
      'label': category.label.trim(),
      'kind': category.kind.name,
      'color': category.color,
      'icon': category.iconId,
      'group_id': groupId,
      'position': category.position,
      'hidden': category.hidden ? 1 : 0,
    },
    where: 'id=?',
    whereArgs: [category.id],
  );
  if (count != 1) throw const FormatException('分类不存在或已删除');
  await _verifyCatalog(db);
  return readCategoryCatalog(db);
}

Future<CategoryCatalog> setCategoryLedgerVisibility(
  Transaction db,
  String categoryId,
  String ledgerId,
  bool visible,
) async {
  if (visible) {
    await db.delete(
      'category_ledger_visibility',
      where: 'ledger=? AND category=?',
      whereArgs: [ledgerId, categoryId],
    );
  } else {
    await db.insert('category_ledger_visibility', {
      'ledger': ledgerId,
      'category': categoryId,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
  await _verifyCatalog(db);
  return readCategoryCatalog(db);
}

Future<CategoryCatalog> setGroupLedgerVisibility(
  Transaction db,
  String groupId,
  String ledgerId,
  bool visible,
) async {
  if (visible) {
    await db.delete(
      'category_group_ledger_visibility',
      where: 'ledger=? AND category_group=?',
      whereArgs: [ledgerId, groupId],
    );
  } else {
    await db.insert('category_group_ledger_visibility', {
      'ledger': ledgerId,
      'category_group': groupId,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
  await _verifyCatalog(db);
  return readCategoryCatalog(db);
}

Future<void> deleteCategory(Transaction db, String id) async {
  final references = await readCategoryReferences(db, id);
  if (references.total > 0) {
    throw FormatException(
      '该分类已被 ${references.transactions} 笔交易、${references.templates} 个模板、${references.recurring} 条周期规则引用，不能删除；可改为隐藏',
    );
  }
  final count = await db.delete('categories', where: 'id=?', whereArgs: [id]);
  if (count != 1) throw const FormatException('分类不存在或已删除');
  await _verifyCatalog(db);
}

Future<void> deleteCategoryGroup(Transaction db, String id) async {
  final children = await db.query(
    'categories',
    columns: ['id'],
    where: 'group_id=?',
    whereArgs: [id],
    limit: 1,
  );
  if (children.isNotEmpty) throw const FormatException('请先移动或删除该一级分类下的二级分类');
  final exists = await db.query(
    'category_groups',
    columns: ['id'],
    where: 'id=?',
    whereArgs: [id],
    limit: 1,
  );
  if (exists.isEmpty) throw const FormatException('分类组不存在或已删除');
  final count = await db.delete(
    'category_groups',
    where: 'id=?',
    whereArgs: [id],
  );
  if (count != 1) throw const FormatException('分类组不存在或已删除');
  await _verifyCatalog(db);
}

Future<void> _verifyCatalog(DatabaseExecutor db) async {
  final catalog = await readCategoryCatalog(db);
  if (!catalog.valid) {
    throw const FormatException('本地分类资料不正确，请从备份恢复后重试');
  }
}
