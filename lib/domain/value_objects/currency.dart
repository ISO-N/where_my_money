import '../../core/errors/app_failure.dart';

/// Explicit P0 catalogue; every supported currency keeps the fixed ×100 scale.
final class Currency {
  factory Currency(String code) {
    if (!supportedCodes.contains(code)) {
      throw const ValidationFailure(
        'Unsupported currency code.',
        field: 'currency',
      );
    }
    return Currency._(code);
  }
  const Currency._(this.code);
  final String code;

  static const supportedCodes = {
    'CNY',
    'USD',
    'EUR',
    'GBP',
    'JPY',
    'HKD',
    'MOP',
    'TWD',
    'SGD',
    'KRW',
    'AUD',
    'CAD',
    'NZD',
    'CHF',
    'SEK',
    'NOK',
    'DKK',
    'THB',
    'MYR',
    'IDR',
    'PHP',
    'VND',
    'INR',
    'AED',
    'SAR',
    'ZAR',
    'BRL',
    'MXN',
    'PLN',
    'CZK',
    'HUF',
    'TRY',
  };

  @override
  bool operator ==(Object other) => other is Currency && other.code == code;
  @override
  int get hashCode => code.hashCode;
  @override
  String toString() => code;
}
