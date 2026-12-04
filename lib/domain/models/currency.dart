/// A currency supported by the ledger.
///
/// [minorDigits] is the number of fractional digits used by the currency's
/// smallest unit. Amounts are always handled in minor units.
class Currency {
  const Currency({
    required this.code,
    required this.minorDigits,
    required this.name,
    required this.symbol,
  });

  final String code;
  final int minorDigits;
  final String name;
  final String symbol;

  bool get hasFraction => minorDigits > 0;

  @override
  bool operator ==(Object other) =>
      other is Currency &&
      other.code == code &&
      other.minorDigits == minorDigits &&
      other.name == name &&
      other.symbol == symbol;

  @override
  int get hashCode => Object.hash(code, minorDigits, name, symbol);

  @override
  String toString() => 'Currency($code)';
}

/// Lookup used by the presentation and data layers to resolve bundled
/// currency metadata without depending on a concrete registry.
abstract interface class CurrencyLookup {
  List<Currency> get all;

  Currency? find(String code);

  Currency require(String code);
}
