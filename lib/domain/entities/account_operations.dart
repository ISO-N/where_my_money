import '../value_objects/revision.dart';
import 'account.dart';
import 'logical_transaction.dart';

final class TransactionBatchReport {
  const TransactionBatchReport({
    required this.selectedCount,
    required this.changedTransactionCount,
    this.changedRelationCount = 0,
    this.cancelledOccurrenceCount = 0,
  });

  final int selectedCount;
  final int changedTransactionCount;
  final int changedRelationCount;
  final int cancelledOccurrenceCount;
}

final class AccountMigrationPreview {
  const AccountMigrationPreview({
    required this.source,
    required this.target,
    required this.sourceOpening,
    required this.targetOpening,
    required this.ordinaryTransactions,
    required this.internalTransfers,
    required this.movedTransactions,
    required this.tagRelationsToClean,
    required this.sourceOpeningTagRelations,
    required this.targetOpeningTagIds,
    required this.occurrencesToCancel,
    required this.counterAccountIds,
    required this.expectedTransactionRevisions,
    required this.mergeOpenings,
    required this.mergedOpeningAmountMinor,
    required this.sourceBalanceMinor,
    required this.targetBalanceMinor,
  });

  final Account source;
  final Account target;
  final OpeningTransaction? sourceOpening;
  final OpeningTransaction targetOpening;
  final List<LogicalTransaction> ordinaryTransactions;
  final List<LogicalTransaction> internalTransfers;
  final List<LogicalTransaction> movedTransactions;
  final int tagRelationsToClean;
  final int sourceOpeningTagRelations;
  final Set<String> targetOpeningTagIds;
  final int occurrencesToCancel;
  final Set<String> counterAccountIds;
  final Map<String, Revision> expectedTransactionRevisions;
  final bool mergeOpenings;
  final int? mergedOpeningAmountMinor;
  final int sourceBalanceMinor;
  final int targetBalanceMinor;

  int get affectedTransactionCount => ordinaryTransactions.length;
}

final class AccountMigrationResult {
  const AccountMigrationResult({
    required this.migratedTransactions,
    required this.deletedInternalTransfers,
    required this.cancelledOccurrences,
    required this.sourceBalanceAfterMinor,
    required this.targetBalanceAfterMinor,
    required this.mergedOpeningAmountMinor,
  });

  final int migratedTransactions;
  final int deletedInternalTransfers;
  final int cancelledOccurrences;
  final int sourceBalanceAfterMinor;
  final int targetBalanceAfterMinor;
  final int? mergedOpeningAmountMinor;
}

final class AccountClearPreview {
  const AccountClearPreview({
    required this.account,
    required this.opening,
    required this.transactions,
    required this.crossAccountTransferCount,
    required this.counterAccountIds,
    required this.tagRelationCount,
    required this.occurrencesToCancel,
    required this.expectedTransactionRevisions,
    required this.balanceMinor,
  });

  final Account account;
  final OpeningTransaction opening;
  final List<LogicalTransaction> transactions;
  final int crossAccountTransferCount;
  final Set<String> counterAccountIds;
  final int tagRelationCount;
  final int occurrencesToCancel;
  final Map<String, Revision> expectedTransactionRevisions;
  final int balanceMinor;

  int get affectedTransactionCount => transactions.length;
  bool get retainsOpening => true;
}

final class AccountClearResult {
  const AccountClearResult({
    required this.deletedTransactions,
    required this.crossAccountTransfers,
    required this.changedCounterAccounts,
    required this.cleanedTagRelations,
    required this.cancelledOccurrences,
    required this.retainedOpeningId,
    required this.balanceAfterMinor,
  });

  final int deletedTransactions;
  final int crossAccountTransfers;
  final int changedCounterAccounts;
  final int cleanedTagRelations;
  final int cancelledOccurrences;
  final String retainedOpeningId;
  final int balanceAfterMinor;
}
