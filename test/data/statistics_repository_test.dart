import 'package:drift/drift.dart' show Batch, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/repositories/drift_statistics_repository.dart';
import 'package:where_my_money/data/repositories/transaction_filter_expansion.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/statistics.dart';
import 'package:where_my_money/domain/models/statistics_facts.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/money/money.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/statistics_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/repositories/transaction_repository.dart';
import 'package:where_my_money/domain/services/statistics_rules.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  late StatisticsRepository repository;
  late int cnyAccount;
  late int usdAccount;
  late int mealRoot;
  late int mealChild;
  late int transportRoot;
  late int salaryRoot;
  late int transferRoot;
  late int groupId;
  late int tagGroupId;
  late int weekdayTag;

  LedgerTime at(int year, int month, int day, {String zone = 'Asia/Shanghai'}) {
    return ledger.store.timeService.resolveLocal(
      wall: DateTime.utc(year, month, day, 12),
      timezoneId: zone,
    );
  }

  StatisticsRange monthOf(int year, int month) => StatisticsRules.rangeFor(
    period: StatisticsPeriod.month,
    today: DateTime.utc(year, month, 15),
  );

  StatisticsQuery query(
    StatisticsRange range, {
    TransactionFilter filter = TransactionFilter.empty,
  }) {
    return StatisticsQuery(range: range, filter: filter);
  }

  Future<int> expense(
    int amountMinor, {
    required int categoryId,
    required LedgerTime at,
    int? accountId,
    String note = '',
    Set<int> tagIds = const <int>{},
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId ?? cnyAccount,
        destinationAccountId: null,
        amountMinor: amountMinor,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: at,
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
      ),
    );
  }

  Future<int> income(
    int amountMinor, {
    required int categoryId,
    required LedgerTime at,
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.income,
        sourceAccountId: cnyAccount,
        destinationAccountId: null,
        amountMinor: amountMinor,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: at,
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  Future<int> transfer(
    int amountMinor, {
    int destinationAmountMinor = 1000,
    required LedgerTime at,
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount,
        destinationAccountId: usdAccount,
        amountMinor: amountMinor,
        destinationAmountMinor: destinationAmountMinor,
        categoryId: transferRoot,
        occurredAt: at,
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
  }

  setUp(() async {
    ledger = await openTestLedger();
    repository = DriftStatisticsRepository(database: ledger.database);
    final opening = ledger.store.timeService.startOfDay(
      date: DateTime.utc(2026, 1, 1),
      timezoneId: 'Asia/Shanghai',
    );
    groupId = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: '现金组', builtinIconKey: null),
    );
    cnyAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '人民币',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: groupId,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    usdAccount = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '美元',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: opening,
      ),
    );
    mealRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    mealChild = await ledger.store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: mealRoot,
        name: '午餐',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
      ),
    );
    transportRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '交通',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    salaryRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: null,
      ),
    );
    transferRoot = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x007AFF,
        builtinIconKey: null,
      ),
    );
    tagGroupId = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '场景'),
    );
    weekdayTag = await ledger.store.tags.createTag(
      TagDraft(groupId: tagGroupId, name: '工作日'),
    );
  });

  tearDown(() async {
    await ledger.close();
  });

  /// Sums of one flow over the facts, for exact comparison.
  ({BigInt amount, int count}) flowTotal(
    List<StatisticsFlowFact> facts,
    StatisticsFlow flow, {
    String? currencyCode,
  }) {
    var amount = BigInt.zero;
    var count = 0;
    for (final fact in facts) {
      if (fact.flow != flow) {
        continue;
      }
      if (currencyCode != null && fact.currencyCode != currencyCode) {
        continue;
      }
      amount += fact.amountMinor;
      count += fact.count;
    }
    return (amount: amount, count: count);
  }

  group('流量事实', () {
    test('四类流水按日期、流向、币种、账户与分类分组', () async {
      await income(1000000, categoryId: salaryRoot, at: at(2026, 3, 6));
      await expense(30000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(20000, categoryId: mealChild, at: at(2026, 3, 5));
      await expense(50000, categoryId: transportRoot, at: at(2026, 3, 7));
      await transfer(70000, at: at(2026, 3, 8));
      // Reconcile the account to 825000, a stored difference of -5000.
      final preview = await ledger.store.transactions.previewAdjustment(
        accountId: cnyAccount,
        occurredAt: at(2026, 3, 9),
        targetBalance: BigInt.from(825000),
      );
      await ledger.store.transactions.saveAdjustment(
        AdjustmentDraft(
          transactionId: null,
          accountId: cnyAccount,
          occurredAt: at(2026, 3, 9),
          targetBalance: BigInt.from(825000),
          fixedDifferenceMinor: null,
          confirmedDifferenceMinor: preview.storableDifference,
          note: '',
          tagIds: const <int>{},
        ),
      );

      final facts = await repository.loadFlowFacts(query(monthOf(2026, 3)));
      // Income, two expense groups (meal root and transport root), the meal
      // child as its own group, both transfer legs and the adjustment.
      expect(facts, hasLength(7));

      final salary = facts.singleWhere(
        (StatisticsFlowFact fact) => fact.flow == StatisticsFlow.income,
      );
      expect(salary.localDate, '2026-03-06');
      expect(salary.currencyCode, 'CNY');
      expect(salary.accountId, cnyAccount);
      expect(salary.accountGroupId, groupId);
      expect(salary.accountGroupName, '现金组');
      expect(salary.categoryId, salaryRoot);
      expect(salary.rootCategoryId, salaryRoot);
      expect(salary.rootCategoryName, '工资');
      expect(salary.amountMinor, BigInt.from(1000000));
      expect(salary.count, 1);

      // The child category keeps its own row but is normalised to its root.
      final lunch = facts.singleWhere(
        (StatisticsFlowFact fact) => fact.categoryId == mealChild,
      );
      expect(lunch.rootCategoryId, mealRoot);
      expect(lunch.categoryName, '午餐');
      expect(lunch.rootCategoryName, '餐饮');
      expect(lunch.amountMinor, BigInt.from(20000));

      // A cross currency transfer is one row and two facts.
      final sent = facts.singleWhere(
        (StatisticsFlowFact fact) => fact.flow == StatisticsFlow.transferOut,
      );
      expect(sent.currencyCode, 'CNY');
      expect(sent.accountId, cnyAccount);
      expect(sent.amountMinor, BigInt.from(70000));
      final received = facts.singleWhere(
        (StatisticsFlowFact fact) => fact.flow == StatisticsFlow.transferIn,
      );
      expect(received.currencyCode, 'USD');
      expect(received.accountId, usdAccount);
      expect(received.accountGroupId, isNull);
      expect(received.amountMinor, BigInt.from(1000));

      // An adjustment has no category and keeps its sign.
      final adjustment = facts.singleWhere(
        (StatisticsFlowFact fact) => fact.flow == StatisticsFlow.adjustment,
      );
      expect(adjustment.categoryId, isNull);
      expect(adjustment.rootCategoryId, isNull);
      expect(adjustment.amountMinor, BigInt.from(-5000));
    });

    test('同一天同一分组的多笔流水折进同一事实', () async {
      await expense(1000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(2000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(4000, categoryId: mealRoot, at: at(2026, 3, 6));

      final facts = await repository.loadFlowFacts(query(monthOf(2026, 3)));
      expect(facts, hasLength(2));
      expect(
        facts
            .singleWhere(
              (StatisticsFlowFact fact) => fact.localDate == '2026-03-05',
            )
            .amountMinor,
        BigInt.from(3000),
      );
      expect(
        facts
            .singleWhere(
              (StatisticsFlowFact fact) => fact.localDate == '2026-03-05',
            )
            .count,
        2,
      );
      expect(
        facts
            .singleWhere(
              (StatisticsFlowFact fact) => fact.localDate == '2026-03-06',
            )
            .amountMinor,
        BigInt.from(4000),
      );
    });

    test('每笔流水保存的本地日期决定归属，不按设备时区重切', () async {
      // The same instant saved in two zones falls on two different dates.
      await expense(
        1000,
        categoryId: mealRoot,
        at: at(2026, 3, 31, zone: 'Asia/Shanghai'),
      );
      await expense(
        2000,
        categoryId: mealRoot,
        at: at(2026, 4, 1, zone: 'America/New_York'),
      );

      final march = await repository.loadFlowFacts(query(monthOf(2026, 3)));
      expect(
        <String>[for (final fact in march) fact.localDate],
        <String>['2026-03-31'],
      );
      final april = await repository.loadFlowFacts(query(monthOf(2026, 4)));
      expect(
        <String>[for (final fact in april) fact.localDate],
        <String>['2026-04-01'],
      );
      expect(
        flowTotal(april, StatisticsFlow.expense).amount,
        BigInt.from(2000),
      );
    });

    test('隐藏账户与隐藏分类计入统计', () async {
      await expense(1000, categoryId: mealRoot, at: at(2026, 3, 5));
      await ledger.store.accounts.setAccountHidden(cnyAccount, true);
      await ledger.store.categories.setCategoryHidden(mealRoot, true);

      final facts = await repository.loadFlowFacts(query(monthOf(2026, 3)));
      expect(
        flowTotal(facts, StatisticsFlow.expense).amount,
        BigInt.from(1000),
      );
      expect(facts.single.rootCategoryId, mealRoot);
    });

    test('过滤器在三腿上套用账户、分类、标签与币种条件', () async {
      await expense(
        1000,
        categoryId: mealRoot,
        at: at(2026, 3, 5),
        tagIds: <int>{weekdayTag},
      );
      await expense(2000, categoryId: mealRoot, at: at(2026, 3, 6));
      await expense(4000, categoryId: transportRoot, at: at(2026, 3, 7));
      await transfer(70000, at: at(2026, 3, 8));

      final byGroup = await repository.loadFlowFacts(
        query(
          monthOf(2026, 3),
          filter: TransactionFilter(accountGroupIds: <int>{groupId}),
        ),
      );
      // The group only holds the CNY account, so the received USD leg is gone.
      expect(
        byGroup.where(
          (StatisticsFlowFact fact) => fact.flow == StatisticsFlow.transferIn,
        ),
        isEmpty,
      );
      expect(
        flowTotal(byGroup, StatisticsFlow.expense).amount,
        BigInt.from(7000),
      );

      final byRoot = await repository.loadFlowFacts(
        query(
          monthOf(2026, 3),
          filter: TransactionFilter(categoryRootIds: <int>{mealRoot}),
        ),
      );
      expect(
        <String>[for (final fact in byRoot) fact.categoryName ?? ''],
        <String>['餐饮', '餐饮'],
      );

      final byTag = await repository.loadFlowFacts(
        query(
          monthOf(2026, 3),
          filter: TransactionFilter(
            tagIds: <int>{weekdayTag},
            tagMatchMode: TagMatchMode.any,
          ),
        ),
      );
      expect(
        flowTotal(byTag, StatisticsFlow.expense).amount,
        BigInt.from(1000),
      );

      final byCurrency = await repository.loadFlowFacts(
        query(
          monthOf(2026, 3),
          filter: const TransactionFilter(currencyCodes: <String>{'USD'}),
        ),
      );
      expect(byCurrency, hasLength(1));
      expect(byCurrency.single.flow, StatisticsFlow.transferIn);
      expect(byCurrency.single.amountMinor, BigInt.from(1000));
    });
  });

  group('精确求和', () {
    test('流量的分组合计超出 64 位整数时仍然精确', () async {
      const rows = 10000;
      final now = DateTime.utc(2026, 3, 5, 4).millisecondsSinceEpoch;
      await ledger.database.batch((Batch batch) {
        for (var index = 0; index < rows; index++) {
          batch.insert(
            ledger.database.transactions,
            TransactionsCompanion.insert(
              kind: TransactionKind.income.code,
              sourceAccountId: cnyAccount,
              currencyCode: 'CNY',
              amountMinor: kMaxMinorAmount,
              categoryId: Value<int?>(salaryRoot),
              occurredAtMs: now,
              localDate: '2026-03-05',
              timezoneId: 'Asia/Shanghai',
              utcOffsetMinutes: 480,
              createdAtMs: now,
              updatedAtMs: now,
            ),
          );
        }
      });
      final expected = BigInt.from(kMaxMinorAmount) * BigInt.from(rows);
      expect(expected, greaterThan(BigInt.parse('9223372036854775807')));

      final facts = await repository.loadFlowFacts(query(monthOf(2026, 3)));
      expect(flowTotal(facts, StatisticsFlow.income).amount, expected);
      expect(flowTotal(facts, StatisticsFlow.income).count, rows);
      expect(
        StatisticsRules.overview(
          range: monthOf(2026, 3),
          facts: facts,
        ).income.single.amountMinor,
        expected,
      );
    });
  });

  group('标签与金额事实', () {
    test('多标签流水在每个标签下各计一次并保留无标签分组', () async {
      final weekendTag = await ledger.store.tags.createTag(
        TagDraft(groupId: tagGroupId, name: '周末'),
      );
      await expense(
        1000,
        categoryId: mealRoot,
        at: at(2026, 3, 5),
        tagIds: <int>{weekdayTag, weekendTag},
      );
      await expense(2000, categoryId: mealRoot, at: at(2026, 3, 6));
      await expense(
        3000,
        categoryId: mealRoot,
        at: at(2026, 3, 7),
        tagIds: <int>{weekdayTag},
      );

      final facts = await repository.loadTagFacts(query(monthOf(2026, 3)));
      final byTag = <int?, BigInt>{};
      for (final fact in facts) {
        byTag.update(
          fact.tagId,
          (value) => value + fact.amountMinor,
          ifAbsent: () => fact.amountMinor,
        );
      }
      expect(byTag[weekdayTag], BigInt.from(4000));
      expect(byTag[weekendTag], BigInt.from(1000));
      // The two rows without a tag share the「无标签」sentinel.
      expect(byTag[null], BigInt.from(2000));
      expect(
        facts
            .firstWhere((StatisticsTagFact fact) => fact.tagId == weekdayTag)
            .tagGroupName,
        '场景',
      );
    });

    test('金额事实与流量事实同口径且逐笔投影', () async {
      await expense(1000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(2500, categoryId: mealChild, at: at(2026, 3, 5));
      await income(9000, categoryId: salaryRoot, at: at(2026, 3, 6));

      final facts = await repository.loadFlowFacts(query(monthOf(2026, 3)));
      final amounts = await repository.loadAmountFacts(query(monthOf(2026, 3)));
      expect(amounts, hasLength(3));

      final expenseFlow = flowTotal(facts, StatisticsFlow.expense);
      final expenseAmounts = amounts
          .where(
            (StatisticsAmountFact fact) => fact.flow == StatisticsFlow.expense,
          )
          .fold(
            BigInt.zero,
            (BigInt sum, StatisticsAmountFact fact) => sum + fact.amountMinor,
          );
      expect(expenseAmounts, expenseFlow.amount);
      expect(
        amounts
            .where(
              (StatisticsAmountFact fact) =>
                  fact.flow == StatisticsFlow.expense,
            )
            .length,
        expenseFlow.count,
      );
      final distribution = StatisticsRules.distribution(
        metric: StatisticsMetric.expense,
        range: monthOf(2026, 3),
        amounts: amounts,
        facts: facts,
      );
      expect(distribution.currencies.single.count, 2);
      expect(distribution.currencies.single.totalMinor, BigInt.from(3500));
    });
  });

  group('口径对齐', () {
    test('统计合计等于流水列表同期间同过滤器的合计', () async {
      await expense(1000, categoryId: mealRoot, at: at(2026, 3, 5));
      await expense(2500, categoryId: mealChild, at: at(2026, 3, 6));
      await expense(4000, categoryId: transportRoot, at: at(2026, 3, 7));
      await income(9000, categoryId: salaryRoot, at: at(2026, 3, 8));
      await ledger.store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.transfer,
          sourceAccountId: cnyAccount,
          destinationAccountId: usdAccount,
          amountMinor: 7000,
          destinationAmountMinor: 1000,
          categoryId: transferRoot,
          occurredAt: at(2026, 3, 9),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );

      final range = monthOf(2026, 3);
      final filter = TransactionFilter(accountGroupIds: <int>{groupId});
      final facts = await repository.loadFlowFacts(
        query(monthOf(2026, 3), filter: filter),
      );
      final overview = StatisticsRules.overview(range: range, facts: facts);

      // The list applies the same filter; its rows are the authority.
      final page = await ledger.store.transactions.loadPage(
        filter: filter.copyWith(
          startLocalDate: range.startLocalDate,
          endLocalDate: range.endLocalDate,
          kinds: const <TransactionKind>{TransactionKind.expense},
        ),
        limit: 100,
      );
      final listSum = page.items.fold(
        BigInt.zero,
        (BigInt sum, TransactionListItem item) =>
            sum + BigInt.from(item.record.amountMinor),
      );
      expect(currencyTotalIn(overview.expense, 'CNY')!.amountMinor, listSum);
      expect(
        currencyTotalIn(overview.expense, 'CNY')!.count,
        page.items.length,
      );

      final incomePage = await ledger.store.transactions.loadPage(
        filter: filter.copyWith(
          startLocalDate: range.startLocalDate,
          endLocalDate: range.endLocalDate,
          kinds: const <TransactionKind>{TransactionKind.income},
        ),
        limit: 100,
      );
      final incomeSum = incomePage.items.fold(
        BigInt.zero,
        (BigInt sum, TransactionListItem item) =>
            sum + BigInt.from(item.record.amountMinor),
      );
      expect(currencyTotalIn(overview.income, 'CNY')!.amountMinor, incomeSum);
      expect(
        currencyTotalIn(overview.net, 'CNY')!.amountMinor,
        incomeSum - listSum,
      );
    });
  });

  group('查询计划', () {
    Future<List<String>> planOf(StatisticsStatement statement) async {
      final rows = await ledger.database
          .customSelect(
            'EXPLAIN QUERY PLAN ${statement.sql}',
            variables: statement.variables,
          )
          .get();
      return <String>[for (final row in rows) row.read<String>('detail')];
    }

    test('三条腿的区间读取各自命中本地日期索引且不扫全表', () async {
      final statement = DriftStatisticsRepository.buildFlowFactsSql(
        query: query(monthOf(2026, 3)),
        expanded: const ExpandedTransactionFilter(
          accountIds: <int>{},
          accountSelectionActive: false,
          categoryIds: <int>{},
          categorySelectionActive: false,
        ),
      );
      final plan = await planOf(statement);
      final indexed = plan
          .where(
            (String detail) =>
                detail.contains('transactions_local_date_kind') ||
                detail.contains('transactions_local_date'),
          )
          .length;
      expect(indexed, 3);
      expect(
        plan.where((String detail) => detail.startsWith('SCAN t')),
        isEmpty,
      );
    });

    test('账户过滤走源侧与目标侧的日期索引', () async {
      final statement = DriftStatisticsRepository.buildFlowFactsSql(
        query: query(
          monthOf(2026, 3),
          filter: TransactionFilter(accountIds: <int>{cnyAccount}),
        ),
        expanded: ExpandedTransactionFilter(
          accountIds: <int>{cnyAccount},
          accountSelectionActive: true,
          categoryIds: <int>{},
          categorySelectionActive: false,
        ),
      );
      final plan = (await planOf(statement)).join(' ');
      expect(plan, contains('transactions_source_local_date'));
      expect(plan, contains('transactions_destination_local_date'));
    });
  });
}
