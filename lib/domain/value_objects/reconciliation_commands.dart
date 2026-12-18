import '../entities/account.dart';
import 'revision.dart';

final class AdvanceAccountReconciliation {
  const AdvanceAccountReconciliation({
    required this.accountId,
    required this.expectedRevision,
    required this.reconciledUntilAt,
  });

  final AccountId accountId;
  final Revision expectedRevision;
  final int reconciledUntilAt;
}
