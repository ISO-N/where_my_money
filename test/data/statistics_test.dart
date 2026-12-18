import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/statistics.dart';
import 'package:where_my_money/domain/entities/valuation.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/report_request.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/report_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  late ReportHarness h;
  setUp(() async {
    h = ReportHarness();
    await h.initialize();
  });
  tearDown(() => h.ledger.close());
  BigInt known(ValuedAmount value) => value.knownSubtotalMinor;
  Future<String> write({
    TransactionKind kind = TransactionKind.income,
    int source = 0,
    int amount = 100,
    int time = 20000,
    String? category,
  }) async {
    final command = h.accounting.command(
      h.accounting.details(
        kind: kind,
        source: source,
        amount: amount,
        time: time,
        category: category,
      ),
    );
    success(await h.accounting.service.create(command));
    return command.id;
  }

  Future<void> participation(
    int index, {
    bool hidden = false,
    bool include = true,
  }) async {
    final a = (await h.ledger.accountReads.get(h.accounting.accounts[index]))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: a.id,
          expectedRevision: Revision(a.metadata.revision),
          details: AccountDetails(
            name: a.details.name,
            currencyCode: a.details.currencyCode,
            nature: a.details.nature,
            isHidden: hidden,
            includeInStatistics: include,
          ),
        ),
      ),
    );
  }

  test('income expense excludes opening and transfer, keeps negative signs including credit card expense', () async {
    await h.rate();
    await write(amount: 10000);
    await write(amount: -2000);
    await write(kind: TransactionKind.expense, source: 3, amount: 3000);
    await write(kind: TransactionKind.expense, amount: -500);
    final transfer = h.accounting.command(
      h.accounting.details(
        kind: TransactionKind.transfer,
        amount: 100,
        counterAmount: 14,
      ),
    );
    success(await h.accounting.service.create(transfer));
    final report = await h.statistics.incomeExpense(h.request());
    expect(known(report.income), BigInt.from(8000));
    expect(known(report.expense), BigInt.from(2500));
    expect(known(report.balance), BigInt.from(5500));
    expect(report.itemValues, hasLength(4));
    expect(report.isComplete, isTrue);
  });

  test('signed liabilities support debt and overpayment; net assets reuses A minus L', () async {
    await h.rate(decimal: '7');
    await write(kind: TransactionKind.expense, source: 3, amount: 20000);
    var assets = await h.statistics.assets(AssetReportRequest());
    expect(known(assets.assets), BigInt.from(240000));
    expect(known(assets.liabilities), BigInt.from(20000));
    expect(known(assets.netAssets), BigInt.from(220000));
    await write(source: 3, amount: 30000);
    assets = await h.statistics.assets(AssetReportRequest());
    expect(known(assets.liabilities), BigInt.from(-10000));
    expect(
      known(assets.netAssets),
      known(assets.assets) - known(assets.liabilities),
    );
    expect(known(assets.netAssets), BigInt.from(250000));
  });

  test('hidden statistics flag and explicit empty scope are independent across reports and drilldown', () async {
    await write(amount: 100);
    await write(source: 1, amount: 200);
    await participation(0, hidden: true);
    await participation(1, include: false);
    final report = await h.statistics.incomeExpense(h.request());
    expect(known(report.income), BigInt.from(100));
    expect(report.scope.hiddenAccountIds, {h.accounting.accounts[0]});
    expect(report.scope.accountIds, isNot(contains(h.accounting.accounts[1])));
    final none = ReportRequest(
      accountIds: {},
      startDate: LocalDate(1970, 1, 1),
      endDateExclusive: LocalDate(2100, 1, 1),
    );
    final empty = await h.statistics.incomeExpense(none);
    expect(empty.itemValues, isEmpty);
    expect(empty.isComplete, isTrue);
    expect(
      (await h.accounting.queries.transactions(empty.scope.query())).items,
      isEmpty,
    );
    expect((await h.statistics.byAccount(none)).groups, isEmpty);
    expect(
      (await h.statistics.assets(AssetReportRequest(accountIds: {}))).accounts,
      isEmpty,
    );
    final explicit = await h.statistics.incomeExpense(
      ReportRequest(
        accountIds: {h.accounting.accounts[1]},
        startDate: LocalDate(1970, 1, 1),
        endDateExclusive: LocalDate(2100, 1, 1),
      ),
    );
    expect(explicit.income.unconverted.single.amountMinor, BigInt.from(200));
  });

  test('saved scope including empty selection and excluded roots resolves atomically from settings', () async {
    await write();
    success(
      await h.ledger.settings.set('reports.default_scope', {
        'accountIds': <String>[],
        'excludedCategoryIds': <String>[],
      }),
    );
    expect((await h.statistics.incomeExpense(h.request())).itemValues, isEmpty);
    final setting = (await h.ledger.settings.get('reports.default_scope'))!;
    success(
      await h.ledger.settings.set('reports.default_scope', {
        'accountIds': null,
        'excludedCategoryIds': [h.accounting.roots[TransactionKind.income]],
      }, expectedRevision: Revision(setting.metadata.revision)),
    );
    final report = await h.statistics.incomeExpense(h.request());
    expect(
      report.scope.excludedCategoryIds,
      contains(h.accounting.categories[TransactionKind.income]),
    );
    expect(report.itemValues, isEmpty);
    expect(
      (await h.accounting.queries.transactions(report.scope.query())).items,
      isEmpty,
    );
    final override = await h.statistics.incomeExpense(
      ReportRequest(
        excludedCategoryIds: {},
        startDate: LocalDate(1970, 1, 1),
        endDateExclusive: LocalDate(2100, 1, 1),
      ),
    );
    expect(override.itemValues, hasLength(1));
  });

  test('category nets 10000 -2000 3000 share common 13000 denominator and TopN preserves negative detail', () async {
    final root = h.accounting.roots[TransactionKind.expense]!;
    final c1 = h.accounting.categories[TransactionKind.expense]!;
    final c2 = await h.ledger.createCategory('退款', parent: root);
    final c3 = await h.ledger.createCategory('其他支出', parent: root);
    await write(kind: TransactionKind.expense, amount: 15000, category: c1);
    await write(kind: TransactionKind.expense, amount: -5000, category: c1);
    await write(kind: TransactionKind.expense, amount: -2000, category: c2);
    await write(kind: TransactionKind.expense, amount: 3000, category: c3);
    final request = ReportRequest(
      startDate: LocalDate(1970, 1, 1),
      endDateExclusive: LocalDate(2100, 1, 1),
      topN: 1,
    );
    final report = await h.statistics.byCategory(request);
    expect(known(report.netTotal), BigInt.from(11000));
    expect(report.positiveBase, BigInt.from(13000));
    expect(report.groups.first.id, c1);
    expect(report.groups.first.share!.percentageText, '76.92%');
    final other = report.groups.singleWhere((g) => g.isOther);
    expect(known(other.amount), BigInt.from(3000));
    expect(other.share!.denominator, report.positiveBase);
    final negative = report.groups.singleWhere((g) => g.id == c2);
    expect(negative.share, isNull);
    expect(known(negative.amount), BigInt.from(-2000));
    expect(
      report.groups.fold(BigInt.zero, (sum, g) => sum + known(g.amount)),
      known(report.netTotal),
    );
    for (final group in report.groups) {
      final drilldown = await h.accounting.queries.transactions(
        group.drilldown,
      );
      expect(drilldown.items.map((t) => t.id).toSet(), group.itemIds);
    }
  });

  test(
    'nonpositive groups have no share; empty report never divides by zero',
    () async {
      await write(kind: TransactionKind.expense, amount: -100);
      final report = await h.statistics.byCategory(h.request());
      expect(report.positiveBase, BigInt.zero);
      expect(report.groups.single.share, isNull);
      final empty = await h.statistics.byAccount(ReportRequest(accountIds: {}));
      expect(empty.positiveBase, BigInt.zero);
      expect(empty.groups, isEmpty);
      expect(empty.isComplete, isTrue);
    },
  );

  test('root grouping nets refunds before share, category exclusions and drilldowns match ledger', () async {
    final root = h.accounting.roots[TransactionKind.expense]!;
    final extra = await h.ledger.createCategory('refund', parent: root);
    await write(kind: TransactionKind.expense, amount: 10000);
    await write(kind: TransactionKind.expense, amount: -9000, category: extra);
    final report = await h.statistics.byCategory(
      ReportRequest(
        categoryLevel: 1,
        startDate: LocalDate(1970, 1, 1),
        endDateExclusive: LocalDate(2100, 1, 1),
      ),
    );
    expect(report.groups.single.id, root);
    expect(known(report.groups.single.amount), BigInt.from(1000));
    expect(report.positiveBase, BigInt.from(1000));
    expect(
      (await h.accounting.queries.transactions(report.groups.single.drilldown))
          .items
          .map((t) => t.id)
          .toSet(),
      report.groups.single.itemIds,
    );
    final excluded = await h.statistics.byCategory(
      ReportRequest(
        excludedCategoryIds: {root},
        startDate: LocalDate(1970, 1, 1),
        endDateExclusive: LocalDate(2100, 1, 1),
      ),
    );
    expect(excluded.groups, isEmpty);
  });

  test('per transaction rounding agrees across income category account and ledger drilldown', () async {
    await h.rate(decimal: '0.5');
    final first = await write(source: 1, amount: 1);
    final second = await write(source: 1, amount: 1);
    final request = ReportRequest(
      startDate: LocalDate(1970, 1, 1),
      endDateExclusive: LocalDate(2100, 1, 1),
      groupKind: TransactionKind.income,
    );
    final report = await h.statistics.incomeExpense(request);
    expect(
      known(report.income),
      BigInt.two,
    ); // Sum before conversion would yield 1.
    for (final grouped in [
      await h.statistics.byCategory(request),
      await h.statistics.byAccount(request),
    ]) {
      expect(known(grouped.netTotal), known(report.income));
      final group = grouped.groups.single;
      expect(group.itemIds, {first, second});
      final rows = (await h.accounting.queries.transactions(group.drilldown))
          .items;
      final snapshot = await h.valuation.loadSnapshot(
        'CNY',
        grouped.scope.valuationAsOf,
      );
      final amount = h.valuation.value(
        rows.map(
          (t) => ValuationItem(
            itemId: t.id,
            currency: t.details.currencyCode,
            amountMinor: BigInt.from(t.details.amountMinor),
          ),
        ),
        snapshot,
      );
      expect(known(amount), known(group.amount));
    }
  });

  test(
    'assets round each account then reuse components for net assets',
    () async {
      final extra = await h.ledger.createAccount(
        name: '美元零钱',
        currency: 'USD',
        amount: 1,
      );
      final opening = (await h.ledger.uow.run(
        (tx) => tx.opening(h.accounting.accounts[1]),
      ))!;
      success(
        await h.ledger.accounts.updateOpening(
          UpdateOpening(
            accountId: h.accounting.accounts[1],
            expectedRevision: Revision(opening.metadata.revision),
            amountMinor: 1,
          ),
        ),
      );
      await h.rate(decimal: '0.5');
      final report = await h.statistics.assets(
        AssetReportRequest(accountIds: {extra, h.accounting.accounts[1]}),
      );
      expect(known(report.assets), BigInt.two);
      expect(known(report.netAssets), BigInt.two);
      expect(report.accounts.map((a) => known(a.value)), [
        BigInt.one,
        BigInt.one,
      ]);
      expect(report.assets.quotesUsed, hasLength(1));
    },
  );

  test('missing income and expense do not cancel completeness of balance or rankings', () async {
    final first = await write(source: 1, amount: 100);
    final second = await write(source: 1, amount: -100);
    final expense = await write(
      kind: TransactionKind.expense,
      source: 1,
      amount: 0,
    );
    final report = await h.statistics.incomeExpense(h.request());
    expect(known(report.income), BigInt.zero);
    expect(report.income.unconverted.single.amountMinor, BigInt.zero);
    expect(report.income.unconverted.single.itemIds, {first, second});
    expect(report.expense.isComplete, isTrue);
    expect(report.itemValues[expense]!.isComplete, isTrue);
    expect(report.balance.isComplete, isFalse);
    final groups = await h.statistics.byAccount(
      ReportRequest(
        groupKind: TransactionKind.income,
        startDate: LocalDate(1970, 1, 1),
        endDateExclusive: LocalDate(2100, 1, 1),
      ),
    );
    expect(groups.isComplete, isFalse);
    expect(groups.groups.single.amount.unconverted.single.itemIds, {
      first,
      second,
    });
    expect(groups.groups.single.share, isNull);
  });

  test('valuation and display currency changes preserve every transaction projection and unrelated business row', () async {
    await write(source: 1);
    final id = await h.rate(decimal: '7');
    Future<String> facts() async => jsonEncode({
      for (final table in [
        'accounts',
        'transaction_categories',
        'transactions',
        'account_balance_projections',
      ])
        table:
            (await h.ledger.db
                    .customSelect('SELECT * FROM $table ORDER BY 1')
                    .get())
                .map((r) => r.data)
                .toList(),
    });
    final before = await facts();
    expect(
      known((await h.statistics.incomeExpense(h.request())).income),
      BigInt.from(700),
    );
    success(
      await h.exchange.saveManual(
        ManualRate(
          id: id,
          expectedRevision: Revision(1),
          baseCurrency: 'USD',
          quoteCurrency: 'CNY',
          decimalRate: '8',
          quotedAt: 1000,
        ),
      ),
    );
    expect(
      known((await h.statistics.incomeExpense(h.request())).income),
      BigInt.from(800),
    );
    success(await h.ledger.settings.set('display.currency', 'USD'));
    expect(
      known(
        (await h.statistics.incomeExpense(
          ReportRequest(
            startDate: LocalDate(1970, 1, 1),
            endDateExclusive: LocalDate(2100, 1, 1),
          ),
        )).income,
      ),
      BigInt.from(100),
    );
    await h.statistics.assets(AssetReportRequest());
    await h.statistics.byCategory(h.request());
    expect(await facts(), before);
  });

  test('overview uses current full ledger month including future posted facts and same quote revision', () async {
    h.ledger.clock.nowMs = DateTime.utc(2024, 2, 10).millisecondsSinceEpoch;
    await h.rate(decimal: '0.5');
    await write(
      source: 1,
      amount: 1,
      time: DateTime.utc(2024, 2, 29, 23).millisecondsSinceEpoch,
    );
    await write(
      source: 1,
      amount: 1,
      time: DateTime.utc(2024, 2, 11).millisecondsSinceEpoch,
    );
    await write(
      amount: 999,
      time: DateTime.utc(2024, 3, 1).millisecondsSinceEpoch,
    );
    final overview = await h.statistics.watchOverview(ReportRequest()).first;
    expect(overview.scope.startDate.toString(), '2024-02-01');
    expect(overview.scope.endDateExclusive.toString(), '2024-03-01');
    expect(known(overview.month.income), BigInt.two);
    expect(overview.recentTransactions, hasLength(2));
    expect(overview.includesFuturePostedTransactions, isTrue);
    expect(overview.quotesUsed.map((q) => q.revision).toSet(), {1});
    expect(overview.assets.scope, same(overview.month.scope));
    expect(
      known(overview.assets.assets),
      BigInt.from(111000),
    ); // 100000+999 + 20002/2.
  });

  test('overview watch refreshes for rate settings metadata and committed facts without mixed legs', () async {
    h.ledger.clock.nowMs = DateTime.utc(2024, 2, 10).millisecondsSinceEpoch;
    final rate = await h.rate(decimal: '7');
    await write(source: 1, amount: 10, time: h.ledger.clock.nowMs);
    final events = <OverviewSnapshot>[];
    final pending = <Completer<void>>[];
    final sub = h.statistics.watchOverview(ReportRequest()).listen((event) {
      events.add(event);
      if (pending.isNotEmpty) pending.removeAt(0).complete();
    });
    Future<void> next(Future<void> Function() action) async {
      final done = Completer<void>();
      pending.add(done);
      await action();
      await done.future.timeout(const Duration(seconds: 2));
    }

    await next(() async {});
    await next(() async {
      success(
        await h.exchange.saveManual(
          ManualRate(
            id: rate,
            expectedRevision: Revision(1),
            baseCurrency: 'USD',
            quoteCurrency: 'CNY',
            decimalRate: '8',
            quotedAt: 1000,
          ),
        ),
      );
    });
    expect(known(events.last.month.income), BigInt.from(80));
    expect(events.last.quotesUsed.map((q) => q.revision).toSet(), {2});
    await next(() async {
      success(await h.ledger.settings.set('display.currency', 'USD'));
    });
    expect(events.last.scope.targetCurrency, 'USD');
    await next(() => participation(1, include: false));
    expect(known(events.last.month.income), BigInt.zero);
    await next(() async {
      await write(amount: 30, time: h.ledger.clock.nowMs);
    });
    expect(events.last.month.income.byOriginalCurrency['CNY'], BigInt.from(30));
    await sub.cancel();
    expect(
      events.every(
        (e) => e.assets.scope.targetCurrency == e.month.scope.targetCurrency,
      ),
      isTrue,
    );
  });

  for (final sample in [
    (
      zone: 'America/New_York',
      start: LocalDate(2024, 3, 10),
      end: LocalDate(2024, 3, 11),
      hours: 23,
    ),
    (
      zone: 'America/New_York',
      start: LocalDate(2024, 11, 3),
      end: LocalDate(2024, 11, 4),
      hours: 25,
    ),
    (
      zone: 'Asia/Shanghai',
      start: LocalDate(2024, 2, 1),
      end: LocalDate(2024, 3, 1),
      hours: 29 * 24,
    ),
  ]) {
    test(
      'report and ledger share half open UTC boundaries for ${sample.zone} ${sample.start}',
      () async {
        final calendar = LedgerCalendar(sample.zone);
        final range = calendar.between(sample.start, sample.end);
        expect(
          range.endExclusiveMs - range.startInclusiveMs,
          sample.hours * 3600000,
        );
        await write(amount: 999, time: range.startInclusiveMs - 1);
        final first = await write(amount: 1, time: range.startInclusiveMs);
        final last = await write(amount: 2, time: range.endExclusiveMs - 1);
        await write(amount: 999, time: range.endExclusiveMs);
        final report = await h.statistics.incomeExpense(
          ReportRequest(
            timezone: sample.zone,
            startDate: sample.start,
            endDateExclusive: sample.end,
          ),
        );
        expect(report.itemValues.keys.toSet(), {first, last});
        expect(known(report.income), BigInt.from(3));
        final ledger = await h.accounting.queries.transactions(
          report.scope.query(),
        );
        expect(ledger.items.map((t) => t.id).toSet(), {first, last});
      },
    );
  }

  test('timezone settings shifts month boundary consistently, and metadata nature is current', () async {
    h.ledger.clock.nowMs = DateTime.utc(
      2024,
      3,
      1,
      0,
      30,
    ).millisecondsSinceEpoch;
    await write(
      amount: 100,
      time: DateTime.utc(2024, 2, 29, 23).millisecondsSinceEpoch,
    );
    success(
      await h.ledger.settings.set(
        'ledger.timezone',
        'America/New_York',
        expectedRevision: Revision(1),
      ),
    );
    final overview = await h.statistics
        .watchOverview(ReportRequest(accountIds: {h.accounting.accounts[0]}))
        .first;
    expect(overview.scope.startDate.toString(), '2024-02-01');
    expect(known(overview.month.income), BigInt.from(100));
    final a = (await h.ledger.accountReads.get(h.accounting.accounts[0]))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: a.id,
          expectedRevision: Revision(1),
          details: AccountDetails(
            name: a.details.name,
            currencyCode: 'CNY',
            nature: AccountNature.liability,
          ),
        ),
      ),
    );
    final assets = await h.statistics.assets(
      AssetReportRequest(accountIds: {a.id}),
    );
    expect(known(assets.assets), BigInt.zero);
    expect(known(assets.liabilities), BigInt.from(-100100));
    expect(known(assets.netAssets), BigInt.from(100100));
  });

  test('draft preferences and masks do not enter report facts; submitting draft is atomic', () async {
    final id = h.ledger.ids.generate().value;
    final before = await h.statistics.incomeExpense(h.request());
    success(
      await h.ledger.settings.set('draft.transaction.$id', {
        'amount': '99.99',
        'kind': 'income',
        'accountId': h.accounting.accounts[0],
      }),
    );
    success(
      await h.ledger.settings.set('ui.preferences', {'hideAmounts': true}),
    );
    success(
      await h.ledger.settings.set('entry.preferences', {
        'recentKind': 'expense',
        'accountId': h.ledger.ids.generate().value,
      }),
    );
    expect(
      (await h.statistics.incomeExpense(h.request())).itemValues,
      before.itemValues,
    );
    success(
      await h.accounting.service.create(
        h.accounting.command(
          h.accounting.details(amount: 9999, hideAmount: true),
          id: id,
          draftId: id,
        ),
      ),
    );
    final data = await h.repository.loadSnapshot();
    expect(
      data.settings.where((s) => s.key == 'draft.transaction.$id'),
      isEmpty,
    );
    expect(data.transactions.where((t) => t.id == id), hasLength(1));
    expect(
      known((await h.statistics.incomeExpense(h.request())).income),
      BigInt.from(9999),
    );
  });

  test(
    'Riverpod assembles unique database services without reporting UI',
    () async {
      final scope = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(h.ledger.db),
          clockProvider.overrideWithValue(h.ledger.clock),
        ],
      );
      try {
        expect(
          scope.read(exchangeRateServiceProvider).unitOfWork,
          same(scope.read(ledgerUnitOfWorkProvider)),
        );
        expect(
          scope.read(statisticsServiceProvider).repository,
          same(scope.read(reportRepositoryProvider)),
        );
        expect(
          (await scope
                  .read(statisticsServiceProvider)
                  .incomeExpense(h.request()))
              .itemValues,
          isEmpty,
        );
        expect(
          (await scope.read(valuationServiceProvider).loadSnapshot('USD', 1000))
              .quotes,
          isEmpty,
        );
      } finally {
        scope.dispose();
      }
    },
  );
  test('hidden root and child categories keep historical statistics and identical drilldown scope', () async {
    final id = await write(kind: TransactionKind.expense, amount: 123);
    for (final categoryId in [
      h.accounting.categories[TransactionKind.expense]!,
      h.accounting.roots[TransactionKind.expense]!,
    ]) {
      final c = (await h.ledger.categoryReads.get(categoryId))!;
      success(
        await h.ledger.categories.update(
          UpdateCategory(
            id: c.id,
            expectedRevision: Revision(c.metadata.revision),
            details: CategoryDetails(
              name: c.details.name,
              kind: c.details.kind,
              parentId: c.details.parentId,
              isHidden: true,
            ),
          ),
        ),
      );
    }
    final report = await h.statistics.byCategory(h.request());
    expect(known(report.netTotal), BigInt.from(123));
    expect(report.groups.single.itemIds, {id});
    expect(
      (await h.accounting.queries.transactions(report.groups.single.drilldown))
          .items
          .single
          .id,
      id,
    );
  });

  test('account grouping uses net amounts and TopN other retains common positive denominator', () async {
    await write(kind: TransactionKind.expense, source: 0, amount: 12000);
    await write(kind: TransactionKind.expense, source: 0, amount: -2000);
    await write(kind: TransactionKind.expense, source: 2, amount: 3000);
    await write(kind: TransactionKind.expense, source: 3, amount: -2000);
    final report = await h.statistics.byAccount(
      ReportRequest(
        topN: 1,
        startDate: LocalDate(1970, 1, 1),
        endDateExclusive: LocalDate(2100, 1, 1),
      ),
    );
    expect(known(report.netTotal), BigInt.from(11000));
    expect(report.positiveBase, BigInt.from(13000));
    expect(report.groups.first.share!.percentageText, '76.92%');
    expect(
      report.groups.singleWhere((g) => g.isOther).amount.knownSubtotalMinor,
      BigInt.from(3000),
    );
    for (final group in report.groups) {
      expect(
        (await h.accounting.queries.transactions(group.drilldown)).items
            .map((t) => t.id)
            .toSet(),
        group.itemIds,
      );
    }
  });

  test('missing signed asset balances cancel original subtotal while completeness retains account IDs', () async {
    final debt = await h.ledger.createAccount(
      name: '美元负债',
      currency: 'USD',
      amount: -20000,
      nature: AccountNature.liability,
    );
    final zero = await h.ledger.createAccount(
      name: '欧元零账户',
      currency: 'EUR',
      amount: 0,
    );
    final report = await h.statistics.assets(
      AssetReportRequest(accountIds: {h.accounting.accounts[1], debt, zero}),
    );
    expect(report.assets.isComplete, isFalse);
    expect(report.liabilities.isComplete, isFalse);
    expect(report.netAssets.isComplete, isFalse);
    expect(report.netAssets.byOriginalCurrency['USD'], BigInt.zero);
    expect(report.netAssets.unconverted.single.amountMinor, BigInt.zero);
    expect(report.netAssets.unconverted.single.itemIds, {
      debt,
      h.accounting.accounts[1],
    });
    expect(
      report.accounts.singleWhere((a) => a.account.id == zero).value.isComplete,
      isTrue,
    );
    expect(report.netAssets.quotesUsed, isEmpty);
  });

  test(
    'overview watch never publishes failed quote changes or one transfer leg',
    () async {
      final rate = await h.rate();
      h.ledger.clock.nowMs = DateTime.utc(2024, 2, 10).millisecondsSinceEpoch;
      final events = <OverviewSnapshot>[];
      final initial = Completer<void>(), committed = Completer<void>();
      final sub = h.statistics.watchOverview(ReportRequest()).listen((event) {
        events.add(event);
        if (!initial.isCompleted) initial.complete();
        if (event.recentTransactions.any(
              (t) => t.details.kind == TransactionKind.transfer,
            ) &&
            !committed.isCompleted) {
          committed.complete();
        }
      });
      try {
        await initial.future.timeout(const Duration(seconds: 2));
        await h.ledger.db.customStatement(
          "CREATE TEMP TRIGGER reject_quote AFTER UPDATE ON exchange_rates BEGIN SELECT RAISE(ABORT,'fail'); END",
        );
        expect(
          failure(
            await h.exchange.saveManual(
              ManualRate(
                id: rate,
                expectedRevision: Revision(1),
                baseCurrency: 'USD',
                quoteCurrency: 'CNY',
                decimalRate: '9',
                quotedAt: 1000,
              ),
            ),
          ),
          isA<StorageFailure>(),
        );
        await h.ledger.db.customStatement(
          "CREATE TEMP TRIGGER reject_transfer AFTER UPDATE ON account_balance_projections BEGIN SELECT RAISE(ABORT,'fail'); END",
        );
        final command = h.accounting.command(
          h.accounting.details(
            kind: TransactionKind.transfer,
            amount: 10000,
            counterAmount: 1400,
            time: h.ledger.clock.nowMs,
          ),
        );
        expect(
          failure(await h.accounting.service.create(command)),
          isA<StorageFailure>(),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        // Drift may invalidate a watch with an unchanged committed snapshot.
        // Every emission must still exclude both failed writes.
        for (final event in events) {
          expect(
            event.recentTransactions.where(
              (t) => t.details.kind == TransactionKind.transfer,
            ),
            isEmpty,
          );
          expect(
            event.assets.accounts
                .singleWhere((a) => a.account.id == h.accounting.accounts[0])
                .balanceMinor,
            100000,
          );
          expect(
            event.assets.accounts
                .singleWhere((a) => a.account.id == h.accounting.accounts[1])
                .balanceMinor,
            20000,
          );
        }
        await h.ledger.db.customStatement('DROP TRIGGER reject_transfer');
        success(await h.accounting.service.create(command));
        await committed.future.timeout(const Duration(seconds: 2));
        expect(
          events.last.assets.accounts
              .singleWhere((a) => a.account.id == h.accounting.accounts[0])
              .balanceMinor,
          90000,
        );
        expect(
          events.last.assets.accounts
              .singleWhere((a) => a.account.id == h.accounting.accounts[1])
              .balanceMinor,
          21400,
        );
        expect(
          events.every((e) => e.quotesUsed.every((q) => q.revision == 1)),
          isTrue,
        );
        for (final event in events) {
          final hasTransfer = event.recentTransactions.any(
            (t) => t.id == command.id,
          );
          expect([
            event.assets.accounts
                .singleWhere((a) => a.account.id == h.accounting.accounts[0])
                .balanceMinor,
            event.assets.accounts
                .singleWhere((a) => a.account.id == h.accounting.accounts[1])
                .balanceMinor,
          ], hasTransfer ? [90000, 21400] : [100000, 20000]);
        }
        expect(known(events.last.month.income), BigInt.zero);
        expect(known(events.last.month.expense), BigInt.zero);
      } finally {
        await sub.cancel();
      }
    },
  );

  test('deleted or nonexistent selected accounts never widen scope and groups stay out of assets', () async {
    final id = h.accounting.accounts[2];
    success(await h.ledger.accounts.delete(id, Revision(1)));
    final missing = h.ledger.ids.generate().value;
    final request = ReportRequest(accountIds: {id, missing});
    final report = await h.statistics.incomeExpense(request);
    expect(report.scope.accountIds, isEmpty);
    expect(report.scope.unavailableAccountIds, {id, missing});
    expect(
      (await h.accounting.queries.transactions(report.scope.query())).items,
      isEmpty,
    );
    final asset = await h.statistics.assets(
      AssetReportRequest(accountIds: {id, missing}),
    );
    expect(asset.accounts, isEmpty);
    expect(asset.isComplete, isTrue);
  });

  test('overview category account and drilldown share per-item rounding for signed mixed currencies', () async {
    h.ledger.clock.nowMs = DateTime.utc(2024, 2, 10).millisecondsSinceEpoch;
    await h.rate(decimal: '0.5');
    await h.rate(base: 'EUR', decimal: '1.5');
    final euro = await h.ledger.createAccount(
      name: '欧元',
      currency: 'EUR',
      amount: 0,
    );
    for (final kind in [TransactionKind.income, TransactionKind.expense]) {
      await write(kind: kind, source: 1, amount: 1, time: h.ledger.clock.nowMs);
      await write(kind: kind, source: 1, amount: 1, time: h.ledger.clock.nowMs);
      await write(
        kind: kind,
        source: 0,
        amount: -1,
        time: h.ledger.clock.nowMs,
      );
      success(
        await h.accounting.service.create(
          CreateTransaction(
            id: h.ledger.ids.generate().value,
            details: TransactionDetails(
              kind: kind,
              accountId: euro,
              currencyCode: 'EUR',
              amountMinor: kind == TransactionKind.income ? 1 : -1,
              categoryId: h.accounting.categories[kind],
              occurredAt: h.ledger.clock.nowMs,
            ),
          ),
        ),
      );
    }
    final overview = await h.statistics.watchOverview(ReportRequest()).first;
    expect(known(overview.month.income), BigInt.from(3));
    expect(known(overview.month.expense), BigInt.from(-1));
    expect(known(overview.month.balance), BigInt.from(4));
    for (final kind in [TransactionKind.income, TransactionKind.expense]) {
      final request = ReportRequest(groupKind: kind);
      for (final groups in [
        await h.statistics.byCategory(request),
        await h.statistics.byAccount(request),
      ]) {
        final expected = kind == TransactionKind.income
            ? overview.month.income
            : overview.month.expense;
        expect(known(groups.netTotal), known(expected));
        expect(groups.netTotal.byOriginalCurrency, expected.byOriginalCurrency);
        final snapshot = await h.valuation.loadSnapshot(
          'CNY',
          groups.scope.valuationAsOf,
        );
        for (final group in groups.groups) {
          final rows = (await h.accounting.queries.transactions(
            group.drilldown,
          )).items;
          final amount = h.valuation.value(
            rows.map(
              (t) => ValuationItem(
                itemId: t.id,
                currency: t.details.currencyCode,
                amountMinor: BigInt.from(t.details.amountMinor),
              ),
            ),
            snapshot,
          );
          expect(known(amount), known(group.amount));
        }
      }
    }
  });
}
