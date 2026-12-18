import '../entities/template.dart';
import 'revision.dart';

enum PendingOccurrenceAction { keep, skip }

final class CreateTemplate {
  const CreateTemplate(this.details);

  final TemplateDetails details;
}

typedef ReplaceTemplate = TemplateDetails;

final class UpdateTemplate {
  const UpdateTemplate({
    required this.id,
    required this.expectedRevision,
    required this.details,
    this.pendingOccurrenceAction = PendingOccurrenceAction.keep,
  });

  final String id;
  final Revision expectedRevision;
  final TemplateDetails details;
  final PendingOccurrenceAction pendingOccurrenceAction;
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
