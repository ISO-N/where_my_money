import 'account.dart';
import 'logical_transaction.dart';
import 'valuation.dart';
import '../value_objects/report_request.dart';
import '../value_objects/transaction_query.dart';

final class IncomeExpenseReport {
  const IncomeExpenseReport({
    required this.scope,
    required this.income,
    required this.expense,
    required this.balance,
    required this.itemValues,
  });
  final ReportScope scope;
  final ValuedAmount income, expense, balance;
  final Map<String, ValuedAmount> itemValues;
  bool get isComplete => income.isComplete && expense.isComplete;
}

/// Exact share of the common positive base. Formatting does not use floating point.
final class PositiveShare {
  const PositiveShare(this.numerator, this.denominator);
  final BigInt numerator, denominator;
  BigInt get basisPoints =>
      (numerator * BigInt.from(10000) + denominator ~/ BigInt.two) ~/
      denominator;
  String get percentageText =>
      '${basisPoints ~/ BigInt.from(100)}.${(basisPoints % BigInt.from(100)).toString().padLeft(2, '0')}%';
}

final class ReportGroup {
  ReportGroup({
    required this.id,
    required this.label,
    required this.amount,
    required this.share,
    required Iterable<String> itemIds,
    required this.drilldown,
    this.isOther = false,
  }) : itemIds = Set.unmodifiable(itemIds);
  final String id, label;
  final ValuedAmount amount;
  final PositiveShare? share;
  final Set<String> itemIds;
  final TransactionQuery drilldown;
  final bool isOther;
}

enum ReportDimension { category, account }

final class GroupedReport {
  GroupedReport({
    required this.scope,
    required this.dimension,
    required this.kind,
    required Iterable<ReportGroup> groups,
    required this.netTotal,
    required this.positiveBase,
    required Map<String, ValuedAmount> itemValues,
  }) : groups = List.unmodifiable(groups),
       itemValues = Map.unmodifiable(itemValues);
  final ReportScope scope;
  final ReportDimension dimension;
  final TransactionKind kind;
  final List<ReportGroup> groups;
  final ValuedAmount netTotal;
  final BigInt positiveBase;
  final Map<String, ValuedAmount> itemValues;
  bool get isComplete => netTotal.isComplete;
}

typedef CategoryReport = GroupedReport;
typedef AccountReport = GroupedReport;

final class AccountAsset {
  const AccountAsset({
    required this.account,
    required this.balanceMinor,
    required this.value,
  });
  final Account account;
  final int balanceMinor;
  final ValuedAmount value;
}

final class AssetReport {
  AssetReport({
    required this.scope,
    required this.assets,
    required this.liabilities,
    required this.netAssets,
    required Iterable<AccountAsset> accounts,
  }) : accounts = List.unmodifiable(accounts);
  final ReportScope scope;
  final ValuedAmount assets, liabilities, netAssets;
  final List<AccountAsset> accounts;
  bool get isComplete => netAssets.isComplete;
}

final class OverviewSnapshot {
  OverviewSnapshot({
    required this.scope,
    required this.assets,
    required this.month,
    required Iterable<LogicalTransaction> recentTransactions,
  }) : recentTransactions = List.unmodifiable(recentTransactions);
  final ReportScope scope;
  final AssetReport assets;

  /// Full local ledger month, including entered future dates in this month.
  final IncomeExpenseReport month;
  final List<LogicalTransaction> recentTransactions;
  bool get includesFuturePostedTransactions => true;
  bool get isComplete => assets.isComplete && month.isComplete;
  List<QuoteUsed> get quotesUsed => List.unmodifiable(
    {
      for (final q in [
        ...assets.netAssets.quotesUsed,
        ...month.income.quotesUsed,
        ...month.expense.quotesUsed,
      ])
        q.identity: q,
    }.values,
  );
}
