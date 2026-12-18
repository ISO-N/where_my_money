import '../entities/account.dart';
import '../entities/app_setting.dart';
import '../entities/category.dart';
import '../entities/exchange_rate.dart';
import '../entities/logical_transaction.dart';

/// A single read transaction supplies every input; Domain never re-reads midway.
final class ReportDataSnapshot {
  ReportDataSnapshot({
    required Iterable<Account> accounts,
    required Iterable<Category> categories,
    required Iterable<LogicalTransaction> transactions,
    required Iterable<BalanceProjection> projections,
    required Iterable<AppSetting> settings,
    required Iterable<ExchangeRate> rates,
  }) : accounts = List.unmodifiable(accounts),
       categories = List.unmodifiable(categories),
       transactions = List.unmodifiable(transactions),
       projections = List.unmodifiable(projections),
       settings = List.unmodifiable(settings),
       rates = List.unmodifiable(rates);
  final List<Account> accounts;
  final List<Category> categories;
  final List<LogicalTransaction> transactions;
  final List<BalanceProjection> projections;
  final List<AppSetting> settings;
  final List<ExchangeRate> rates;
}

abstract interface class ReportRepository {
  Future<ReportDataSnapshot> loadSnapshot();
  Stream<void> watchChanges();
}
