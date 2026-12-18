import '../entities/template.dart';
import 'revision.dart';

enum PendingOccurrenceAction { keep, skip }

final class CreateTemplate {
  CreateTemplate(this.details, {Set<String> tagIds = const {}})
    : tagIds = Set.unmodifiable(tagIds);

  final TemplateDetails details;
  final Set<String> tagIds;
}

typedef ReplaceTemplate = TemplateDetails;

final class UpdateTemplate {
  const UpdateTemplate({
    required this.id,
    required this.expectedRevision,
    required this.details,
    this.pendingOccurrenceAction = PendingOccurrenceAction.keep,
    this.tagIds,
  });

  final String id;
  final Revision expectedRevision;
  final TemplateDetails details;
  final PendingOccurrenceAction pendingOccurrenceAction;
  final Set<String>? tagIds;
}

final class SetTemplateHidden {
  const SetTemplateHidden({
    required this.id,
    required this.expectedRevision,
    required this.hidden,
  });

  final String id;
  final Revision expectedRevision;
  final bool hidden;
}

final class ReorderTemplates {
  const ReorderTemplates(this.ordered);

  final List<Template> ordered;
}
