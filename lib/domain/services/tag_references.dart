import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/tag.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/revision.dart';

Future<Map<String, Tag>> validateTagSelection(
  LedgerTx tx,
  Set<String> requested, {
  Set<String> previous = const {},
  bool checkVisibility = true,
  Map<String, Tag>? knownTags,
}) async {
  final selected = <String, Tag>{};
  for (final id in requested.toList()..sort()) {
    UuidV7.parse(id);
    final tag = knownTags == null ? await tx.tag(id) : knownTags[id];
    if (tag == null) {
      throw const ReferenceNotFound('Tag is missing.', field: 'tag');
    }
    if (tag.metadata.isDeleted) {
      throw const ReferenceDeleted('Tag is deleted.', field: 'tag');
    }
    if (checkVisibility && tag.details.isHidden && !previous.contains(id)) {
      throw const ValidationFailure(
        'A new reference cannot select a hidden tag.',
        field: 'tag',
      );
    }
    selected[id] = tag;
  }
  return selected;
}

Future<void> replaceTransactionTags({
  required LedgerTx tx,
  required IdGenerator ids,
  required String transactionId,
  required List<TagRelation> current,
  required Set<String> next,
  required MutationStamp stamp,
}) async {
  final currentByTag = {for (final link in current) link.tagId: link};
  for (final entry
      in currentByTag.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key))) {
    if (next.contains(entry.key)) continue;
    await tx.deleteTransactionTag(entry.value.metadata, stamp);
  }
  for (final tagId in next.toList()..sort()) {
    if (currentByTag.containsKey(tagId)) continue;
    await tx.insertTransactionTag(
      ids.generate().value,
      transactionId,
      tagId,
      stamp,
    );
  }
}

Future<void> replaceTemplateTags({
  required LedgerTx tx,
  required IdGenerator ids,
  required String templateId,
  required List<TagRelation> current,
  required Set<String> next,
  required MutationStamp stamp,
}) async {
  final currentByTag = {for (final link in current) link.tagId: link};
  for (final entry
      in currentByTag.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key))) {
    if (next.contains(entry.key)) continue;
    await tx.deleteTemplateTag(entry.value.metadata, stamp);
  }
  for (final tagId in next.toList()..sort()) {
    if (currentByTag.containsKey(tagId)) continue;
    await tx.insertTemplateTag(ids.generate().value, templateId, tagId, stamp);
  }
}

Iterable<RowMetadata> relationMetadata(List<TagRelation> relations) =>
    relations.map((relation) => relation.metadata);
