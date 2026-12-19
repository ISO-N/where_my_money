import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/tag.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/reference_report.dart';
import '../value_objects/revision.dart';
import '../value_objects/tag_commands.dart';
import '../value_objects/tag_validation.dart';
import 'ledger_result.dart';

final class TagService {
  TagService(this.unitOfWork, {required this.ids});

  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;

  Future<Result<TagId, LedgerFailure>> create(CreateTag command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          validateTagDetails(command.details);
          await _uniqueName(tx, command.details.name);
          final id = ids.generate().value;
          await tx.insertTag(id, command.details, tx.prepareMutation([]));
          return id;
        }),
      );

  Future<Result<void, LedgerFailure>> update(UpdateTag command) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _tag(tx, command.id);
      requireRevision(old.metadata, command.expectedRevision);
      validateTagDetails(command.details);
      await _uniqueName(tx, command.details.name, except: old.id);
      await tx.updateTag(
        old,
        command.details,
        command.expectedRevision,
        tx.prepareMutation([old.metadata]),
      );
    }),
  );

  Future<Result<void, LedgerFailure>> setHidden(SetTagHidden command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          final old = await _tag(tx, command.id);
          requireRevision(old.metadata, command.expectedRevision);
          await tx.updateTag(
            old,
            old.details.copyWith(isHidden: command.hidden),
            command.expectedRevision,
            tx.prepareMutation([old.metadata]),
          );
        }),
      );

  Future<Result<void, LedgerFailure>> reorder(ReorderTags command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          if (command.ordered.length < 2) return;
          final loaded = <Tag>[];
          final orderedIds = <String>{};
          for (final requested in command.ordered) {
            if (!orderedIds.add(requested.id)) {
              throw const ValidationFailure(
                'Tag reorder contains a duplicate ID.',
                field: 'tag',
              );
            }
            final current = await _tag(tx, requested.id);
            requireRevision(
              current.metadata,
              Revision(requested.metadata.revision),
            );
            loaded.add(current);
          }
          final siblings = (await tx.tags()).map((row) => row.id).toSet();
          if (siblings.length != orderedIds.length ||
              !siblings.containsAll(orderedIds)) {
            throw const ValidationFailure(
              'Tag reorder must include every live tag.',
              field: 'tag',
            );
          }
          final stamp = tx.prepareMutation(loaded.map((tag) => tag.metadata));
          for (var index = 0; index < loaded.length; index++) {
            final current = loaded[index];
            if (current.details.sortOrder == index) continue;
            await tx.updateTag(
              current,
              current.details.copyWith(sortOrder: index),
              Revision(current.metadata.revision),
              stamp,
            );
          }
        }),
      );

  Future<TagReferenceReport> inspectDelete(TagId id) =>
      unitOfWork.run((tx) async {
        await _tag(tx, id);
        return tx.tagReferences(id);
      });

  Future<Result<void, LedgerFailure>> delete(
    TagId id,
    Revision expected,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _tag(tx, id);
      requireRevision(old.metadata, expected);
      final references = await tx.tagReferences(id);
      if (references.hasOrphans) {
        throw const IntegrityFailure(
          'Live tag relations point to missing or deleted owners.',
        );
      }
      if (!references.canDelete) {
        throw ReferenceInUse(
          'Tag has live references: ${references.transactions} transactions, ${references.templates} templates.',
          field: 'tag',
        );
      }
      await tx.deleteTag(old, expected, tx.prepareMutation([old.metadata]));
    }),
  );

  Future<Tag> _tag(LedgerTx tx, String id) async {
    UuidV7.parse(id);
    final value = await tx.tag(id);
    if (value == null) {
      throw const ReferenceNotFound('Tag not found.', field: 'tag');
    }
    if (value.metadata.isDeleted) {
      throw const ReferenceDeleted('Tag is deleted.', field: 'tag');
    }
    return value;
  }
}

Future<void> _uniqueName(LedgerTx tx, String name, {String? except}) async {
  final key = nameKey(name);
  if ((await tx.tags()).any((tag) => tag.id != except && tag.nameKey == key)) {
    throw const ValidationFailure(
      'A tag with this name already exists.',
      field: 'name',
    );
  }
}

Future<void> validateTagInTransaction(
  LedgerTx tx,
  TagDetails details, {
  String? except,
}) async {
  validateTagDetails(details);
  final key = nameKey(details.name);
  if ((await tx.tags()).any((tag) => tag.id != except && tag.nameKey == key)) {
    throw const ValidationFailure(
      'A tag with this name already exists.',
      field: 'name',
    );
  }
}

Future<TagId> createTagInTransaction(
  LedgerTx tx,
  IdGenerator ids,
  TagDetails details,
  MutationStamp stamp,
) async {
  await validateTagInTransaction(tx, details);
  final id = ids.generate().value;
  await tx.insertTag(id, details, stamp);
  return id;
}
