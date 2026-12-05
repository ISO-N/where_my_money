import '../models/account_migration.dart';
import '../repositories/account_reconciliation_repository.dart';

/// Preview and commit entry points for moving a whole account.
///
/// Both calls are one repository round trip; the UI never chooses a subset of
/// transactions and never loops over single transaction writes.
class MigrateAccountTransactionsUseCase {
  const MigrateAccountTransactionsUseCase({required this.repository});

  final AccountTransactionMigrationRepository repository;

  Future<AccountMigrationPreview> preview({
    required int sourceAccountId,
    required int targetAccountId,
  }) {
    return repository.preview(
      sourceAccountId: sourceAccountId,
      targetAccountId: targetAccountId,
    );
  }

  Future<AccountMigrationResult> commit(
    AccountMigrationConfirmation confirmation,
  ) {
    return repository.commit(confirmation);
  }
}
