import 'package:timezone/timezone.dart' as tz;

import '../models/exchange_rate.dart';
import '../models/exchange_rate_source.dart';
import '../money/rate_decimal.dart';

/// Shared decoding used by every exchange rate source parser.
///
/// Everything here is a pure function: no network, no database and no clock, so
/// each source can be verified against a fixed sample response.

/// Months the Czech style English date format uses.
const List<String> _englishMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Failed source response: the ledger is left untouched.
ExchangeRateSourceFailure unparseableResponse() =>
    const ExchangeRateSourceFailure('所选数据源返回的内容无法解析');

/// The selected source published no rate for the pivot currency.
ExchangeRateSourceFailure missingBaseCurrency() =>
    const ExchangeRateSourceFailure(
      '所选数据源未提供 CNY 的汇率，已保留原有汇率',
      isMissingBaseCurrency: true,
    );

/// Reads a decimal from a JSON number, a JSON string or an XML attribute.
///
/// A comma is accepted as decimal separator because several sources publish
/// rates that way. Returns null when the text is not a plain decimal.
RateDecimal? decimalValue(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return RateDecimal.fromInt(value);
  }
  if (value is num) {
    return decimalText(value.toString());
  }
  return decimalText(value.toString().trim());
}

/// Reads a decimal from text, accepting a comma decimal separator.
RateDecimal? decimalText(String text) {
  final value = text.replaceAll(',', '.').replaceAll(' ', '');
  if (value.isEmpty) {
    return null;
  }
  return RateDecimal.tryParse(value);
}

/// Reads a decimal that must be greater than zero, else null.
RateDecimal? positiveDecimal(Object? value) {
  final decimal = decimalValue(value);
  if (decimal == null || !decimal.isPositive) {
    return null;
  }
  return decimal;
}

/// Reads a whole number from a JSON number or string.
int? intValue(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

/// Instant of a wall clock time in [timezoneId].
int zoneTimeMs(
  String timezoneId, {
  required int year,
  required int month,
  required int day,
  int hour = 0,
  int minute = 0,
}) {
  final location = tz.getLocation(timezoneId);
  return tz.TZDateTime(
    location,
    year,
    month,
    day,
    hour,
    minute,
  ).millisecondsSinceEpoch;
}

/// Instant of `YYYY-MM-DD` (optionally followed by a time) in [timezoneId].
int? isoDateMs(String text, String timezoneId, {int hour = 0, int minute = 0}) {
  final parts = text.trim().split('T');
  final date = _threeInts(parts.first, '-');
  if (date == null) {
    return null;
  }
  return zoneTimeMs(
    timezoneId,
    year: date[0],
    month: date[1],
    day: date[2],
    hour: hour,
    minute: minute,
  );
}

/// Instant of `YYYY-MM-DD`, `YYYY-MM-DD HH:MM` or `YYYY-MM-DDTHH:MM` in
/// [timezoneId]; seconds are accepted and ignored.
int? zonedDateTimeMs(String text, String timezoneId) {
  final parts = text.trim().split(RegExp(r'[T ]'));
  final date = _threeInts(parts.first, '-');
  if (date == null) {
    return null;
  }
  var hour = 0;
  var minute = 0;
  if (parts.length > 1) {
    final time = parts[1].split(':');
    if (time.length < 2) {
      return null;
    }
    final parsedHour = int.tryParse(time[0]);
    final parsedMinute = int.tryParse(time[1]);
    if (parsedHour == null || parsedMinute == null) {
      return null;
    }
    hour = parsedHour;
    minute = parsedMinute;
  }
  return zoneTimeMs(
    timezoneId,
    year: date[0],
    month: date[1],
    day: date[2],
    hour: hour,
    minute: minute,
  );
}

/// Instant of `DD.MM.YYYY` in [timezoneId].
int? dottedDateMs(
  String text,
  String timezoneId, {
  int hour = 0,
  int minute = 0,
}) {
  final date = _threeInts(text.trim(), '.');
  if (date == null) {
    return null;
  }
  return zoneTimeMs(
    timezoneId,
    year: date[2],
    month: date[1],
    day: date[0],
    hour: hour,
    minute: minute,
  );
}

/// Instant of `DD Mon YYYY` in [timezoneId].
int? englishDateMs(
  String text,
  String timezoneId, {
  int hour = 0,
  int minute = 0,
}) {
  final parts = text.trim().split(RegExp(r'\s+'));
  if (parts.length != 3) {
    return null;
  }
  final day = int.tryParse(parts[0]);
  final month = _englishMonths.indexOf(parts[1]) + 1;
  final year = int.tryParse(parts[2]);
  if (day == null || month < 1 || year == null) {
    return null;
  }
  return zoneTimeMs(
    timezoneId,
    year: year,
    month: month,
    day: day,
    hour: hour,
    minute: minute,
  );
}

/// Instant of an ISO 8601 instant with a zone designator, or of an RFC 1123
/// date such as `Thu, 01 Apr 2021 08:00:00 +0200`.
int? instantMs(String text) {
  // Some central banks publish seven fractional second digits while
  // `DateTime.parse` accepts at most six.
  final normalized = text.trim().replaceAllMapped(
    RegExp(r'(\.\d{6})\d+'),
    (Match match) => match.group(1)!,
  );
  final parsed = DateTime.tryParse(normalized);
  if (parsed != null) {
    return parsed.toUtc().millisecondsSinceEpoch;
  }
  return _rfc1123Ms(normalized);
}

/// RFC 1123 instants such as `Tue, 12 Nov 2024 11:00:50 GMT`.
///
/// `DateTime.parse` does not accept the English month name, so the RSS
/// publication date of the Swiss source needs its own reader.
int? _rfc1123Ms(String text) {
  final match = RegExp(
    r'^(?:[A-Za-z]{3},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+'
    r'(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(GMT|UTC|[+-]\d{4})?$',
  ).firstMatch(text);
  if (match == null) {
    return null;
  }
  final month =
      _englishMonths.indexOf(
        match.group(2)![0].toUpperCase() +
            match.group(2)!.substring(1).toLowerCase(),
      ) +
      1;
  if (month < 1) {
    return null;
  }
  final monthIndex = month;
  final zone = match.group(7);
  var offsetMinutes = 0;
  if (zone != null && zone != 'GMT' && zone != 'UTC') {
    final sign = zone.startsWith('-') ? -1 : 1;
    final hours = int.tryParse(zone.substring(1, 3));
    final minutes = int.tryParse(zone.substring(3, 5));
    if (hours == null || minutes == null) {
      return null;
    }
    offsetMinutes = sign * (hours * 60 + minutes);
  }
  final local = DateTime.utc(
    int.parse(match.group(3)!),
    monthIndex,
    int.parse(match.group(1)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6) ?? '0'),
  );
  return local.millisecondsSinceEpoch -
      offsetMinutes * Duration.millisecondsPerMinute;
}

/// Merges responses in request order.
///
/// A later response overwrites an earlier one for the same currency, the final
/// base currency and metadata come from the last response, and the base
/// currency itself is always exactly one.
ParsedExchangeRates mergeParsedExchangeRates(
  List<ParsedExchangeRates> responses,
) {
  if (responses.isEmpty) {
    throw unparseableResponse();
  }
  final last = responses.last;
  final merged = <String, RateDecimal>{};
  for (final response in responses) {
    for (final rate in response.rates) {
      merged[rate.currency] = rate.rate;
    }
  }
  merged[last.baseCurrency] = RateDecimal.fromInt(1);
  final currencies = merged.keys.toList()..sort();
  return ParsedExchangeRates(
    sourceId: last.sourceId,
    baseCurrency: last.baseCurrency,
    updateTimeMs: last.updateTimeMs,
    rates: <ParsedExchangeRate>[
      for (final currency in currencies)
        ParsedExchangeRate(currency, merged[currency]!),
    ],
  );
}

/// Rates converted to the fixed base currency and ready to be stored.
class StoredExchangeRates {
  const StoredExchangeRates({required this.rates, required this.rejected});

  /// Scaled rates relative to the base currency, keyed by currency code.
  final Map<String, int> rates;

  /// Currencies dropped because the rate could not be represented.
  final List<String> rejected;
}

/// Converts a merged source response into rates relative to [baseCurrency].
///
/// Only [allowedCurrencies] are kept, non positive values are skipped, and a
/// rate below the fixed point resolution is rejected instead of being stored
/// distorted. Throws [ExchangeRateSourceFailure] when the source did not
/// publish the base currency: bridging through a third currency would mix the
/// fetched values with old ones and blur where a rate came from.
StoredExchangeRates toStoredRates(
  ParsedExchangeRates merged, {
  required Iterable<String> allowedCurrencies,
  String baseCurrency = kBaseCurrencyCode,
}) {
  final baseRate = merged.rateFor(baseCurrency)?.rate;
  if (baseRate == null || !baseRate.isPositive) {
    throw missingBaseCurrency();
  }
  final allowed = allowedCurrencies.toSet();
  final rates = <String, int>{};
  final rejected = <String>[];
  for (final rate in merged.rates) {
    if (!allowed.contains(rate.currency)) {
      continue;
    }
    if (rate.currency == baseCurrency) {
      rates[baseCurrency] = kExchangeRateScale;
      continue;
    }
    if (!rate.rate.isPositive) {
      continue;
    }
    final scaled = rate.rate.divideBy(baseRate).scaledToInt(kExchangeRateScale);
    if (scaled == null) {
      rejected.add(rate.currency);
      continue;
    }
    if (scaled < kMinRateScaled) {
      rejected.add(rate.currency);
      continue;
    }
    rates[rate.currency] = scaled;
  }
  rates[baseCurrency] = kExchangeRateScale;
  return StoredExchangeRates(rates: rates, rejected: rejected);
}

List<int>? _threeInts(String text, String separator) {
  final parts = text.split(separator);
  if (parts.length != 3) {
    return null;
  }
  final values = <int>[];
  for (final part in parts) {
    final value = int.tryParse(part.trim());
    if (value == null) {
      return null;
    }
    values.add(value);
  }
  return values;
}
