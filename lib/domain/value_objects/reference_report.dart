final class ReferenceReport {
  const ReferenceReport({
    this.transactions = 0,
    this.templates = 0,
    this.pendingOccurrences = 0,
    this.openings = 0,
  });
  final int transactions;
  final int templates;
  final int pendingOccurrences;
  final int openings;
  bool get canDelete =>
      transactions == 0 && templates == 0 && pendingOccurrences == 0;
}
