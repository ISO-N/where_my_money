import 'revision.dart';

final class MigrateAccountTransactions {
  MigrateAccountTransactions({
    required this.sourceAccountId,
    required this.targetAccountId,
    required this.expectedSourceRevision,
    required this.expectedTargetRevision,
    required Map<String, Revision> expectedTransactionRevisions,
  }) : expectedTransactionRevisions = Map.unmodifiable(
         expectedTransactionRevisions,
       );

  final String sourceAccountId;
  final String targetAccountId;
  final Revision expectedSourceRevision;
  final Revision expectedTargetRevision;
  final Map<String, Revision> expectedTransactionRevisions;
}

final class ClearAccountTransactions {
  ClearAccountTransactions({
    required this.accountId,
    required this.expectedAccountRevision,
    required Map<String, Revision> expectedTransactionRevisions,
  }) : expectedTransactionRevisions = Map.unmodifiable(
         expectedTransactionRevisions,
       );

  final String accountId;
  final Revision expectedAccountRevision;
  final Map<String, Revision> expectedTransactionRevisions;
}
