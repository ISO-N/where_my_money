import '../models/exchange_rate_source.dart';

/// Sends the fixed requests of one exchange rate source.
///
/// Implementations must only reach the public addresses declared by the source
/// definition: a rate request never carries a ledger identifier or value.
abstract interface class ExchangeRateFetcher {
  /// Response bodies of [source], in request order.
  ///
  /// [proxy] is `system`, `none` or a proxy URL; [skipTlsVerify] disables
  /// certificate checks and is off by default. Throws
  /// [ExchangeRateSourceFailure] when a request fails, so the caller can keep
  /// every stored rate untouched.
  Future<List<String>> fetch(
    ExchangeRateSourceDefinition source, {
    required String proxy,
    required bool skipTlsVerify,
  });
}
