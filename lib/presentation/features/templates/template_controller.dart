import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/template.dart';
import '../../../domain/value_objects/revision.dart';
import '../../../domain/value_objects/template_commands.dart';
import '../../controllers/ledger_controllers.dart';

final templateControllerProvider =
    NotifierProvider<TemplateController, CommandState>(TemplateController.new);

class TemplateController extends CommandController {
  Future<String?> createDraft(String templateId) => execute(
    () =>
        ref.read(templateServiceProvider).loadNormalTemplateAsDraft(templateId),
  );

  Future<String?> create(
    TemplateDetails details, {
    Set<String> tagIds = const {},
  }) => execute(
    () => ref
        .read(templateServiceProvider)
        .create(CreateTemplate(details, tagIds: tagIds)),
  );

  Future<bool> update(UpdateTemplate command) =>
      perform(() => ref.read(templateServiceProvider).update(command));

  Future<bool> setHidden(Template template, bool hidden) => perform(
    () => ref
        .read(templateServiceProvider)
        .setHidden(
          SetTemplateHidden(
            id: template.id,
            expectedRevision: Revision(template.metadata.revision),
            hidden: hidden,
          ),
        ),
  );

  Future<bool> reorder(List<Template> ordered) => perform(
    () => ref.read(templateServiceProvider).reorder(ReorderTemplates(ordered)),
  );

  Future<bool> delete(Template template) => perform(
    () => ref
        .read(templateServiceProvider)
        .delete(template.id, Revision(template.metadata.revision)),
  );
}
