import '../entities/template.dart';

abstract interface class TemplateRepository {
  Future<Template?> get(String id);

  Stream<List<Template>> watch({TemplateKind? kind});

  Stream<List<Occurrence>> watchOccurrences({
    String? templateId,
    OccurrenceStatus? status,
    int limit = 200,
  });
}
