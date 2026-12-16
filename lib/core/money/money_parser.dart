import '../errors/app_failure.dart';
import '../errors/result.dart';

/// Locale-independent decimal input with a fixed scale of 100.
final class MoneyParser {
  const MoneyParser();

  static const maxAmountMinor = 999999999999999;
  static final _maxAmount = BigInt.from(maxAmountMinor);
  static final _scale = BigInt.from(100);
  static final _decimal = RegExp(r'^-?[0-9]+(?:\.[0-9]{1,2})?$');

  /// Rejects grouping, whitespace, exponents and more than two fractional digits.
  Result<int, AppFailure> parse(String text) {
    final match = _decimal.firstMatch(text);
    if (match == null || match.end != text.length) {
      return const Failure(
        ValidationFailure(
          'Expected a decimal with at most two fraction digits.',
          field: 'amount',
        ),
      );
    }

    final negative = text.startsWith('-');
    final parts = (negative ? text.substring(1) : text).split('.');
    final fraction = parts.length == 2 ? parts[1].padRight(2, '0') : '00';
    final magnitude = BigInt.parse(parts[0]) * _scale + BigInt.parse(fraction);
    if (magnitude > _maxAmount) {
      return const Failure(
        AmountOverflow(
          'Single amounts must be within ±9999999999999.99.',
          field: 'amount',
        ),
      );
    }
    return Success((negative ? -magnitude : magnitude).toInt());
  }

  /// Formats any int64 balance, including its minimum, without native abs overflow.
  String format(int minor) {
    final value = BigInt.from(minor);
    final magnitude = value.abs();
    final whole = magnitude ~/ _scale;
    final fraction = (magnitude % _scale).toString().padLeft(2, '0');
    return '${value.isNegative ? '-' : ''}$whole.$fraction';
  }
}
