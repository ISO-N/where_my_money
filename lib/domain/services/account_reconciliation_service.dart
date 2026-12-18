import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/reconciliation.dart';
import '../ports/ledger_unit_of_work.dart';
import '../repositories/account_reconciliation_repository.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/reconciliation_commands.dart';
import 'ledger_result.dart';

final class AccountReconciliationService {
  const AccountReconciliationService(
    this.unitOfWork, {
    required this.repository,
  });

  final LedgerUnitOfWork unitOfWork;
  final AccountReconciliationRepository repository;

  Stream<AccountStatement> watchStatement(AccountStatementQuery query) =>
      repository.watchStatement(query);

  Future<Result<AccountStatement, LedgerFailure>> statement(
    AccountStatementQuery query,
  ) => ledgerResult(() => repository.statement(query));

  Stream<int> watchUnreconciledCount(String accountId) =>
      repository.watchUnreconciledCount(accountId);

  Future<Result<void, LedgerFailure>> advance(
    AdvanceAccountReconciliation command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      UuidV7.parse(command.accountId);
      final account = await tx.account(command.accountId);
      if (account == null) {
        throw const ReferenceNotFound('Account not found.', field: 'account');
      }
      if (account.metadata.isDeleted) {
        throw const ReferenceDeleted('Account is deleted.', field: 'account');
      }
      if (account.kind != 'leaf') {
        throw const ValidationFailure(
          'Reconciliation is only supported for leaf accounts.',
          field: 'account',
        );
      }
      requireRevision(account.metadata, command.expectedRevision);
      if (command.reconciledUntilAt < 0) {
        throw const ValidationFailure(
          'Reconciliation time must be nonnegative.',
          field: 'reconciledUntilAt',
        );
      }
      final current = account.reconciledUntilAt;
      if (current != null && command.reconciledUntilAt < current) {
        throw const ValidationFailure(
          'Reconciliation watermark cannot move backwards.',
          field: 'reconciledUntilAt',
        );
      }
      if (current == command.reconciledUntilAt) return;
      final stamp = tx.prepareMutation([account.metadata]);
      await tx.updateAccountReconciledUntil(
        account,
        command.reconciledUntilAt,
        command.expectedRevision,
        stamp,
      );
    }),
  );
}
