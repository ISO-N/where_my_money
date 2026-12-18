import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/result.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/value_objects/reference_report.dart';
import '../../../domain/value_objects/revision.dart';
import '../../../domain/value_objects/tag_commands.dart';
import '../../controllers/ledger_controllers.dart';

final tagControllerProvider = NotifierProvider<TagController, CommandState>(
  TagController.new,
);

class TagController extends CommandController {
  Future<String?> create(TagDetails details) =>
      execute(() => ref.read(tagServiceProvider).create(CreateTag(details)));

  Future<bool> update(Tag old, TagDetails details) => perform(
    () => ref
        .read(tagServiceProvider)
        .update(
          UpdateTag(
            id: old.id,
            expectedRevision: Revision(old.metadata.revision),
            details: details,
          ),
        ),
  );

  Future<bool> setHidden(Tag tag, bool hidden) => perform(
    () => ref
        .read(tagServiceProvider)
        .setHidden(
          SetTagHidden(
            id: tag.id,
            expectedRevision: Revision(tag.metadata.revision),
            hidden: hidden,
          ),
        ),
  );

  Future<bool> reorder(List<Tag> ordered) =>
      perform(() => ref.read(tagServiceProvider).reorder(ReorderTags(ordered)));

  Future<TagReferenceReport?> inspect(String id) => execute(
    () async => Success(await ref.read(tagServiceProvider).inspectDelete(id)),
  );

  Future<bool> delete(Tag tag) => perform(
    () => ref
        .read(tagServiceProvider)
        .delete(tag.id, Revision(tag.metadata.revision)),
  );
}
