import 'account.dart';
import 'category.dart';
import 'logical_transaction.dart';
import 'tag.dart';

final class AuditIssue {
  const AuditIssue(
    this.code,
    this.message, {
    this.accountId,
    this.transactionId,
    this.repairable = false,
  });
  final String code;
  final String message;
  final String? accountId;
  final String? transactionId;

  /// Only projection defects are repairable. Invalid facts always block rebuild.
  final bool repairable;
}

final class AccountBalanceAudit {
  const AccountBalanceAudit({
    required this.accountId,
    required this.currencyCode,
    required this.expected,
    required this.actual,
  });
  final String accountId;
  final String currencyCode;
  final BigInt expected;
  final int? actual;
  BigInt? get diff => actual == null ? null : BigInt.from(actual!) - expected;
}

final class BalanceAudit {
  BalanceAudit(
    Iterable<AccountBalanceAudit> accounts,
    Iterable<AuditIssue> issues,
  ) : accounts = List.unmodifiable(accounts),
      issues = List.unmodifiable(issues);
  final List<AccountBalanceAudit> accounts;
  final List<AuditIssue> issues;
  int get errorCount => issues.length;
  bool get isClean => issues.isEmpty;
  bool get factsValid => issues.every((issue) => issue.repairable);
}

/// All rows (including tombstones) loaded by the adapter in one read snapshot.
final class LedgerSnapshot {
  const LedgerSnapshot({
    required this.accounts,
    required this.categories,
    required this.transactions,
    required this.projections,
    this.tags = const [],
    this.issues = const [],
  });
  final List<Account> accounts;
  final List<Category> categories;
  final List<LogicalTransaction> transactions;
  final List<BalanceProjection> projections;
  final List<Tag> tags;
  final List<AuditIssue> issues;
}
