import 'dart:math' as math;

import '../models/currency.dart';
import '../models/exchange_rate.dart';
import '../money/money.dart';
import '../money/rate_decimal.dart';

/// Reasons a manually entered rate cannot be saved.
enum ExchangeRateInputError {
  empty('请输入汇率'),
  malformed('请按「基准金额 : 目标金额」录入，例如 1 : 7.24'),
  notPositive('两个金额都必须大于零'),
  tooSmall('汇率小于最小可保存精度 0.00000001'),
  tooLarge('汇率超出可保存范围');

  const ExchangeRateInputError(this.message);

  final String message;
}

/// Result of parsing one manually entered rate.
class ExchangeRateInputResult {
  const ExchangeRateInputResult.success(this.rateScaled) : error = null;

  const ExchangeRateInputResult.failure(this.error) : rateScaled = null;

  final int? rateScaled;
  final ExchangeRateInputError? error;

  bool get isValid => rateScaled != null;

  String get message => error?.message ?? '';
}

/// Integer only rules of the single value rate table.
///
/// The stored meaning of every rate is "1 CNY equals `rateScaled / 1e8` units
/// of this currency"; any currency pair is the quotient of the two stored
/// rates, never a stored pair nor a stored reverse value.
abstract final class ExchangeRateRules {
  /// Whether [rateScaled] can be stored at all.
  static bool isRepresentable(int? rateScaled) =>
      rateScaled != null &&
      rateScaled >= kMinRateScaled &&
      rateScaled <= kMaxRateScaled;

  /// Cross rate `target / source`, scaled.
  ///
  /// Null when either side is unset: an unset currency is never treated as 1.
  static int? crossRateScaled({
    required int? sourceRateScaled,
    required int? targetRateScaled,
  }) {
    if (!isRepresentable(sourceRateScaled) ||
        !isRepresentable(targetRateScaled)) {
      return null;
    }
    final scaled =
        (BigInt.from(targetRateScaled!) * BigInt.from(kExchangeRateScale) +
            BigInt.from(sourceRateScaled!) ~/ BigInt.two) ~/
        BigInt.from(sourceRateScaled);
    if (scaled < BigInt.one || scaled > BigInt.from(kMaxRateScaled)) {
      return null;
    }
    return scaled.toInt();
  }

  /// Converts [amountMinor] of [source] into minor units of [target].
  ///
  /// The result is truncated to the target currency precision, matching the
  /// reference product: a suggestion or a displayed total never claims a
  /// fraction the currency cannot hold. Null when a rate is missing or the
  /// result is outside the storable range.
  static int? convertMinorAmount({
    required int amountMinor,
    required Currency source,
    required Currency target,
    required int? sourceRateScaled,
    required int? targetRateScaled,
  }) {
    final converted = convertMinorBigAmount(
      amountMinor: BigInt.from(amountMinor),
      source: source,
      target: target,
      sourceRateScaled: sourceRateScaled,
      targetRateScaled: targetRateScaled,
    );
    if (converted == null || converted.abs() > BigInt.from(kMaxMinorAmount)) {
      return null;
    }
    return converted.toInt();
  }

  /// Conversion of an arbitrary precision amount, truncated like
  /// [convertMinorAmount].
  ///
  /// Balances and totals can exceed the per transaction limit, so they need the
  /// same exact formula without the storable range check. Null when a rate is
  /// missing.
  static BigInt? convertMinorBigAmount({
    required BigInt amountMinor,
    required Currency source,
    required Currency target,
    required int? sourceRateScaled,
    required int? targetRateScaled,
  }) {
    if (!isRepresentable(sourceRateScaled) ||
        !isRepresentable(targetRateScaled)) {
      return null;
    }
    final numerator =
        amountMinor *
        BigInt.from(targetRateScaled!) *
        _pow10(target.minorDigits);
    final denominator =
        BigInt.from(sourceRateScaled!) * _pow10(source.minorDigits);
    return numerator ~/ denominator;
  }

  /// Value of [amountMinor] of [currency] in the base currency, minor units.
  ///
  /// A convenience wrapper for the "reference amount" next to a money field.
  static int? convertToBaseMinor({
    required int amountMinor,
    required Currency currency,
    required int? rateScaled,
    required CurrencyLookup currencies,
  }) {
    final base = currencies.find(kBaseCurrencyCode);
    if (base == null) {
      return null;
    }
    return convertMinorAmount(
      amountMinor: amountMinor,
      source: currency,
      target: base,
      sourceRateScaled: rateScaled,
      targetRateScaled: kExchangeRateScale,
    );
  }

  /// Parses `base amount : target amount`, for example `1 : 7.24`.
  ///
  /// The ratio form avoids typing a value that the fixed point table cannot
  /// represent, so a very small or very large rate stays enterable.
  static ExchangeRateInputResult parseRatioInput(String text) {
    final value = text.trim();
    if (value.isEmpty) {
      return const ExchangeRateInputResult.failure(
        ExchangeRateInputError.empty,
      );
    }
    final parts = value.split(':');
    if (parts.length != 2) {
      return const ExchangeRateInputResult.failure(
        ExchangeRateInputError.malformed,
      );
    }
    final baseAmount = _parsePositive(parts[0]);
    final targetAmount = _parsePositive(parts[1]);
    if (baseAmount == null || targetAmount == null) {
      return const ExchangeRateInputResult.failure(
        ExchangeRateInputError.malformed,
      );
    }
    if (!baseAmount.isPositive || !targetAmount.isPositive) {
      return const ExchangeRateInputResult.failure(
        ExchangeRateInputError.notPositive,
      );
    }
    final scaled = targetAmount
        .divideBy(baseAmount)
        .scaledToInt(kExchangeRateScale);
    if (scaled == null) {
      return const ExchangeRateInputResult.failure(
        ExchangeRateInputError.tooLarge,
      );
    }
    if (!isRepresentable(scaled)) {
      return const ExchangeRateInputResult.failure(
        ExchangeRateInputError.tooSmall,
      );
    }
    return ExchangeRateInputResult.success(scaled);
  }

  /// Ratio text of a stored value, ready to be edited as `1 : x`.
  static String formatRatioInput(int rateScaled) =>
      '1 : ${RateDecimal.fromScaledRate(rateScaled).toText()}';

  /// Whether [rateScaled] is a valid manual override of [currency].
  static bool canOverride(String currency) => currency != kBaseCurrencyCode;

  /// Adaptive display of the pair as `x : 1` or `1 : x`.
  ///
  /// The larger side is normalised to one, matching the reference product, so a
  /// strong and a weak currency read the same way.
  static String? adaptiveRateText({
    required int? baseRateScaled,
    required int? targetRateScaled,
  }) {
    if (!isRepresentable(baseRateScaled) ||
        !isRepresentable(targetRateScaled)) {
      return null;
    }
    final base = baseRateScaled!;
    final target = targetRateScaled!;
    if (base >= target) {
      return '${_formatRateValue(base, target)} : 1';
    }
    return '1 : ${_formatRateValue(target, base)}';
  }

  /// Value of [amountMinor] of [baseCurrency] expressed in [targetCurrency].
  ///
  /// Used by the rates page: the selected base amount is converted into every
  /// other currency with the same adaptive formatting as a rate.
  static String? convertedValueText({
    required int amountMinor,
    required Currency baseCurrency,
    required Currency targetCurrency,
    required int? baseRateScaled,
    required int? targetRateScaled,
  }) {
    if (!isRepresentable(baseRateScaled) ||
        !isRepresentable(targetRateScaled) ||
        amountMinor <= 0) {
      return null;
    }
    final numerator = BigInt.from(amountMinor) * BigInt.from(baseRateScaled!);
    final denominator =
        _pow10(baseCurrency.minorDigits) * BigInt.from(targetRateScaled!);
    return _formatDecimal(numerator, denominator);
  }

  static RateDecimal? _parsePositive(String text) {
    final value = text.trim();
    if (value.isEmpty) {
      return null;
    }
    return RateDecimal.tryParse(value);
  }

  static String _formatRateValue(int numerator, int denominator) {
    return _formatDecimal(BigInt.from(numerator), BigInt.from(denominator));
  }

  /// Decimal text of `numerator / denominator`, rounded to twelve fractional
  /// digits and then trimmed like the reference product does for rates.
  static String _formatDecimal(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero || numerator <= BigInt.zero) {
      return '0';
    }
    const fractionDigits = 12;
    final scaled =
        (numerator * _pow10(fractionDigits) * BigInt.two + denominator) ~/
        (denominator * BigInt.two);
    if (scaled == BigInt.zero) {
      return '0';
    }
    var text = RateDecimal.fromFixed(scaled, fractionDigits).toText();
    text = _trimRateText(text);
    return _groupIntegerPart(text);
  }

  /// Keeps at least six characters and four significant digits after the first
  /// non zero digit, the same reading as the reference product.
  static String _trimRateText(String text) {
    final decimalIndex = text.indexOf('.');
    if (decimalIndex < 0) {
      return text;
    }
    var firstNonZero = 0;
    for (var i = 0; i < text.length; i++) {
      final character = text[i];
      if (character != '.' && character != '0') {
        firstNonZero = math.min(i + 4, text.length);
        break;
      }
    }
    final end = math.max(6, math.max(firstNonZero, decimalIndex + 2));
    return text.substring(0, math.min(end, text.length));
  }

  static String _groupIntegerPart(String text) {
    final decimalIndex = text.indexOf('.');
    final integer = decimalIndex < 0 ? text : text.substring(0, decimalIndex);
    final fraction = decimalIndex < 0 ? '' : text.substring(decimalIndex);
    final grouped = Money.groupDigits(integer);
    return decimalIndex < 0 ? grouped : '$grouped$fraction';
  }

  static BigInt _pow10(int exponent) => BigInt.from(10).pow(exponent);
}
