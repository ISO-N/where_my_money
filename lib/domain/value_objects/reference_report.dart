final class ReferenceReport {
  const ReferenceReport({
    this.transactions = 0,
    this.templates = 0,
    this.pendingOccurrences = 0,
    this.openings = 0,
    this.childAccounts = 0,
  });
  final int transactions;
  final int templates;
  final int pendingOccurrences;
  final int openings;
  final int childAccounts;
  bool get canDelete =>
      transactions == 0 &&
      templates == 0 &&
      pendingOccurrences == 0 &&
      childAccounts == 0;
}

final class TagReferenceReport {
  const TagReferenceReport({
    this.transactions = 0,
    this.templates = 0,
    this.orphanTransactionRelations = 0,
    this.orphanTemplateRelations = 0,
  });

  final int transactions;
  final int templates;
  final int orphanTransactionRelations;
  final int orphanTemplateRelations;

  bool get hasOrphans =>
      orphanTransactionRelations > 0 || orphanTemplateRelations > 0;
  bool get canDelete => transactions == 0 && templates == 0 && !hasOrphans;
}
