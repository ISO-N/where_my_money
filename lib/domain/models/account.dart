import '../time/local_months.dart';
import 'account_type.dart';
import 'currency.dart';

/// A funding account: the only object transactions can point at.
class Account {
  Account({
    required this.id,
    required this.groupId,
    required this.groupName,
    required this.type,
    required this.currency,
    required this.name,
    required this.sortOrder,
    required this.hidden,
    required this.builtinIconKey,
    this.customIconId,
    required this.creditLimitMinor,
    required this.statementDay,
    required this.ledgerRevision,
    required this.balanceMinor,
    required this.groupHidden,
  });

  final int id;
  final int? groupId;
  final String? groupName;
  final AccountType type;
  final Currency currency;
  final String name;
  final int sortOrder;
  final bool hidden;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; exactly one icon is set.
  final int? customIconId;
  final int? creditLimitMinor;
  final int? statementDay;
  final int ledgerRevision;

  /// Book balance computed from committed transactions.
  final BigInt balanceMinor;

  /// Hidden state of the containing group, if any.
  final bool groupHidden;

  /// Effective visibility for new transactions.
  bool get effectivelyHidden => hidden || groupHidden;

  bool get isLiability => type.isLiability;

  bool get isCreditCard => type.isCreditCard;

  /// Outstanding debt in minor units: `max(0, -balance)`.
  BigInt get debtMinor => balanceMinor.isNegative ? -balanceMinor : BigInt.zero;

  /// Available credit when a limit is configured: `limit + balance`.
  BigInt? get availableCreditMinor => creditLimitMinor == null
      ? null
      : BigInt.from(creditLimitMinor!) + balanceMinor;

  /// Billing day clamped to the length of [month].
  int? statementDayOf(DateTime month) {
    final configured = statementDay;
    if (configured == null) {
      return null;
    }
    final length = daysInMonth(month.year, month.month);
    return configured < length ? configured : length;
  }
}

/// An account group heading a set of funding accounts.
class AccountGroup {
  const AccountGroup({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.hidden,
    required this.builtinIconKey,
    this.customIconId,
  });

  final int id;
  final String name;
  final int sortOrder;
  final bool hidden;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; exactly one icon is set.
  final int? customIconId;
}

/// A group with its children and the per-currency balance totals.
class AccountGroupSummary {
  AccountGroupSummary({
    required this.group,
    required this.accounts,
    required this.balancesByCurrency,
  });

  final AccountGroup group;
  final List<Account> accounts;
  final Map<String, BigInt> balancesByCurrency;
}

/// Account list grouped for presentation.
class AccountsOverview {
  AccountsOverview({required this.sections, required this.standaloneAccounts});

  final List<AccountGroupSummary> sections;
  final List<Account> standaloneAccounts;

  bool get isEmpty => sections.isEmpty && standaloneAccounts.isEmpty;
}
