import 'account.dart';

final class AccountWithBalance {
  const AccountWithBalance(this.account, this.projection);
  final Account account;
  final BalanceProjection projection;
}

final class AccountHierarchy {
  AccountHierarchy({
    required Iterable<Account> accounts,
    required Iterable<BalanceProjection> projections,
  }) : accounts = List.unmodifiable(accounts),
       projections = Map.unmodifiable({
         for (final projection in projections) projection.accountId: projection,
       });

  final List<Account> accounts;
  final Map<String, BalanceProjection> projections;

  Account? byId(String id) =>
      accounts.where((account) => account.id == id).firstOrNull;

  List<Account> roots() {
    final rows = accounts.where((account) => account.parentId == null).toList();
    rows.sort(_compareSiblings);
    return rows;
  }

  List<Account> childrenOf(String groupId) {
    final rows = accounts
        .where((account) => account.parentId == groupId)
        .toList();
    rows.sort(_compareSiblings);
    return rows;
  }

  Account? parentOf(Account account) {
    final id = account.parentId;
    return id == null ? null : byId(id);
  }

  bool isEffectivelyHidden(Account account) {
    if (account.details.isHidden) return true;
    final parent = parentOf(account);
    return parent?.details.isHidden == true;
  }

  BalanceProjection? projectionOf(String id) => projections[id];

  static int _compareSiblings(Account left, Account right) {
    final order = left.details.sortOrder.compareTo(right.details.sortOrder);
    return order != 0 ? order : left.id.compareTo(right.id);
  }
}

final class AccountEditorSnapshot {
  const AccountEditorSnapshot(this.account, this.opening);
  final Account account;
  final OpeningTransaction? opening;
}
