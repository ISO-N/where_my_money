import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/features/rates/rates_view_model.dart';

class _Tables extends ExchangeRateTableService {
  int attempts = 0;
  Future<RateTable> Function(RateProvider)? respond;
  @override
  Future<RateTable> fetch(RateProvider provider) {
    attempts++;
    return respond?.call(provider) ?? Future.value(table(provider));
  }
}

RateTable table(RateProvider provider, {String? day}) => RateTable(
  provider: provider,
  base: 'EUR',
  quotes: [
    for (final (code, rate) in [('USD', '1.2'), ('CNY', '8.4'), ('JPY', '180')])
      Quote(
        'EUR',
        code,
        day ?? dayKey(DateTime.now()),
        rate,
        manual: false,
        providerId: provider.id,
      ),
  ],
);

Entry foreignReceipt(String account, Quote quote) => Entry(
  id: 'foreign',
  type: CategoryType.expense,
  time: DateTime.parse(quote.day),
  code: 'USD',
  total: 300,
  fx: {'CNY': quote},
  movements: [Movement(account, -300, 300)],
  items: [const Item('测试消费', 300, 1000, Ledger.daily, Category.home)],
);

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late MoneyRepository repository;
  late _Tables rates;
  Future<MoneyRepository> open() => MoneyRepository.open(
    factory: databaseFactoryFfi,
    path: '${directory.path}/journal.db',
    tableRates: rates,
  );
  Future<void> reopen() async {
    await repository.close();
    repository = await open();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm-rates-test-');
    rates = _Tables();
    repository = await open();
  });
  tearDown(() async {
    await repository.close();
    await directory.delete(recursive: true);
  });

  test('inverse and cross conversion preserve exact ratios and currency precisions', () {
    final quotes = [
      const Quote('EUR', 'USD', '2025-01-01', '1.2', manual: false),
      const Quote('EUR', 'CNY', '2025-01-01', '8.4', manual: false),
      const Quote('EUR', 'JPY', '2025-01-01', '180', manual: false),
    ];
    final usd = findQuote(quotes, 'USD', 'CNY', '2025-01-01')!;
    expect(usd.convert(100), 700);
    expect(usd.convert(-100), -700);
    expect(usd.convertLines([1, 1, 1]), [7, 7, 7]);
    expect(findQuote(quotes, 'JPY', 'CNY', '2025-01-01')!.convert(150), 700);
    final third = Quote.ratio(
      'USD',
      'CNY',
      '2025-01-01',
      RateRatio(BigInt.one, BigInt.from(3)),
    );
    expect(third.convert(3), 1);
    expect(third.convertLines([1, 1, 1]), [1, 0, 0]);
    expect(findQuote(quotes, 'CNY', 'USD', '2025-01-01')!.convert(700), 100);
  });

  test(
    'manual precedence is dated and cross rates keep the oldest component day',
    () {
      const quotes = [
        Quote('USD', 'CNY', '2025-01-01', '7.2'),
        Quote('USD', 'CNY', '2025-01-01', '7.3', manual: false),
        Quote('USD', 'CNY', '2025-01-03', '7.4', manual: false),
        Quote('EUR', 'USD', '2025-01-02', '1.2', manual: false),
      ];
      expect(findQuote(quotes, 'USD', 'CNY', '2025-01-01')!.rate, '7.2');
      expect(findQuote(quotes, 'USD', 'CNY', '2025-01-03')!.rate, '7.4');
      expect(findQuote(quotes, 'EUR', 'CNY', '2025-01-03')!.day, '2025-01-02');
      expect(findQuote(quotes, 'EUR', 'CNY', '2024-12-31'), isNull);
    },
  );

  test(
    'custom two-amount rates rebase, scale, delete and survive a restart',
    () async {
      await repository.setRateSettings(
        const RateSettings(provider: RateProvider.custom),
      );
      await repository.saveCustomRate('USD', '7.2', '1', expectedBase: 'CNY');
      await repository.saveCustomRate('JPY', '7.2', '150', expectedBase: 'CNY');
      expect(repository.data.quote('USD')!.convert(100), 720);
      await repository.changeBase('USD');
      expect(repository.data.quote('JPY')!.convert(150), 100);
      await repository.saveCustomRate('USD', '1', '2', expectedBase: 'USD');
      expect(repository.data.quote('JPY')!.convert(150), 200);
      await reopen();
      expect(repository.data.rateSettings.provider, RateProvider.custom);
      expect(repository.data.base, 'USD');
      expect(repository.data.quote('JPY')!.convert(150), 200);
      await expectLater(
        repository.deleteCustomCurrency('USD'),
        throwsFormatException,
      );
      await repository.deleteCustomCurrency('JPY');
      expect(repository.data.quote('JPY'), isNull);
      expect(repository.data.quote('CNY'), isNotNull);
    },
  );

  test(
    'cache clearing and manual deletion keep original transaction FX intact',
    () async {
      final account = await repository.addAccount(
        const Account('外币测试卡', 'ebk:8', 10000, code: 'USD'),
      );
      final quote = Quote.ratio(
        'USD',
        'CNY',
        '2025-01-01',
        RateRatio(BigInt.from(22), BigInt.from(3)),
        manual: false,
        provider: RateProvider.ecb.id,
      );
      await repository.save(foreignReceipt(account, quote));
      await repository.saveQuotes([
        quote,
        const Quote('USD', 'CNY', '2025-01-01', '7.2'),
      ]);
      await repository.clearRateCache();
      expect(repository.data.quotes.single.manual, isTrue);
      await repository.deleteQuote(repository.data.quotes.single);
      await reopen();
      final saved = repository.data.entries.single.fx['CNY']!;
      expect(saved.provider, RateProvider.ecb.id);
      expect(saved.numerator, '22');
      expect(saved.denominator, '3');
      expect(Report(repository.data.entries, 'CNY').expenses, 2200);
      expect(repository.data.quotes, isEmpty);
    },
  );

  test(
    'session-only cache is usable immediately and absent after reopening',
    () async {
      await repository.setRateSettings(const RateSettings(cacheSeconds: -1));
      await repository.saveQuotes([
        const Quote('GBP', 'CNY', '2025-01-01', '9'),
      ]);
      await repository.refreshRates();
      expect(repository.data.quote('USD')!.convert(100), 700);
      expect(
        (await repository.refreshRates(force: false)).status,
        RateRefreshStatus.cached,
      );
      expect(rates.attempts, 1);
      await reopen();
      expect(repository.data.rateSettings.cacheSeconds, -1);
      expect(repository.data.quote('USD'), isNull);
      expect(repository.data.quote('GBP')!.convert(100), 900);
    },
  );

  test(
    'expired online rates disappear while manual quotes remain available',
    () async {
      final stale = DateTime.now()
          .subtract(const Duration(days: 2))
          .millisecondsSinceEpoch;
      await repository.saveQuotes([
        Quote('USD', 'CNY', '2025-01-01', '7', manual: false, fetched: stale),
        const Quote('GBP', 'CNY', '2025-01-01', '9'),
      ]);
      await repository.setRateSettings(const RateSettings(cacheSeconds: 86400));
      expect(repository.data.quote('USD'), isNull);
      expect(repository.data.quote('GBP')!.convert(100), 900);
      await reopen();
      expect(repository.data.rateSettings.cacheSeconds, 86400);
      expect(repository.data.quotes.single.manual, isTrue);
    },
  );

  test('automatic update can be disabled while explicit refresh and custom mode work', () async {
    await repository.addAccount(
      const Account('外币测试卡', 'ebk:8', 0, code: 'USD'),
    );
    await repository.setRateSettings(
      const RateSettings(provider: RateProvider.ecb, autoUpdate: false),
    );
    expect(await repository.refresh(), 0);
    expect(rates.attempts, 0);
    await repository.refreshRates();
    expect(rates.attempts, 1);
    expect(repository.data.quote('USD')!.convert(100), 700);
    await repository.setRateSettings(
      const RateSettings(provider: RateProvider.custom),
    );
    expect(repository.data.quote('USD'), isNull);
    await repository.refreshRates();
    expect(rates.attempts, 1);
    await repository.saveCustomRate('USD', '7.2', '1', expectedBase: 'CNY');
    expect(repository.data.quote('USD')!.convert(100), 720);
  });

  test('successful refresh is cached by publication day and reports unchanged data', () async {
    final first = await repository.refreshRates(force: false);
    expect(first.status, RateRefreshStatus.updated);
    expect(
      (await repository.refreshRates(force: false)).status,
      RateRefreshStatus.cached,
    );
    expect(rates.attempts, 1);
    expect(
      (await repository.refreshRates()).status,
      RateRefreshStatus.unchanged,
    );
    expect(rates.attempts, 2);
    await reopen();
    await repository.refreshRates(force: false);
    expect(rates.attempts, 2);
  });

  test(
    'switching providers during a request ignores late old-provider results',
    () async {
      final delayed = Completer<RateTable>();
      rates.respond = (provider) => provider == RateProvider.frankfurter
          ? delayed.future
          : Future.value(table(provider));
      final old = repository.refreshRates();
      await repository.setRateSettings(
        const RateSettings(provider: RateProvider.ecb),
      );
      await repository.refreshRates();
      delayed.complete(table(RateProvider.frankfurter));
      expect((await old).status, RateRefreshStatus.superseded);
      expect(
        repository.data.quotes.every((q) => q.provider == RateProvider.ecb.id),
        isTrue,
      );
      expect(repository.data.rateChecks.single.provider, RateProvider.ecb.id);
    },
  );

  test('clearing cache invalidates an in-flight refresh', () async {
    final delayed = Completer<RateTable>();
    rates.respond = (_) => delayed.future;
    final pending = repository.refreshRates();
    await repository.clearRateCache();
    delayed.complete(table(RateProvider.frankfurter));
    expect((await pending).status, RateRefreshStatus.superseded);
    expect(repository.data.quotes, isEmpty);
    expect(repository.data.rateChecks, isEmpty);
  });

  test('a failed refresh retains cached amounts and retry succeeds', () async {
    await repository.refreshRates();
    rates.respond = (_) => Future.error(const SocketException('offline'));
    final model = RatesViewModel(repository);
    addTearDown(model.dispose);
    await model.refresh();
    expect(model.error, contains('暂时无法获取报价'));
    expect(model.converted('USD'), 14);
    rates.respond = null;
    await model.refresh();
    expect(model.error, isNull);
    expect(model.notice, '汇率数据已是最新');
  });

  test(
    'conversion baseline and search do not change the report currency',
    () async {
      await repository.refreshRates();
      final model = RatesViewModel(repository);
      addTearDown(model.dispose);
      model.setAmount('7');
      expect(model.converted('USD'), 100);
      expect(model.setAsBaseline('USD'), isTrue);
      expect(model.amount, '1.00');
      expect(model.base, 'CNY');
      expect(model.converted('JPY'), 150);
      model.setSearch('日元');
      expect(model.currenciesShown, ['JPY']);
      model.setAmount('0');
      expect(model.converted('JPY'), 0);
      model.setAmount('-1');
      expect(model.converted('JPY'), -150);
      model.setAmount('1.001');
      expect(model.amountError, isNotNull);
    },
  );

  test('a latest-only provider cannot supply a future quote for an older transaction', () async {
    await repository.setRateSettings(
      const RateSettings(provider: RateProvider.ecb),
    );
    await expectLater(
      repository.fetchHistoricalQuote('USD', 'CNY', '2025-01-01'),
      throwsFormatException,
    );
    expect(repository.data.quotes, isEmpty);
  });

  test(
    'editing a large two-amount ratio preserves all four decimal places',
    () async {
      await repository.saveCustomRate(
        'USD',
        '999999999.1234',
        '888888888.5678',
        expectedBase: 'CNY',
      );
      final before = repository.data.quote('USD')!.ratio;
      final model = CustomRateViewModel(repository, currency: 'USD');
      addTearDown(model.dispose);
      expect(model.canSave, isTrue);
      await model.save();
      final after = repository.data.quote('USD')!.ratio;
      expect(after.numerator, before.numerator);
      expect(after.denominator, before.denominator);
    },
  );

  test('a legacy quote outside two-amount precision cannot be silently replaced by one-to-one', () async {
    await repository.saveQuotes([
      const Quote('CNY', 'USD', '2025-01-01', '0.123456789012345678'),
    ]);
    final model = CustomRateViewModel(repository, currency: 'USD');
    addTearDown(model.dispose);
    expect(model.initialQuote!.rate, '0.123456789012345678');
    expect(model.canSave, isFalse);
    expect(model.dirty, isFalse);
    await expectLater(model.save(), throwsFormatException);
    expect(repository.data.quotes.single.rate, '0.123456789012345678');
  });

  test(
    'cache policy switches retain session data and persist it when re-enabled',
    () async {
      await repository.refreshRates();
      await repository.setRateSettings(const RateSettings(cacheSeconds: -1));
      expect(repository.data.quote('USD')!.convert(100), 700);
      await repository.setRateSettings(const RateSettings(cacheSeconds: 86400));
      await reopen();
      expect(repository.data.quote('USD')!.convert(100), 700);
    },
  );

  test('v4 migration preserves original dates, providers, cached rates and saved FX', () async {
    await repository.close();
    final legacyPath = '${directory.path}/legacy.db';
    final db = await databaseFactoryFfi.openDatabase(
      legacyPath,
      options: OpenDatabaseOptions(version: 4, onCreate: createSchema),
    );
    await db.insert('accounts', {
      'id': 'usd',
      'name': '测试外币卡',
      'type': 'ebk:8',
      'group_name': '',
      'currency': 'USD',
      'opening': 10000,
      'color': 0,
    });
    await db.insert('transactions', {
      'id': 'old',
      'version': 1,
      'type': 'expense',
      'occurred': DateTime.utc(2025, 1, 1).millisecondsSinceEpoch,
      'offset_minutes': 480,
      'currency': 'USD',
      'total': 100,
      'title': '测试消费',
      'note': '',
    });
    await db.insert('account_movement', {
      'id': 'old-pay',
      'tx': 'old',
      'position': 0,
      'account': 'usd',
      'amount': -100,
      'settled': 100,
    });
    await db.insert('line_item', {
      'id': 'old-item',
      'tx': 'old',
      'position': 0,
      'ledger': Ledger.daily.id,
      'category': Category.home.id,
      'name': '测试',
      'price': 100,
      'quantity': 1000,
      'actual': 100,
    });
    final row = {
      'source': 'USD',
      'target': 'CNY',
      'day': '2025-01-01',
      'rate': '7.2',
      'manual': 0,
    };
    await db.insert('transaction_fx', {'tx': 'old', ...row});
    await db.insert('exchange_rate', {
      ...row,
      'fetched': DateTime.now().millisecondsSinceEpoch,
    });
    await db.close();
    repository = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: legacyPath,
      tableRates: rates,
    );
    expect(repository.data.entries.single.offset, 480);
    expect(
      repository.data.entries.single.fx['CNY']!.provider,
      RateProvider.frankfurter.id,
    );
    expect(repository.data.quote('USD')!.convert(100), 720);
    expect(Report(repository.data.entries, 'CNY').expenses, 720);
    expect(repository.data.rateSettings.autoUpdate, isTrue);
    expect(repository.data.rateSettings.cacheSeconds, 0);
  });
}
