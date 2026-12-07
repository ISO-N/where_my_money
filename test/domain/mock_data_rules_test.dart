import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/models/mock_data_config.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/services/mock_data_rules.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

import '../support/test_ledger.dart';

const Currency cny = Currency(
  code: 'CNY',
  minorDigits: 2,
  name: '人民币',
  symbol: '¥',
);
const Currency usd = Currency(
  code: 'USD',
  minorDigits: 2,
  name: '美元',
  symbol: r'$',
);

/// Local date the generation treats as today.
final DateTime today = DateTime.utc(2026, 12, 4);

MockDataConfig configFor({
  int count = 100,
  MockTimeRange range = MockTimeRange.last90Days,
  DateTime? customStart,
  DateTime? customEnd,
  Set<MockAccountChoice>? accounts,
  Set<TransactionKind>? kinds,
}) {
  return MockDataConfig(
    count: count,
    range: range,
    customStart: customStart,
    customEnd: customEnd,
    accounts:
        accounts ??
        <MockAccountChoice>{
          MockAccountChoice.cashCny,
          MockAccountChoice.checkingCny,
          MockAccountChoice.savingsUsd,
        },
    kinds:
        kinds ??
        <TransactionKind>{
          TransactionKind.expense,
          TransactionKind.income,
          TransactionKind.transfer,
        },
    createAccountGroup: false,
  );
}

Map<MockAccountChoice, MockPreparedAccount> preparedFor(MockDataConfig config) {
  final prepared = <MockAccountChoice, MockPreparedAccount>{};
  var nextId = 1;
  for (final choice in MockAccountChoice.values) {
    if (!config.accounts.contains(choice)) {
      continue;
    }
    prepared[choice] = MockPreparedAccount(
      choice: choice,
      accountId: nextId++,
      currency: choice.currencyCode == 'USD' ? usd : cny,
    );
  }
  return prepared;
}

const Map<TransactionKind, List<int>> categoryIds =
    <TransactionKind, List<int>>{
      TransactionKind.expense: <int>[11, 12, 13],
      TransactionKind.income: <int>[21],
      TransactionKind.transfer: <int>[31],
    };

void main() {
  setUpAll(ensureTimeZonesInitialized);

  const rules = MockDataRules();
  final timeService = LedgerTimeService(
    timeSource: FixedTimeSource(
      nowUtc: DateTime.utc(2026, 12, 4, 10, 30),
      deviceZoneId: 'Asia/Shanghai',
    ),
  );

  List<MockTransactionDraft> generate(
    MockDataConfig config, {
    int seed = 7,
    Map<TransactionKind, List<int>>? categories,
  }) {
    return rules.generate(
      config: config,
      accounts: preparedFor(config),
      categoryIds: categories ?? categoryIds,
      today: today,
      timezoneId: 'Asia/Shanghai',
      timeService: timeService,
      random: Random(seed),
    );
  }

  group('allocateCounts', () {
    test('folds the weight of unselected kinds back into the total', () {
      final counts = rules.allocateCounts(100, <TransactionKind>{
        TransactionKind.expense,
        TransactionKind.income,
        TransactionKind.transfer,
      });

      expect(counts.values.reduce((int a, int b) => a + b), 100);
      expect(counts.containsKey(TransactionKind.adjustment), isFalse);
      expect(
        counts[TransactionKind.expense],
        greaterThan(counts[TransactionKind.income]!),
      );
      expect(
        counts[TransactionKind.income],
        greaterThan(counts[TransactionKind.transfer]!),
      );
    });

    test('conserves the total for every selection and size', () {
      final selections = <Set<TransactionKind>>[
        <TransactionKind>{TransactionKind.expense},
        <TransactionKind>{TransactionKind.adjustment},
        <TransactionKind>{TransactionKind.income, TransactionKind.transfer},
        <TransactionKind>{
          TransactionKind.expense,
          TransactionKind.income,
          TransactionKind.transfer,
          TransactionKind.adjustment,
        },
      ];
      for (final selection in selections) {
        for (final total in <int>[1, 3, 7, 99, 100, 2000]) {
          final counts = rules.allocateCounts(total, selection);
          expect(
            counts.values.reduce((int a, int b) => a + b),
            total,
            reason: 'selection $selection at $total',
          );
          expect(counts.keys.toSet(), selection);
        }
      }
    });

    test('keeps every selected kind present when the total allows it', () {
      final counts = rules.allocateCounts(8, <TransactionKind>{
        TransactionKind.expense,
        TransactionKind.income,
        TransactionKind.transfer,
        TransactionKind.adjustment,
      });

      expect(counts.values.reduce((int a, int b) => a + b), 8);
      for (final kind in TransactionKind.values) {
        expect(counts[kind], greaterThanOrEqualTo(1), reason: '$kind');
      }
      expect(counts[TransactionKind.expense], greaterThanOrEqualTo(4));
    });
  });

  group('generate', () {
    test('produces exactly the configured number of drafts', () {
      final drafts = generate(configFor(count: 120));

      expect(drafts, hasLength(120));
    });

    test('keeps every amount inside its currency precision and the limit', () {
      final drafts = generate(configFor(count: 300));

      expect(drafts, isNotEmpty);
      for (final draft in drafts) {
        if (draft.kind == TransactionKind.adjustment) {
          expect(draft.amountMinor, 0);
          expect(draft.targetBalanceMinor, isNotNull);
          continue;
        }
        expect(draft.amountMinor, greaterThan(0));
        expect(draft.amountMinor, lessThanOrEqualTo(kMaxMinorAmount));
        final formatted = Money.format(
          BigInt.from(draft.amountMinor),
          draft.sourceCurrency,
        );
        final fraction = formatted.contains('.')
            ? formatted.split('.').last.length
            : 0;
        expect(fraction, lessThanOrEqualTo(draft.sourceCurrency.minorDigits));
      }
    });

    test('uses the amount band of each kind', () {
      final drafts = generate(configFor(count: 200));

      for (final draft in drafts) {
        final major = draft.amountMinor ~/ 100;
        switch (draft.kind) {
          case TransactionKind.expense:
            expect(major, inInclusiveRange(5, 300));
          case TransactionKind.income:
            expect(major, inInclusiveRange(100, 20000));
          case TransactionKind.transfer:
            expect(major, inInclusiveRange(20, 2000));
          case TransactionKind.adjustment:
            break;
        }
      }
    });

    test('places every instant on a day of the selected range', () {
      final drafts = generate(configFor(count: 200));

      for (final draft in drafts) {
        expect(
          draft.occurredAt.localDate.compareTo('2026-09-06'),
          greaterThanOrEqualTo(0),
        );
        expect(
          draft.occurredAt.localDate.compareTo('2026-12-04'),
          lessThanOrEqualTo(0),
        );
        expect(draft.occurredAt.timezoneId, 'Asia/Shanghai');
      }
      // 90 days of entries group under several natural days.
      expect(<String>{
        for (final draft in drafts) draft.occurredAt.localDate,
      }, hasLength(greaterThan(1)));
    });

    test('keeps a custom range inclusive on both ends', () {
      final drafts = generate(
        configFor(
          count: 60,
          range: MockTimeRange.custom,
          customStart: DateTime.utc(2026, 11, 1),
          customEnd: DateTime.utc(2026, 11, 3),
        ),
      );

      for (final draft in drafts) {
        expect(
          draft.occurredAt.localDate.compareTo('2026-11-01'),
          greaterThanOrEqualTo(0),
        );
        expect(
          draft.occurredAt.localDate.compareTo('2026-11-03'),
          lessThanOrEqualTo(0),
        );
      }
    });

    test('converts both sides of a cross currency transfer plausibly', () {
      final config = configFor(
        count: 40,
        kinds: <TransactionKind>{TransactionKind.transfer},
        accounts: <MockAccountChoice>{
          MockAccountChoice.cashUsd,
          MockAccountChoice.checkingCny,
        },
      );
      final drafts = generate(config);

      expect(drafts, isNotEmpty);
      for (final draft in drafts) {
        final destinationAmount = draft.destinationAmountMinor!;
        expect(draft.destinationAccountId, isNot(draft.sourceAccountId));
        expect(
          draft.destinationCurrency!.code,
          isNot(draft.sourceCurrency.code),
        );
        final expected = draft.sourceCurrency.code == 'USD'
            ? draft.amountMinor * 7.2
            : draft.amountMinor / 7.2;
        expect(
          (destinationAmount - expected).abs(),
          lessThanOrEqualTo(draft.amountMinor * 0.01 + 1),
        );
        expect(destinationAmount, greaterThan(0));
      }
    });

    test(
      'gives each category bearing kind one of its available categories',
      () {
        final drafts = generate(configFor(count: 150));

        for (final draft in drafts) {
          if (draft.kind.requiresCategory) {
            expect(categoryIds[draft.kind], contains(draft.categoryId));
          } else {
            expect(draft.categoryId, isNull);
            expect(draft.destinationAccountId, isNull);
          }
        }
      },
    );

    test('orders drafts chronologically', () {
      final drafts = generate(configFor(count: 120));

      for (var index = 1; index < drafts.length; index++) {
        expect(
          drafts[index].occurredAt.occurredAtMs,
          greaterThanOrEqualTo(drafts[index - 1].occurredAt.occurredAtMs),
        );
      }
    });

    test('refuses to generate without an available category', () {
      final config = configFor(count: 10);

      expect(
        () =>
            generate(config, categories: const <TransactionKind, List<int>>{}),
        throwsA(
          isA<Exception>().having(
            (Object error) => error.toString(),
            'message',
            contains('模拟数据缺少可用分类'),
          ),
        ),
      );
    });
  });

  group('convertMinorAmount', () {
    test('converts a cross currency amount at the fixed rate', () {
      expect(
        rules.convertMinorAmount(minor: 10000, source: usd, destination: cny),
        72000,
      );
      expect(
        rules.convertMinorAmount(minor: 720, source: cny, destination: usd),
        100,
      );
    });

    test('keeps a converted amount storable and positive', () {
      expect(
        rules.convertMinorAmount(
          minor: kMaxMinorAmount,
          source: cny,
          destination: usd,
        ),
        lessThanOrEqualTo(kMaxMinorAmount),
      );
      expect(
        rules.convertMinorAmount(minor: 1, source: cny, destination: usd),
        greaterThanOrEqualTo(1),
      );
    });
  });

  group('config validation', () {
    test('accepts the default parameters', () {
      expect(MockDataConfig.initial().validationErrors(), isEmpty);
    });

    test('rejects a count outside the allowed range', () {
      expect(
        MockDataConfig.initial().copyWith(count: 0).validationErrors(),
        containsPair('count', '笔数需在 1 至 2000 之间'),
      );
      expect(
        MockDataConfig.initial().copyWith(count: 2001).validationErrors(),
        containsPair('count', '笔数需在 1 至 2000 之间'),
      );
      expect(
        MockDataConfig.initial()
            .copyWith(count: MockDataLimits.maxCount)
            .validationErrors(),
        isEmpty,
      );
    });

    test('rejects a custom range that starts after it ends', () {
      final config = MockDataConfig.initial().copyWith(
        range: MockTimeRange.custom,
        customStart: DateTime.utc(2026, 12, 5),
        customEnd: DateTime.utc(2026, 12, 1),
      );

      expect(
        config.validationErrors(),
        containsPair('startDate', '起始日不得晚于结束日'),
      );
    });

    test('requires both custom ends', () {
      final config = MockDataConfig.initial().copyWith(
        range: MockTimeRange.custom,
      );

      expect(config.validationErrors(), containsPair('startDate', '请选择起始日'));
      expect(config.validationErrors(), containsPair('endDate', '请选择结束日'));
    });

    test(
      'requires one account and one kind, and two accounts for transfer',
      () {
        expect(
          MockDataConfig.initial()
              .copyWith(accounts: const <MockAccountChoice>{})
              .validationErrors(),
          containsPair('accounts', '请至少勾选一个账户'),
        );
        expect(
          MockDataConfig.initial()
              .copyWith(kinds: const <TransactionKind>{})
              .validationErrors(),
          containsPair('kinds', '请至少勾选一种流水类型'),
        );
        expect(
          MockDataConfig.initial()
              .copyWith(
                accounts: const <MockAccountChoice>{MockAccountChoice.cashCny},
              )
              .validationErrors(),
          containsPair('kinds', '转账需要至少两个账户'),
        );
      },
    );
  });

  group('date parsing', () {
    test('refuses a normalised calendar date', () {
      expect(MockDataConfig.tryParseDate('2026-02-30'), isNull);
      expect(MockDataConfig.tryParseDate('2026-2-1'), isNull);
      expect(
        MockDataConfig.tryParseDate('2026-02-28'),
        DateTime.utc(2026, 2, 28),
      );
      expect(MockDataConfig.formatDate(DateTime.utc(2026, 2, 8)), '2026-02-08');
    });

    test('resolves the preset ranges to whole days ending today', () {
      final range = MockDataConfig.initial().resolveDateRange(today);

      expect(range.end, DateTime.utc(2026, 12, 4));
      expect(range.start, DateTime.utc(2026, 11, 5));
      expect(
        MockDataConfig.initial()
            .copyWith(range: MockTimeRange.lastYear)
            .resolveDateRange(today)
            .start,
        DateTime.utc(2025, 12, 5),
      );
    });
  });
}
