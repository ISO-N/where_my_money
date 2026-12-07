/// Exact, non negative decimal value used while parsing and rebasing rates.
///
/// Exchange rate sources publish decimal strings, and a data source may need so
/// many divisions (unit normalisation, cross rate rebasing to the base
/// currency) that a lossy `double` or an early fixed point rounding would shift
/// the last displayed digit. This type keeps the value as an integer numerator
/// and a decimal scale, so every step stays exact and only the final storage
/// conversion rounds.
class RateDecimal {
  const RateDecimal._(this.units, this.scale);

  /// Numerator; the value is `units / 10^scale`.
  final BigInt units;

  /// Number of decimal digits of [units].
  final int scale;

  /// Value of [value] as a decimal with scale zero.
  factory RateDecimal.fromInt(int value) =>
      RateDecimal._(BigInt.from(value), 0);

  /// Decimal of [units] divided by `10^scale`.
  factory RateDecimal.fromFixed(BigInt units, int scale) =>
      RateDecimal._(units, scale);

  /// Stored rate of [scaled] with the fixed point factor as its scale.
  factory RateDecimal.fromScaledRate(int scaled) =>
      RateDecimal._(BigInt.from(scaled), 8);

  static final RegExp _pattern = RegExp(r'^(\d+)(?:\.(\d*))?$');

  /// Parses a plain decimal such as `7.24` or `0.0001234`.
  ///
  /// Grouping separators, signs and exponents are not accepted; callers
  /// normalise those first. A null result means the text is not a plain
  /// decimal; a zero value parses and callers decide whether it is usable.
  static RateDecimal? tryParse(String text) {
    final value = text.trim();
    final match = _pattern.firstMatch(value);
    if (match == null) {
      return null;
    }
    final integer = match.group(1)!;
    final fraction = match.group(2) ?? '';
    return RateDecimal._(BigInt.parse('$integer$fraction'), fraction.length);
  }

  bool get isPositive => units > BigInt.zero;

  /// Product of two decimals; exact, the scales add up.
  RateDecimal multiply(RateDecimal other) =>
      RateDecimal._(units * other.units, scale + other.scale);

  /// Quotient rounded half up to [precision] decimal digits.
  ///
  /// Division is the only inexact step of the parsers, and 24 digits are far
  /// beyond what the `1e8` storage or the displayed four significant digits can
  /// resolve.
  RateDecimal divideBy(RateDecimal divisor, {int precision = 24}) {
    if (!divisor.isPositive) {
      throw ArgumentError.value(divisor, 'divisor', 'must be positive');
    }
    final numerator = units * _pow10(divisor.scale + precision);
    final denominator = divisor.units * _pow10(scale);
    return RateDecimal._(_divideRounded(numerator, denominator), precision);
  }

  /// Value multiplied by [factor] and rounded half up to an `int`.
  ///
  /// Returns null when the result does not fit the signed 64 bit range, which
  /// is the range the ledger stores.
  int? scaledToInt(int factor) {
    final numerator = units * BigInt.from(factor);
    final denominator = _pow10(scale);
    final scaled = _divideRounded(numerator, denominator);
    if (scaled > BigInt.from(9223372036854775807)) {
      return null;
    }
    return scaled.toInt();
  }

  /// Plain decimal text without trailing fractional zeros.
  String toText() {
    var digits = units.toString();
    if (scale == 0) {
      return digits;
    }
    if (digits.length <= scale) {
      digits = digits.padLeft(scale + 1, '0');
    }
    final integer = digits.substring(0, digits.length - scale);
    var fraction = digits.substring(digits.length - scale);
    while (fraction.endsWith('0')) {
      fraction = fraction.substring(0, fraction.length - 1);
    }
    return fraction.isEmpty ? integer : '$integer.$fraction';
  }

  static BigInt _divideRounded(BigInt numerator, BigInt denominator) {
    // Half up for the positive values rates allow; a rate is never negative.
    return (numerator * BigInt.two + denominator) ~/ (denominator * BigInt.two);
  }

  static BigInt _pow10(int exponent) => BigInt.from(10).pow(exponent);
}
