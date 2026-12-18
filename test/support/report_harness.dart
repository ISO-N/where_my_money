import 'package:where_my_money/data/repositories/drift_exchange_rate_repository.dart';
import 'package:where_my_money/data/repositories/drift_report_repository.dart';
import 'package:where_my_money/domain/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/services/valuation_service.dart';
import 'package:where_my_money/domain/services/statistics_service.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/report_request.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';

import 'accounting_harness.dart';
import 'ledger_harness.dart';

final class ReportHarness {
  final accounting = AccountingHarness();
  LedgerHarness get ledger => accounting.ledger;
  late final rates = DriftExchangeRateRepository(ledger.db);
  late final exchange = ExchangeRateService(
    ledger.uow,
    ids: ledger.ids,
    reads: rates,
  );
  late final valuation = ValuationService(rates);
  late final repository = DriftReportRepository(ledger.db);
  late final statistics = StatisticsService(
    repository,
    valuation,
    clock: ledger.clock,
  );
  Future<void> initialize() async {
    await accounting.initialize();
    success(await ledger.settings.set('ledger.timezone', 'Etc/UTC'));
  }

  Future<String> rate({
    String base = 'USD',
    String quote = 'CNY',
    String decimal = '7',
    int time = 1000,
    String? id,
  }) async => success(
    await exchange.saveManual(
      ManualRate(
        id: id,
        baseCurrency: base,
        quoteCurrency: quote,
        decimalRate: decimal,
        quotedAt: time,
      ),
    ),
  );
  ReportRequest request({String target = 'CNY', int asOf = 1700000000000}) =>
      ReportRequest(
        startDate: LocalDate(1970, 1, 1),
        endDateExclusive: LocalDate(2100, 1, 1),
        targetCurrency: target,
        valuationAsOf: asOf,
      );
}
