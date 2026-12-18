import 'revision.dart';

/// With expectedRevision, replaces an existing row (including historical quotes).
final class ManualRate {
  const ManualRate({
    this.id,
    this.expectedRevision,
    required this.baseCurrency,
    required this.quoteCurrency,
    required this.decimalRate,
    required this.quotedAt,
    this.source = 'manual',
    this.sourceRef,
    this.note = '',
  });
  final String? id;
  final Revision? expectedRevision;
  final String baseCurrency;
  final String quoteCurrency;
  final String decimalRate;
  final int quotedAt;
  final String source;
  final String? sourceRef;
  final String note;
}
