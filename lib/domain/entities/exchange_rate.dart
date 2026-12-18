import '../value_objects/positive_rational.dart';
import '../value_objects/revision.dart';

final class ExchangeRate {
  const ExchangeRate({
    required this.metadata,
    required this.baseCurrency,
    required this.quoteCurrency,
    required this.ratio,
    required this.quotedAt,
    required this.source,
    this.sourceRef,
    this.note = '',
  });
  final RowMetadata metadata;
  final String baseCurrency;
  final String quoteCurrency;
  final PositiveRational ratio;
  final int quotedAt;
  final String source;
  final String? sourceRef;
  final String note;
  String get id => metadata.id;
}
