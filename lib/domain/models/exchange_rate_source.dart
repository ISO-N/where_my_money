import '../money/rate_decimal.dart';

/// HTTP method of one data source request.
enum ExchangeRateRequestMethod { get, post }

/// One request a data source needs to publish its rates.
///
/// Requests only ever point at the fixed public address of the source: no
/// ledger value, account, category, tag, draft or media metadata is ever part
/// of a rate request.
class ExchangeRateSourceRequest {
  const ExchangeRateSourceRequest.get(
    this.url, {
    this.headers = const <String, String>{},
  }) : method = ExchangeRateRequestMethod.get,
       body = null;

  const ExchangeRateSourceRequest.post(
    this.url, {
    required this.body,
    this.headers = const <String, String>{},
  }) : method = ExchangeRateRequestMethod.post;

  final String url;
  final String? body;
  final Map<String, String> headers;
  final ExchangeRateRequestMethod method;
}

/// One rate as the source published it, relative to the source base currency.
class ParsedExchangeRate {
  const ParsedExchangeRate(this.currency, this.rate);

  final String currency;

  /// Units of [currency] per one unit of the source base currency.
  final RateDecimal rate;
}

/// Outcome of parsing one response, or of merging several of them.
class ParsedExchangeRates {
  const ParsedExchangeRates({
    required this.sourceId,
    required this.baseCurrency,
    required this.updateTimeMs,
    required this.rates,
  });

  final String sourceId;

  /// Base currency of this response; the merged result takes the last one.
  final String baseCurrency;

  /// Publication instant of the rates, UTC milliseconds.
  final int updateTimeMs;

  /// Every rate the response contained, including unknown currency codes.
  ///
  /// Unknown codes are dropped by the caller against the bundled currency
  /// whitelist, so a new currency at a source never becomes a ledger currency.
  final List<ParsedExchangeRate> rates;

  ParsedExchangeRate? rateFor(String currency) {
    for (final rate in rates) {
      if (rate.currency == currency) {
        return rate;
      }
    }
    return null;
  }
}

/// A data source that can be selected for a refresh.
class ExchangeRateSourceDefinition {
  const ExchangeRateSourceDefinition({
    required this.id,
    required this.displayName,
    required this.referenceUrl,
    required this.baseCurrency,
    required this.requests,
    required this.parser,
  });

  /// Stable identifier stored in `app_settings.exchange_rate_source`.
  final String id;

  /// Official native language name shown on the rates page.
  final String displayName;

  /// Public page explaining the published rates.
  final String referenceUrl;

  /// Base currency the source publishes its rates against.
  ///
  /// Some sources announce the base in the response instead; the parser
  /// returns the authoritative value.
  final String baseCurrency;

  /// Requests needed to fetch every published rate, in reference order.
  final List<ExchangeRateSourceRequest> requests;

  /// Parses the responses in request order into one merged result.
  final ParsedExchangeRates Function(List<String> bodies) parser;

  /// The manual source sends no request at all.
  bool get isManual => requests.isEmpty;
}

/// Why a refresh could not produce usable rates.
class ExchangeRateSourceFailure implements Exception {
  const ExchangeRateSourceFailure(
    this.message, {
    this.isMissingBaseCurrency = false,
  });

  /// Reason shown to the user; the ledger is left untouched.
  final String message;

  /// Whether the failure is "the source did not publish the base currency".
  ///
  /// This case has its own message because it is actionable: switching to a
  /// source that publishes CNY makes the refresh work again.
  final bool isMissingBaseCurrency;

  @override
  String toString() => message;
}
