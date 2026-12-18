import '../entities/tag.dart';
import 'revision.dart';

final class CreateTag {
  const CreateTag(this.details);

  final TagDetails details;
}

final class UpdateTag {
  const UpdateTag({
    required this.id,
    required this.expectedRevision,
    required this.details,
  });

  final TagId id;
  final Revision expectedRevision;
  final TagDetails details;
}

final class SetTagHidden {
  const SetTagHidden({
    required this.id,
    required this.expectedRevision,
    required this.hidden,
  });

  final TagId id;
  final Revision expectedRevision;
  final bool hidden;
}

final class ReorderTags {
  const ReorderTags(this.ordered);

  final List<Tag> ordered;
}
