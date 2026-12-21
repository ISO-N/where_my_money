import '../../core/time/clock.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/calendar_month.dart';
import '../entities/logical_transaction.dart';
import '../entities/valuation.dart';
import '../repositories/transaction_calendar_repository.dart';
import '../value_objects/calendar_request.dart';
import 'valuation_service.dart';

final class TransactionCalendarService {
  const TransactionCalendarService(
    this.repository,
    this.valuation, {
    this.clock = const SystemClock(),
  });

  final TransactionCalendarRepository repository;
  final ValuationService valuation;
  final Clock clock;

  Future<CalendarMonthSnapshot> loadMonth(CalendarMonthRequest request) async {
    final asOf = request.valuationAsOf ?? clock.nowMs;
    final data = await repository.loadMonth(request, valuationAsOf: asOf);
    return _buildMonth(request, data);
  }

  Stream<CalendarMonthSnapshot> watchMonth(CalendarMonthRequest request) =>
      repository.watchChanges().asyncMap((_) => loadMonth(request));

  CalendarMonthSnapshot _buildMonth(
    CalendarMonthRequest request,
    CalendarMonthData data,
  ) {
    final calendar = LedgerCalendar(data.timezone);
    final quotes = valuation.snapshotFromRates(
      data.targetCurrency,
      data.valuationAsOf,
      data.rates,
    );
    final byDate = <LocalDate, List<LogicalTransaction>>{};
    for (final transaction in data.transactions) {
      final date = calendar.localDateAt(transaction.details.occurredAt);
      if (date.year != request.month.year ||
          date.month != request.month.month) {
        continue;
      }
      byDate.putIfAbsent(date, () => []).add(transaction);
    }
    final monthEnd = request.month.month == 12
        ? LocalDate(request.month.year + 1, 1, 1)
        : LocalDate(request.month.year, request.month.month + 1, 1);
    final days = <LocalDate, CalendarDaySummary>{};
    final monthIncome = <ValuedAmount>[];
    final monthExpense = <ValuedAmount>[];
    for (
      var date = request.month;
      date.compareTo(monthEnd) < 0;
      date = date.next
    ) {
      final transactions = [...?byDate[date]]
        ..sort((left, right) {
          final time = right.details.occurredAt.compareTo(
            left.details.occurredAt,
          );
          return time != 0 ? time : right.id.compareTo(left.id);
        });
      final incomeValues = <ValuedAmount>[];
      final expenseValues = <ValuedAmount>[];
      for (final transaction in transactions) {
        switch (transaction.details.kind) {
          case TransactionKind.income:
            final value = _value(transaction, quotes);
            incomeValues.add(value);
            monthIncome.add(value);
          case TransactionKind.expense:
            final value = _value(transaction, quotes);
            expenseValues.add(value);
            monthExpense.add(value);
          case TransactionKind.opening:
          case TransactionKind.transfer:
            break;
        }
      }
      final income = _sum(incomeValues, data);
      final expense = _sum(expenseValues, data);
      days[date] = CalendarDaySummary(
        date: date,
        transactions: transactions,
        income: income,
        expense: expense,
        balance: _sum([income, expense.negated()], data),
      );
    }
    final income = _sum(monthIncome, data);
    final expense = _sum(monthExpense, data);
    return CalendarMonthSnapshot(
      month: request.month,
      timezone: data.timezone,
      targetCurrency: data.targetCurrency,
      valuationAsOf: data.valuationAsOf,
      days: days,
      income: income,
      expense: expense,
      balance: _sum([income, expense.negated()], data),
    );
  }

  ValuedAmount _value(
    LogicalTransaction transaction,
    ValuationSnapshot quotes,
  ) => valuation.convert(
    ValuationItem(
      itemId: transaction.id,
      currency: transaction.details.currencyCode,
      amountMinor: BigInt.from(transaction.details.amountMinor),
    ),
    quotes,
  );

  ValuedAmount _sum(Iterable<ValuedAmount> amounts, CalendarMonthData data) =>
      ValuedAmount.combine(
        amounts,
        targetCurrency: data.targetCurrency,
        valuationAsOf: data.valuationAsOf,
      );
}
