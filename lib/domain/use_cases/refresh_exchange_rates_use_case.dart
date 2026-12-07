import '../models/currency.dart';
import '../models/exchange_rate.dart';
import '../models/exchange_rate_refresh.dart';
import '../models/exchange_rate_source.dart';
import '../repositories/exchange_rate_fetcher.dart';
import '../repositories/exchange_rate_repository.dart';
import '../repositories/settings_repository.dart';
import '../services/exchange_rate_parsing.dart';
import '../services/exchange_rate_sources.dart';
import '../time/ledger_time_service.dart';

typedef ExchangeRateSourceResolver = ExchangeRateSourceDefinition? Function(
  String sourceId,
);

/// Fetches, parses and stores the rates of the selected source.
///
/// The network request happens outside the write queue; only the finished
/// result enters the repository, which writes it in one queued transaction.
/// Any failure keeps every stored rate and every manual override as it was, so
/// the ledger itself is never blocked by a rate problem.
class RefreshExchangeRatesUseCase {
  RefreshExchangeRatesUseCase({
    required this.repository,
    required this.settings,
    required this.fetcher,
    required this.timeSource,
    required this.currencies,
    this.resolveSource = ExchangeRateSources.find,
  });

  final ExchangeRateRepository repository;
  final SettingsRepository settings;
  final ExchangeRateFetcher fetcher;
  final TimeSource timeSource;
  final CurrencyLookup currencies;
  final ExchangeRateSourceResolver resolveSource;

  /// Called once when the rates page opens.
  ///
  /// Requests nothing unless automatic refresh is enabled; an automatic failure
  /// is reported through the result and never shown as an interruption.
  Future<ExchangeRateRefreshResult> onPageOpen() async {
    final current = await settings.loadExchangeRateSettings();
    final source = resolveSource(current.sourceId);
    if (source == null) {
      return const ExchangeRateRefreshResult.failed('未知的汇率数据源');
    }
    if (source.isManual) {
      return const ExchangeRateRefreshResult(
        status: ExchangeRateRefreshStatus.manual,
        message: '当前数据源为手工维护，只使用手工汇率，不发起网络请求',
      );
    }
    if (!current.autoUpdate) {
      return const ExchangeRateRefreshResult(
        status: ExchangeRateRefreshStatus.idle,
        message: '未开启自动刷新，使用已保存的汇率',
      );
    }
    return refresh();
  }

  /// Refreshes now; [force] skips the cache and detects unchanged data.
  Future<ExchangeRateRefreshResult> refresh({bool force = false}) async {
    final current = await settings.loadExchangeRateSettings();
    final source = resolveSource(current.sourceId);
    if (source == null) {
      return const ExchangeRateRefreshResult.failed('未知的汇率数据源');
    }
    if (source.isManual) {
      return const ExchangeRateRefreshResult(
        status: ExchangeRateRefreshStatus.manual,
        message: '当前数据源为手工维护，只使用手工汇率，不发起网络请求',
      );
    }
    var snapshot = await repository.loadSnapshot();
    final now = timeSource.nowUtc();
    if (!force &&
        !current.cacheDisabled &&
        _isFresh(snapshot.fetchedAtMs, now)) {
      return const ExchangeRateRefreshResult(
        status: ExchangeRateRefreshStatus.cached,
        message: '已使用最近一次抓取的汇率',
      );
    }
    // An expired cache is dropped before the request, so a failed refresh
    // cannot keep showing values the user configured to expire. The snapshot is
    // re-read because "unchanged" must compare against what is stored now.
    if (current.cacheExpirationSeconds > 0) {
      final cleared = await repository.clearFetchedRatesOlderThan(
        current.cacheExpirationSeconds,
      );
      if (cleared) {
        snapshot = await repository.loadSnapshot();
      }
    }

    final List<String> bodies;
    try {
      bodies = await fetcher.fetch(
        source,
        proxy: current.proxy,
        skipTlsVerify: current.skipTlsVerify,
      );
    } on ExchangeRateSourceFailure catch (failure) {
      return ExchangeRateRefreshResult.failed(failure.message);
    } on Object {
      return const ExchangeRateRefreshResult.failed('刷新汇率失败，已保留原有汇率');
    }

    final StoredExchangeRates stored;
    try {
      final parsed = source.parser(bodies);
      stored = toStoredRates(
        parsed,
        allowedCurrencies: <String>[
          for (final currency in currencies.all) currency.code,
        ],
      );
    } on ExchangeRateSourceFailure catch (failure) {
      return ExchangeRateRefreshResult.failed(failure.message);
    } on Object {
      return const ExchangeRateRefreshResult.failed('所选数据源返回的内容无法解析，已保留原有汇率');
    }

    if (force && _matchesStored(snapshot, stored.rates)) {
      return const ExchangeRateRefreshResult(
        status: ExchangeRateRefreshStatus.upToDate,
        message: '汇率数据已是最新',
      );
    }

    await repository.replaceFetchedRates(
      rates: stored.rates,
      sourceId: source.id,
      fetchedAtMs: now.millisecondsSinceEpoch,
    );
    final rejected = stored.rejected;
    return ExchangeRateRefreshResult(
      status: ExchangeRateRefreshStatus.updated,
      message: rejected.isEmpty
          ? '汇率已更新'
          : '汇率已更新，${rejected.length} 个币种精度不足已保持未设',
      rejected: rejected,
    );
  }

  /// Drops fetched values older than the configured cache lifetime.
  ///
  /// Returns whether anything was cleared, so the page can explain why the
  /// amounts disappeared before the next refresh.
  Future<bool> removeExpiredCache() async {
    final current = await settings.loadExchangeRateSettings();
    if (current.cacheExpirationSeconds <= 0) {
      return false;
    }
    return repository.clearFetchedRatesOlderThan(
      current.cacheExpirationSeconds,
    );
  }

  /// Whether the stored rates are recent enough to reuse.
  ///
  /// Fresh means the same UTC calendar day as now (which also covers the same
  /// hour), matching the reference product: reopening the page within a session
  /// never requests again, and a manual refresh still does.
  static bool _isFresh(int? fetchedAtMs, DateTime now) {
    if (fetchedAtMs == null) {
      return false;
    }
    final fetched = DateTime.fromMillisecondsSinceEpoch(
      fetchedAtMs,
      isUtc: true,
    );
    return fetched.year == now.year &&
        fetched.month == now.month &&
        fetched.day == now.day;
  }

  /// Whether [rates] equals the values already stored.
  static bool _matchesStored(
    ExchangeRatesSnapshot snapshot,
    Map<String, int> rates,
  ) {
    for (final entry in snapshot.entries) {
      if (entry.currency == kBaseCurrencyCode) {
        continue;
      }
      if (entry.fetchedRateScaled != rates[entry.currency]) {
        return false;
      }
    }
    return true;
  }
}
