import '../models/account_migration.dart';
import '../models/account_reconciliation.dart';

/// Reads and confirms reconciliation state for one funding account.
abstract interface class AccountReconciliationRepository {
  /// Account, currency, book balance, reconciliation state and the account's
  /// whole unreconciled count, all from one ledger snapshot.
  Future<AccountReconciliationSummary> loadSummary(int accountId);

  /// Immutable preview of [range] for [accountId] from one snapshot.
  Future<ReconciliationPreview> preview({
    required int accountId,
    required ReconciliationRange range,
  });

  /// Confirms a preview that is still current.
  ///
  /// The write runs in one queued transaction that re-reads the account
  /// currency, its transaction revision and its reconciliation state. A stale
  /// preview or an insufficient review range writes nothing.
  Future<ReconciliationConfirmResult> confirm(
    ReconciliationPreviewToken token,
  );
}

/// Moves every transaction of one funding account to another one.
abstract interface class AccountTransactionMigrationRepository {
  /// One-snapshot preview of the whole migration including every conflict.
  Future<AccountMigrationPreview> preview({
    required int sourceAccountId,
    required int targetAccountId,
  });

  /// Commits a preview that is still current, all or nothing.
  Future<AccountMigrationResult> commit(
    AccountMigrationConfirmation confirmation,
  );
}
