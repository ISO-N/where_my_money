import 'dart:async';
import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../../core/time/clock.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/entities/exchange_rate.dart';
import '../../domain/entities/logical_transaction.dart';
import '../../domain/entities/statistics.dart';
import '../../domain/entities/valuation.dart';
import '../../domain/repositories/exchange_rate_repository.dart';
import '../../domain/repositories/report_repository.dart';
import '../../domain/services/statistics_service.dart';
import '../../domain/services/valuation_service.dart';
import '../../domain/value_objects/report_request.dart';
import 'backup_codec.dart';

final class BackupReportSpec {
  const BackupReportSpec({
    required this.startDate,
    required this.endDateExclusive,
    required this.timezone,
    required this.valuationAsOf,
  });

  final LocalDate startDate;
  final LocalDate endDateExclusive;
  final String timezone;
  final int valuationAsOf;

  Map<String, Object?> toJson() => {
    'startDate': startDate.toString(),
    'endDateExclusive': endDateExclusive.toString(),
    'timezone': timezone,
    'accountIds': null,
    'excludedCategoryIds': null,
    'categoryLevel': 2,
    'targetCurrency': null,
    'valuationAsOf': valuationAsOf,
  };

  ReportRequest toReportRequest({
    int categoryLevel = 2,
    TransactionKind groupKind = TransactionKind.expense,
  }) => ReportRequest(
    startDate: startDate,
    endDateExclusive: endDateExclusive,
    timezone: timezone,
    accountIds: null,
    excludedCategoryIds: null,
    categoryLevel: categoryLevel,
    targetCurrency: null,
    valuationAsOf: valuationAsOf,
    groupKind: groupKind,
  );
}

BackupReportSpec backupReportSpecAt({
  required int snapshotAtMs,
  required String timezone,
}) {
  if (snapshotAtMs < 0) {
    throw const IntegrityFailure('Snapshot time cannot be negative.');
  }
  final calendar = LedgerCalendar(timezone);
  final today = calendar.localDateAt(snapshotAtMs);
  final start = LocalDate(today.year, today.month, 1);
  final end = today.month == 12
      ? LocalDate(today.year + 1, 1, 1)
      : LocalDate(today.year, today.month + 1, 1);
  return BackupReportSpec(
    startDate: start,
    endDateExclusive: end,
    timezone: timezone,
    valuationAsOf: snapshotAtMs,
  );
}

BackupReportSpec parseBackupReportSpec(Object? value, {required String path}) {
  if (value is! Map<String, Object?>) {
    throw BackupIncompatible('$path must be a JSON object.');
  }
  const keys = {
    'startDate',
    'endDateExclusive',
    'timezone',
    'accountIds',
    'excludedCategoryIds',
    'categoryLevel',
    'targetCurrency',
    'valuationAsOf',
  };
  if (value.length != keys.length ||
      value.keys.any((key) => !keys.contains(key)) ||
      value['accountIds'] != null ||
      value['excludedCategoryIds'] != null ||
      value['targetCurrency'] != null ||
      value['categoryLevel'] != 2 ||
      value['valuationAsOf'] is! int ||
      (value['valuationAsOf'] as int) < 0) {
    throw BackupIncompatible('$path has an unsupported request shape.');
  }
  final timezone = value['timezone'];
  if (timezone is! String) {
    throw BackupIncompatible('$path timezone must be a string.');
  }
  try {
    LedgerCalendar(timezone);
  } on AppFailure catch (error) {
    throw BackupIncompatible('$path has an invalid timezone.', cause: error);
  }
  final startDate = _parseDate(value['startDate'], '$path.startDate');
  final endDateExclusive = _parseDate(
    value['endDateExclusive'],
    '$path.endDateExclusive',
  );
  if (startDate.compareTo(endDateExclusive) > 0) {
    throw BackupIncompatible('$path has a reversed date range.');
  }
  return BackupReportSpec(
    startDate: startDate,
    endDateExclusive: endDateExclusive,
    timezone: timezone,
    valuationAsOf: value['valuationAsOf'] as int,
  );
}

LocalDate _parseDate(Object? value, String path) {
  if (value is! String) {
    throw BackupIncompatible('$path must be a string.');
  }
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) {
    throw BackupIncompatible('$path is not YYYY-MM-DD.');
  }
  try {
    return LocalDate(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  } on AppFailure catch (error) {
    throw BackupIncompatible('$path is not a valid date.', cause: error);
  }
}

String canonicalJsonEncode(Object? value) {
  Object? canonical(Object? current) {
    if (current is Map) {
      final keys = current.keys.map((key) => key as String).toList()..sort();
      return <String, Object?>{
        for (final key in keys) key: canonical(current[key]),
      };
    }
    if (current is Iterable) {
      return current.map(canonical).toList();
    }
    return current;
  }

  return jsonEncode(canonical(value));
}

final class BackupReportDocument {
  const BackupReportDocument({
    required this.request,
    required this.businessResult,
    required this.statisticsFingerprint,
  });

  final BackupReportSpec request;
  final Map<String, Object?> businessResult;
  final String statisticsFingerprint;

  Map<String, Object?> toJson() => {
    'formatVersion': 1,
    'request': request.toJson(),
    'valuationAsOf': request.valuationAsOf,
    'summary': businessResult,
    'statisticsFingerprint': statisticsFingerprint,
  };
}

Future<BackupReportDocument> computeBackupReport({
  required ReportDataSnapshot data,
  required BackupReportSpec spec,
  required int snapshotAtMs,
}) async {
  final repository = _SnapshotReportRepository(data);
  final valuation = ValuationService(_SnapshotRateRepository(data.rates));
  final statistics = StatisticsService(
    repository,
    valuation,
    clock: _FixedClock(snapshotAtMs),
  );
  final income = await statistics.incomeExpense(
    spec.toReportRequest(groupKind: TransactionKind.income),
  );
  final assets = await statistics.assets(
    AssetReportRequest(
      accountIds: null,
      targetCurrency: null,
      valuationAsOf: spec.valuationAsOf,
    ),
  );
  final categories = <String, Object?>{};
  for (final kind in [TransactionKind.income, TransactionKind.expense]) {
    categories[kind.name] = {
      'level1': _groupedReport(
        await statistics.byCategory(
          spec.toReportRequest(categoryLevel: 1, groupKind: kind),
        ),
      ),
      'level2': _groupedReport(
        await statistics.byCategory(
          spec.toReportRequest(categoryLevel: 2, groupKind: kind),
        ),
      ),
    };
  }
  final missing = _missingQuotes([
    ...income.income.unconverted,
    ...income.expense.unconverted,
    ...assets.assets.unconverted,
    ...assets.liabilities.unconverted,
  ]);
  final business = <String, Object?>{
    'request': spec.toJson(),
    'scope': _scope(income.scope),
    'month': {
      'income': _valuedAmount(income.income),
      'expense': _valuedAmount(income.expense),
      'balance': _valuedAmount(income.balance),
    },
    'assets': {
      'assets': _valuedAmount(assets.assets),
      'liabilities': _valuedAmount(assets.liabilities),
      'netAssets': _valuedAmount(assets.netAssets),
      'accounts': [
        for (final account in [
          ...assets.accounts,
        ]..sort((left, right) => left.account.id.compareTo(right.account.id)))
          {
            'accountId': account.account.id,
            'currency': account.account.details.currencyCode,
            'balanceMinor': account.balanceMinor.toString(),
            'value': _valuedAmount(account.value),
          },
      ],
    },
    'categories': categories,
    'missingQuotes': missing,
  };
  final fingerprint = sha256String(canonicalJsonEncode(business));
  return BackupReportDocument(
    request: spec,
    businessResult: business,
    statisticsFingerprint: fingerprint,
  );
}

void validateBackupReportDocument(
  BackupReportDocument expected,
  Object? raw, {
  required String path,
}) {
  if (raw is! Map<String, Object?>) {
    throw BackupIncompatible('$path must be a JSON object.');
  }
  final request = parseBackupReportSpec(raw['request'], path: '$path.request');
  final fingerprint = raw['statisticsFingerprint'];
  final summary = raw['summary'];
  if (raw['formatVersion'] != 1 ||
      raw['valuationAsOf'] is! int ||
      raw['valuationAsOf'] != request.valuationAsOf ||
      fingerprint is! String ||
      summary is! Map<String, Object?> ||
      canonicalJsonEncode(request.toJson()) !=
          canonicalJsonEncode(expected.request.toJson()) ||
      canonicalJsonEncode(summary) !=
          canonicalJsonEncode(expected.businessResult) ||
      fingerprint != expected.statisticsFingerprint) {
    throw BackupIncompatible(
      '$path differs from independently rebuilt reports.',
    );
  }
}

Map<String, Object?> _scope(ReportScope scope) => {
  'timezone': scope.timezone,
  'startDate': scope.startDate.toString(),
  'endDateExclusive': scope.endDateExclusive.toString(),
  'utcStart': scope.utcRange.startInclusiveMs,
  'utcEnd': scope.utcRange.endExclusiveMs,
  'accountIds': [...scope.accountIds]..sort(),
  'excludedCategoryIds': [...scope.excludedCategoryIds]..sort(),
  'hiddenAccountIds': [...scope.hiddenAccountIds]..sort(),
  'unavailableAccountIds': [...scope.unavailableAccountIds]..sort(),
  'usesDefaultAccounts': scope.usesDefaultAccounts,
  'categoryLevel': scope.categoryLevel,
  'targetCurrency': scope.targetCurrency,
  'valuationAsOf': scope.valuationAsOf,
};

Map<String, Object?> _valuedAmount(ValuedAmount amount) => {
  'targetCurrency': amount.targetCurrency,
  'knownSubtotalMinor': amount.knownSubtotalMinor.toString(),
  'byOriginalCurrency': {
    for (final key in amount.byOriginalCurrency.keys.toList()..sort())
      key: amount.byOriginalCurrency[key]!.toString(),
  },
  'unconverted': [
    for (final missing
        in [...amount.unconverted]..sort((left, right) {
          final currency = left.currency.compareTo(right.currency);
          return currency != 0 ? currency : left.reason.compareTo(right.reason);
        }))
      {
        'currency': missing.currency,
        'amountMinor': missing.amountMinor.toString(),
        'reason': missing.reason,
        'itemIds': [...missing.itemIds]..sort(),
      },
  ],
  'valuationAsOf': amount.valuationAsOf,
  'quotesUsed': [
    for (final quote in [
      ...amount.quotesUsed,
    ]..sort((left, right) => left.identity.compareTo(right.identity)))
      {
        'id': quote.id,
        'revision': quote.revision.toString(),
        'quotedAt': quote.quotedAt,
        'source': quote.source,
        'inverted': quote.inverted,
        'numerator': quote.ratio.numerator.toString(),
        'denominator': quote.ratio.denominator.toString(),
      },
  ],
};

Map<String, Object?> _groupedReport(GroupedReport report) => {
  'dimension': report.dimension.name,
  'kind': report.kind.name,
  'netTotal': _valuedAmount(report.netTotal),
  'positiveBase': report.positiveBase.toString(),
  'groups': [
    for (final group in report.groups)
      {
        'id': group.id,
        'label': group.label,
        'amount': _valuedAmount(group.amount),
        'shareNumerator': group.share?.numerator.toString(),
        'shareDenominator': group.share?.denominator.toString(),
        'itemIds': [...group.itemIds]..sort(),
        'isOther': group.isOther,
      },
  ],
};

List<Map<String, Object?>> _missingQuotes(Iterable<UnconvertedAmount> values) {
  final aggregate = <String, UnconvertedAmount>{};
  for (final value in values) {
    final key = '${value.currency}:${value.reason}';
    final previous = aggregate[key];
    aggregate[key] = UnconvertedAmount(
      currency: value.currency,
      amountMinor: (previous?.amountMinor ?? BigInt.zero) + value.amountMinor,
      itemIds: {...?previous?.itemIds, ...value.itemIds},
      reason: value.reason,
    );
  }
  final keys = aggregate.keys.toList()..sort();
  return [
    for (final key in keys)
      {
        'currency': aggregate[key]!.currency,
        'amountMinor': aggregate[key]!.amountMinor.toString(),
        'reason': aggregate[key]!.reason,
        'itemIds': [...aggregate[key]!.itemIds]..sort(),
      },
  ];
}

final class _FixedClock implements Clock {
  const _FixedClock(this.nowMs);
  @override
  final int nowMs;
}

final class _SnapshotReportRepository implements ReportRepository {
  const _SnapshotReportRepository(this.data);
  final ReportDataSnapshot data;
  @override
  Future<ReportDataSnapshot> loadSnapshot() async => data;
  @override
  Stream<void> watchChanges() => const Stream<void>.empty();
}

final class _SnapshotRateRepository implements ExchangeRateRepository {
  const _SnapshotRateRepository(this.rates);
  final List<ExchangeRate> rates;
  @override
  Future<ExchangeRate?> get(String id) async => null;
  @override
  Future<List<ExchangeRate>> list({bool includeDeleted = false}) async => rates;
  @override
  Stream<List<ExchangeRate>> watch({bool includeDeleted = false}) =>
      Stream.value(rates);
  @override
  Future<List<ExchangeRate>> quotesAsOf(int valuationAsOf) async => rates;
}
