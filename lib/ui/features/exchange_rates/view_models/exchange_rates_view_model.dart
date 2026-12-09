import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/currency.dart';
import '../../../../domain/models/exchange_rate.dart';
import '../../../core/async_part.dart';
import '../../../../domain/models/exchange_rate_refresh.dart';
import '../../../../domain/models/exchange_rate_settings.dart';
import '../../../../domain/repositories/exchange_rate_repository.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/use_cases/refresh_exchange_rates_use_case.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/exchange_rate_rules.dart';
import '../../../../domain/services/exchange_rate_sources.dart';

/// One currency of the rates list, ready to render.
class ExchangeRateRowView {
  const ExchangeRateRowView({
    required this.entry,
    required this.currency,
    this.rateText,
    this.convertedValue,
    this.updatedAt,
  });

  final ExchangeRateEntry entry;
  final Currency currency;

  /// Adaptive `x : 1` / `1 : x` text against the display base, null when unset.
  final String? rateText;

  /// The base amount expressed in this currency, null when either is unset.
  final String? convertedValue;

  /// When the effective value was recorded, null when unset.
  final DateTime? updatedAt;
}

/// Default amount the rates page shows next to every currency.
const int kDefaultExchangeRateBaseAmountMinor = 10000;

/// State behind the exchange rates page.
/// Rates and settings shown by the exchange rate page.
typedef ExchangeRatesData = ({
  ExchangeRatesSnapshot snapshot,
  ExchangeRateSettings settings,
});

class ExchangeRatesViewModel extends ChangeNotifier {
  ExchangeRatesViewModel({
    required this.currencies,
    required this.exchangeRates,
    required this.refreshExchangeRates,
    required this.settingsRepository,
  });

  final CurrencyLookup currencies;
  final ExchangeRateRepository exchangeRates;
  final RefreshExchangeRatesUseCase refreshExchangeRates;
  final SettingsRepository settingsRepository;

  AsyncPart<ExchangeRatesData> _part =
      const AsyncPart<ExchangeRatesData>.loading();
  String _baseCurrencyCode = kBaseCurrencyCode;
  int? _baseAmountMinor = kDefaultExchangeRateBaseAmountMinor;
  String _query = '';
  String? _message;
  bool _refreshing = false;
  bool _disposed = false;

  ExchangeRatesSnapshot? get _snapshot => _part.value?.snapshot;

  ExchangeRateSettings get _settings =>
      _part.value?.settings ?? ExchangeRateSettings.defaults;

  ExchangeRatesSnapshot? get snapshot => _snapshot;

  ExchangeRateSettings get settings => _settings;

  /// Loading, failure and last rates of the page.
  AsyncPart<ExchangeRatesData> get part => _part;

  String get baseCurrencyCode => _baseCurrencyCode;

  int? get baseAmountMinor => _baseAmountMinor;

  String get baseAmountText => _baseAmountMinor == null
      ? ''
      : Money.format(BigInt.from(_baseAmountMinor!), baseCurrency);

  Currency get baseCurrency =>
      currencies.find(_baseCurrencyCode) ??
      currencies.require(kBaseCurrencyCode);

  bool get isLoading => _part.isLoading;

  bool get isRefreshing => _refreshing;

  String? get message => _message;

  /// Data source of the values currently shown.
  ///
  /// A refresh replaces the whole fetched set, so the stored source is what the
  /// visible numbers came from; before the first refresh the selected source is
  /// shown so its reference is still reachable.
  String get sourceId => _snapshot?.sourceId ?? _settings.sourceId;

  /// Name of [sourceId] in the source's native language.
  String get sourceName => ExchangeRateSources.displayNameOf(sourceId);

  /// Currencies that can be used as the display base: the fixed base always,
  /// every other only with a rate, so the page never divides by an unset value.
  List<Currency> get selectableBaseCurrencies {
    final snapshot = _snapshot;
    if (snapshot == null) {
      return <Currency>[currencies.require(kBaseCurrencyCode)];
    }
    return <Currency>[
      for (final entry in snapshot.entries)
        if (entry.isSet)
          currencies.find(entry.currency) ??
              Currency(
                code: entry.currency,
                minorDigits: 2,
                name: entry.currency,
                symbol: '',
              ),
    ];
  }

  /// Whether at least one rate other than the fixed base is known.
  bool get hasRates =>
      _snapshot?.entries.any(
        (ExchangeRateEntry entry) =>
            entry.currency != kBaseCurrencyCode && entry.isSet,
      ) ??
      false;

  /// Currencies whose effective value is a manual override.
  int get overrideCount =>
      _snapshot?.entries
          .where(
            (ExchangeRateEntry entry) =>
                entry.origin == ExchangeRateOrigin.manualOverride,
          )
          .length ??
      0;

  /// Whether fetched values exist and can be cleared.
  bool get hasFetchedRates => _snapshot?.fetchedAtMs != null;

  /// Rows of the list after search and sorting.
  List<ExchangeRateRowView> get rows {
    final snapshot = _snapshot;
    if (snapshot == null) {
      return const <ExchangeRateRowView>[];
    }
    final query = _query.trim().toLowerCase();
    final result = <ExchangeRateRowView>[];
    for (final entry in snapshot.entries) {
      final currency = currencies.find(entry.currency);
      if (currency == null) {
        continue;
      }
      if (query.isNotEmpty &&
          !currency.code.toLowerCase().contains(query) &&
          !currency.name.toLowerCase().contains(query)) {
        continue;
      }
      result.add(_rowView(entry, currency));
    }
    _sortRows(result);
    return result;
  }

  void _withSnapshot(ExchangeRatesSnapshot snapshot) {
    final current = _part.value;
    if (current == null) {
      return;
    }
    _part = AsyncPart<ExchangeRatesData>.ready((
      snapshot: snapshot,
      settings: current.settings,
    ));
  }

  void _withSettings(ExchangeRateSettings settings) {
    final current = _part.value;
    if (current == null) {
      return;
    }
    _part = AsyncPart<ExchangeRatesData>.ready((
      snapshot: current.snapshot,
      settings: settings,
    ));
  }

  Future<void> load() async {
    _part = _part.withLoading();
    _notify();
    try {
      final settings = await settingsRepository.loadExchangeRateSettings();
      final snapshot = await exchangeRates.loadSnapshot();
      _part = AsyncPart<ExchangeRatesData>.ready((
        snapshot: snapshot,
        settings: settings,
      ));
    } on Object catch (error) {
      _part = _part.withFailure(error);
    }
    _notify();

    // Automatic refresh happens at most once per page visit and stays silent on
    // failure: the page keeps showing the saved rates.
    final result = await refreshExchangeRates.onPageOpen();
    if (result.didWrite) {
      _withSnapshot(await exchangeRates.loadSnapshot());
      _notify();
    }
  }

  /// Manual refresh; every outcome except success is reported.
  Future<void> refresh() async {
    if (_refreshing) {
      return;
    }
    _refreshing = true;
    _notify();
    ExchangeRateRefreshResult result;
    try {
      result = await refreshExchangeRates.refresh(force: true);
    } on Object {
      result = const ExchangeRateRefreshResult.failed('刷新汇率失败，已保留原有汇率');
    }
    _withSnapshot(await exchangeRates.loadSnapshot());
    _refreshing = false;
    _message = _refreshMessage(result);
    _notify();
  }

  /// Removes every fetched value, keeping manual overrides and the base row.
  Future<void> clearFetchedRates() async {
    try {
      await exchangeRates.clearFetchedRates();
      _withSnapshot(await exchangeRates.loadSnapshot());
      _message = '已清除抓取到的汇率，手工覆盖保持不变';
    } on LedgerFailure catch (failure) {
      _message = failure.message;
    }
    _notify();
  }

  void setQuery(String value) {
    if (_query == value) {
      return;
    }
    _query = value;
    _notify();
  }

  void setBaseCurrency(String code) {
    if (_baseCurrencyCode == code) {
      return;
    }
    _baseCurrencyCode = code;
    _notify();
  }

  /// Parses the typed base amount; an unusable value clears every converted
  /// number instead of silently using a different one.
  void setBaseAmountText(String text) {
    final parsed = Money.parse(text, baseCurrency, allowZero: true);
    final next = parsed.isValid && parsed.minorAmount! > 0
        ? parsed.minorAmount
        : null;
    if (next == _baseAmountMinor) {
      return;
    }
    _baseAmountMinor = next;
    _notify();
  }

  Future<void> setSort(ExchangeRateSort sort) async {
    if (_settings.sort == sort) {
      return;
    }
    final updated = _settings.copyWith(sort: sort);
    await settingsRepository.saveExchangeRateSettings(updated);
    _withSettings(updated);
    _notify();
  }

  /// Saves a manual override of [currency].
  Future<bool> saveOverride(String currency, int rateScaled) async {
    try {
      await exchangeRates.saveOverride(
        currency: currency,
        rateScaled: rateScaled,
      );
      _withSnapshot(await exchangeRates.loadSnapshot());
      _message = '已保存 $currency 的手工汇率';
      _notify();
      return true;
    } on LedgerFailure catch (failure) {
      _message = failure.message;
      _notify();
      return false;
    }
  }

  /// Deletes the active override of [currency] and falls back to the base when
  /// the deleted rate was the display base.
  Future<bool> deleteOverride(String currency) async {
    try {
      await exchangeRates.deleteOverride(currency);
      if (_baseCurrencyCode == currency) {
        _baseCurrencyCode = kBaseCurrencyCode;
      }
      _withSnapshot(await exchangeRates.loadSnapshot());
      _message = '已删除 $currency 的手工汇率';
      _notify();
      return true;
    } on LedgerFailure catch (failure) {
      _message = failure.message;
      _notify();
      return false;
    }
  }

  /// Ratio text prefilled in the edit dialog of [currency].
  String ratioTextFor(String currency) {
    final entry = _snapshot?.entryFor(currency);
    final rate = entry?.effectiveRateScaled;
    if (rate == null) {
      return '1 : 1';
    }
    return ExchangeRateRules.formatRatioInput(rate);
  }

  /// Whether [currency] has a manual override that can be deleted.
  bool hasOverride(String currency) {
    final entry = _snapshot?.entryFor(currency);
    return entry?.origin == ExchangeRateOrigin.manualOverride;
  }

  void clearMessage() {
    _message = null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  ExchangeRateRowView _rowView(ExchangeRateEntry entry, Currency currency) {
    final baseRate = _snapshot?.rateFor(_baseCurrencyCode);
    final targetRate = entry.effectiveRateScaled;
    final amount = _baseAmountMinor;
    final rateText = ExchangeRateRules.adaptiveRateText(
      baseRateScaled: baseRate,
      targetRateScaled: targetRate,
    );
    final converted = amount == null || rateText == null
        ? null
        : ExchangeRateRules.convertedValueText(
            amountMinor: amount,
            baseCurrency: baseCurrency,
            targetCurrency: currency,
            baseRateScaled: baseRate,
            targetRateScaled: targetRate,
          );
    final updatedAtMs = entry.effectiveUpdatedAtMs;
    return ExchangeRateRowView(
      entry: entry,
      currency: currency,
      rateText: rateText,
      convertedValue: converted,
      updatedAt: updatedAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(updatedAtMs, isUtc: true),
    );
  }

  void _sortRows(List<ExchangeRateRowView> rows) {
    switch (_settings.sort) {
      case ExchangeRateSort.code:
        rows.sort(
          (ExchangeRateRowView a, ExchangeRateRowView b) =>
              a.currency.code.compareTo(b.currency.code),
        );
      case ExchangeRateSort.name:
        rows.sort((ExchangeRateRowView a, ExchangeRateRowView b) {
          final byName = a.currency.name.compareTo(b.currency.name);
          return byName != 0
              ? byName
              : a.currency.code.compareTo(b.currency.code);
        });
      case ExchangeRateSort.rate:
        rows.sort((ExchangeRateRowView a, ExchangeRateRowView b) {
          final aRate = a.entry.effectiveRateScaled;
          final bRate = b.entry.effectiveRateScaled;
          if (aRate == null && bRate == null) {
            return a.currency.code.compareTo(b.currency.code);
          }
          if (aRate == null) {
            return 1;
          }
          if (bRate == null) {
            return -1;
          }
          return bRate.compareTo(aRate);
        });
    }
  }

  String? _refreshMessage(ExchangeRateRefreshResult result) {
    switch (result.status) {
      case ExchangeRateRefreshStatus.updated:
        return result.message ?? '汇率已更新';
      case ExchangeRateRefreshStatus.upToDate:
        return '汇率数据已是最新';
      case ExchangeRateRefreshStatus.manual:
        return '当前数据源为手工维护，不发起网络请求';
      case ExchangeRateRefreshStatus.idle:
        return null;
      case ExchangeRateRefreshStatus.cached:
        return '已使用最近一次抓取的汇率';
      case ExchangeRateRefreshStatus.failed:
        return result.message ?? '刷新汇率失败，已保留原有汇率';
    }
  }

  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }
}
