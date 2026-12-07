/// Sort order of the rates list.
enum ExchangeRateSort {
  code('code', '币种代码'),
  name('name', '币种名称'),
  rate('rate', '汇率');

  const ExchangeRateSort(this.storageCode, this.label);

  /// Stable value stored in `app_settings.exchange_rate_sort`.
  final String storageCode;

  /// Chinese label of the option.
  final String label;
}

/// How refresh requests reach the network.
///
/// [system] follows the device configuration, [none] connects directly and any
/// other value is used as a proxy URL.
abstract final class ExchangeRateProxy {
  static const String system = 'system';
  static const String none = 'none';
}

/// Stored exchange rate preferences of one ledger.
class ExchangeRateSettings {
  const ExchangeRateSettings({
    required this.sourceId,
    required this.cacheExpirationSeconds,
    required this.autoUpdate,
    required this.sort,
    required this.proxy,
    required this.skipTlsVerify,
  });

  /// Values of a ledger that never changed an exchange rate preference.
  static const ExchangeRateSettings defaults = ExchangeRateSettings(
    sourceId: 'euro_central_bank',
    cacheExpirationSeconds: 0,
    autoUpdate: false,
    sort: ExchangeRateSort.code,
    proxy: ExchangeRateProxy.system,
    skipTlsVerify: false,
  );

  /// Selected data source identifier, always a known source.
  final String sourceId;

  /// Cached seconds before a fetched rate is dropped.
  ///
  /// `0` keeps the cache without expiry and a negative value disables it.
  final int cacheExpirationSeconds;

  /// Whether opening the rates page refreshes once.
  final bool autoUpdate;

  final ExchangeRateSort sort;

  /// `system`, `none` or a proxy URL.
  final String proxy;

  final bool skipTlsVerify;

  /// Whether the cache never expires.
  bool get cachesForever => cacheExpirationSeconds == 0;

  /// Whether every visit must refresh.
  bool get cacheDisabled => cacheExpirationSeconds < 0;

  ExchangeRateSettings copyWith({
    String? sourceId,
    int? cacheExpirationSeconds,
    bool? autoUpdate,
    ExchangeRateSort? sort,
    String? proxy,
    bool? skipTlsVerify,
  }) {
    return ExchangeRateSettings(
      sourceId: sourceId ?? this.sourceId,
      cacheExpirationSeconds:
          cacheExpirationSeconds ?? this.cacheExpirationSeconds,
      autoUpdate: autoUpdate ?? this.autoUpdate,
      sort: sort ?? this.sort,
      proxy: proxy ?? this.proxy,
      skipTlsVerify: skipTlsVerify ?? this.skipTlsVerify,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ExchangeRateSettings &&
      other.sourceId == sourceId &&
      other.cacheExpirationSeconds == cacheExpirationSeconds &&
      other.autoUpdate == autoUpdate &&
      other.sort == sort &&
      other.proxy == proxy &&
      other.skipTlsVerify == skipTlsVerify;

  @override
  int get hashCode => Object.hash(
    sourceId,
    cacheExpirationSeconds,
    autoUpdate,
    sort,
    proxy,
    skipTlsVerify,
  );
}
