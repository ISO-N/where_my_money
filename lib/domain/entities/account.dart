import '../value_objects/revision.dart';

typedef AccountId = String;

enum AccountType {
  cash,
  bank,
  creditCard,
  investment,
  receivable,
  payable,
  other,
}

enum AccountNature { asset, liability }

final class AccountDetails {
  const AccountDetails({
    required this.name,
    required this.currencyCode,
    this.accountType = AccountType.cash,
    this.nature = AccountNature.asset,
    this.iconKey = 'wallet',
    this.colorArgb = 4283215696,
    this.sortOrder = 0,
    this.isHidden = false,
    this.includeInStatistics = true,
    this.note = '',
    this.statementDay,
    this.creditLimitMinor,
  });
  final String name;

  /// Leaf accounts store a supported ISO currency code. Group accounts use an
  /// empty string as the in-memory sentinel for SQLite's NULL currency.
  final String currencyCode;
  final AccountType accountType;
  final AccountNature nature;
  final String iconKey;
  final int colorArgb;
  final int sortOrder;
  final bool isHidden;
  final bool includeInStatistics;
  final String note;
  final int? statementDay;
  final int? creditLimitMinor;
}

final class Account {
  const Account({
    required this.metadata,
    required this.details,
    required this.nameKey,
    this.kind = 'leaf',
    this.parentId,
    this.reconciledUntilAt,
  });
  final RowMetadata metadata;
  final AccountDetails details;
  final String nameKey;
  final String kind;
  final String? parentId;
  final int? reconciledUntilAt;
  AccountId get id => metadata.id;
  bool get isGroup => kind == 'group';
  bool get isLeaf => kind == 'leaf';
}

final class OpeningTransaction {
  const OpeningTransaction({
    required this.metadata,
    required this.accountId,
    required this.currencyCode,
    required this.amountMinor,
    required this.occurredAt,
    required this.utcOffsetMinutes,
    required this.creationHash,
  });
  final RowMetadata metadata;
  final AccountId accountId;
  final String currencyCode;
  final int amountMinor;
  final int occurredAt;
  final int utcOffsetMinutes;
  final String creationHash;
}

final class BalanceProjection {
  const BalanceProjection(this.accountId, this.balanceMinor, this.calculatedAt);
  final AccountId accountId;
  final int balanceMinor;
  final int calculatedAt;
}
