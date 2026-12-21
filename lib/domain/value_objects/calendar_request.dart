import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import 'transaction_query.dart';

final class CalendarMonthRequest {
  CalendarMonthRequest({
    required LocalDate month,
    required this.filter,
    this.valuationAsOf,
  }) : month = LocalDate(month.year, month.month, 1) {
    if (valuationAsOf != null && valuationAsOf! < 0) {
      throw const ValidationFailure(
        'Invalid valuation time.',
        field: 'valuationAsOf',
      );
    }
  }

  final LocalDate month;
  final TransactionQuery filter;
  final int? valuationAsOf;
}
