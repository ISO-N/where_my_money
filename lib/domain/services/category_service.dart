import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/category.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_commands.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/reference_report.dart';
import '../value_objects/revision.dart';
import 'ledger_result.dart';

final class CategoryService {
  CategoryService(this.unitOfWork, {required this.ids});
  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;

  Future<Result<CategoryId, LedgerFailure>> create(CreateCategory command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          await _validate(tx, command.details);
          final id = ids.generate().value;
          await tx.insertCategory(id, command.details, tx.prepareMutation([]));
          return id;
        }),
      );

  Future<Result<void, LedgerFailure>> update(UpdateCategory command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          final old = await _category(tx, command.id);
          requireRevision(old.metadata, command.expectedRevision);
          final all = await tx.categories();
          final children = _subtree(
            old,
            all,
          ).where((row) => row.id != old.id).toList();
          final structuralChange =
              old.details.kind != command.details.kind ||
              old.details.parentId != command.details.parentId;
          if (structuralChange) {
            final references = await tx.categoryReferences({
              old.id,
              ...children.map((row) => row.id),
            });
            if (!references.canDelete) {
              throw const ReferenceInUse(
                'Referenced category structure cannot change.',
                field: 'category',
              );
            }
            // No implicit migration of child types or a third layer.
            if (children.isNotEmpty) {
              throw const InvalidCategory(
                'Move child categories before changing their parent structure.',
              );
            }
          }
          await _validate(tx, command.details, except: old.id);
          await tx.updateCategory(
            old,
            command.details,
            command.expectedRevision,
            tx.prepareMutation([old.metadata]),
          );
        }),
      );

  Future<Result<void, LedgerFailure>> reorder(ReorderCategories command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          if (command.ordered.length < 2) return;
          final loaded = <Category>[];
          final orderedIds = <String>{};
          Category? first;
          for (final requested in command.ordered) {
            if (!orderedIds.add(requested.id)) {
              throw const ValidationFailure(
                'Category reorder contains a duplicate ID.',
                field: 'category',
              );
            }
            final current = await _category(tx, requested.id);
            requireRevision(
              current.metadata,
              Revision(requested.metadata.revision),
            );
            first ??= current;
            if (current.details.kind != first.details.kind ||
                current.details.parentId != first.details.parentId) {
              throw const ValidationFailure(
                'Category reorder must stay within one kind and parent.',
                field: 'category',
              );
            }
            loaded.add(current);
          }
          final group = first!;
          final siblings = (await tx.categories())
              .where(
                (row) =>
                    row.details.kind == group.details.kind &&
                    row.details.parentId == group.details.parentId,
              )
              .map((row) => row.id)
              .toSet();
          if (siblings.length != orderedIds.length ||
              !siblings.containsAll(orderedIds)) {
            throw const ValidationFailure(
              'Category reorder must include every live sibling.',
              field: 'category',
            );
          }
          final stamp = tx.prepareMutation(
            loaded.map((category) => category.metadata),
          );
          for (var index = 0; index < loaded.length; index++) {
            final current = loaded[index];
            if (current.details.sortOrder == index) continue;
            final details = current.details;
            await tx.updateCategory(
              current,
              CategoryDetails(
                name: details.name,
                kind: details.kind,
                parentId: details.parentId,
                iconKey: details.iconKey,
                colorArgb: details.colorArgb,
                sortOrder: index,
                isHidden: details.isHidden,
                note: details.note,
              ),
              Revision(current.metadata.revision),
              stamp,
            );
          }
        }),
      );

  Future<ReferenceReport> inspectDelete(CategoryId id) =>
      unitOfWork.run((tx) async {
        final old = await _category(tx, id);
        return tx.categoryReferences(
          _subtree(old, await tx.categories()).map((row) => row.id).toSet(),
        );
      });

  Future<Result<void, LedgerFailure>> delete(
    CategoryId id,
    Revision expected,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _category(tx, id);
      requireRevision(old.metadata, expected);
      final rows = _subtree(old, await tx.categories());
      final references = await tx.categoryReferences(
        rows.map((row) => row.id).toSet(),
      );
      if (!references.canDelete) {
        throw ReferenceInUse(
          'Category subtree has ${references.transactions} transactions and ${references.templates} templates.',
          field: 'category',
        );
      }
      final stamp = tx.prepareMutation(rows.map((row) => row.metadata));
      for (final row in rows.reversed) {
        await tx.deleteCategory(
          row,
          row.id == id ? expected : Revision(row.metadata.revision),
          stamp,
        );
      }
    }),
  );

  Future<Category> _category(LedgerTx tx, String id) async {
    UuidV7.parse(id);
    final category = await tx.category(id);
    if (category == null) {
      throw const ReferenceNotFound('Category not found.', field: 'category');
    }
    if (category.metadata.isDeleted) {
      throw const ReferenceDeleted('Category is deleted.', field: 'category');
    }
    return category;
  }

  Future<void> _validate(
    LedgerTx tx,
    CategoryDetails details, {
    String? except,
  }) => validateCategoryInTransaction(tx, details, except: except);

  List<Category> _subtree(Category root, List<Category> all) {
    final rows = <Category>[root];
    final seen = {root.id};
    for (var i = 0; i < rows.length; i++) {
      for (final child in all.where(
        (row) => row.details.parentId == rows[i].id,
      )) {
        if (!seen.add(child.id)) {
          throw const IntegrityFailure('Category graph contains a cycle.');
        }
        rows.add(child);
      }
    }
    return rows;
  }
}

/// Shared category validation used by CRUD and atomic import commit.
Future<void> validateCategoryInTransaction(
  LedgerTx tx,
  CategoryDetails details, {
  String? except,
}) async {
  validateCategoryDetails(details);
  if (details.parentId != null) {
    if (details.parentId == except) {
      throw const InvalidCategory('A category cannot parent itself.');
    }
    UuidV7.parse(details.parentId!);
    final parent = await tx.category(details.parentId!);
    if (parent == null) {
      throw const ReferenceNotFound(
        'Parent category not found.',
        field: 'category',
      );
    }
    if (parent.metadata.isDeleted) {
      throw const ReferenceDeleted(
        'Parent category is deleted.',
        field: 'category',
      );
    }
    if (parent.details.level != 1 || parent.details.kind != details.kind) {
      throw const InvalidCategory(
        'Parent must be a live first-level category of the same kind.',
      );
    }
  }
  final key = nameKey(details.name);
  if ((await tx.categories()).any(
    (row) =>
        row.id != except &&
        row.details.kind == details.kind &&
        row.details.parentId == details.parentId &&
        row.nameKey == key,
  )) {
    throw const ValidationFailure(
      'Category name is already used under this parent and kind.',
      field: 'name',
    );
  }
}

Future<CategoryId> createCategoryInTransaction(
  LedgerTx tx,
  IdGenerator ids,
  CategoryDetails details,
  MutationStamp stamp,
) async {
  await validateCategoryInTransaction(tx, details);
  final id = ids.generate().value;
  await tx.insertCategory(id, details, stamp);
  return id;
}
