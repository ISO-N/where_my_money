import '../entities/exchange_rate.dart';

abstract interface class ExchangeRateRepository {
  Future<ExchangeRate?> get(String id);
  Future<List<ExchangeRate>> list({bool includeDeleted = false});
  Stream<List<ExchangeRate>> watch({bool includeDeleted = false});
  Future<List<ExchangeRate>> quotesAsOf(int valuationAsOf);
}
