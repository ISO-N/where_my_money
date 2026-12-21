import 'dart:convert';

import 'package:drift/drift.dart' show Variable;

import '../../core/time/ledger_calendar.dart';
import '../../domain/entities/logical_transaction.dart';
import '../../domain/repositories/transaction_calendar_repository.dart';
import '../../domain/value_objects/calendar_request.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';
import 'drift_transaction_filter.dart';

final class DriftTransactionCalendarRepository
    implements TransactionCalendarRepository {
  const DriftTransactionCalendarRepository(this.database);

  final AppDatabase database;

  @override
  Future<CalendarMonthData> loadMonth(
    CalendarMonthRequest request, {
    required int valuationAsOf,
  }) => database.transaction(() async {
    final settings = await database
        .customSelect(
          "SELECT setting_key, value_json FROM app_settings "
          "WHERE setting_key IN ('ledger.timezone', 'display.currency') "
          'AND deleted_at IS NULL',
        )
        .get();
    final values = {
      for (final row in settings)
        row.read<String>('setting_key'): row.read<String>('value_json'),
    };
    final timezone = _decodeString(values['ledger.timezone']) ?? 'Etc/UTC';
    final targetCurrency = _decodeString(values['display.currency']) ?? 'CNY';
    final calendar = LedgerCalendar(timezone);
    final monthStart = LocalDate(request.month.year, request.month.month, 1);
    final monthEnd = monthStart.month == 12
        ? LocalDate(monthStart.year + 1, 1, 1)
        : LocalDate(monthStart.year, monthStart.month + 1, 1);
    final filterStart = request.filter.startDate;
    final filterEnd = request.filter.endDateExclusive;
    final start = filterStart != null && filterStart.compareTo(monthStart) > 0
        ? filterStart
        : monthStart;
    final end = filterEnd != null && filterEnd.compareTo(monthEnd) < 0
        ? filterEnd
        : monthEnd;
    var transactions = const <LogicalTransaction>[];
    if (start.compareTo(end) < 0) {
      final effective = TransactionQuery(
        timezone: calendar.timezoneName,
        matchNone: request.filter.matchNone,
        startDate: start,
        endDateExclusive: end,
        kinds: request.filter.kinds,
        accountIds: request.filter.accountIds,
        categoryIds: request.filter.categoryIds,
        excludedCategoryIds: request.filter.excludedCategoryIds,
        tagFilters: request.filter.tagFilters,
        noTags: request.filter.noTags,
        amount: request.filter.amount,
        noteKeyword: request.filter.noteKeyword,
        limit: 500,
      );
      final filter = await buildTransactionFilterSql(
        database,
        effective,
        includeCursor: false,
      );
      final rows = await database
          .customSelect(
            'SELECT t.* FROM transactions t WHERE ${filter.where} '
            'ORDER BY t.occurred_at ASC, t.id ASC',
            variables: filter.variables,
          )
          .get();
      transactions = rows.map(readTransaction).toList();
    }
    final rates = await database
        .customSelect(
          'SELECT * FROM exchange_rates WHERE deleted_at IS NULL '
          'AND quoted_at <= ? ORDER BY quoted_at DESC, updated_at DESC, id DESC',
          variables: [Variable(valuationAsOf)],
        )
        .get();
    return CalendarMonthData(
      timezone: calendar.timezoneName,
      targetCurrency: targetCurrency,
      valuationAsOf: valuationAsOf,
      transactions: transactions,
      rates: rates.map(readExchangeRate),
    );
  });

  @override
  Stream<void> watchChanges() => database
      .customSelect(
        'SELECT 1',
        readsFrom: {
          database.accounts,
          database.transactionCategories,
          database.transactions,
          database.transactionTags,
          database.tags,
          database.appSettings,
          database.exchangeRates,
        },
      )
      .watch()
      .map((_) {});
}

String? _decodeString(String? json) {
  if (json == null) return null;
  final value = jsonDecode(json);
  return value is String ? value : null;
}
