import 'statistics.dart';

/// Largest number of days a single fact read may cover at day granularity.
///
/// Kept next to the fact types so the SQL layer and the rules agree on what a
/// "day fact" means: one saved local date, never a device time zone range.
const int kStatisticsDayChunk = 400;

/// One atomic flow fact: the committed transactions that share their saved
/// local date, flow, currency, account, root category and category.
///
/// The statement groups by exactly this key and sums exactly (two 31 bit
/// halves), so every figure of the statistics view is a pure fold over these
/// rows. One transfer yields a [StatisticsFlow.transferOut] fact of its source
/// account and source currency and a [StatisticsFlow.transferIn] fact of its
/// destination account and destination currency.
class StatisticsFlowFact {
  const StatisticsFlowFact({
    required this.localDate,
    required this.flow,
    required this.currencyCode,
    required this.amountMinor,
    required this.count,
    this.accountId,
    this.accountName,
    this.accountSortOrder = 0,
    this.accountGroupId,
    this.accountGroupName,
    this.accountGroupSortOrder = 0,
    this.categoryId,
    this.rootCategoryId,
    this.categoryName,
    this.rootCategoryName,
    this.rootColorRgb,
    this.categorySortOrder = 0,
    this.rootSortOrder = 0,
  });

  /// Fixed width `YYYY-MM-DD` the transaction was saved with.
  final String localDate;

  final StatisticsFlow flow;
  final String currencyCode;

  /// Exact sum of the group, positive except for adjustments.
  final BigInt amountMinor;

  /// Number of transactions behind this fact.
  final int count;

  /// Source account, or the destination account of a transfer inflow.
  final int? accountId;

  /// Name of [accountId].
  final String? accountName;

  /// Saved display order of [accountId].
  final int accountSortOrder;

  /// Group of [accountId], null for a standalone account.
  final int? accountGroupId;
  final String? accountGroupName;

  /// Saved display order of [accountGroupId].
  final int accountGroupSortOrder;

  /// Category the transaction referenced directly, null for adjustments.
  final int? categoryId;

  /// Root the row was normalised to, null when it has no category.
  final int? rootCategoryId;

  /// Name of [categoryId].
  final String? categoryName;

  /// Name of [rootCategoryId].
  final String? rootCategoryName;

  /// Color of the root category.
  final int? rootColorRgb;

  /// Saved display order of [categoryId] and of [rootCategoryId].
  final int categorySortOrder;
  final int rootSortOrder;

  bool get isSourceSide => flow.isSourceSide;
}

/// One atomic tag fact: the committed transactions that share their saved local
/// date, flow, currency and tag.
///
/// A transaction with several tags is counted once per tag, which is why tag
/// rows may add up to more than the flow total. A null [tagId] is the「无标签」
/// sentinel: transactions that carry no tag at all.
class StatisticsTagFact {
  const StatisticsTagFact({
    required this.localDate,
    required this.flow,
    required this.currencyCode,
    required this.amountMinor,
    required this.count,
    this.tagId,
    this.tagName,
    this.tagSortOrder = 0,
    this.tagGroupId,
    this.tagGroupName,
    this.tagGroupSortOrder = 0,
  });

  final String localDate;
  final StatisticsFlow flow;
  final String currencyCode;
  final BigInt amountMinor;
  final int count;

  /// Tag the fact belongs to, null for the「无标签」row.
  final int? tagId;
  final String? tagName;
  final int tagSortOrder;
  final int? tagGroupId;
  final String? tagGroupName;
  final int tagGroupSortOrder;
}

/// One transaction amount, projected for the derived distribution figures.
///
/// The projected rows only serve median, P90 and top five shares; they never
/// replace the exact flow facts. Their sum is checked against the flow total of
/// the same metric and currency before a figure is shown.
class StatisticsAmountFact {
  const StatisticsAmountFact({
    required this.flow,
    required this.currencyCode,
    required this.localDate,
    required this.amountMinor,
  });

  final StatisticsFlow flow;
  final String currencyCode;

  /// Day the amount belongs to, used for the active day average.
  final String localDate;

  /// Magnitude of the single transaction.
  final BigInt amountMinor;
}

/// Account definition an asset trend read needs alongside its balance series.
class StatisticsAccountInfo {
  const StatisticsAccountInfo({
    required this.accountId,
    required this.name,
    required this.currencyCode,
    required this.isLiability,
    required this.hidden,
    this.groupId,
    this.groupName,
    this.sortOrder = 0,
    this.groupSortOrder = 0,
  });

  final int accountId;
  final String name;
  final String currencyCode;

  /// Whether the account is a liability: its balance is subtracted from the net
  /// worth of its currency.
  final bool isLiability;

  /// Whether the account (or its group) is hidden. Hidden accounts are counted
  /// like visible ones.
  final bool hidden;

  final int? groupId;
  final String? groupName;
  final int sortOrder;
  final int groupSortOrder;
}

/// Balance sequence of one account on one saved date.
///
/// The list holds the balance before the first transaction of the day followed
/// by the balance after each transaction of that day, in replay order. Opening,
/// closing and the bucket statistics are read from this one sequence, so the
/// figures of a day can never disagree with each other.
class StatisticsBalanceDay {
  const StatisticsBalanceDay({
    required this.accountId,
    required this.localDate,
    required this.balances,
  });

  final int accountId;
  final String localDate;

  /// Opening balance first, then one entry per transaction of the day.
  final List<BigInt> balances;

  /// Balance right before the first transaction of the day.
  BigInt get openingMinor => balances.first;

  /// Balance right after the last transaction of the day.
  BigInt get closingMinor => balances.last;
}

/// Balance facts of one read: the accounts in play and their daily history.
class StatisticsBalanceFacts {
  const StatisticsBalanceFacts({
    required this.accounts,
    required this.days,
    required this.replayEndLocalDate,
  });

  /// Every account of the ledger, including hidden ones and ones without a
  /// transaction in the range.
  final List<StatisticsAccountInfo> accounts;

  /// Days that hold at least one transaction, ascending by account and date.
  final List<StatisticsBalanceDay> days;

  /// Last date the replay covered inclusive; a range end later than the last
  /// transaction still reports the closing balance of this date.
  final String? replayEndLocalDate;

  bool get isEmpty => accounts.isEmpty || days.isEmpty;
}
