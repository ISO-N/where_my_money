// Exact positive ratios keep inverse/cross rates and two-amount input lossless.
class RateRatio {
  factory RateRatio(BigInt numerator, BigInt denominator) {
    if (numerator <= BigInt.zero || denominator <= BigInt.zero) {
      throw const FormatException('汇率必须大于 0');
    }
    final divisor = numerator.gcd(denominator);
    return RateRatio._(numerator ~/ divisor, denominator ~/ divisor);
  }
  const RateRatio._(this.numerator, this.denominator);
  final BigInt numerator, denominator;

  factory RateRatio.decimal(String text) {
    if (!RegExp(r'^\d{1,30}(?:\.\d{1,30})?$').hasMatch(text)) {
      throw const FormatException('请输入有效的十进制汇率');
    }
    final places = text.contains('.') ? text.split('.').last.length : 0;
    return RateRatio(
      BigInt.parse(text.replaceAll('.', '')),
      BigInt.from(10).pow(places),
    );
  }

  RateRatio get inverse => RateRatio(denominator, numerator);
  RateRatio operator *(RateRatio other) =>
      RateRatio(numerator * other.numerator, denominator * other.denominator);
  RateRatio operator /(RateRatio other) => this * other.inverse;

  String decimal({int places = 18}) {
    final scale = BigInt.from(10).pow(places);
    final rounded =
        (numerator * scale * BigInt.two + denominator) ~/
        (denominator * BigInt.two);
    final raw = rounded.toString().padLeft(places + 1, '0');
    if (places == 0) return raw;
    return '${raw.substring(0, raw.length - places)}.${raw.substring(raw.length - places)}'
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  int convert(int amount, int fromPrecision, int toPrecision) {
    final value =
        BigInt.from(amount).abs() *
        numerator *
        BigInt.from(10).pow(toPrecision);
    final unit = denominator * BigInt.from(10).pow(fromPrecision);
    final rounded = (value * BigInt.two + unit) ~/ (unit * BigInt.two);
    if (!rounded.isValidInt || rounded >= BigInt.from(0x7fffffffffffffff)) {
      throw const FormatException('折算金额过大，请核对金额和汇率');
    }
    return amount < 0 ? -rounded.toInt() : rounded.toInt();
  }
}
