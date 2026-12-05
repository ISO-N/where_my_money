import 'package:drift/drift.dart';

import '../../domain/models/category.dart';
import '../../domain/models/icon_keys.dart';
import '../../domain/models/category_preset.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/template_dependency.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/repositories/category_repository.dart';
import '../../domain/services/category_name.dart';
import '../../domain/services/icon_selection.dart';
import '../../domain/services/category_tree_builder.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import '../resources/category_presets.dart';
import 'row_mappers.dart';
import 'template_reference_store.dart';

/// SQLite backed category repository.
class DriftCategoryRepository implements CategoryRepository {
  DriftCategoryRepository({required this.database, required this.writeQueue})
    : _templateReferences = TemplateReferenceStore(database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TemplateReferenceStore _templateReferences;

  @override
  Future<List<Category>> loadCategories({TransactionKind? kind}) async {
    final query = database.select(database.categories);
    if (kind != null) {
      query.where((table) => table.kind.equals(kind.code));
    }
    query.orderBy([
      (table) => OrderingTerm(expression: table.sortOrder),
      (table) => OrderingTerm(expression: table.id),
    ]);
    final rows = await query.get();
    final hiddenByRoot = <int, bool>{
      for (final row in rows)
        if (row.parentId == null) row.id: row.hidden,
    };
    return rows
        .map(
          (row) => categoryFromRow(
            row,
            parentHidden: row.parentId == null
                ? false
                : hiddenByRoot[row.parentId] ?? false,
          ),
        )
        .toList();
  }

  @override
  Future<List<CategoryTree>> loadTrees(
    TransactionKind kind, {
    bool selectableOnly = false,
  }) async {
    final categories = await loadCategories(kind: kind);
    return buildCategoryTrees(categories, selectableOnly: selectableOnly);
  }

  @override
  Future<Category?> findCategory(int id) async {
    final row = await _categoryRow(id);
    if (row == null) {
      return null;
    }
    var parentHidden = false;
    if (row.parentId != null) {
      final parent = await _categoryRow(row.parentId!);
      parentHidden = parent?.hidden ?? false;
    }
    return categoryFromRow(row, parentHidden: parentHidden);
  }

  @override
  Future<List<Category>> selectableCategories(TransactionKind kind) async {
    final trees = await loadTrees(kind, selectableOnly: true);
    return <Category>[
      for (final tree in trees) ...[tree.root, ...tree.selectableChildren],
    ];
  }

  @override
  Future<int> createCategory(CategoryDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final name = draft.name.trim();
        final nameKey = normalizeCategoryName(draft.name);
        if (name.isEmpty || nameKey.isEmpty) {
          throw LedgerFailure.validation(
            '请填写分类名称',
            fieldErrors: <String, String>{'name': '名称不能为空'},
          );
        }
        if (draft.colorRgb < 0 || draft.colorRgb > 0xFFFFFF) {
          throw LedgerFailure.validation(
            '分类颜色无效',
            fieldErrors: <String, String>{'color': '请选择有效颜色'},
          );
        }
        if (draft.parentId != null) {
          final parent = await _categoryRow(draft.parentId!);
          if (parent == null) {
            throw LedgerFailure.validation(
              '父分类不存在',
              fieldErrors: <String, String>{'parentId': '父分类不存在'},
            );
          }
          if (parent.parentId != null) {
            throw LedgerFailure.validation(
              '分类最多两级',
              fieldErrors: <String, String>{'parentId': '不能在二级分类下继续创建'},
            );
          }
          if (parent.kind != draft.kind.code) {
            throw LedgerFailure.validation(
              '父分类类型不一致',
              fieldErrors: <String, String>{'parentId': '请选择同类型分类'},
            );
          }
        }
        await _assertNameAvailable(
          kind: draft.kind,
          parentId: draft.parentId,
          nameKey: nameKey,
          exceptId: null,
        );
        final icon = await _resolveIcon(
          builtinIconKey: draft.builtinIconKey,
          customIconId: draft.customIconId,
        );
        final sortOrder = await _nextSortOrder(
          kind: draft.kind,
          parentId: draft.parentId,
        );
        return database
            .into(database.categories)
            .insert(
              CategoriesCompanion.insert(
                parentId: Value<int?>(draft.parentId),
                kind: draft.kind.code,
                name: name,
                nameKey: nameKey,
                colorRgb: draft.colorRgb,
                sortOrder: sortOrder,
                builtinIconKey: Value<String?>(icon.builtinIconKey),
                customIconId: Value<int?>(icon.customIconId),
              ),
            );
      });
    });
  }

  @override
  Future<void> updateCategory(int id, CategoryUpdate update) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final row = await _categoryRow(id);
        if (row == null) {
          throw LedgerFailure.notFound('分类不存在');
        }
        final name = update.name.trim();
        final nameKey = normalizeCategoryName(update.name);
        if (name.isEmpty || nameKey.isEmpty) {
          throw LedgerFailure.validation(
            '请填写分类名称',
            fieldErrors: <String, String>{'name': '名称不能为空'},
          );
        }
        if (update.colorRgb < 0 || update.colorRgb > 0xFFFFFF) {
          throw LedgerFailure.validation(
            '分类颜色无效',
            fieldErrors: <String, String>{'color': '请选择有效颜色'},
          );
        }
        final kind = TransactionKind.fromCode(row.kind);
        if (kind == null) {
          throw LedgerFailure.notFound('分类类型无效');
        }
        await _assertNameAvailable(
          kind: kind,
          parentId: row.parentId,
          nameKey: nameKey,
          exceptId: id,
        );
        final icon = await _resolveIcon(
          builtinIconKey: update.builtinIconKey,
          customIconId: update.customIconId,
        );
        await (database.update(
          database.categories,
        )..where((table) => table.id.equals(id))).write(
          CategoriesCompanion(
            name: Value<String>(name),
            nameKey: Value<String>(nameKey),
            colorRgb: Value<int>(update.colorRgb),
            builtinIconKey: Value<String?>(icon.builtinIconKey),
            customIconId: Value<int?>(icon.customIconId),
          ),
        );
      });
    });
  }

  @override
  Future<void> setCategoryHidden(int id, bool hidden) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(database.categories)
                  ..where((table) => table.id.equals(id)))
                .write(CategoriesCompanion(hidden: Value<bool>(hidden)));
        if (affected == 0) {
          throw LedgerFailure.notFound('分类不存在');
        }
      });
    });
  }

  @override
  Future<List<String>> categoryDeleteBlockers(int id) async {
    final blockers = <String>[];
    final children =
        await (database.select(database.categories)
              ..where((table) => table.parentId.equals(id))
              ..orderBy([
                (table) => OrderingTerm(expression: table.sortOrder),
                (table) => OrderingTerm(expression: table.id),
              ]))
            .get();
    for (final child in children) {
      blockers.add('子分类：${child.name}');
    }
    final references = await database
        .customSelect(
          'SELECT id, kind, amount_minor, local_date FROM transactions '
          'WHERE category_id = ? ORDER BY occurred_at_ms DESC, id DESC LIMIT 10',
          variables: <Variable<int>>[Variable<int>(id)],
        )
        .get();
    for (final row in references) {
      blockers.add(
        '流水 #${row.read<int>('id')} ${row.read<String>('local_date')}',
      );
    }
    // Direct template references block deletion too; child categories keep
    // their own existing rule and are listed above.
    blockers.addAll((await _templateReferences.forCategory(id)).blockers);
    return blockers;
  }

  @override
  Future<TemplateDependency> categoryTemplateDependencies(int id) {
    return database.transaction(() => _templateReferences.forCategory(id));
  }

  @override
  Future<void> deleteCategory(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final blockers = await categoryDeleteBlockers(id);
        if (blockers.isNotEmpty) {
          throw LedgerFailure.referenceInUse(
            '分类仍被子分类、流水或模板引用，无法删除',
            blockingItems: blockers,
          );
        }
        final affected = await (database.delete(
          database.categories,
        )..where((table) => table.id.equals(id))).go();
        if (affected == 0) {
          throw LedgerFailure.notFound('分类不存在');
        }
      });
    });
  }

  @override
  Future<void> reorderCategories(
    List<int> orderedIds, {
    required TransactionKind kind,
    int? parentId,
  }) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final query = database.select(database.categories)
          ..where((table) => table.kind.equals(kind.code));
        if (parentId == null) {
          query.where((table) => table.parentId.isNull());
        } else {
          query.where((table) => table.parentId.equals(parentId));
        }
        final rows = await query.get();
        final existing = rows.map((row) => row.id).toSet();
        if (existing.length != orderedIds.length ||
            !existing.containsAll(orderedIds)) {
          throw LedgerFailure.validation('分类顺序数据不完整');
        }
        for (var index = 0; index < orderedIds.length; index++) {
          await (database.update(database.categories)
                ..where((table) => table.id.equals(orderedIds[index])))
              .write(CategoriesCompanion(sortOrder: Value<int>(index)));
        }
      });
    });
  }

  @override
  Future<PresetImportResult> importPresets(TransactionKind kind) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final presets = presetsFor(kind);
        var added = 0;
        var skipped = 0;
        var rootSortOrder = await _nextSortOrder(kind: kind, parentId: null);
        for (final rootPreset in presets) {
          final rootNameKey = normalizeCategoryName(rootPreset.name);
          final existingRoot = await _findByName(
            kind: kind,
            parentId: null,
            nameKey: rootNameKey,
          );
          final int rootId;
          if (existingRoot == null) {
            rootId = await database
                .into(database.categories)
                .insert(
                  CategoriesCompanion.insert(
                    parentId: const Value<int?>(null),
                    kind: kind.code,
                    name: rootPreset.name,
                    nameKey: rootNameKey,
                    colorRgb: rootPreset.colorRgb,
                    sortOrder: rootSortOrder,
                    builtinIconKey: Value<String?>(
                      resolveIconSelection(
                        builtinIconKey: rootPreset.iconKey,
                        fallbackBuiltinIconKey: kFallbackCategoryIconKey,
                      ).builtinIconKey,
                    ),
                  ),
                );
            rootSortOrder++;
            added++;
          } else {
            rootId = existingRoot.id;
            skipped++;
          }

          var childSortOrder = await _nextSortOrder(
            kind: kind,
            parentId: rootId,
          );
          for (final childPreset in rootPreset.children) {
            final childNameKey = normalizeCategoryName(childPreset.name);
            final existingChild = await _findByName(
              kind: kind,
              parentId: rootId,
              nameKey: childNameKey,
            );
            if (existingChild != null) {
              skipped++;
              continue;
            }
            await database
                .into(database.categories)
                .insert(
                  CategoriesCompanion.insert(
                    parentId: Value<int?>(rootId),
                    kind: kind.code,
                    name: childPreset.name,
                    nameKey: childNameKey,
                    colorRgb: childPreset.colorRgb,
                    sortOrder: childSortOrder,
                    builtinIconKey: Value<String?>(
                      resolveIconSelection(
                        builtinIconKey: childPreset.iconKey,
                        fallbackBuiltinIconKey: kFallbackCategoryIconKey,
                      ).builtinIconKey,
                    ),
                  ),
                );
            childSortOrder++;
            added++;
          }
        }
        return PresetImportResult(added: added, skipped: skipped);
      });
    });
  }

  @override
  List<CategoryPresetNode> presetsFor(TransactionKind kind) =>
      kCategoryPresets[kind.code] ?? const <CategoryPresetNode>[];

  /// Normalises a submitted icon and rejects an unknown custom icon.
  Future<IconSelection> _resolveIcon({
    required String? builtinIconKey,
    int? customIconId,
  }) async {
    final icon = resolveIconSelection(
      builtinIconKey: builtinIconKey,
      customIconId: customIconId,
      fallbackBuiltinIconKey: kFallbackCategoryIconKey,
    );
    if (icon.isCustom) {
      final exists = await (database.select(
        database.customIcons,
      )..where((table) => table.id.equals(icon.customIconId!))).getSingleOrNull();
      if (exists == null) {
        throw LedgerFailure.notFound('自定义图标不存在');
      }
    }
    return icon;
  }

  Future<CategoryRow?> _categoryRow(int id) async {
    return (database.select(
      database.categories,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<CategoryRow?> _findByName({
    required TransactionKind kind,
    required int? parentId,
    required String nameKey,
  }) async {
    final query = database.select(database.categories)
      ..where(
        (table) => table.kind.equals(kind.code) & table.nameKey.equals(nameKey),
      );
    if (parentId == null) {
      query.where((table) => table.parentId.isNull());
    } else {
      query.where((table) => table.parentId.equals(parentId));
    }
    return query.getSingleOrNull();
  }

  Future<void> _assertNameAvailable({
    required TransactionKind kind,
    required int? parentId,
    required String nameKey,
    required int? exceptId,
  }) async {
    final existing = await _findByName(
      kind: kind,
      parentId: parentId,
      nameKey: nameKey,
    );
    if (existing != null && existing.id != exceptId) {
      throw LedgerFailure.validation(
        '同级下已存在同名分类',
        fieldErrors: <String, String>{'name': '同级下已存在同名分类'},
      );
    }
  }

  Future<int> _nextSortOrder({
    required TransactionKind kind,
    required int? parentId,
  }) async {
    final row = await database
        .customSelect(
          parentId == null
              ? 'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next '
                    'FROM categories WHERE kind = ? AND parent_id IS NULL'
              : 'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next '
                    'FROM categories WHERE kind = ? AND parent_id = ?',
          variables: <Variable<Object>>[
            Variable<String>(kind.code),
            if (parentId != null) Variable<int>(parentId),
          ],
        )
        .getSingle();
    return row.read<int>('next');
  }
}
