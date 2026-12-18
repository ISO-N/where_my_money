import '../../core/errors/app_failure.dart';

final class Revision {
  factory Revision(int value) {
    if (value < 1) {
      throw const ValidationFailure(
        'Revision must be positive.',
        field: 'revision',
      );
    }
    return Revision._(value);
  }
  const Revision._(this.value);
  final int value;
}

final class RowMetadata {
  const RowMetadata({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.revision,
    this.deletedAt,
  });
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  bool get isDeleted => deletedAt != null;
}

final class MutationStamp {
  const MutationStamp(this.timeMs);
  final int timeMs;
}
