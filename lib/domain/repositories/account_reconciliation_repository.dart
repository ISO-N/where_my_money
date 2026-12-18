import '../entities/reconciliation.dart';

abstract interface class AccountReconciliationRepository {
  Stream<AccountStatement> watchStatement(AccountStatementQuery query);
  Future<AccountStatement> statement(AccountStatementQuery query);
  Stream<int> watchUnreconciledCount(String accountId);
  Future<int> unreconciledCount(String accountId);
}
