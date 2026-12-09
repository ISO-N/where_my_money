import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/exchange_rate_repository.dart';
import '../../../../domain/models/exchange_rate.dart';
import '../../../../domain/services/exchange_rate_rules.dart';
import '../../../core/async_part.dart';

/// One currency with the current balance of its accounts.
class NetWorthCurrencyTotal {
  const NetWorthCurrencyTotal({
    required this.currency,
    required this.balanceMinor,
    required this.convertedMinor,
  });

  final Currency currency;

  /// Sum of the current balances of every account in this currency.
  final BigInt balanceMinor;

  /// The same balance in the display base, null when the rate is unset.
  final BigInt? convertedMinor;

  bool get isConverted => convertedMinor != null;
}

/// Read only conversion of the current account balances into one currency.
///
/// Nothing here writes: the base is a viewing choice and no statistics figure
/// changes. A currency without a rate is reported separately and never counted
/// as if its rate were one.
class NetWorthViewModel extends ChangeNotifier {
  NetWorthViewModel({
    required this.accounts,
    required this.exchangeRates,
    required this.currencies,
  });

  final AccountRepository accounts;
  final ExchangeRateRepository exchangeRates;
  final CurrencyLookup currencies;

  AsyncPart<List<Account>> _state = const AsyncPart.loading();
  ExchangeRatesSnapshot? _snapshot;
  String _baseCurrencyCode = kBaseCurrencyCode;
  bool _disposed = false;

  /// The loaded accounts with one shared load and failure policy.
  AsyncPart<List<Account>> get state => _state;

  List<Account> get _accounts => _state.value ?? const <Account>[];

  bool get isLoading => _state.isLoading;

  bool get hasError => _state.hasError;

  String failureText([String fallback = '净资产加载失败']) =>
      _state.failureText(fallback);

  String get baseCurrencyCode => _baseCurrencyCode;

  Currency get baseCurrency =>
      currencies.find(_baseCurrencyCode) ??
      currencies.require(kBaseCurrencyCode);

  /// Accounts with a non zero balance or any movement, for the count line.
  int get accountCount => _accounts.length;

  /// Data source of the rates used by this view.
  String? get sourceId => _snapshot?.sourceId;

  /// Time of the last refresh, null when never refreshed.
  DateTime? get fetchedAt {
    final milliseconds = _snapshot?.fetchedAtMs;
    return milliseconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  }

  /// Currencies whose balance could be converted, ordered by code.
  List<NetWorthCurrencyTotal> get convertedTotals {
    final result = <NetWorthCurrencyTotal>[
      for (final total in _currencyTotals())
        if (total.isConverted) total,
    ];
    result.sort(
      (NetWorthCurrencyTotal a, NetWorthCurrencyTotal b) =>
          a.currency.code.compareTo(b.currency.code),
    );
    return result;
  }

  /// Currencies without a rate: listed, never counted.
  List<NetWorthCurrencyTotal> get unsetTotals {
    final result = <NetWorthCurrencyTotal>[
      for (final total in _currencyTotals())
        if (!total.isConverted && total.currency.code != _baseCurrencyCode)
          total,
    ];
    result.sort(
      (NetWorthCurrencyTotal a, NetWorthCurrencyTotal b) =>
          a.currency.code.compareTo(b.currency.code),
    );
    return result;
  }

  /// Sum of the converted balances, in minor units of the display base.
  BigInt get totalMinor {
    var total = BigInt.zero;
    for (final entry in convertedTotals) {
      total += entry.convertedMinor!;
    }
    return total;
  }

  /// Currencies the user can pick as the display base.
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

  Future<void> load() async {
    _state = _state.withLoading();
    _notify();
    try {
      final loadedAccounts = await accounts.loadAccounts();
      final snapshot = await exchangeRates.loadSnapshot();
      _snapshot = snapshot;
      _state = AsyncPart<List<Account>>.ready(loadedAccounts);
    } on Object catch (error) {
      _state = _state.withFailure(error);
    } finally {
      _notify();
    }
  }

  void setBaseCurrency(String code) {
    if (_baseCurrencyCode == code) {
      return;
    }
    _baseCurrencyCode = code;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<NetWorthCurrencyTotal> _currencyTotals() {
    final balances = <String, BigInt>{};
    final currencies = <String, Currency>{};
    for (final account in _accounts) {
      final code = account.currency.code;
      balances[code] = (balances[code] ?? BigInt.zero) + account.balanceMinor;
      currencies[code] = account.currency;
    }
    final baseRate = _snapshot?.rateFor(_baseCurrencyCode);
    return <NetWorthCurrencyTotal>[
      for (final entry in balances.entries)
        NetWorthCurrencyTotal(
          currency: currencies[entry.key]!,
          balanceMinor: entry.value,
          convertedMinor: _convert(
            amount: entry.value,
            currency: currencies[entry.key]!,
            baseCurrency: baseCurrency,
            sourceRateScaled: _snapshot?.rateFor(entry.key),
            targetRateScaled: baseRate,
          ),
        ),
    ];
  }

  BigInt? _convert({
    required BigInt amount,
    required Currency currency,
    required Currency baseCurrency,
    required int? sourceRateScaled,
    required int? targetRateScaled,
  }) {
    if (currency.code == baseCurrency.code) {
      return amount;
    }
    return ExchangeRateRules.convertMinorBigAmount(
      amountMinor: amount,
      source: currency,
      target: baseCurrency,
      sourceRateScaled: sourceRateScaled,
      targetRateScaled: targetRateScaled,
    );
  }

  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }
}
