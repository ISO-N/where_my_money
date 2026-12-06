import '../models/account.dart';
import '../models/account_type.dart';
import '../models/ledger_time.dart';
import '../models/template_dependency.dart';

/// Input for creating or editing a funding account.
class AccountDraft {
  const AccountDraft({
    required this.name,
    required this.type,
    required this.currencyCode,
    required this.groupId,
    required this.builtinIconKey,
    this.customIconId,
    required this.creditLimitMinor,
    required this.statementDay,
    required this.initialBalanceMinor,
    required this.openingBalanceTime,
  });

  final String name;
  final AccountType type;
  final String currencyCode;
  final int? groupId;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; mutually exclusive with
  /// [builtinIconKey].
  final int? customIconId;
  final int? creditLimitMinor;
  final int? statementDay;

  /// Only used when creating; ignored by updates.
  final int initialBalanceMinor;

  /// Opening day in the device zone; required when the initial balance is not
  /// zero.
  final LedgerTime? openingBalanceTime;
}

/// Input for creating or editing an account group.
class AccountGroupDraft {
  const AccountGroupDraft({
    required this.name,
    required this.builtinIconKey,
    this.customIconId,
  });

  final String name;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; mutually exclusive with
  /// [builtinIconKey].
  final int? customIconId;
}

/// Account read and write operations.
abstract interface class AccountRepository {
  Future<List<AccountType>> loadTypeOrder();

  Future<List<AccountGroup>> loadGroups();

  Future<List<Account>> loadAccounts();

  /// Whether the ledger owns at least one account, hidden ones included.
  ///
  /// Callers that only need the empty state use this instead of
  /// [loadAccounts]: reading every balance costs one row per transaction.
  Future<bool> hasAccounts();

  Future<AccountsOverview> loadOverview();

  Future<Account?> findAccount(int id);

  Future<AccountGroup?> findGroup(int id);

  Future<List<Account>> selectableAccounts();

  Future<int> createGroup(AccountGroupDraft draft);

  Future<int> createAccount(AccountDraft draft);

  Future<void> updateGroup(int id, AccountGroupDraft draft);

  Future<void> updateAccount(int id, AccountDraft draft);

  Future<void> setGroupHidden(int id, bool hidden);

  Future<void> setAccountHidden(int id, bool hidden);

  /// Human readable references that prevent deleting the account.
  Future<List<String>> accountDeleteBlockers(int id);

  /// Templates referencing this account on either side, hidden ones included.
  Future<TemplateDependency> accountTemplateDependencies(int id);

  /// Templates referencing any account of the group.
  Future<TemplateDependency> groupTemplateDependencies(int id);

  /// Human readable references that prevent deleting the group.
  Future<List<String>> groupDeleteBlockers(int id);

  Future<void> deleteAccount(int id);

  Future<void> deleteGroup(int id);

  Future<void> reorderGroups(List<int> orderedIds);

  Future<void> reorderAccounts(List<int> orderedIds, {int? groupId});

  Future<void> reorderAccountTypes(List<String> codes);

  Future<BigInt> accountBalance(int id);

  Future<bool> isCurrencyLocked(int id);
}
