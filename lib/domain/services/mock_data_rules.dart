import 'dart:math';

import '../models/currency.dart';
import '../models/ledger_failure.dart';
import '../models/ledger_time.dart';
import '../models/mock_data_config.dart';
import '../models/transaction_kind.dart';
import '../money/money.dart';
import '../time/ledger_time_service.dart';

/// An account the generator may write into, resolved by the prepare stage.
class MockPreparedAccount {
  const MockPreparedAccount({
    required this.choice,
    required this.accountId,
    required this.currency,
  });

  final MockAccountChoice choice;
  final int accountId;

  /// Currency snapshot of the account, taken when it was reused or created.
  final Currency currency;
}

/// One generated transaction before it becomes a batch pending item.
///
/// The draft carries resolved identities, currencies and the recorded instant,
/// so the batch adapter only has to copy fields.
class MockTransactionDraft {
  const MockTransactionDraft({
    required this.kind,
    required this.sourceAccountId,
    required this.sourceCurrency,
    required this.destinationAccountId,
    required this.destinationCurrency,
    required this.categoryId,
    required this.amountMinor,
    required this.destinationAmountMinor,
    required this.targetBalanceMinor,
    required this.occurredAt,
    required this.note,
  });

  final TransactionKind kind;
  final int sourceAccountId;
  final Currency sourceCurrency;
  final int? destinationAccountId;
  final Currency? destinationCurrency;
  final int? categoryId;

  /// Positive amount of income, expense and transfer; zero for an adjustment,
  /// whose stored difference is planned from the target balance.
  final int amountMinor;

  /// Amount received by the destination side of a cross currency transfer.
  final int? destinationAmountMinor;

  /// Target balance of an adjustment.
  final BigInt? targetBalanceMinor;

  final LedgerTime occurredAt;
  final String note;
}

/// Pure generation rules of the mock data page.
///
/// Nothing here touches the database or Flutter: parameters plus the prepared
/// accounts and categories in, drafts out. The orchestration use case prepares
/// both, then hands the drafts to the batch insert path.
class MockDataRules {
  const MockDataRules();

  /// Reference rates expressed as CNY major units per one major unit of the
  /// currency, as an exact fraction.
  ///
  /// The ledger never converts currencies; this fixed table only keeps both
  /// sides of a generated cross currency transfer plausible.
  static const Map<String, (int, int)> _cnyPerUnit = <String, (int, int)>{
    'CNY': (1, 1),
    'USD': (72, 10),
  };

  /// Major unit bands of one transaction amount per kind.
  static const Map<TransactionKind, (int, int)> _amountBands =
      <TransactionKind, (int, int)>{
        TransactionKind.expense: (5, 300),
        TransactionKind.income: (100, 20000),
        TransactionKind.transfer: (20, 2000),
      };

  /// Target balance band of an adjustment, in major units.
  static const (int, int) _targetBalanceBand = (-5000, 50000);

  /// Notes that read like manually recorded entries.
  static const Map<TransactionKind, List<String>> _notePools =
      <TransactionKind, List<String>>{
        TransactionKind.expense: <String>[
          '早餐',
          '午餐',
          '晚餐',
          '超市',
          '交通',
          '咖啡',
          '日用',
        ],
        TransactionKind.income: <String>['工资', '奖金', '利息', '报销'],
        TransactionKind.transfer: <String>['转账', '还款', '账户间划转'],
        TransactionKind.adjustment: <String>[''],
      };

  /// Splits [total] over [selected] by the base weights.
  ///
  /// Unselected kinds leave the pool entirely and their weight is distributed
  /// over the rest, so the shares always add up to exactly [total] instead of
  /// silently losing the share of a skipped kind. The largest remainder decides
  /// the rounding, keeping the result deterministic for one input.
  Map<TransactionKind, int> allocateCounts(
    int total,
    Set<TransactionKind> selected,
  ) {
    final kinds = <TransactionKind>[
      for (final kind in TransactionKind.values)
        if (selected.contains(kind)) kind,
    ];
    if (kinds.isEmpty || total <= 0) {
      return <TransactionKind, int>{for (final kind in kinds) kind: 0};
    }
    final weights = <int>[
      for (final kind in kinds) MockDataLimits.baseWeights[kind] ?? 1,
    ];
    final weightSum = weights.reduce((int a, int b) => a + b);
    final counts = <TransactionKind, int>{};
    final remainders = <int>[];
    var assigned = 0;
    for (var index = 0; index < kinds.length; index++) {
      final exact = total * weights[index];
      final share = exact ~/ weightSum;
      counts[kinds[index]] = share;
      remainders.add(exact % weightSum);
      assigned += share;
    }
    var leftover = total - assigned;
    // A kind that rounded to zero gets one entry first, so a selected kind is
    // never silently absent while entries are still unassigned. The smallest
    // weight goes first to keep the higher weighted kinds proportional.
    final emptyKinds = <int>[
      for (var index = 0; index < kinds.length; index++)
        if (counts[kinds[index]] == 0) index,
    ]..sort((int a, int b) => weights[a].compareTo(weights[b]));
    for (final index in emptyKinds) {
      if (leftover == 0) {
        break;
      }
      final kind = kinds[index];
      counts[kind] = counts[kind]! + 1;
      leftover--;
    }
    final order =
        <int>[for (var index = 0; index < kinds.length; index++) index]
          ..sort((int a, int b) {
            final byRemainder = remainders[b].compareTo(remainders[a]);
            return byRemainder != 0 ? byRemainder : a.compareTo(b);
          });
    var cursor = 0;
    while (leftover > 0) {
      final kind = kinds[order[cursor % order.length]];
      counts[kind] = counts[kind]! + 1;
      leftover--;
      cursor++;
    }
    return counts;
  }

  /// Expands [config] into ready to commit drafts.
  ///
  /// [accounts] must hold one entry per selected combination and [categoryIds]
  /// one non empty list per selected kind that needs a category. [today] is the
  /// current local date of [timezoneId]; every instant lands on a whole local
  /// day of the configured range, so the list groups by several natural days.
  List<MockTransactionDraft> generate({
    required MockDataConfig config,
    required Map<MockAccountChoice, MockPreparedAccount> accounts,
    required Map<TransactionKind, List<int>> categoryIds,
    required DateTime today,
    required String timezoneId,
    required LedgerTimeService timeService,
    required Random random,
  }) {
    final choices = <MockAccountChoice>[
      for (final choice in MockAccountChoice.values)
        if (config.accounts.contains(choice)) choice,
    ];
    if (choices.isEmpty) {
      throw LedgerFailure.validation('请至少勾选一个账户');
    }
    for (final choice in choices) {
      if (!accounts.containsKey(choice)) {
        throw LedgerFailure.validation('模拟数据缺少账户，请重新选择后生成');
      }
    }
    final counts = allocateCounts(config.count, config.kinds);
    final range = config.resolveDateRange(today);
    final spanDays = range.end.difference(range.start).inDays + 1;
    final drafts = <MockTransactionDraft>[];
    for (final kind in TransactionKind.values) {
      final count = counts[kind] ?? 0;
      for (var index = 0; index < count; index++) {
        final draft = _draftFor(
          kind: kind,
          choices: choices,
          accounts: accounts,
          categoryIds: categoryIds,
          spanDays: spanDays,
          start: range.start,
          timezoneId: timezoneId,
          timeService: timeService,
          random: random,
        );
        drafts.add(draft);
      }
    }
    // Chronological order gives the batch a realistic merge order and lets the
    // stable item key follow the generated sequence.
    drafts.sort(
      (MockTransactionDraft a, MockTransactionDraft b) =>
          a.occurredAt.occurredAtMs.compareTo(b.occurredAt.occurredAtMs),
    );
    return drafts;
  }

  /// Converts [minor] of [source] into [destination] at the fixed table rate.
  ///
  /// Unknown currencies fall back to a one to one major unit rate, which only
  /// differs by the precision of the two currencies.
  int convertMinorAmount({
    required int minor,
    required Currency source,
    required Currency destination,
  }) {
    final sourceRate = _cnyPerUnit[source.code] ?? (1, 1);
    final destinationRate = _cnyPerUnit[destination.code] ?? (1, 1);
    final numerator =
        BigInt.from(minor) *
        _pow10(destination.minorDigits) *
        BigInt.from(sourceRate.$1) *
        BigInt.from(destinationRate.$2);
    final denominator =
        _pow10(source.minorDigits) *
        BigInt.from(sourceRate.$2) *
        BigInt.from(destinationRate.$1);
    final converted = (numerator + denominator ~/ BigInt.two) ~/ denominator;
    if (converted > BigInt.from(kMaxMinorAmount)) {
      return kMaxMinorAmount;
    }
    if (converted < BigInt.one) {
      return 1;
    }
    return converted.toInt();
  }

  MockTransactionDraft _draftFor({
    required TransactionKind kind,
    required List<MockAccountChoice> choices,
    required Map<MockAccountChoice, MockPreparedAccount> accounts,
    required Map<TransactionKind, List<int>> categoryIds,
    required int spanDays,
    required DateTime start,
    required String timezoneId,
    required LedgerTimeService timeService,
    required Random random,
  }) {
    final sourceChoice = choices[random.nextInt(choices.length)];
    final source = accounts[sourceChoice]!;
    final occurredAt = _randomInstant(
      spanDays: spanDays,
      start: start,
      timezoneId: timezoneId,
      timeService: timeService,
      random: random,
    );
    switch (kind) {
      case TransactionKind.expense:
      case TransactionKind.income:
        return MockTransactionDraft(
          kind: kind,
          sourceAccountId: source.accountId,
          sourceCurrency: source.currency,
          destinationAccountId: null,
          destinationCurrency: null,
          categoryId: _categoryFor(kind, categoryIds, random),
          amountMinor: _randomAmountMinor(kind, source.currency, random),
          destinationAmountMinor: null,
          targetBalanceMinor: null,
          occurredAt: occurredAt,
          note: _noteFor(kind, random),
        );
      case TransactionKind.transfer:
        final destinationChoice = _otherChoice(choices, sourceChoice, random);
        if (destinationChoice == null) {
          throw LedgerFailure.validation('转账需要至少两个账户');
        }
        final destination = accounts[destinationChoice]!;
        final amount = _randomAmountMinor(kind, source.currency, random);
        return MockTransactionDraft(
          kind: kind,
          sourceAccountId: source.accountId,
          sourceCurrency: source.currency,
          destinationAccountId: destination.accountId,
          destinationCurrency: destination.currency,
          categoryId: _categoryFor(kind, categoryIds, random),
          amountMinor: amount,
          destinationAmountMinor:
              destination.currency.code == source.currency.code
              ? amount
              : convertMinorAmount(
                  minor: amount,
                  source: source.currency,
                  destination: destination.currency,
                ),
          targetBalanceMinor: null,
          occurredAt: occurredAt,
          note: _noteFor(kind, random),
        );
      case TransactionKind.adjustment:
        return MockTransactionDraft(
          kind: kind,
          sourceAccountId: source.accountId,
          sourceCurrency: source.currency,
          destinationAccountId: null,
          destinationCurrency: null,
          categoryId: null,
          amountMinor: 0,
          destinationAmountMinor: null,
          targetBalanceMinor: _randomTargetBalance(source.currency, random),
          occurredAt: occurredAt,
          note: '',
        );
    }
  }

  int _categoryFor(
    TransactionKind kind,
    Map<TransactionKind, List<int>> categoryIds,
    Random random,
  ) {
    final ids = categoryIds[kind];
    if (ids == null || ids.isEmpty) {
      throw LedgerFailure.validation('模拟数据缺少可用分类，请重试');
    }
    return ids[random.nextInt(ids.length)];
  }

  MockAccountChoice? _otherChoice(
    List<MockAccountChoice> choices,
    MockAccountChoice source,
    Random random,
  ) {
    final others = <MockAccountChoice>[
      for (final choice in choices)
        if (choice != source) choice,
    ];
    if (others.isEmpty) {
      return null;
    }
    return others[random.nextInt(others.length)];
  }

  LedgerTime _randomInstant({
    required int spanDays,
    required DateTime start,
    required String timezoneId,
    required LedgerTimeService timeService,
    required Random random,
  }) {
    final day = DateTime.utc(
      start.year,
      start.month,
      start.day + random.nextInt(spanDays),
    );
    // A waking hour never falls inside a daylight saving gap, so the recorded
    // local date stays the sampled day.
    final hour = 8 + random.nextInt(14);
    final minute = random.nextInt(60);
    return timeService.resolveLocal(
      wall: DateTime.utc(day.year, day.month, day.day, hour, minute),
      timezoneId: timezoneId,
    );
  }

  int _randomAmountMinor(
    TransactionKind kind,
    Currency currency,
    Random random,
  ) {
    final band = _amountBands[kind] ?? const (1, 100);
    final major = band.$1 + random.nextInt(band.$2 - band.$1 + 1);
    final factor = _pow10(currency.minorDigits);
    final fraction = currency.minorDigits == 0
        ? BigInt.zero
        : BigInt.from(random.nextInt(factor.toInt()));
    final amount = BigInt.from(major) * factor + fraction;
    if (amount > BigInt.from(kMaxMinorAmount)) {
      return kMaxMinorAmount;
    }
    if (amount < BigInt.one) {
      return 1;
    }
    return amount.toInt();
  }

  BigInt _randomTargetBalance(Currency currency, Random random) {
    final major =
        _targetBalanceBand.$1 +
        random.nextInt(_targetBalanceBand.$2 - _targetBalanceBand.$1 + 1);
    return BigInt.from(major) * _pow10(currency.minorDigits);
  }

  String _noteFor(TransactionKind kind, Random random) {
    final pool = _notePools[kind] ?? const <String>[''];
    return pool[random.nextInt(pool.length)];
  }

  static BigInt _pow10(int exponent) => BigInt.from(10).pow(exponent);
}
