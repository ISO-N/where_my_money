import '../../domain/models/currency.dart';
import '../resources/currencies.dart';

/// Currency lookup backed by the currencies table merged with bundled labels.
class LedgerCurrencyLookup implements CurrencyLookup {
  LedgerCurrencyLookup(Iterable<Currency> currencies)
    : _byCode = <String, Currency>{
        for (final currency in currencies) currency.code: currency,
      },
      _ordered = List<Currency>.unmodifiable(currencies);

  /// Registry using only bundled data; useful before the database is open.
  factory LedgerCurrencyLookup.bundled() =>
      LedgerCurrencyLookup(kBundledCurrencies.values);

  final Map<String, Currency> _byCode;
  final List<Currency> _ordered;

  @override
  List<Currency> get all => _ordered;

  @override
  Currency? find(String code) => _byCode[code];

  @override
  Currency require(String code) {
    final currency = find(code);
    if (currency == null) {
      throw ArgumentError.value(code, 'code', 'Unknown currency');
    }
    return currency;
  }
}
