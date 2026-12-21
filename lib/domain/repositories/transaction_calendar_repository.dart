import '../entities/exchange_rate.dart';
import '../entities/logical_transaction.dart';
import '../value_objects/calendar_request.dart';

final class CalendarMonthData {
  CalendarMonthData({
    required this.timezone,
    required this.targetCurrency,
    required this.valuationAsOf,
    required Iterable<LogicalTransaction> transactions,
    required Iterable<ExchangeRate> rates,
  }) : transactions = List.unmodifiable(transactions),
       rates = List.unmodifiable(rates);

  final String timezone;
  final String targetCurrency;
  final int valuationAsOf;
  final List<LogicalTransaction> transactions;
  final List<ExchangeRate> rates;
}

abstract interface class TransactionCalendarRepository {
  Future<CalendarMonthData> loadMonth(
    CalendarMonthRequest request, {
    required int valuationAsOf,
  });
  Stream<void> watchChanges();
}
