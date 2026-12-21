import '../../core/errors/app_failure.dart';
import '../../core/time/clock.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/account.dart';
import '../entities/logical_transaction.dart';
import '../entities/statistics.dart';
import '../entities/trend.dart';
import '../entities/valuation.dart';
import '../repositories/report_repository.dart';
import '../value_objects/currency.dart';
import '../value_objects/report_request.dart';
import '../value_objects/trend_request.dart';
import 'valuation_service.dart';

final class StatisticsService {
  const StatisticsService(
    this.repository,
    this.valuation, {
    this.clock = const SystemClock(),
  });
  final ReportRepository repository;
  final ValuationService valuation;
  final Clock clock;

  Future<IncomeExpenseReport> incomeExpense(ReportRequest request) async {
    final data = await repository.loadSnapshot();
    final scope = _scope(data, request);
    return _incomeExpense(data, scope, _quotes(data, scope));
  }

  Future<CategoryReport> byCategory(ReportRequest request) async =>
      _grouped(request, ReportDimension.category);
  Future<AccountReport> byAccount(ReportRequest request) async =>
      _grouped(request, ReportDimension.account);
  Future<AssetReport> assets(AssetReportRequest request) async {
    final data = await repository.loadSnapshot();
    final scope = _scope(data, request.asReportRequest());
    return _assets(data, scope, _quotes(data, scope));
  }

  Future<CashFlowTrendReport> cashFlowTrend(
    CashFlowTrendRequest request,
  ) async {
    final data = await repository.loadSnapshot();
    final scope = _scope(data, request.asReportRequest());
    final quotes = _quotes(data, scope);
    return _cashFlowTrend(data, scope, quotes, request.granularity);
  }

  Future<AssetTrendReport> assetTrend(AssetTrendRequest request) async {
    final data = await repository.loadSnapshot();
    final scope = _scope(data, request.asReportRequest());
    final quotes = _quotes(data, scope);
    return _assetTrend(data, scope, quotes, request.granularity);
  }

  /// One event contains a coherent month, holdings, metadata, settings and quotes.
  /// Overview always uses the current full ledger month; custom ranges belong to reports.
  Stream<OverviewSnapshot> watchOverview(ReportRequest request) =>
      repository.watchChanges().asyncMap((_) async {
        final data = await repository.loadSnapshot();
        final scope = _scope(data, request, currentMonth: true);
        final quotes = _quotes(data, scope);
        final recent =
            data.transactions
                .where((t) => _contains(data, scope, t, ordinaryOnly: false))
                .toList()
              ..sort((a, b) {
                final time = b.details.occurredAt.compareTo(
                  a.details.occurredAt,
                );
                return time != 0 ? time : b.id.compareTo(a.id);
              });
        return OverviewSnapshot(
          scope: scope,
          assets: _assets(data, scope, quotes),
          month: _incomeExpense(data, scope, quotes),
          recentTransactions: recent.take(request.recentLimit),
        );
      });

  ReportScope _scope(
    ReportDataSnapshot data,
    ReportRequest request, {
    bool currentMonth = false,
  }) {
    final settings = {for (final s in data.settings) s.key: s.value};
    final zone =
        request.timezone ?? settings['ledger.timezone'] as String? ?? 'Etc/UTC';
    final calendar = LedgerCalendar(zone);
    final target =
        request.targetCurrency ??
        settings['display.currency'] as String? ??
        'CNY';
    Currency(target);
    final now = clock.nowMs;
    if (now < 0) throw const ValidationFailure('Invalid report clock.');
    final today = calendar.localDateAt(now);
    final start = !currentMonth && request.startDate != null
        ? request.startDate!
        : LocalDate(today.year, today.month, 1);
    final end = !currentMonth && request.endDateExclusive != null
        ? request.endDateExclusive!
        : today.month == 12
        ? LocalDate(today.year + 1, 1, 1)
        : LocalDate(today.year, today.month + 1, 1);
    final saved = settings['reports.default_scope'] as Map? ?? {};
    final requestedIds =
        request.accountIds ??
        (saved['accountIds'] as List?)?.cast<String>().toSet();
    final live = {
      for (final a in data.accounts.where(
        (a) => a.kind == 'leaf' && !a.metadata.isDeleted,
      ))
        a.id: a,
    };
    final selected = requestedIds == null
        ? live.values
              .where((a) => a.details.includeInStatistics)
              .map((a) => a.id)
              .toSet()
        : requestedIds.intersection(live.keys.toSet());
    final exclusions =
        request.excludedCategoryIds ??
        (saved['excludedCategoryIds'] as List?)?.cast<String>().toSet() ??
        <String>{};
    final excluded = {...exclusions};
    final roots = {...excluded};
    for (final c in data.categories) {
      if (!c.metadata.isDeleted && roots.contains(c.details.parentId)) {
        excluded.add(c.id);
      }
    }
    return ReportScope(
      timezone: zone,
      startDate: start,
      endDateExclusive: end,
      utcRange: calendar.between(start, end),
      accountIds: selected,
      excludedCategoryIds: excluded,
      hiddenAccountIds: selected.where((id) {
        final account = live[id]!;
        if (account.details.isHidden) return true;
        final parentId = account.parentId;
        return parentId != null && live[parentId]?.details.isHidden == true;
      }).toSet(),
      unavailableAccountIds: requestedIds?.difference(live.keys.toSet()) ?? {},
      tagFilters: request.tagFilters,
      noTags: request.noTags,
      usesDefaultAccounts: requestedIds == null,
      categoryLevel: request.categoryLevel,
      targetCurrency: target,
      valuationAsOf: request.valuationAsOf ?? now,
    );
  }

  bool _contains(
    ReportDataSnapshot data,
    ReportScope scope,
    LogicalTransaction transaction, {
    bool ordinaryOnly = true,
  }) => scope.contains(
    transaction,
    ordinaryOnly: ordinaryOnly,
    tagIds: data.liveTransactionTagIds[transaction.id] ?? const {},
  );

  ValuationSnapshot _quotes(ReportDataSnapshot data, ReportScope scope) =>
      valuation.snapshotFromRates(
        scope.targetCurrency,
        scope.valuationAsOf,
        data.rates,
      );
  ValuedAmount _sum(Iterable<ValuedAmount> amounts, ReportScope scope) =>
      ValuedAmount.combine(
        amounts,
        targetCurrency: scope.targetCurrency,
        valuationAsOf: scope.valuationAsOf,
      );
  ValuedAmount _value(LogicalTransaction t, ValuationSnapshot quotes) =>
      valuation.convert(
        ValuationItem(
          itemId: t.id,
          currency: t.details.currencyCode,
          amountMinor: BigInt.from(t.details.amountMinor),
        ),
        quotes,
      );

  IncomeExpenseReport _incomeExpense(
    ReportDataSnapshot data,
    ReportScope scope,
    ValuationSnapshot quotes,
  ) {
    final facts = data.transactions
        .where((t) => _contains(data, scope, t))
        .toList();
    final values = {for (final t in facts) t.id: _value(t, quotes)};
    final income = _sum(
      facts
          .where((t) => t.details.kind == TransactionKind.income)
          .map((t) => values[t.id]!),
      scope,
    );
    final expense = _sum(
      facts
          .where((t) => t.details.kind == TransactionKind.expense)
          .map((t) => values[t.id]!),
      scope,
    );
    return IncomeExpenseReport(
      scope: scope,
      income: income,
      expense: expense,
      balance: _sum([income, expense.negated()], scope),
      itemValues: Map.unmodifiable(values),
    );
  }

  AssetReport _assets(
    ReportDataSnapshot data,
    ReportScope scope,
    ValuationSnapshot quotes,
  ) {
    final projections = {for (final p in data.projections) p.accountId: p};
    final accounts = <AccountAsset>[];
    for (final a in data.accounts.where(
      (a) => scope.accountIds.contains(a.id),
    )) {
      final p = projections[a.id];
      if (p == null) {
        throw const IntegrityFailure('A selected leaf projection is missing.');
      }
      accounts.add(
        AccountAsset(
          account: a,
          balanceMinor: p.balanceMinor,
          value: valuation.convert(
            ValuationItem(
              itemId: a.id,
              currency: a.details.currencyCode,
              amountMinor: BigInt.from(p.balanceMinor),
            ),
            quotes,
          ),
        ),
      );
    }
    final assets = _sum(
      accounts
          .where((a) => a.account.details.nature == AccountNature.asset)
          .map((a) => a.value),
      scope,
    );
    final liabilities = _sum(
      accounts
          .where((a) => a.account.details.nature == AccountNature.liability)
          .map((a) => a.value),
      scope,
    ).negated();
    return AssetReport(
      scope: scope,
      assets: assets,
      liabilities: liabilities,
      netAssets: _sum([assets, liabilities.negated()], scope),
      accounts: accounts,
    );
  }

  CashFlowTrendReport _cashFlowTrend(
    ReportDataSnapshot data,
    ReportScope scope,
    ValuationSnapshot quotes,
    TrendGranularity granularity,
  ) {
    final periods = _trendPeriods(
      scope.startDate,
      scope.endDateExclusive,
      granularity,
    );
    if (scope.accountIds.isEmpty || periods.isEmpty) {
      return CashFlowTrendReport(
        scope: scope,
        granularity: granularity,
        points: const [],
      );
    }
    final buckets = {
      for (final period in periods) period.key: _CashFlowBucket(),
    };
    final calendar = LedgerCalendar(scope.timezone);
    for (final transaction in data.transactions) {
      if (!_contains(data, scope, transaction, ordinaryOnly: false)) continue;
      final details = transaction.details;
      if (details.kind == TransactionKind.opening) continue;
      final localDate = calendar.localDateAt(details.occurredAt);
      final periodKey = _periodKeyForDate(localDate, granularity);
      final bucket = buckets[periodKey];
      if (bucket == null) continue;
      switch (details.kind) {
        case TransactionKind.opening:
          break;
        case TransactionKind.income:
          final value = _value(transaction, quotes);
          bucket.income.add(value);
          bucket.inflows.add(value);
        case TransactionKind.expense:
          final value = _value(transaction, quotes);
          bucket.expense.add(value);
          bucket.outflows.add(value);
        case TransactionKind.transfer:
          final sourceSelected = scope.accountIds.contains(details.accountId);
          final targetId = details.counterAccountId;
          final targetSelected =
              targetId != null && scope.accountIds.contains(targetId);
          if (sourceSelected && !targetSelected) {
            bucket.outflows.add(
              valuation.convert(
                ValuationItem(
                  itemId: transaction.id,
                  currency: details.currencyCode,
                  amountMinor: BigInt.from(details.amountMinor),
                ),
                quotes,
              ),
            );
          } else if (!sourceSelected && targetSelected) {
            final currency = details.counterCurrencyCode;
            final amount = details.counterAmountMinor;
            if (currency == null || amount == null) {
              throw const IntegrityFailure(
                'A transfer is missing its counter leg.',
              );
            }
            bucket.inflows.add(
              valuation.convert(
                ValuationItem(
                  itemId: transaction.id,
                  currency: currency,
                  amountMinor: BigInt.from(amount),
                ),
                quotes,
              ),
            );
          }
      }
    }
    final points = <CashFlowTrendPoint>[];
    for (final period in periods) {
      final bucket = buckets[period.key]!;
      final totalIncome = _sum(bucket.income, scope);
      final totalExpense = _sum(bucket.expense, scope);
      final totalInflows = _sum(bucket.inflows, scope);
      final totalOutflows = _sum(bucket.outflows, scope);
      points.add(
        CashFlowTrendPoint(
          period: period,
          totalIncome: totalIncome,
          totalExpense: totalExpense,
          netIncome: _sum([totalIncome, totalExpense.negated()], scope),
          totalInflows: totalInflows,
          totalOutflows: totalOutflows,
          netCashFlow: _sum([totalInflows, totalOutflows.negated()], scope),
        ),
      );
    }
    return CashFlowTrendReport(
      scope: scope,
      granularity: granularity,
      points: points,
    );
  }

  AssetTrendReport _assetTrend(
    ReportDataSnapshot data,
    ReportScope scope,
    ValuationSnapshot quotes,
    TrendGranularity granularity,
  ) {
    final periods = _trendPeriods(
      scope.startDate,
      scope.endDateExclusive,
      granularity,
    );
    if (scope.accountIds.isEmpty || periods.isEmpty) {
      return AssetTrendReport(
        scope: scope,
        granularity: granularity,
        points: const [],
      );
    }
    final accounts =
        data.accounts
            .where(
              (account) =>
                  account.kind == 'leaf' &&
                  !account.metadata.isDeleted &&
                  scope.accountIds.contains(account.id),
            )
            .toList()
          ..sort((a, b) {
            final order = a.details.sortOrder.compareTo(b.details.sortOrder);
            return order != 0 ? order : a.id.compareTo(b.id);
          });
    final calendar = LedgerCalendar(scope.timezone);
    final postings = <String, List<_BalancePosting>>{};
    void addPosting(
      String accountId,
      BigInt deltaMinor,
      int occurredAt,
      LocalDate localDate,
      String transactionId,
      String leg,
    ) {
      if (!scope.accountIds.contains(accountId)) return;
      postings
          .putIfAbsent(accountId, () => [])
          .add(
            _BalancePosting(
              occurredAt: occurredAt,
              localDate: localDate,
              transactionId: transactionId,
              leg: leg,
              deltaMinor: deltaMinor,
            ),
          );
    }

    for (final transaction in data.transactions) {
      if (transaction.metadata.isDeleted) continue;
      final details = transaction.details;
      if (details.occurredAt >= scope.utcRange.endExclusiveMs) continue;
      final localDate = calendar.localDateAt(details.occurredAt);
      final amount = BigInt.from(details.amountMinor);
      switch (details.kind) {
        case TransactionKind.opening:
        case TransactionKind.income:
          addPosting(
            details.accountId,
            amount,
            details.occurredAt,
            localDate,
            transaction.id,
            'primary',
          );
        case TransactionKind.expense:
          addPosting(
            details.accountId,
            -amount,
            details.occurredAt,
            localDate,
            transaction.id,
            'primary',
          );
        case TransactionKind.transfer:
          addPosting(
            details.accountId,
            -amount,
            details.occurredAt,
            localDate,
            transaction.id,
            'primary',
          );
          final targetId = details.counterAccountId;
          final targetCurrency = details.counterCurrencyCode;
          final targetAmount = details.counterAmountMinor;
          if (targetId == null ||
              targetCurrency == null ||
              targetAmount == null) {
            throw const IntegrityFailure(
              'A transfer is missing its counter leg.',
            );
          }
          addPosting(
            targetId,
            BigInt.from(targetAmount),
            details.occurredAt,
            localDate,
            transaction.id,
            'counter',
          );
      }
    }
    for (final list in postings.values) {
      list.sort((a, b) {
        final date = a.localDate.compareTo(b.localDate);
        if (date != 0) return date;
        final time = a.occurredAt.compareTo(b.occurredAt);
        if (time != 0) return time;
        final transaction = a.transactionId.compareTo(b.transactionId);
        return transaction != 0 ? transaction : a.leg.compareTo(b.leg);
      });
    }

    final runningBalance = <String, BigInt>{};
    final postingIndex = <String, int>{};
    for (final account in accounts) {
      final list = postings[account.id] ?? const <_BalancePosting>[];
      var index = 0;
      var balance = BigInt.zero;
      while (index < list.length &&
          list[index].localDate.compareTo(scope.startDate) < 0) {
        balance += list[index].deltaMinor;
        index++;
      }
      runningBalance[account.id] = balance;
      postingIndex[account.id] = index;
    }

    final points = <AssetTrendPoint>[];
    for (final period in periods) {
      final accountBalances = <TrendAccountBalance>[];
      for (final account in accounts) {
        final list = postings[account.id] ?? const <_BalancePosting>[];
        var index = postingIndex[account.id]!;
        var balance = runningBalance[account.id]!;
        while (index < list.length &&
            list[index].localDate.compareTo(period.endDateExclusive) < 0) {
          balance += list[index].deltaMinor;
          index++;
        }
        runningBalance[account.id] = balance;
        postingIndex[account.id] = index;
        accountBalances.add(
          TrendAccountBalance(
            account: account,
            balanceMinor: balance,
            value: valuation.convert(
              ValuationItem(
                itemId: account.id,
                currency: account.details.currencyCode,
                amountMinor: balance,
              ),
              quotes,
            ),
          ),
        );
      }
      final assets = _sum(
        accountBalances
            .where((item) => item.account.details.nature == AccountNature.asset)
            .map((item) => item.value),
        scope,
      );
      final liabilities = _sum(
        accountBalances
            .where(
              (item) => item.account.details.nature == AccountNature.liability,
            )
            .map((item) => item.value),
        scope,
      ).negated();
      points.add(
        AssetTrendPoint(
          period: period,
          assets: assets,
          liabilities: liabilities,
          netAssets: _sum([assets, liabilities.negated()], scope),
          accounts: accountBalances,
        ),
      );
    }
    return AssetTrendReport(
      scope: scope,
      granularity: granularity,
      points: points,
    );
  }

  Future<GroupedReport> _grouped(
    ReportRequest request,
    ReportDimension dimension,
  ) async {
    final data = await repository.loadSnapshot();
    final scope = _scope(data, request);
    final quotes = _quotes(data, scope);
    final categories = {for (final c in data.categories) c.id: c};
    final accounts = {for (final a in data.accounts) a.id: a};
    final buckets = <String, List<LogicalTransaction>>{};
    final labels = <String, String>{};
    final values = <String, ValuedAmount>{};
    for (final t in data.transactions.where(
      (t) => _contains(data, scope, t) && t.details.kind == request.groupKind,
    )) {
      String id, label;
      if (dimension == ReportDimension.account) {
        id = t.details.accountId;
        label = accounts[id]!.details.name;
      } else {
        var category = categories[t.details.categoryId];
        if (category == null) {
          throw const IntegrityFailure(
            'Report fact references a missing category.',
          );
        }
        if (scope.categoryLevel == 1 && category.details.parentId != null) {
          category = categories[category.details.parentId];
          if (category == null) {
            throw const IntegrityFailure('Report category parent is missing.');
          }
        }
        id = category.id;
        label = category.details.name;
      }
      buckets.putIfAbsent(id, () => []).add(t);
      labels[id] = label;
      values[t.id] = _value(t, quotes);
    }
    final amounts = {
      for (final e in buckets.entries)
        e.key: _sum(e.value.map((t) => values[t.id]!), scope),
    };
    var positiveBase = BigInt.zero;
    for (final a in amounts.values) {
      if (a.knownSubtotalMinor > BigInt.zero) {
        positiveBase += a.knownSubtotalMinor;
      }
    }
    ReportGroup group(String id, Set<String> ids, {bool other = false}) {
      final amount = _sum(ids.map((id) => amounts[id]!), scope);
      final itemIds = {for (final id in ids) ...buckets[id]!.map((t) => t.id)};
      return ReportGroup(
        id: id,
        label: other ? '其他' : labels[id]!,
        amount: amount,
        share:
            amount.knownSubtotalMinor > BigInt.zero &&
                positiveBase > BigInt.zero
            ? PositiveShare(amount.knownSubtotalMinor, positiveBase)
            : null,
        itemIds: itemIds,
        isOther: other,
        drilldown: scope.query(
          kinds: {request.groupKind},
          categoryIds: dimension == ReportDimension.category ? ids : {},
          accounts: dimension == ReportDimension.account ? ids : null,
        ),
      );
    }

    final ordered = amounts.keys.toList()
      ..sort((a, b) {
        final amount = amounts[b]!.knownSubtotalMinor.compareTo(
          amounts[a]!.knownSubtotalMinor,
        );
        return amount != 0 ? amount : a.compareTo(b);
      });
    final positive = ordered
        .where((id) => amounts[id]!.knownSubtotalMinor > BigInt.zero)
        .toList();
    final nonpositive = ordered.where(
      (id) => amounts[id]!.knownSubtotalMinor <= BigInt.zero,
    );
    final limit = request.topN ?? positive.length;
    final groups = [
      for (final id in positive.take(limit)) group(id, {id}),
    ];
    if (positive.length > limit) {
      groups.add(group('other', positive.skip(limit).toSet(), other: true));
    }
    groups.addAll(nonpositive.map((id) => group(id, {id})));
    return GroupedReport(
      scope: scope,
      dimension: dimension,
      kind: request.groupKind,
      groups: groups,
      netTotal: _sum(values.values, scope),
      positiveBase: positiveBase,
      itemValues: values,
    );
  }
}

final class _CashFlowBucket {
  final income = <ValuedAmount>[];
  final expense = <ValuedAmount>[];
  final inflows = <ValuedAmount>[];
  final outflows = <ValuedAmount>[];
}

final class _BalancePosting {
  const _BalancePosting({
    required this.occurredAt,
    required this.localDate,
    required this.transactionId,
    required this.leg,
    required this.deltaMinor,
  });

  final int occurredAt;
  final LocalDate localDate;
  final String transactionId;
  final String leg;
  final BigInt deltaMinor;
}

LocalDate _periodAnchor(LocalDate date, TrendGranularity granularity) =>
    switch (granularity) {
      TrendGranularity.day => date,
      TrendGranularity.month => LocalDate(date.year, date.month, 1),
      TrendGranularity.quarter => LocalDate(
        date.year,
        ((date.month - 1) ~/ 3) * 3 + 1,
        1,
      ),
      TrendGranularity.year => LocalDate(date.year, 1, 1),
    };

LocalDate _nextPeriodAnchor(LocalDate anchor, TrendGranularity granularity) =>
    switch (granularity) {
      TrendGranularity.day => anchor.next,
      TrendGranularity.month =>
        anchor.month == 12
            ? LocalDate(anchor.year + 1, 1, 1)
            : LocalDate(anchor.year, anchor.month + 1, 1),
      TrendGranularity.quarter =>
        anchor.month == 10
            ? LocalDate(anchor.year + 1, 1, 1)
            : LocalDate(anchor.year, anchor.month + 3, 1),
      TrendGranularity.year => LocalDate(anchor.year + 1, 1, 1),
    };

String _periodKeyForAnchor(
  LocalDate anchor,
  TrendGranularity granularity,
) => switch (granularity) {
  TrendGranularity.day => anchor.toString(),
  TrendGranularity.month =>
    '${anchor.year.toString().padLeft(4, '0')}-${anchor.month.toString().padLeft(2, '0')}',
  TrendGranularity.quarter =>
    '${anchor.year.toString().padLeft(4, '0')}-Q${((anchor.month - 1) ~/ 3) + 1}',
  TrendGranularity.year => anchor.year.toString().padLeft(4, '0'),
};

String _periodKeyForDate(LocalDate date, TrendGranularity granularity) =>
    _periodKeyForAnchor(_periodAnchor(date, granularity), granularity);

List<TrendPeriod> _trendPeriods(
  LocalDate startDate,
  LocalDate endDateExclusive,
  TrendGranularity granularity,
) {
  if (startDate.compareTo(endDateExclusive) >= 0) return const [];
  final periods = <TrendPeriod>[];
  var anchor = _periodAnchor(startDate, granularity);
  while (anchor.compareTo(endDateExclusive) < 0) {
    final naturalEnd = _nextPeriodAnchor(anchor, granularity);
    final clippedStart = anchor.compareTo(startDate) < 0 ? startDate : anchor;
    final clippedEnd = naturalEnd.compareTo(endDateExclusive) > 0
        ? endDateExclusive
        : naturalEnd;
    periods.add(
      TrendPeriod(
        anchorDate: anchor,
        startDate: clippedStart,
        endDateExclusive: clippedEnd,
        granularity: granularity,
      ),
    );
    anchor = naturalEnd;
  }
  return periods;
}
