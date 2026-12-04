import '../models/currency.dart';

/// Largest absolute amount, in minor units, that may be stored for one
/// transaction. Matches the reference product.
const int kMaxMinorAmount = 999999999999999;

/// Reasons an amount text cannot be accepted.
enum MoneyInputError {
  empty('请输入金额'),
  notANumber('金额格式不正确'),
  tooManyDecimals('小数位数超出该币种允许范围'),
  outOfRange('金额超出可保存范围'),
  mustBePositive('金额必须大于零'),
  mustBeNonNegative('金额不能为负数');

  const MoneyInputError(this.message);

  final String message;
}

/// Result of parsing an amount string.
class MoneyParseResult {
  const MoneyParseResult.success(this.minorAmount)
    : error = null,
      allowedMinorDigits = null;

  const MoneyParseResult.failure(this.error, {this.allowedMinorDigits})
    : minorAmount = null;

  final int? minorAmount;
  final MoneyInputError? error;
  final int? allowedMinorDigits;

  bool get isValid => minorAmount != null;

  /// User facing message, extended with the allowed fraction digits when the
  /// failure is about precision.
  String get message {
    final base = error?.message ?? '金额格式不正确';
    if (error == MoneyInputError.tooManyDecimals &&
        allowedMinorDigits != null) {
      return '$base（最多 $allowedMinorDigits 位小数）';
    }
    return base;
  }
}

/// Exact amount parsing and formatting in a currency's minor units.
abstract final class Money {
  static final RegExp _digitsOnly = RegExp(r'^\d+$');

  /// Parses [input] into minor units of [currency].
  ///
  /// Inputs are plain decimal strings. Grouping separators are not accepted.
  /// Trailing zeros beyond the currency precision are tolerated
  /// (`12.340` for a two digit currency means `12.34`), anything else with too
  /// many digits is rejected.
  static MoneyParseResult parse(
    String input,
    Currency currency, {
    bool allowNegative = false,
    bool allowZero = false,
  }) {
    final text = input.trim();
    if (text.isEmpty) {
      return const MoneyParseResult.failure(MoneyInputError.empty);
    }

    var sign = 1;
    var body = text;
    if (body.startsWith('-')) {
      sign = -1;
      body = body.substring(1);
    } else if (body.startsWith('+')) {
      body = body.substring(1);
    }
    if (body.isEmpty) {
      return const MoneyParseResult.failure(MoneyInputError.notANumber);
    }

    final parts = body.split('.');
    if (parts.length > 2) {
      return const MoneyParseResult.failure(MoneyInputError.notANumber);
    }
    final integerPart = parts[0];
    final fractionPart = parts.length == 2 ? parts[1] : '';
    if (!_digitsOnly.hasMatch(integerPart) ||
        (fractionPart.isNotEmpty && !_digitsOnly.hasMatch(fractionPart))) {
      return const MoneyParseResult.failure(MoneyInputError.notANumber);
    }

    var fraction = fractionPart;
    while (fraction.length > currency.minorDigits && fraction.endsWith('0')) {
      fraction = fraction.substring(0, fraction.length - 1);
    }
    if (fraction.length > currency.minorDigits) {
      return MoneyParseResult.failure(
        MoneyInputError.tooManyDecimals,
        allowedMinorDigits: currency.minorDigits,
      );
    }

    final digits = integerPart + fraction.padRight(currency.minorDigits, '0');
    final value = BigInt.parse(digits);
    if (value > BigInt.from(kMaxMinorAmount)) {
      return const MoneyParseResult.failure(MoneyInputError.outOfRange);
    }

    final signed = sign < 0 ? -value : value;
    if (!allowNegative && signed.isNegative) {
      return const MoneyParseResult.failure(MoneyInputError.mustBeNonNegative);
    }
    if (!allowZero && signed == BigInt.zero) {
      return const MoneyParseResult.failure(MoneyInputError.mustBePositive);
    }

    return MoneyParseResult.success(signed.toInt());
  }

  /// Formats [minor] with grouping separators and the currency precision.
  static String format(BigInt minor, Currency currency) {
    final negative = minor.isNegative;
    final absolute = minor.abs();
    final divisor = _pow10(currency.minorDigits);
    final whole = absolute ~/ divisor;
    final fraction = absolute % divisor;
    final buffer = StringBuffer();
    if (negative) {
      buffer.write('-');
    }
    buffer.write(groupDigits(whole.toString()));
    if (currency.minorDigits > 0) {
      buffer
        ..write('.')
        ..write(fraction.toString().padLeft(currency.minorDigits, '0'));
    }
    return buffer.toString();
  }

  /// Formats [minor] prefixed with the currency symbol when it is short
  /// enough, otherwise suffixed with the currency code.
  static String formatWithSymbol(BigInt minor, Currency currency) {
    final number = format(minor, currency);
    final symbol = currency.symbol.trim();
    if (symbol.isNotEmpty && symbol.runes.length <= 4) {
      if (number.startsWith('-')) {
        return '-$symbol${number.substring(1)}';
      }
      return '$symbol$number';
    }
    return '$number ${currency.code}';
  }

  /// Formats [minor] followed by the ISO code, always unambiguous.
  static String formatWithCode(BigInt minor, Currency currency) =>
      '${format(minor, currency)} ${currency.code}';

  /// Exact sum of already validated minor amounts.
  static BigInt sum(Iterable<int> values) {
    var total = BigInt.zero;
    for (final value in values) {
      total += BigInt.from(value);
    }
    return total;
  }

  /// Exact sum of minor deltas that may exceed the signed 64 bit range when
  /// accumulated.
  static BigInt sumBig(Iterable<BigInt> values) {
    var total = BigInt.zero;
    for (final value in values) {
      total += value;
    }
    return total;
  }

  /// Cross currency reference rate as `1 SOURCE ≈ x.yyyy DESTINATION`.
  ///
  /// Returns null when either side is not a positive amount.
  static String? formatConversionRate({
    required int sourceMinor,
    required Currency source,
    required int destinationMinor,
    required Currency destination,
  }) {
    if (sourceMinor <= 0 || destinationMinor <= 0) {
      return null;
    }
    const scale = 4;
    final numerator =
        BigInt.from(destinationMinor) * _pow10(source.minorDigits + scale);
    final denominator =
        BigInt.from(sourceMinor) * _pow10(destination.minorDigits);
    final scaled = (numerator + denominator ~/ BigInt.two) ~/ denominator;
    if (scaled == BigInt.zero) {
      return '1 ${source.code} ≈ 0 ${destination.code}';
    }
    final whole = scaled ~/ _pow10(scale);
    final fraction = scaled % _pow10(scale);
    final rate = _trimTrailingZeros(
      '${groupDigits(whole.toString())}.'
      '${fraction.toString().padLeft(scale, '0')}',
    );
    return '1 ${source.code} ≈ $rate ${destination.code}';
  }

  /// Inserts grouping separators every three digits.
  static String groupDigits(String digits) {
    if (digits.length <= 3) {
      return digits;
    }
    final buffer = StringBuffer();
    final firstGroup = digits.length % 3;
    var index = 0;
    if (firstGroup > 0) {
      buffer.write(digits.substring(0, firstGroup));
      index = firstGroup;
    }
    while (index < digits.length) {
      if (buffer.isNotEmpty) {
        buffer.write(',');
      }
      buffer.write(digits.substring(index, index + 3));
      index += 3;
    }
    return buffer.toString();
  }

  static BigInt _pow10(int exponent) => BigInt.from(10).pow(exponent);

  static String _trimTrailingZeros(String value) {
    var text = value;
    if (!text.contains('.')) {
      return text;
    }
    while (text.endsWith('0')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.endsWith('.')) {
      text = text.substring(0, text.length - 1);
    }
    return text;
  }
}
