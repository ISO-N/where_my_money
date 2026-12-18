import '../../core/errors/app_failure.dart';
import 'ledger_validation.dart';

/// A reduced, positive rational that can be stored in SQLite INTEGER columns.
final class PositiveRational {
  factory PositiveRational(BigInt numerator, BigInt denominator) {
    if (numerator <= BigInt.zero || denominator <= BigInt.zero) {
      throw const ValidationFailure('Rate must be positive.', field: 'rate');
    }
    final gcd = numerator.gcd(denominator);
    final n = numerator ~/ gcd;
    final d = denominator ~/ gcd;
    final max = BigInt.from(maxInt64);
    if (n > max || d > max) {
      throw const ValidationFailure(
        'Reduced rate exceeds int64.',
        field: 'rate',
      );
    }
    return PositiveRational._(n.toInt(), d.toInt());
  }
  factory PositiveRational.parse(String decimal) {
    final match = RegExp(r'^[0-9]+(?:\.[0-9]{1,12})?$').firstMatch(decimal);
    if (match == null || match.end != decimal.length) {
      throw const ValidationFailure(
        'Rate requires a plain positive decimal with at most 12 fractional digits.',
        field: 'rate',
      );
    }
    final parts = decimal.split('.');
    final fraction = parts.length == 2 ? parts[1] : '';
    return PositiveRational(
      BigInt.parse(parts[0] + fraction),
      BigInt.from(10).pow(fraction.length),
    );
  }
  const PositiveRational._(this.numerator, this.denominator);
  final int numerator;
  final int denominator;
  PositiveRational get inverted => PositiveRational._(denominator, numerator);
}
