import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/data/repositories/drift_exchange_rate_repository.dart';
import 'package:where_my_money/data/repositories/drift_ledger_queries.dart';
import 'package:where_my_money/data/repositories/drift_transaction_calendar_repository.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/services/transaction_calendar_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/services/valuation_service.dart';
import 'package:where_my_money/domain/value_objects/calendar_request.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';

import '../support/ledger_harness.dart';

CreateAccountWithOpening _opening({
  required String name,
  required String currency,
  required int occurredAt,
  int amount = 0,
  int utcOffsetMinutes = -300,
  int sortOrder = 0,
}) => CreateAccountWithOpening(
  details: AccountDetails(
    name: name,
    currencyCode: currency,
    accountType: AccountType.bank,
    nature: AccountNature.asset,
    iconKey: 'wallet',
    sortOrder: sortOrder,
  ),
  occurredAt: occurredAt,
  openingAmountMinor: amount,
  utcOffsetMinutes: utcOffsetMinutes,
);

CreateTransaction _transaction({
  required String id,
  required TransactionKind kind,
  required String accountId,
  required String currency,
  required int amountMinor,
  required String? categoryId,
  required int occurredAt,
  String? counterAccountId,
  String? counterCurrency,
  int? counterAmountMinor,
  String note = '',
  Set<String> tagIds = const {},
  int utcOffsetMinutes = -300,
}) => CreateTransaction(
  id: id,
  details: TransactionDetails(
    kind: kind,
    accountId: accountId,
    currencyCode: currency,
    amountMinor: amountMinor,
    counterAccountId: counterAccountId,
    counterCurrencyCode: counterCurrency,
    counterAmountMinor: counterAmountMinor,
    categoryId: categoryId,
    occurredAt: occurredAt,
    utcOffsetMinutes: utcOffsetMinutes,
    note: note,
  ),
  tagIds: tagIds,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('calendar uses IANA day/month and leap boundaries, BigInt sums, excludes transfer/opening and keeps fixed quote snapshots', () async {
    final h = LedgerHarness();
    addTearDown(h.close);
    h.clock.nowMs = DateTime.utc(2024, 3, 20).millisecondsSinceEpoch;
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(
          timezone: 'America/New_York',
          displayCurrency: 'CNY',
        ),
      ),
    );
    final calendar = LedgerCalendar('America/New_York');
    final feb1 = calendar.startOfDate(LocalDate(2024, 2, 1));
    final feb29 = LocalDate(2024, 2, 29);
    final mar1 = LocalDate(2024, 3, 1);
    int localTime(LocalDate date, int hour, int minute) =>
        calendar.resolveLocalDateTime(date, hour, minute).scheduledAtMs;

    final cny = await h.createAccount(
      name: '人民币',
      currency: 'CNY',
      amount: 100000,
      openingTime: feb1,
      openingUtcOffsetMinutes: -300,
    );
    final cny2 = await h.createAccount(
      name: '人民币二',
      currency: 'CNY',
      amount: 50000,
      openingTime: feb1,
      openingUtcOffsetMinutes: -300,
    );
    final usd = await h.createAccount(
      name: '美元',
      currency: 'USD',
      amount: 10000,
      openingTime: feb1,
      openingUtcOffsetMinutes: -300,
    );
    final jpy = await h.createAccount(
      name: '日元',
      currency: 'JPY',
      amount: 500000,
      openingTime: feb1,
      openingUtcOffsetMinutes: -300,
    );
    await h.createAccount(
      name: '闰日开户',
      currency: 'CNY',
      amount: 22200,
      openingTime: localTime(feb29, 8, 0),
      openingUtcOffsetMinutes: -300,
    );
    final incomeRoot = await h.createCategory('收入根', kind: CategoryKind.income);
    final incomeCategory = await h.createCategory(
      '工资',
      kind: CategoryKind.income,
      parent: incomeRoot,
    );
    final expenseRoot = await h.createCategory(
      '支出根',
      kind: CategoryKind.expense,
    );
    final expenseCategory = await h.createCategory(
      '餐饮',
      kind: CategoryKind.expense,
      parent: expenseRoot,
    );
    final transferRoot = await h.createCategory(
      '转账根',
      kind: CategoryKind.transfer,
    );
    final transferCategory = await h.createCategory(
      '互转',
      kind: CategoryKind.transfer,
      parent: transferRoot,
    );
    final transactions = TransactionService(h.uow, ids: h.ids);

    success(
      await transactions.create(
        _transaction(
          id: h.ids.generate().value,
          kind: TransactionKind.income,
          accountId: cny,
          currency: 'CNY',
          amountMinor: 999999999999999,
          categoryId: incomeCategory,
          occurredAt: localTime(feb29, 20, 0),
          note: '闰日收入',
        ),
      ),
    );
    success(
      await transactions.create(
        _transaction(
          id: h.ids.generate().value,
          kind: TransactionKind.income,
          accountId: cny,
          currency: 'CNY',
          amountMinor: 1,
          categoryId: incomeCategory,
          occurredAt: localTime(feb29, 20, 1),
        ),
      ),
    );
    success(
      await transactions.create(
        _transaction(
          id: h.ids.generate().value,
          kind: TransactionKind.expense,
          accountId: cny,
          currency: 'CNY',
          amountMinor: 333333333333333,
          categoryId: expenseCategory,
          occurredAt: localTime(feb29, 23, 30),
          note: '跨 UTC 日期的当地闰日支出',
        ),
      ),
    );
    success(
      await transactions.create(
        _transaction(
          id: h.ids.generate().value,
          kind: TransactionKind.expense,
          accountId: usd,
          currency: 'USD',
          amountMinor: 12345,
          categoryId: expenseCategory,
          occurredAt: localTime(feb29, 12, 0),
        ),
      ),
    );
    success(
      await transactions.create(
        _transaction(
          id: h.ids.generate().value,
          kind: TransactionKind.income,
          accountId: jpy,
          currency: 'JPY',
          amountMinor: 500000,
          categoryId: incomeCategory,
          occurredAt: localTime(feb29, 10, 0),
        ),
      ),
    );
    success(
      await transactions.create(
        _transaction(
          id: h.ids.generate().value,
          kind: TransactionKind.transfer,
          accountId: cny,
          currency: 'CNY',
          amountMinor: 1000,
          counterAccountId: cny2,
          counterCurrency: 'CNY',
          counterAmountMinor: 1000,
          categoryId: transferCategory,
          occurredAt: localTime(feb29, 9, 0),
        ),
      ),
    );
    success(
      await transactions.create(
        _transaction(
          id: h.ids.generate().value,
          kind: TransactionKind.income,
          accountId: cny,
          currency: 'CNY',
          amountMinor: 888,
          categoryId: incomeCategory,
          occurredAt: localTime(mar1, 0, 15),
          note: '三月首日零点后',
        ),
      ),
    );

    final rates = ExchangeRateService(
      h.uow,
      ids: h.ids,
      reads: DriftExchangeRateRepository(h.db),
    );
    success(
      await rates.saveManual(
        ManualRate(
          baseCurrency: 'USD',
          quoteCurrency: 'CNY',
          decimalRate: '7',
          quotedAt: localTime(LocalDate(2024, 2, 1), 0, 0),
        ),
      ),
    );
    success(
      await rates.saveManual(
        ManualRate(
          baseCurrency: 'USD',
          quoteCurrency: 'CNY',
          decimalRate: '8',
          quotedAt: localTime(LocalDate(2024, 2, 20), 0, 0),
        ),
      ),
    );

    final service = TransactionCalendarService(
      DriftTransactionCalendarRepository(h.db),
      ValuationService(DriftExchangeRateRepository(h.db)),
      clock: h.clock,
    );
    final feb15 = localTime(LocalDate(2024, 2, 15), 12, 0);
    final feb = await service.loadMonth(
      CalendarMonthRequest(
        month: LocalDate(2024, 2, 1),
        filter: TransactionQuery(),
        valuationAsOf: feb15,
      ),
    );

    expect(feb.month, LocalDate(2024, 2, 1));
    expect(feb.timezone, 'America/New_York');
    expect(feb.targetCurrency, 'CNY');
    expect(feb.days, hasLength(29));
    expect(feb.days.keys.last, feb29);
    final leapDay = feb.day(feb29)!;
    expect(
      leapDay.transactions.map((transaction) => transaction.details.kind),
      containsAll([
        TransactionKind.transfer,
        TransactionKind.opening,
        TransactionKind.income,
        TransactionKind.expense,
      ]),
    );
    expect(
      leapDay.transactions.any(
        (transaction) => transaction.details.kind == TransactionKind.opening,
      ),
      isTrue,
    );
    expect(
      leapDay.transactions
          .singleWhere(
            (transaction) => transaction.details.note == '跨 UTC 日期的当地闰日支出',
          )
          .details
          .accountId,
      cny,
    );
    expect(
      feb.days.values
          .expand((day) => day.transactions)
          .any((transaction) => transaction.details.note == '三月首日零点后'),
      isFalse,
    );
    expect(leapDay.income.knownSubtotalMinor, BigInt.parse('1000000000000000'));
    expect(leapDay.expense.knownSubtotalMinor, BigInt.parse('333333333419748'));
    expect(feb.income.knownSubtotalMinor, leapDay.income.knownSubtotalMinor);
    expect(feb.expense.knownSubtotalMinor, leapDay.expense.knownSubtotalMinor);
    expect(feb.balance.knownSubtotalMinor, BigInt.parse('666666666580252'));
    expect(feb.income.isComplete, isFalse);
    expect(feb.income.unconverted.single.currency, 'JPY');
    expect(feb.income.unconverted.single.amountMinor, BigInt.from(500000));
    expect(feb.income.byOriginalCurrency['JPY'], BigInt.from(500000));
    expect(
      '${feb.income.unconverted.single.currency}|${feb.income.unconverted.single.amountMinor}',
      'JPY|500000',
    );
    expect(
      feb.quotesUsed.single.quotedAt,
      localTime(LocalDate(2024, 2, 1), 0, 0),
    );
    final empty = feb.day(LocalDate(2024, 2, 5))!;
    expect(empty.transactions, isEmpty);
    expect(empty.income.knownSubtotalMinor, BigInt.zero);
    expect(empty.income.isComplete, isTrue);

    final later = await service.loadMonth(
      CalendarMonthRequest(
        month: LocalDate(2024, 2, 1),
        filter: TransactionQuery(),
        valuationAsOf: localTime(LocalDate(2024, 2, 25), 12, 0),
      ),
    );
    expect(later.income.knownSubtotalMinor, BigInt.parse('1000000000000000'));
    expect(later.expense.knownSubtotalMinor, BigInt.parse('333333333432093'));
    expect(
      later.quotesUsed.single.quotedAt,
      localTime(LocalDate(2024, 2, 20), 0, 0),
    );

    final march = await service.loadMonth(
      CalendarMonthRequest(
        month: LocalDate(2024, 3, 1),
        filter: TransactionQuery(),
        valuationAsOf: feb15,
      ),
    );
    expect(march.days, hasLength(31));
    expect(march.day(mar1)!.transactions.single.details.note, '三月首日零点后');
    expect(march.income.knownSubtotalMinor, BigInt.from(888));
  });

  test('calendar month query shares account group, category, tag, kind and keyword filters with the transaction list', () async {
    final h = LedgerHarness();
    addTearDown(h.close);
    h.clock.nowMs = DateTime.utc(2024, 2, 20).millisecondsSinceEpoch;
    success(
      await h.bootstrap.createNewLedger(
        const CreateLedger(timezone: 'Asia/Shanghai', displayCurrency: 'CNY'),
      ),
    );
    final calendar = LedgerCalendar('Asia/Shanghai');
    final openingAt = calendar.startOfDate(LocalDate(2024, 1, 1));
    final groupId = success(
      await h.accounts.createGroup(
        CreateAccountGroup(
          details: const AccountDetails(
            name: '组合',
            currencyCode: '',
            accountType: AccountType.bank,
            nature: AccountNature.asset,
            iconKey: 'folder',
          ),
          subAccounts: [
            _opening(
              name: '组合人民币',
              currency: 'CNY',
              occurredAt: openingAt,
              amount: 100000,
              utcOffsetMinutes: 480,
            ),
            _opening(
              name: '组合美元',
              currency: 'USD',
              occurredAt: openingAt,
              amount: 20000,
              utcOffsetMinutes: 480,
              sortOrder: 1,
            ),
          ],
        ),
      ),
    );
    final children = (await h.accountReads.loadHierarchy()).childrenOf(groupId);
    final groupCny = children
        .singleWhere((account) => account.details.currencyCode == 'CNY')
        .id;
    final groupUsd = children
        .singleWhere((account) => account.details.currencyCode == 'USD')
        .id;
    final standalone = await h.createAccount(
      name: '独立账户',
      currency: 'CNY',
      amount: 50000,
      openingTime: openingAt,
      openingUtcOffsetMinutes: 480,
    );
    final expenseRoot = await h.createCategory(
      '支出根',
      kind: CategoryKind.expense,
    );
    final food = await h.createCategory(
      '餐饮',
      kind: CategoryKind.expense,
      parent: expenseRoot,
    );
    final transport = await h.createCategory(
      '交通',
      kind: CategoryKind.expense,
      parent: expenseRoot,
    );
    final incomeRoot = await h.createCategory('收入根', kind: CategoryKind.income);
    final salary = await h.createCategory(
      '工资',
      kind: CategoryKind.income,
      parent: incomeRoot,
    );
    final transferRoot = await h.createCategory(
      '转账根',
      kind: CategoryKind.transfer,
    );
    final move = await h.createCategory(
      '互转',
      kind: CategoryKind.transfer,
      parent: transferRoot,
    );
    final tagA = await h.createTag('标签A');
    final tagB = await h.createTag('标签B');
    final transactions = TransactionService(h.uow, ids: h.ids);
    int time(int day, int hour) => calendar
        .resolveLocalDateTime(LocalDate(2024, 2, day), hour, 0)
        .scheduledAtMs;

    Future<String> add({
      required TransactionKind kind,
      required String accountId,
      required String currency,
      required int amount,
      required String categoryId,
      required int occurredAt,
      String note = '',
      Set<String> tagIds = const {},
      String? counterAccountId,
      String? counterCurrency,
      int? counterAmount,
    }) async {
      final id = h.ids.generate().value;
      success(
        await transactions.create(
          _transaction(
            id: id,
            kind: kind,
            accountId: accountId,
            currency: currency,
            amountMinor: amount,
            categoryId: categoryId,
            occurredAt: occurredAt,
            note: note,
            tagIds: tagIds,
            counterAccountId: counterAccountId,
            counterCurrency: counterCurrency,
            counterAmountMinor: counterAmount,
            utcOffsetMinutes: 480,
          ),
        ),
      );
      return id;
    }

    final tx1 = await add(
      kind: TransactionKind.expense,
      accountId: groupCny,
      currency: 'CNY',
      amount: 1000,
      categoryId: food,
      occurredAt: time(10, 9),
      note: 'coffee beans',
      tagIds: {tagA},
    );
    final tx2 = await add(
      kind: TransactionKind.expense,
      accountId: groupCny,
      currency: 'CNY',
      amount: 2500,
      categoryId: transport,
      occurredAt: time(10, 10),
      note: 'taxi',
      tagIds: {tagB},
    );
    final tx3 = await add(
      kind: TransactionKind.income,
      accountId: groupUsd,
      currency: 'USD',
      amount: 1234,
      categoryId: salary,
      occurredAt: time(11, 9),
      note: 'salary',
      tagIds: {tagA},
    );
    final tx4 = await add(
      kind: TransactionKind.transfer,
      accountId: groupCny,
      currency: 'CNY',
      amount: 5000,
      counterAccountId: groupUsd,
      counterCurrency: 'USD',
      counterAmount: 700,
      categoryId: move,
      occurredAt: time(12, 9),
      note: 'exchange',
    );
    final tx5 = await add(
      kind: TransactionKind.expense,
      accountId: standalone,
      currency: 'CNY',
      amount: 300,
      categoryId: food,
      occurredAt: time(12, 10),
      note: 'coffee shop',
    );
    final tx6 = await add(
      kind: TransactionKind.income,
      accountId: groupUsd,
      currency: 'USD',
      amount: 100,
      categoryId: salary,
      occurredAt: time(13, 9),
      note: 'bonus',
      tagIds: {tagB},
    );

    final queries = DriftLedgerQueries(h.db);
    final service = TransactionCalendarService(
      DriftTransactionCalendarRepository(h.db),
      ValuationService(DriftExchangeRateRepository(h.db)),
      clock: h.clock,
    );
    final filters = <String, TransactionQuery>{
      'group child': TransactionQuery(accountIds: {groupCny}),
      'both group children': TransactionQuery(accountIds: {groupCny, groupUsd}),
      'category root': TransactionQuery(categoryIds: {expenseRoot}),
      'tag any': TransactionQuery(
        tagFilters: [
          TransactionTagFilter(
            tagIds: {tagA},
            mode: TransactionTagMatch.hasAny,
          ),
        ],
      ),
      'two tags all': TransactionQuery(
        tagFilters: [
          TransactionTagFilter(
            tagIds: {tagA, tagB},
            mode: TransactionTagMatch.hasAll,
          ),
        ],
      ),
      'keyword': TransactionQuery(noteKeyword: 'coffee'),
      'kind': TransactionQuery(kinds: {TransactionKind.transfer}),
      'combined': TransactionQuery(
        accountIds: {groupCny},
        categoryIds: {expenseRoot},
        kinds: {TransactionKind.expense},
        tagFilters: [
          TransactionTagFilter(
            tagIds: {tagA},
            mode: TransactionTagMatch.hasAll,
          ),
        ],
        noteKeyword: 'coffee',
      ),
      'none': TransactionQuery(matchNone: true),
      'excluded category': TransactionQuery(excludedCategoryIds: {expenseRoot}),
    };
    final expected = <String, Set<String>>{
      'group child': {tx1, tx2, tx4},
      'both group children': {tx1, tx2, tx3, tx4, tx6},
      'category root': {tx1, tx2, tx5},
      'tag any': {tx1, tx3},
      'two tags all': <String>{},
      'keyword': {tx1, tx5},
      'kind': {tx4},
      'combined': {tx1},
      'none': <String>{},
      'excluded category': {tx3, tx4, tx6},
    };
    for (final entry in filters.entries) {
      final listQuery = TransactionQuery(
        timezone: 'Asia/Shanghai',
        startDate: LocalDate(2024, 2, 1),
        endDateExclusive: LocalDate(2024, 3, 1),
        kinds: entry.value.kinds,
        accountIds: entry.value.accountIds,
        categoryIds: entry.value.categoryIds,
        excludedCategoryIds: entry.value.excludedCategoryIds,
        tagFilters: entry.value.tagFilters,
        noTags: entry.value.noTags,
        amount: entry.value.amount,
        noteKeyword: entry.value.noteKeyword,
        matchNone: entry.value.matchNone,
        limit: 500,
      );
      final listIds = (await queries.transactions(listQuery)).items
          .map((transaction) => transaction.id)
          .toSet();
      final month = await service.loadMonth(
        CalendarMonthRequest(
          month: LocalDate(2024, 2, 1),
          filter: entry.value,
          valuationAsOf: h.clock.nowMs,
        ),
      );
      final calendarIds = month.days.values
          .expand((day) => day.transactions)
          .map((transaction) => transaction.id)
          .toSet();
      expect(calendarIds, listIds, reason: entry.key);
      expect(calendarIds, expected[entry.key], reason: entry.key);
      for (final day in month.days.values) {
        for (final transaction in day.transactions) {
          expect(
            calendar.localDateAt(transaction.details.occurredAt),
            day.date,
            reason: entry.key,
          );
        }
      }
    }
  });
}
