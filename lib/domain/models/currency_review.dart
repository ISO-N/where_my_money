import 'currency.dart';

/// Currency identity an amount was interpreted with when the user reviewed it.
///
/// A form carries the reviewed value; the write transaction compares it with
/// the latest account currency before saving an amount. That way an amount is
/// never silently reinterpreted after an account gains or loses its currency
/// lock.
class CurrencyReview {
  const CurrencyReview({required this.code, required this.minorDigits});

  factory CurrencyReview.of(Currency currency) {
    return CurrencyReview(
      code: currency.code,
      minorDigits: currency.minorDigits,
    );
  }

  final String code;
  final int minorDigits;

  bool matches(Currency currency) =>
      currency.code == code && currency.minorDigits == minorDigits;

  @override
  bool operator ==(Object other) =>
      other is CurrencyReview &&
      other.code == code &&
      other.minorDigits == minorDigits;

  @override
  int get hashCode => Object.hash(code, minorDigits);

  @override
  String toString() => 'CurrencyReview($code/$minorDigits)';
}
