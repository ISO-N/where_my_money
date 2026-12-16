import 'account.dart';

final class AccountWithBalance {
  const AccountWithBalance(this.account, this.projection);
  final Account account;
  final BalanceProjection projection;
}

final class AccountEditorSnapshot {
  const AccountEditorSnapshot(this.account, this.opening);
  final Account account;
  final OpeningTransaction? opening;
}
