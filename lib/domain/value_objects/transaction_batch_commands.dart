import '../../core/errors/app_failure.dart';
import 'revision.dart';

Map<String, Revision> _frozenRevisions(Map<String, Revision> revisions) {
  if (revisions.isEmpty) {
    throw const ValidationFailure(
      'Select at least one live ordinary transaction.',
      field: 'batch',
    );
  }
  return Map.unmodifiable(revisions);
}

final class BatchUpdateTransactionsCategory {
  BatchUpdateTransactionsCategory({
    required Map<String, Revision> expectedRevisions,
    required this.categoryId,
  }) : expectedRevisions = _frozenRevisions(expectedRevisions);

  final Map<String, Revision> expectedRevisions;
  final String categoryId;
}

final class BatchAddTransactionsTags {
  BatchAddTransactionsTags({
    required Map<String, Revision> expectedRevisions,
    required Set<String> tagIds,
  }) : expectedRevisions = _frozenRevisions(expectedRevisions),
       tagIds = Set.unmodifiable(tagIds) {
    if (this.tagIds.isEmpty) {
      throw const ValidationFailure(
        'Select at least one tag to add.',
        field: 'tag',
      );
    }
  }

  final Map<String, Revision> expectedRevisions;
  final Set<String> tagIds;
}

final class BatchRemoveTransactionsTags {
  BatchRemoveTransactionsTags({
    required Map<String, Revision> expectedRevisions,
    required Set<String> tagIds,
  }) : expectedRevisions = _frozenRevisions(expectedRevisions),
       tagIds = Set.unmodifiable(tagIds) {
    if (this.tagIds.isEmpty) {
      throw const ValidationFailure(
        'Select at least one tag to remove.',
        field: 'tag',
      );
    }
  }

  final Map<String, Revision> expectedRevisions;
  final Set<String> tagIds;
}

final class BatchDeleteTransactions {
  BatchDeleteTransactions({required Map<String, Revision> expectedRevisions})
    : expectedRevisions = _frozenRevisions(expectedRevisions);

  final Map<String, Revision> expectedRevisions;
}
