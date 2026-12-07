/// Fixed pivot currency of the single value exchange rate table.
///
/// The application never offers a setting for it: the stored meaning of every
/// row is always "1 CNY equals `rate` units of this currency", so a currency
/// can never lose the row that a conversion needs as its numerator.
const String kBaseCurrencyCode = 'CNY';

/// Fixed point factor of every stored rate.
///
/// A rate of `724000000` means "1 base unit equals 7.24 units of this
/// currency". `1e8` matches the reference product and keeps eight fractional
/// digits, which is the smallest rate the table can represent.
const int kExchangeRateScale = 100000000;

/// Smallest positive rate in scaled units; below it the fixed point form would
/// round to zero.
const int kMinRateScaled = 1;

/// Largest rate the `int` form can hold, equal to the signed 64 bit maximum.
const int kMaxRateScaled = 9223372036854775807;

/// Marker of the single current row of a currency in the override table.
///
/// Any value greater than zero is the millisecond at which that historical
/// version stopped being current.
const int kActiveExchangeRateOverride = 0;

/// Identifier of the data source that only uses manually maintained rates.
const String kManualExchangeRateSourceId = 'user_custom';

/// Display name of the manual data source.
const String kManualExchangeRateSourceName = '手工维护';

/// Where the effective rate of one currency comes from.
enum ExchangeRateOrigin {
  /// The fixed base currency row, always exactly `1`.
  base('基准币'),

  /// A manually maintained override.
  manualOverride('手工覆盖'),

  /// The value of the most recent successful refresh.
  fetched('数据源'),

  /// Neither an override nor a fetched value exists.
  unset('未设');

  const ExchangeRateOrigin(this.label);

  /// Short Chinese label for badges and subtitles.
  final String label;
}

/// Stored rate values of one currency.
class ExchangeRateEntry {
  const ExchangeRateEntry({
    required this.currency,
    this.fetchedRateScaled,
    this.fetchedAtMs,
    this.sourceId,
    this.overrideRateScaled,
    this.overrideAtMs,
  });

  /// ISO 4217 code this entry belongs to.
  final String currency;

  /// Rate of the most recent refresh, null when the data source omitted it.
  final int? fetchedRateScaled;

  /// When the fetched value was saved, null together with it.
  final int? fetchedAtMs;

  /// Data source the fetched value came from, null together with it.
  final String? sourceId;

  /// Current manual override, null when there is none.
  final int? overrideRateScaled;

  /// When the current manual override was saved.
  final int? overrideAtMs;

  bool get isBase => currency == kBaseCurrencyCode;

  /// Manual override first, then the fetched value, otherwise unset.
  ///
  /// A non positive stored value is treated as absent: it cannot be produced by
  /// the application, and treating it as a real rate would divide by zero.
  int? get effectiveRateScaled {
    if (isBase) {
      return kExchangeRateScale;
    }
    final override = overrideRateScaled;
    if (override != null && override > 0) {
      return override;
    }
    final fetched = fetchedRateScaled;
    if (fetched != null && fetched > 0) {
      return fetched;
    }
    return null;
  }

  /// Whether an effective rate exists.
  bool get isSet => effectiveRateScaled != null;

  ExchangeRateOrigin get origin {
    if (isBase) {
      return ExchangeRateOrigin.base;
    }
    final override = overrideRateScaled;
    if (override != null && override > 0) {
      return ExchangeRateOrigin.manualOverride;
    }
    final fetched = fetchedRateScaled;
    if (fetched != null && fetched > 0) {
      return ExchangeRateOrigin.fetched;
    }
    return ExchangeRateOrigin.unset;
  }

  /// Time the effective value was recorded, null when unset.
  int? get effectiveUpdatedAtMs =>
      origin == ExchangeRateOrigin.manualOverride ? overrideAtMs : fetchedAtMs;

  /// Data source of the effective value; overrides have no source.
  String? get effectiveSourceId =>
      origin == ExchangeRateOrigin.fetched ? sourceId : null;
}

/// Every currency of one ledger together with the metadata of the last refresh.
class ExchangeRatesSnapshot {
  const ExchangeRatesSnapshot({
    required this.entries,
    this.sourceId,
    this.fetchedAtMs,
  });

  /// One entry per bundled currency, ordered by currency code.
  final List<ExchangeRateEntry> entries;

  /// Data source of the most recent successful refresh, null when never
  /// refreshed.
  final String? sourceId;

  /// Time of the most recent successful refresh, null when never refreshed.
  final int? fetchedAtMs;

  ExchangeRateEntry? entryFor(String currency) {
    for (final entry in entries) {
      if (entry.currency == currency) {
        return entry;
      }
    }
    return null;
  }

  /// Scaled rate of [currency], null when unset.
  int? rateFor(String currency) => entryFor(currency)?.effectiveRateScaled;
}

/// Outcome of saving one manual override.
class ExchangeRateOverrideResult {
  const ExchangeRateOverrideResult({
    required this.entry,
    this.previousRateScaled,
  });

  /// Entry after the write.
  final ExchangeRateEntry entry;

  /// Rate the override replaced, null when this was the first one.
  final int? previousRateScaled;
}
