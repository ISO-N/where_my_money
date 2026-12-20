import '../entities/attachment.dart';

abstract interface class AttachmentRepository {
  Future<Attachment?> byId(String id);
  Future<List<Attachment>> list({
    String? transactionId,
    bool includeDeleted = false,
  });
  Future<List<Attachment>> bySha256(String sha256);
  Stream<List<Attachment>> watchForTransaction(String transactionId);
  Future<Map<String, int>> liveCountsForTransactions(
    Iterable<String> transactionIds,
  );
}
