import '../../core/time/ledger_calendar.dart';
import 'logical_transaction.dart';
import 'valuation.dart';

final class CalendarDaySummary {
  CalendarDaySummary({
    required this.date,
    required Iterable<LogicalTransaction> transactions,
    required this.income,
    required this.expense,
    required this.balance,
  }) : transactions = List.unmodifiable(transactions);

  final LocalDate date;
  final List<LogicalTransaction> transactions;
  final ValuedAmount income;
  final ValuedAmount expense;
  final ValuedAmount balance;

  bool get isEmpty => transactions.isEmpty;
  bool get hasHiddenAmounts =>
      transactions.any((transaction) => transaction.details.hideAmount);
  bool get isComplete => income.isComplete && expense.isComplete;
}

final class CalendarMonthSnapshot {
  CalendarMonthSnapshot({
    required this.month,
    required this.timezone,
    required this.targetCurrency,
    required this.valuationAsOf,
    required Map<LocalDate, CalendarDaySummary> days,
    required this.income,
    required this.expense,
    required this.balance,
  }) : days = Map.unmodifiable(days);

  final LocalDate month;
  final String timezone;
  final String targetCurrency;
  final int valuationAsOf;
  final Map<LocalDate, CalendarDaySummary> days;
  final ValuedAmount income;
  final ValuedAmount expense;
  final ValuedAmount balance;

  CalendarDaySummary? day(LocalDate date) => days[date];
  int get transactionCount =>
      days.values.fold(0, (count, day) => count + day.transactions.length);
  bool get isComplete => income.isComplete && expense.isComplete;
  List<QuoteUsed> get quotesUsed => List.unmodifiable(
    {
      for (final quote in [...income.quotesUsed, ...expense.quotesUsed])
        quote.identity: quote,
    }.values,
  );
}
