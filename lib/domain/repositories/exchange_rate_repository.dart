import '../models/exchange_rate.dart';

/// Effective rates, manual overrides and refresh state of one ledger.
///
/// The effective value of a currency is its current manual override, else the
/// value of the last refresh, else unset. An unset currency is never treated as
/// one: it is reported as unset everywhere a conversion could use it.
abstract interface class ExchangeRateRepository {
  /// Every currency of this ledger with its effective rate, ordered by code.
  Future<ExchangeRatesSnapshot> loadSnapshot();

  /// Entry of one currency, null when the ledger does not have it.
  Future<ExchangeRateEntry?> loadEntry(String currency);

  /// Saves a manual override of [currency].
  ///
  /// Rejects the base currency and rates outside the representable range. The
  /// previous version is kept as history; the write is one queued transaction.
  Future<ExchangeRateOverrideResult> saveOverride({
    required String currency,
    required int rateScaled,
  });

  /// Deletes the active override of [currency] and falls back to the fetched
  /// value. Returns the deleted rate and throws [LedgerFailure] with `notFound`
  /// when there is no active override.
  Future<int> deleteOverride(String currency);

  /// Replaces every fetched value with [rates], which are relative to the base
  /// currency, and stamps [sourceId] and [fetchedAtMs].
  ///
  /// Manual overrides are never touched; a currency without a value in [rates]
  /// becomes unset.
  Future<void> replaceFetchedRates({
    required Map<String, int> rates,
    required String sourceId,
    required int fetchedAtMs,
  });

  /// Clears fetched values, keeping manual overrides and the base row.
  Future<void> clearFetchedRates();

  /// Removes fetched values older than [maxAgeSeconds].
  ///
  /// Returns whether anything was cleared. A non positive [maxAgeSeconds] and a
  /// cache that is still fresh clear nothing.
  Future<bool> clearFetchedRatesOlderThan(int maxAgeSeconds);
}
