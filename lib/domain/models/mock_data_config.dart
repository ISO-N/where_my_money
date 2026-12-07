import 'account_type.dart';
import 'ledger_failure.dart';
import 'transaction_kind.dart';

/// Candidate account combination the mock data page can generate into.
///
/// The list is fixed instead of a type times currency matrix: these six
/// entries cover assets, liabilities, credits, multiple currencies and cross
/// currency transfers, and a matrix of nine types by every bundled currency
/// could not be offered in two pickers.
enum MockAccountChoice {
  cashCny('现金', AccountType.cash, 'CNY', null, null),
  checkingCny('活期账户', AccountType.checking, 'CNY', null, null),
  creditCardCny('信用卡', AccountType.creditCard, 'CNY', 2000000, 5),
  virtualCny('虚拟账户', AccountType.virtual, 'CNY', null, null),
  savingsUsd('美元储蓄', AccountType.savings, 'USD', null, null),
  cashUsd('美元现金', AccountType.cash, 'USD', null, null);

  const MockAccountChoice(
    this.label,
    this.type,
    this.currencyCode,
    this.creditLimitMinor,
    this.statementDay,
  );

  /// Combination name, also used as the `模拟-<label>` account name.
  final String label;
  final AccountType type;
  final String currencyCode;
  final int? creditLimitMinor;
  final int? statementDay;

  /// Subtitle of the selection row: type and currency of this combination.
  String get detailLabel => '${type.label} · $currencyCode';

  /// Name of an account this combination creates.
  String get accountName => '模拟-$label';
}

/// The four kinds of time range the mock data page offers.
enum MockTimeRange {
  last30Days('近 30 天'),
  last90Days('近 90 天'),
  lastYear('近 1 年'),
  custom('自定义');

  const MockTimeRange(this.label);

  final String label;
}

/// Bounds, weights and defaults of the mock data generator.
abstract final class MockDataLimits {
  /// Smallest accepted number of generated transactions.
  static const int minCount = 1;

  /// Largest accepted number of generated transactions.
  static const int maxCount = 2000;

  /// Count the page starts with.
  static const int defaultCount = 100;

  /// Relative share of every kind before unselected kinds are folded back.
  static const Map<TransactionKind, int> baseWeights = <TransactionKind, int>{
    TransactionKind.expense: 6,
    TransactionKind.income: 2,
    TransactionKind.transfer: 1,
    TransactionKind.adjustment: 1,
  };

  /// Kinds checked by default; adjustments stay opt in.
  static const Set<TransactionKind> defaultKinds = <TransactionKind>{
    TransactionKind.expense,
    TransactionKind.income,
    TransactionKind.transfer,
  };

  /// Account combinations checked by default.
  static const Set<MockAccountChoice> defaultAccounts = <MockAccountChoice>{
    MockAccountChoice.cashCny,
    MockAccountChoice.checkingCny,
    MockAccountChoice.creditCardCny,
  };

  /// Name of the group that collects accounts created by one generation.
  static const String accountGroupName = '模拟账户';
}

/// Parameters of one mock data generation.
///
/// The model is a pure input snapshot: it validates itself without touching the
/// ledger, so the same rules guard the page and the orchestration use case.
class MockDataConfig {
  MockDataConfig({
    required this.count,
    required this.range,
    this.customStart,
    this.customEnd,
    required Set<MockAccountChoice> accounts,
    required Set<TransactionKind> kinds,
    required this.createAccountGroup,
  }) : accounts = Set<MockAccountChoice>.unmodifiable(accounts),
       kinds = Set<TransactionKind>.unmodifiable(kinds);

  /// Defaults of the page: 100 entries over the last 30 days into the three
  /// CNY combinations and the three category carrying kinds.
  factory MockDataConfig.initial() => MockDataConfig(
    count: MockDataLimits.defaultCount,
    range: MockTimeRange.last30Days,
    accounts: MockDataLimits.defaultAccounts,
    kinds: MockDataLimits.defaultKinds,
    createAccountGroup: true,
  );

  final int count;
  final MockTimeRange range;

  /// First day of a custom range, calendar components only.
  final DateTime? customStart;

  /// Last day of a custom range, calendar components only.
  final DateTime? customEnd;

  final Set<MockAccountChoice> accounts;
  final Set<TransactionKind> kinds;

  /// Whether accounts created by this generation join the mock account group.
  final bool createAccountGroup;

  bool get isCustomRange => range == MockTimeRange.custom;

  /// Accepted range of local dates, both ends inclusive.
  ///
  /// [today] is the current local date of the ledger zone. The custom ends are
  /// normalised to calendar days so a partially filled input still yields whole
  /// days.
  ({DateTime start, DateTime end}) resolveDateRange(DateTime today) {
    final end = _dayOnly(today);
    switch (range) {
      case MockTimeRange.last30Days:
        return (start: _addDays(end, -29), end: end);
      case MockTimeRange.last90Days:
        return (start: _addDays(end, -89), end: end);
      case MockTimeRange.lastYear:
        return (start: _addDays(end, -364), end: end);
      case MockTimeRange.custom:
        final start = customStart ?? end;
        final chosenEnd = customEnd ?? end;
        return (
          start: _dayOnly(start),
          end: chosenEnd.isBefore(start)
              ? _dayOnly(start)
              : _dayOnly(chosenEnd),
        );
    }
  }

  /// Field errors a page can show directly; empty when the input is usable.
  Map<String, String> validationErrors() {
    final errors = <String, String>{};
    if (count < MockDataLimits.minCount || count > MockDataLimits.maxCount) {
      errors['count'] =
          '笔数需在 ${MockDataLimits.minCount} 至 ${MockDataLimits.maxCount} 之间';
    }
    if (isCustomRange) {
      if (customStart == null) {
        errors['startDate'] = '请选择起始日';
      }
      if (customEnd == null) {
        errors['endDate'] = '请选择结束日';
      }
      if (customStart != null &&
          customEnd != null &&
          customStart!.isAfter(customEnd!)) {
        errors['startDate'] = '起始日不得晚于结束日';
        errors['endDate'] = '结束日不得早于起始日';
      }
    }
    if (accounts.isEmpty) {
      errors['accounts'] = '请至少勾选一个账户';
    }
    if (kinds.isEmpty) {
      errors['kinds'] = '请至少勾选一种流水类型';
    } else if (kinds.contains(TransactionKind.transfer) &&
        accounts.length < 2) {
      errors['kinds'] = '转账需要至少两个账户';
    }
    return errors;
  }

  /// Throws the first located validation error.
  void requireValid() {
    final errors = validationErrors();
    if (errors.isEmpty) {
      return;
    }
    throw LedgerFailure.validation(errors.values.first, fieldErrors: errors);
  }

  MockDataConfig copyWith({
    int? count,
    MockTimeRange? range,
    DateTime? customStart,
    DateTime? customEnd,
    Set<MockAccountChoice>? accounts,
    Set<TransactionKind>? kinds,
    bool? createAccountGroup,
    bool clearCustomStart = false,
    bool clearCustomEnd = false,
  }) {
    return MockDataConfig(
      count: count ?? this.count,
      range: range ?? this.range,
      customStart: clearCustomStart ? null : (customStart ?? this.customStart),
      customEnd: clearCustomEnd ? null : (customEnd ?? this.customEnd),
      accounts: accounts ?? this.accounts,
      kinds: kinds ?? this.kinds,
      createAccountGroup: createAccountGroup ?? this.createAccountGroup,
    );
  }

  /// Strict `YYYY-MM-DD` parsing that refuses normalised dates such as
  /// `2026-02-30`.
  static DateTime? tryParseDate(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
    if (match == null) {
      return null;
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (year < 1 || year > 9999) {
      return null;
    }
    final parsed = DateTime.utc(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  /// Fixed width `YYYY-MM-DD` of calendar [value].
  static String formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  static DateTime _dayOnly(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  static DateTime _addDays(DateTime value, int days) =>
      DateTime.utc(value.year, value.month, value.day + days);
}
