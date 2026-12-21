import '../../domain/entities/attachment.dart';
import '../../domain/repositories/attachment_repository.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../local/app_database.dart';
import '../local/dao/attachment_dao.dart';

final class DriftAttachmentRepository implements AttachmentRepository {
  DriftAttachmentRepository(AppDatabase db) : _dao = AttachmentDao(db);

  final AttachmentDao _dao;

  @override
  Future<Attachment?> byId(String id) => _dao.byId(id);

  @override
  Future<List<Attachment>> list({
    String? transactionId,
    bool includeDeleted = false,
  }) => _dao.list(transactionId: transactionId, includeDeleted: includeDeleted);

  @override
  Future<List<Attachment>> bySha256(String sha256) => _dao.bySha256(sha256);

  @override
  Stream<List<Attachment>> watchForTransaction(String transactionId) {
    UuidV7.parse(transactionId);
    return _dao.watchForTransaction(transactionId);
  }

  @override
  Future<Map<String, int>> liveCountsForTransactions(
    Iterable<String> transactionIds,
  ) {
    for (final id in transactionIds) {
      UuidV7.parse(id);
    }
    return _dao.liveCountsForTransactions(transactionIds);
  }
}
