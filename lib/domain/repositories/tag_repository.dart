import '../entities/tag.dart';

abstract interface class TagRepository {
  Future<Tag?> get(String id);
  Future<List<Tag>> list();
  Stream<List<Tag>> watch();
  Stream<Set<String>> watchTransactionTagIds(String transactionId);
  Stream<Set<String>> watchTemplateTagIds(String templateId);
}
