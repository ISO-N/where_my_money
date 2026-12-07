import 'dart:convert';

import 'package:xml/xml.dart' as xml;

import '../models/exchange_rate.dart';
import '../models/exchange_rate_source.dart';
import '../money/rate_decimal.dart';
import 'exchange_rate_parsing.dart';

/// The bundled official exchange rate sources and the manual one.
///
/// Every parser is a pure function over the raw response bodies in request
/// order: unit normalisation, update time derivation and the cross rate to the
/// fixed base currency stay in integer arithmetic, so a fixed sample response
/// fully determines the result.
abstract final class ExchangeRateSources {
  static const String argentina = 'central_bank_of_argentina';
  static const String belarus = 'national_bank_of_belarus';
  static const String canada = 'bank_of_canada';
  static const String czech = 'czech_national_bank';
  static const String denmark = 'danmarks_national_bank';
  static const String europeanCentralBank = 'euro_central_bank';
  static const String georgia = 'national_bank_of_georgia';
  static const String hungary = 'central_bank_of_hungary';
  static const String israel = 'bank_of_israel';
  static const String italy = 'bank_of_italy';
  static const String kazakhstan = 'national_bank_of_kazakhstan';
  static const String malaysia = 'central_bank_of_malaysia';
  static const String myanmar = 'central_bank_of_myanmar';
  static const String norway = 'norges_bank';
  static const String poland = 'national_bank_of_poland';
  static const String romania = 'national_bank_of_romania';
  static const String russia = 'bank_of_russia';
  static const String switzerland = 'swiss_national_bank';
  static const String ukraine = 'national_bank_of_ukraine';
  static const String uzbekistan = 'central_bank_of_uzbekistan';

  /// `user_custom` is the manual source: no request, overrides only.
  static const String manual = kManualExchangeRateSourceId;

  /// Every selectable source, in the order of the reference product.
  static const List<ExchangeRateSourceDefinition>
  all = <ExchangeRateSourceDefinition>[
    ExchangeRateSourceDefinition(
      id: argentina,
      displayName: 'Banco Central de la República Argentina',
      referenceUrl: 'https://www.bcra.gob.ar/en/quotes-by-date/',
      baseCurrency: 'ARS',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://api.bcra.gob.ar/estadisticascambiarias/v1.0/Cotizaciones',
        ),
      ],
      parser: _parseArgentina,
    ),
    ExchangeRateSourceDefinition(
      id: belarus,
      displayName: 'Нацыянальны банк Рэспублiкi Беларусь',
      referenceUrl: 'https://www.nbrb.by/engl/statistics/rates/ratesdaily',
      baseCurrency: 'BYN',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://api.nbrb.by/exrates/rates?periodicity=0',
        ),
      ],
      parser: _parseBelarus,
    ),
    ExchangeRateSourceDefinition(
      id: canada,
      displayName: 'Bank of Canada',
      referenceUrl:
          'https://www.bankofcanada.ca/rates/exchange/daily-exchange-rates/',
      baseCurrency: 'CAD',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://www.bankofcanada.ca/valet/observations/group/'
          'FX_RATES_DAILY/json?recent=1',
        ),
      ],
      parser: _parseCanada,
    ),
    ExchangeRateSourceDefinition(
      id: czech,
      displayName: 'Česká národní banka',
      referenceUrl:
          'https://www.cnb.cz/en/financial-markets/foreign-exchange-market/'
          'central-bank-exchange-rate-fixing/'
          'central-bank-exchange-rate-fixing/',
      baseCurrency: 'CZK',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://www.cnb.cz/en/financial-markets/foreign-exchange-market/'
          'fx-rates-of-other-currencies/fx-rates-of-other-currencies/'
          'fx_rates.txt',
        ),
        ExchangeRateSourceRequest.get(
          'https://www.cnb.cz/en/financial-markets/foreign-exchange-market/'
          'central-bank-exchange-rate-fixing/'
          'central-bank-exchange-rate-fixing/daily.txt',
        ),
      ],
      parser: _parseCzech,
    ),
    ExchangeRateSourceDefinition(
      id: denmark,
      displayName: 'Danmarks Nationalbank',
      referenceUrl:
          'https://www.nationalbanken.dk/en/what-we-do/stable-prices-'
          'monetary-policy-and-the-danish-economy/exchange-rates',
      baseCurrency: 'DKK',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://www.nationalbanken.dk/api/currencyratesxml?lang=en',
        ),
      ],
      parser: _parseDenmark,
    ),
    ExchangeRateSourceDefinition(
      id: europeanCentralBank,
      displayName: 'European Central Bank',
      referenceUrl:
          'https://www.ecb.europa.eu/stats/policy_and_exchange_rates/'
          'euro_reference_exchange_rates/html/index.en.html',
      baseCurrency: 'EUR',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml',
        ),
      ],
      parser: _parseEuropeanCentralBank,
    ),
    ExchangeRateSourceDefinition(
      id: georgia,
      displayName: 'საქართველოს ეროვნული ბანკი',
      referenceUrl: 'https://nbg.gov.ge/en/monetary-policy/currency',
      baseCurrency: 'GEL',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://nbg.gov.ge/gw/api/ct/monetarypolicy/currencies/en/json',
        ),
      ],
      parser: _parseGeorgia,
    ),
    ExchangeRateSourceDefinition(
      id: hungary,
      displayName: 'Magyar Nemzeti Bank',
      referenceUrl: 'https://www.mnb.hu/en/arfolyamok',
      baseCurrency: 'HUF',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.post(
          'http://www.mnb.hu/arfolyamok.asmx',
          body:
              '<s:Envelope '
              'xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">'
              '<s:Body><GetCurrentExchangeRates '
              'xmlns="http://www.mnb.hu/webservices/" '
              'xmlns:i="http://www.w3.org/2001/XMLSchema-instance"/>'
              '</s:Body></s:Envelope>',
          headers: <String, String>{
            'Content-Type': 'text/xml; charset=utf-8',
            'SOAPAction':
                'http://www.mnb.hu/webservices/MNBArfolyamServiceSoap/'
                'GetCurrentExchangeRates',
          },
        ),
      ],
      parser: _parseHungary,
    ),
    ExchangeRateSourceDefinition(
      id: israel,
      displayName: 'בנק ישראל',
      referenceUrl:
          'https://www.boi.org.il/en/economic-roles/financial-markets/'
          'exchange-rates/',
      baseCurrency: 'ILS',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://boi.org.il/PublicApi/GetExchangeRates?asXml=true',
        ),
      ],
      parser: _parseIsrael,
    ),
    ExchangeRateSourceDefinition(
      id: italy,
      displayName: "Banca d'Italia",
      referenceUrl:
          'https://tassidicambio.bancaditalia.it/terzevalute-wf-ui-web/'
          'latestRates',
      baseCurrency: 'EUR',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://tassidicambio.bancaditalia.it/terzevalute-wf-web/'
          'rest/v1.0/latestRates?lang=en',
          headers: <String, String>{'Accept': 'application/json'},
        ),
      ],
      parser: _parseItaly,
    ),
    ExchangeRateSourceDefinition(
      id: kazakhstan,
      displayName: 'Қазақстан Республикасының Ұлттық Банкі',
      referenceUrl:
          'https://nationalbank.kz/en/exchangerates/'
          'ezhednevnye-oficialnye-rynochnye-kursy-valyut',
      baseCurrency: 'KZT',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://www.nationalbank.kz/rss/rates_all.xml',
        ),
      ],
      parser: _parseKazakhstan,
    ),
    ExchangeRateSourceDefinition(
      id: malaysia,
      displayName: 'Bank Negara Malaysia',
      referenceUrl: 'https://www.bnm.gov.my/exchange-rates',
      baseCurrency: 'MYR',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://api.bnm.gov.my/public/exchange-rate?quote=rm',
          headers: <String, String>{
            'Accept': 'application/vnd.BNM.API.v1+json',
          },
        ),
      ],
      parser: _parseMalaysia,
    ),
    ExchangeRateSourceDefinition(
      id: myanmar,
      displayName: 'မြန်မာနိုင်ငံတော်ဗဟိုဘဏ်',
      referenceUrl: 'https://forex.cbm.gov.mm/index.php/fxrate',
      baseCurrency: 'MMK',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get('https://forex.cbm.gov.mm/api/latest'),
      ],
      parser: _parseMyanmar,
    ),
    ExchangeRateSourceDefinition(
      id: norway,
      displayName: 'Norges Bank',
      referenceUrl:
          'https://www.norges-bank.no/en/topics/Statistics/exchange_rates/',
      baseCurrency: 'NOK',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://data.norges-bank.no/api/data/EXR/B..NOK.SP'
          '?format=sdmx-compact-2.1&lastNObservations=1',
        ),
      ],
      parser: _parseNorway,
    ),
    ExchangeRateSourceDefinition(
      id: poland,
      displayName: 'Narodowy Bank Polski',
      referenceUrl:
          'https://nbp.pl/en/statistic-and-financial-reporting/rates/',
      baseCurrency: 'PLN',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://api.nbp.pl/api/exchangerates/tables/B?format=xml',
        ),
        ExchangeRateSourceRequest.get(
          'https://api.nbp.pl/api/exchangerates/tables/A?format=xml',
        ),
      ],
      parser: _parsePoland,
    ),
    ExchangeRateSourceDefinition(
      id: romania,
      displayName: 'Banca Naţională a României',
      referenceUrl: 'https://www.bnr.ro/en/561-exchange-rates',
      baseCurrency: 'RON',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get('https://curs.bnr.ro/nbrfxrates.xml'),
      ],
      parser: _parseRomania,
    ),
    ExchangeRateSourceDefinition(
      id: russia,
      displayName: 'Банк России',
      referenceUrl: 'https://www.cbr.ru/eng/currency_base/daily/',
      baseCurrency: 'RUB',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://cbr.ru/scripts/XML_daily_eng.asp',
        ),
      ],
      parser: _parseRussia,
    ),
    ExchangeRateSourceDefinition(
      id: switzerland,
      displayName: 'Schweizerische Nationalbank',
      referenceUrl:
          'https://www.snb.ch/en/the-snb/mandates-goals/statistics/'
          'statistics-pub/current_interest_exchange_rates',
      baseCurrency: 'CHF',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://www.snb.ch/public/en/rss/exchangeRates',
        ),
      ],
      parser: _parseSwitzerland,
    ),
    ExchangeRateSourceDefinition(
      id: ukraine,
      displayName: 'Національний банк України',
      referenceUrl: 'https://bank.gov.ua/en/markets/exchangerates',
      baseCurrency: 'UAH',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://bank.gov.ua/NBU_Exchange/exchange?json',
        ),
      ],
      parser: _parseUkraine,
    ),
    ExchangeRateSourceDefinition(
      id: uzbekistan,
      displayName: 'O‘zbekiston Respublikasi Markaziy banki',
      referenceUrl: 'https://cbu.uz/en/arkhiv-kursov-valyut/',
      baseCurrency: 'UZS',
      requests: <ExchangeRateSourceRequest>[
        ExchangeRateSourceRequest.get(
          'https://cbu.uz/ru/arkhiv-kursov-valyut/json/',
        ),
      ],
      parser: _parseUzbekistan,
    ),
    ExchangeRateSourceDefinition(
      id: manual,
      displayName: kManualExchangeRateSourceName,
      referenceUrl: '',
      baseCurrency: kBaseCurrencyCode,
      requests: <ExchangeRateSourceRequest>[],
      parser: _parseManual,
    ),
  ];

  /// Source with [id], null when the identifier is unknown.
  static ExchangeRateSourceDefinition? find(String id) {
    for (final source in all) {
      if (source.id == id) {
        return source;
      }
    }
    return null;
  }

  /// Display name of [id], or the raw identifier for an unknown value.
  static String displayNameOf(String id) => find(id)?.displayName ?? id;

  /// Whether [id] names a source this build can refresh from.
  static bool isKnown(String id) => find(id) != null;
}

// -----------------------------------------------------------------------------
// Shared request helpers
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseManual(List<String> bodies) =>
    const ParsedExchangeRates(
      sourceId: ExchangeRateSources.manual,
      baseCurrency: kBaseCurrencyCode,
      updateTimeMs: 0,
      rates: <ParsedExchangeRate>[],
    );

String _body(List<String> bodies, int index) {
  if (index >= bodies.length) {
    throw unparseableResponse();
  }
  return bodies[index];
}

Object? _json(String body) {
  try {
    return jsonDecode(body);
  } on FormatException {
    throw unparseableResponse();
  }
}

xml.XmlDocument _xml(String body) {
  try {
    return xml.XmlDocument.parse(body);
  } on xml.XmlParserException {
    throw unparseableResponse();
  } on xml.XmlTagException {
    throw unparseableResponse();
  }
}

Map<String, dynamic>? _map(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return <String, dynamic>{
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };
  }
  return null;
}

List<Object?>? _list(Object? value) {
  if (value is List) {
    return List<Object?>.unmodifiable(value);
  }
  return null;
}

String? _text(Object? value) {
  if (value == null) {
    return null;
  }
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

Iterable<xml.XmlElement> _elements(xml.XmlNode node, String localName) => node
    .descendants
    .whereType<xml.XmlElement>()
    .where((xml.XmlElement element) => element.name.local == localName);

Iterable<xml.XmlElement> _children(xml.XmlNode node, String localName) => node
    .children
    .whereType<xml.XmlElement>()
    .where((xml.XmlElement element) => element.name.local == localName);

/// Text of the first [localName] descendant, null when absent.
String? _elementText(xml.XmlNode node, String localName) {
  for (final element in _elements(node, localName)) {
    return element.innerText.trim();
  }
  return null;
}

ParsedExchangeRates _result({
  required String sourceId,
  required String baseCurrency,
  required int? updateTimeMs,
  required Iterable<ParsedExchangeRate?> rates,
}) {
  final parsed = <ParsedExchangeRate>[
    for (final rate in rates)
      if (rate != null && rate.rate.isPositive) rate,
  ];
  if (parsed.isEmpty || updateTimeMs == null) {
    throw unparseableResponse();
  }
  // The source base is exactly one of itself; dropping it would leave the base
  // currency without a fetched value after rebasing.
  if (!parsed.any((ParsedExchangeRate rate) => rate.currency == baseCurrency)) {
    parsed.add(ParsedExchangeRate(baseCurrency, RateDecimal.fromInt(1)));
  }
  return ParsedExchangeRates(
    sourceId: sourceId,
    baseCurrency: baseCurrency,
    updateTimeMs: updateTimeMs,
    rates: List<ParsedExchangeRate>.unmodifiable(parsed),
  );
}

ParsedExchangeRate? _inverse(String currency, Object? basePerUnit) {
  final rate = positiveDecimal(basePerUnit);
  if (rate == null) {
    return null;
  }
  return ParsedExchangeRate(currency, RateDecimal.fromInt(1).divideBy(rate));
}

// -----------------------------------------------------------------------------
// Source time zones
// -----------------------------------------------------------------------------

// Publication zones of the sources, spelled exactly as the reference product
// spells them. The bundled database is the complete IANA set, so they resolve.

const String _argentinaZone = 'America/Buenos_Aires';
const String _ukraineZone = 'Europe/Kiev';
const String _malaysiaZone = 'Asia/Kuala_Lumpur';

// -----------------------------------------------------------------------------
// Argentina
// -----------------------------------------------------------------------------

/// `C/100 UNIDADES` declares how many foreign units the quote is for.
final RegExp _perUnitPattern = RegExp(r'C/(\d+(?:\.\d+)*)\s+UNIDADES');

ParsedExchangeRates _parseArgentina(List<String> bodies) {
  final root = _map(_json(_body(bodies, 0)));
  final results = _map(root?['results']);
  final details = _list(results?['detalle']);
  if (results == null || details == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  for (final item in details) {
    final detail = _map(item);
    if (detail == null) {
      continue;
    }
    final currency = _text(detail['codigoMoneda']);
    final quote = positiveDecimal(detail['tipoCotizacion']);
    if (currency == null || quote == null) {
      continue;
    }
    var unit = RateDecimal.fromInt(1);
    final description = _text(detail['descripcion']);
    if (description != null) {
      final match = _perUnitPattern.firstMatch(description);
      if (match != null) {
        // Dots group thousands in the description, e.g. `C/1.000 UNIDADES`.
        final parsed = decimalText(match.group(1)!.replaceAll('.', ''));
        if (parsed == null || !parsed.isPositive) {
          continue;
        }
        unit = parsed;
      }
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(quote)));
  }
  return _result(
    sourceId: ExchangeRateSources.argentina,
    baseCurrency: 'ARS',
    updateTimeMs: isoDateMs(_text(results['fecha']) ?? '', _argentinaZone),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Belarus
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseBelarus(List<String> bodies) {
  final items = _list(_json(_body(bodies, 0)));
  if (items == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  int? latestUpdateMs;
  for (final item in items) {
    final row = _map(item);
    if (row == null) {
      continue;
    }
    final currency = _text(row['Cur_Abbreviation']);
    if (currency == null) {
      continue;
    }
    final updateMs = zonedDateTimeMs(_text(row['Date']) ?? '', 'Europe/Minsk');
    if (updateMs == null) {
      throw unparseableResponse();
    }
    if (latestUpdateMs == null || updateMs > latestUpdateMs) {
      latestUpdateMs = updateMs;
    }
    final unit = positiveDecimal(row['Cur_Scale']);
    final officialRate = positiveDecimal(row['Cur_OfficialRate']);
    if (unit == null || officialRate == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(officialRate)));
  }
  return _result(
    sourceId: ExchangeRateSources.belarus,
    baseCurrency: 'BYN',
    updateTimeMs: latestUpdateMs,
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Canada
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseCanada(List<String> bodies) {
  final root = _map(_json(_body(bodies, 0)));
  final observations = _list(root?['observations']);
  if (observations == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate>[];
  final seen = <String>{};
  String? latestDate;
  for (final item in observations) {
    final observation = _map(item);
    if (observation == null) {
      continue;
    }
    final date = _text(observation['d']);
    if (date != null &&
        (latestDate == null || date.compareTo(latestDate) > 0)) {
      latestDate = date;
    }
    for (final entry in observation.entries) {
      final name = entry.key;
      if (name.length < 8 || !name.startsWith('FX') || !name.endsWith('CAD')) {
        continue;
      }
      final currency = name.substring(2, 5);
      final value = _map(entry.value);
      final rate = _inverse(currency, value?['v']);
      if (rate == null || !seen.add(currency)) {
        continue;
      }
      rates.add(rate);
    }
  }
  return _result(
    sourceId: ExchangeRateSources.canada,
    baseCurrency: 'CAD',
    updateTimeMs: latestDate == null
        ? null
        : isoDateMs(latestDate, 'America/Toronto', hour: 16, minute: 30),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Czech National Bank
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseCzech(List<String> bodies) {
  return mergeParsedExchangeRates(<ParsedExchangeRates>[
    _parseCzechBody(_body(bodies, 0)),
    _parseCzechBody(_body(bodies, 1)),
  ]);
}

ParsedExchangeRates _parseCzechBody(String body) {
  final lines = body.split('\n');
  if (lines.length < 3) {
    throw unparseableResponse();
  }
  final header = lines[0].split('#');
  if (header.length != 2) {
    throw unparseableResponse();
  }
  final updateDate = header[0].trim();
  final titles = <String>[
    for (final title in lines[1].split('|')) title.trim(),
  ];
  final codeIndex = titles.indexOf('Code');
  final amountIndex = titles.indexOf('Amount');
  final rateIndex = titles.indexOf('Rate');
  if (codeIndex < 0 || amountIndex < 0 || rateIndex < 0) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  for (final raw in lines.skip(2)) {
    final line = raw.trim();
    if (line.isEmpty) {
      continue;
    }
    final items = line.split('|');
    if (codeIndex >= items.length ||
        amountIndex >= items.length ||
        rateIndex >= items.length) {
      continue;
    }
    final currency = items[codeIndex].trim();
    final amount = positiveDecimal(items[amountIndex].trim());
    final rate = positiveDecimal(items[rateIndex].trim());
    if (currency.isEmpty || amount == null || rate == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, amount.divideBy(rate)));
  }
  return _result(
    sourceId: ExchangeRateSources.czech,
    baseCurrency: 'CZK',
    // The fixing is declared every working day after 14:30 Prague time.
    updateTimeMs: englishDateMs(
      updateDate,
      'Europe/Prague',
      hour: 14,
      minute: 30,
    ),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Danmarks Nationalbank
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseDenmark(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  final root = document.rootElement;
  final baseCurrency = _text(root.getAttribute('refcur'));
  final days = _children(root, 'dailyrates').toList();
  if (baseCurrency == null || days.isEmpty) {
    throw unparseableResponse();
  }
  final day = days.first;
  final rates = <ParsedExchangeRate?>[];
  for (final currency in _children(day, 'currency')) {
    final code = _text(currency.getAttribute('code'));
    final rate = positiveDecimal(currency.getAttribute('rate'));
    if (code == null || rate == null) {
      continue;
    }
    // The list is the price in Danish kroner for 100 units.
    rates.add(
      ParsedExchangeRate(code, RateDecimal.fromInt(100).divideBy(rate)),
    );
  }
  return _result(
    sourceId: ExchangeRateSources.denmark,
    baseCurrency: baseCurrency,
    updateTimeMs: isoDateMs(
      _text(day.getAttribute('id')) ?? '',
      'Europe/Copenhagen',
      hour: 16,
    ),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// European Central Bank
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseEuropeanCentralBank(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  xml.XmlElement? timeCube;
  for (final element in _elements(document.rootElement, 'Cube')) {
    if (element.getAttribute('time') != null) {
      timeCube = element;
      break;
    }
  }
  if (timeCube == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  for (final currency in _children(timeCube, 'Cube')) {
    final code = _text(currency.getAttribute('currency'));
    final rate = positiveDecimal(currency.getAttribute('rate'));
    if (code == null || rate == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(code, rate));
  }
  return _result(
    sourceId: ExchangeRateSources.europeanCentralBank,
    baseCurrency: 'EUR',
    // Reference rates are published around 16:00 CET on every working day.
    updateTimeMs: isoDateMs(
      _text(timeCube.getAttribute('time')) ?? '',
      'Europe/Berlin',
      hour: 16,
    ),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// National Bank of Georgia
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseGeorgia(List<String> bodies) {
  final groups = _list(_json(_body(bodies, 0)));
  final group = groups == null || groups.isEmpty ? null : _map(groups.first);
  final currencies = _list(group?['currencies']);
  if (currencies == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  int? latestUpdateMs;
  for (final item in currencies) {
    final row = _map(item);
    if (row == null) {
      continue;
    }
    final currency = _text(row['code']);
    final updateMs = instantMs(_text(row['date']) ?? '');
    if (updateMs == null) {
      throw unparseableResponse();
    }
    if (latestUpdateMs == null || updateMs > latestUpdateMs) {
      latestUpdateMs = updateMs;
    }
    final quantity = positiveDecimal(row['quantity']);
    final rate = positiveDecimal(row['rate']);
    if (currency == null || quantity == null || rate == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, quantity.divideBy(rate)));
  }
  return _result(
    sourceId: ExchangeRateSources.georgia,
    baseCurrency: 'GEL',
    updateTimeMs: latestUpdateMs,
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Central Bank of Hungary
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseHungary(List<String> bodies) {
  final envelope = _xml(_body(bodies, 0));
  final payload = _elementText(
    envelope.rootElement,
    'GetCurrentExchangeRatesResult',
  );
  if (payload == null || payload.isEmpty) {
    throw unparseableResponse();
  }
  final document = _xml(payload);
  final days = _elements(document.rootElement, 'Day').toList();
  if (days.isEmpty) {
    throw unparseableResponse();
  }
  final day = days.first;
  final rates = <ParsedExchangeRate?>[];
  for (final element in _children(day, 'Rate')) {
    final currency = _text(element.getAttribute('curr'));
    final unit = positiveDecimal(element.getAttribute('unit'));
    final rate = positiveDecimal(element.innerText.trim());
    if (currency == null || unit == null || rate == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(rate)));
  }
  return _result(
    sourceId: ExchangeRateSources.hungary,
    baseCurrency: 'HUF',
    // Rates are fixed at 11 am Budapest time.
    updateTimeMs: isoDateMs(
      _text(day.getAttribute('date')) ?? '',
      'Europe/Budapest',
      hour: 11,
    ),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Bank of Israel
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseIsrael(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  final items = _elements(
    document.rootElement,
    'ExchangeRateResponseDTO',
  ).toList();
  if (items.isEmpty) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  for (final item in items) {
    final currency = _text(_elementText(item, 'Key'));
    final rate = positiveDecimal(_elementText(item, 'CurrentExchangeRate'));
    final unit = positiveDecimal(_elementText(item, 'Unit'));
    if (currency == null || rate == null || unit == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(rate)));
  }
  final lastUpdate = _text(_elementText(items.first, 'LastUpdate'));
  return _result(
    sourceId: ExchangeRateSources.israel,
    baseCurrency: 'ILS',
    updateTimeMs: lastUpdate == null ? null : instantMs(lastUpdate),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Bank of Italy
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseItaly(List<String> bodies) {
  final root = _map(_json(_body(bodies, 0)));
  final items = _list(root?['latestRates']);
  if (items == null) {
    throw unparseableResponse();
  }
  final latestPerCurrency = <String, ({int updateMs, RateDecimal rate})>{};
  int? latestUpdateMs;
  for (final item in items) {
    final row = _map(item);
    if (row == null) {
      continue;
    }
    final currency = _text(row['isoCode']);
    final updateMs = isoDateMs(
      _text(row['referenceDate']) ?? '',
      'Europe/Rome',
    );
    if (currency == null || updateMs == null) {
      throw unparseableResponse();
    }
    if (latestUpdateMs == null || updateMs > latestUpdateMs) {
      latestUpdateMs = updateMs;
    }
    final rate = positiveDecimal(row['eurRate']);
    if (rate == null) {
      continue;
    }
    final existing = latestPerCurrency[currency];
    if (existing == null || updateMs > existing.updateMs) {
      latestPerCurrency[currency] = (updateMs: updateMs, rate: rate);
    }
  }
  return _result(
    sourceId: ExchangeRateSources.italy,
    baseCurrency: 'EUR',
    updateTimeMs: latestUpdateMs,
    rates: <ParsedExchangeRate?>[
      for (final entry in latestPerCurrency.entries)
        ParsedExchangeRate(entry.key, entry.value.rate),
    ],
  );
}

// -----------------------------------------------------------------------------
// National Bank of Kazakhstan
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseKazakhstan(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  final items = _elements(document.rootElement, 'item').toList();
  if (items.isEmpty) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  int? latestUpdateMs;
  for (final item in items) {
    final currency = _text(_elementText(item, 'title'));
    final rate = positiveDecimal(_elementText(item, 'description'));
    final unit = positiveDecimal(_elementText(item, 'quant'));
    final date = _text(_elementText(item, 'pubDate'));
    if (currency == null || rate == null || unit == null || date == null) {
      continue;
    }
    // The tenge rate against the dollar is fixed at 15:30, other currencies
    // through the cross rates fixed at 16:00 Astana time.
    final minute = currency == 'USD' ? 30 : 0;
    final hour = currency == 'USD' ? 15 : 16;
    final updateMs = dottedDateMs(
      date,
      'Asia/Almaty',
      hour: hour,
      minute: minute,
    );
    if (updateMs == null) {
      throw unparseableResponse();
    }
    if (latestUpdateMs == null || updateMs > latestUpdateMs) {
      latestUpdateMs = updateMs;
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(rate)));
  }
  return _result(
    sourceId: ExchangeRateSources.kazakhstan,
    baseCurrency: 'KZT',
    updateTimeMs: latestUpdateMs,
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Central Bank of Malaysia
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseMalaysia(List<String> bodies) {
  final root = _map(_json(_body(bodies, 0)));
  final items = _list(root?['data']);
  final meta = _map(root?['meta']);
  if (items == null || meta == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  for (final item in items) {
    final row = _map(item);
    if (row == null) {
      continue;
    }
    final currency = _text(row['currency_code']);
    final unit = positiveDecimal(row['unit']);
    final rate = _map(row['rate']);
    final middle = positiveDecimal(rate?['middle_rate']);
    if (currency == null || unit == null || middle == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(middle)));
  }
  return _result(
    sourceId: ExchangeRateSources.malaysia,
    baseCurrency: 'MYR',
    updateTimeMs: zonedDateTimeMs(
      _text(meta['last_updated']) ?? '',
      _malaysiaZone,
    ),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Central Bank of Myanmar
// -----------------------------------------------------------------------------

/// Currencies the central bank quotes per 100 units instead of per unit.
const Map<String, int> _myanmarSpecialUnits = <String, int>{
  'JPY': 100,
  'KHR': 100,
  'IDR': 100,
  'KRW': 100,
  'LAK': 100,
  'VND': 100,
};

ParsedExchangeRates _parseMyanmar(List<String> bodies) {
  final root = _map(_json(_body(bodies, 0)));
  final rateMap = _map(root?['rates']);
  final timestamp = intValue(root?['timestamp']);
  if (rateMap == null || timestamp == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  for (final entry in rateMap.entries) {
    final text = entry.value.toString().replaceAll(',', '');
    final rate = positiveDecimal(text);
    if (rate == null) {
      continue;
    }
    final unit = _myanmarSpecialUnits[entry.key] ?? 1;
    rates.add(
      ParsedExchangeRate(entry.key, RateDecimal.fromInt(unit).divideBy(rate)),
    );
  }
  return _result(
    sourceId: ExchangeRateSources.myanmar,
    baseCurrency: 'MMK',
    // The API reports seconds, the ledger stores milliseconds.
    updateTimeMs: timestamp * 1000,
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Norges Bank
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseNorway(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  final series = _elements(document.rootElement, 'Series');
  final rates = <ParsedExchangeRate?>[];
  int? latestUpdateMs;
  for (final item in series) {
    final baseCurrency = _text(item.getAttribute('BASE_CUR'));
    final targetCurrency = _text(item.getAttribute('QUOTE_CUR'));
    if (baseCurrency == null || targetCurrency != 'NOK') {
      continue;
    }
    final observations = _children(item, 'Obs').toList();
    if (observations.isEmpty) {
      continue;
    }
    final observation = observations.first;
    final updateMs = isoDateMs(
      _text(observation.getAttribute('TIME_PERIOD')) ?? '',
      'Europe/Oslo',
      hour: 16,
    );
    if (updateMs == null) {
      throw unparseableResponse();
    }
    if (latestUpdateMs == null || updateMs > latestUpdateMs) {
      latestUpdateMs = updateMs;
    }
    final rate = positiveDecimal(observation.getAttribute('OBS_VALUE'));
    final exponent = intValue(item.getAttribute('UNIT_MULT'));
    if (rate == null || exponent == null || exponent < 0) {
      continue;
    }
    var finalRate = RateDecimal.fromInt(1).divideBy(rate);
    if (exponent > 0) {
      finalRate = finalRate.multiply(RateDecimal.fromInt(_tenPow(exponent)));
    }
    rates.add(ParsedExchangeRate(baseCurrency, finalRate));
  }
  return _result(
    sourceId: ExchangeRateSources.norway,
    baseCurrency: 'NOK',
    updateTimeMs: latestUpdateMs,
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// National Bank of Poland
// -----------------------------------------------------------------------------

ParsedExchangeRates _parsePoland(List<String> bodies) {
  return mergeParsedExchangeRates(<ParsedExchangeRates>[
    _parsePolandTable(_body(bodies, 0)),
    _parsePolandTable(_body(bodies, 1)),
  ]);
}

ParsedExchangeRates _parsePolandTable(String body) {
  final document = _xml(body);
  final tables = _children(document.rootElement, 'ExchangeRatesTable').toList();
  if (tables.isEmpty) {
    throw unparseableResponse();
  }
  final table = tables.first;
  final date = _text(_elementText(table, 'EffectiveDate'));
  final rates = <ParsedExchangeRate?>[];
  for (final rateElement in _elements(table, 'Rate')) {
    final currency = _text(_elementText(rateElement, 'Code'));
    final mid = positiveDecimal(_elementText(rateElement, 'Mid'));
    if (currency == null || mid == null) {
      continue;
    }
    rates.add(
      ParsedExchangeRate(currency, RateDecimal.fromInt(1).divideBy(mid)),
    );
  }
  return _result(
    sourceId: ExchangeRateSources.poland,
    baseCurrency: 'PLN',
    // Table A is published between 11:45 and 12:15 Warsaw time.
    updateTimeMs: date == null
        ? null
        : isoDateMs(date, 'Europe/Warsaw', hour: 12, minute: 15),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// National Bank of Romania
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseRomania(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  final root = document.rootElement;
  final baseCurrency = _text(_elementText(root, 'OrigCurrency'));
  final publishingDate = _text(_elementText(root, 'PublishingDate'));
  final cubes = _elements(root, 'Cube').toList();
  if (baseCurrency == null || publishingDate == null || cubes.isEmpty) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  for (final element in _children(cubes.first, 'Rate')) {
    final currency = _text(element.getAttribute('currency'));
    final rate = positiveDecimal(element.innerText.trim());
    if (currency == null || rate == null) {
      continue;
    }
    final multiplierText = _text(element.getAttribute('multiplier'));
    var unit = RateDecimal.fromInt(1);
    if (multiplierText != null) {
      final multiplier = decimalText(multiplierText);
      if (multiplier == null || !multiplier.isPositive) {
        continue;
      }
      unit = multiplier;
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(rate)));
  }
  return _result(
    sourceId: ExchangeRateSources.romania,
    baseCurrency: baseCurrency,
    updateTimeMs: isoDateMs(publishingDate, 'Europe/Bucharest', hour: 13),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Bank of Russia
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseRussia(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  final root = document.rootElement;
  final date = _text(root.getAttribute('Date'));
  final rates = <ParsedExchangeRate?>[];
  for (final item in _children(root, 'Valute')) {
    final currency = _text(_elementText(item, 'CharCode'));
    final unitRate = positiveDecimal(_elementText(item, 'VunitRate'));
    if (currency == null || unitRate == null) {
      continue;
    }
    rates.add(
      ParsedExchangeRate(currency, RateDecimal.fromInt(1).divideBy(unitRate)),
    );
  }
  return _result(
    sourceId: ExchangeRateSources.russia,
    baseCurrency: 'RUB',
    // Official rates are set as of 15:30 Moscow time.
    updateTimeMs: date == null
        ? null
        : dottedDateMs(date, 'Europe/Moscow', hour: 15, minute: 30),
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Swiss National Bank
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseSwitzerland(List<String> bodies) {
  final document = _xml(_body(bodies, 0));
  final root = document.rootElement;
  final published = _text(_elementText(root, 'pubDate'));
  final latestPerCurrency = <String, ({int period, RateDecimal rate})>{};
  for (final exchangeRate in _elements(root, 'exchangeRate')) {
    final baseCurrency = _text(_elementText(exchangeRate, 'baseCurrency'));
    final targetCurrency = _text(_elementText(exchangeRate, 'targetCurrency'));
    final unit = _text(_elementText(exchangeRate, 'unit'));
    if (baseCurrency != 'CHF' || unit != 'CHF' || targetCurrency == null) {
      continue;
    }
    final periodText = _text(_elementText(exchangeRate, 'period'));
    final value = positiveDecimal(_elementText(exchangeRate, 'value'));
    final exponent = intValue(_elementText(exchangeRate, 'unit_mult'));
    final period = periodText == null
        ? null
        : isoDateMs(periodText, 'Europe/Zurich');
    if (value == null || exponent == null || period == null) {
      continue;
    }
    var rate = RateDecimal.fromInt(1).divideBy(value);
    if (exponent > 1) {
      rate = rate.divideBy(RateDecimal.fromInt(_tenPow(exponent - 1)));
    } else if (exponent < 0) {
      rate = rate.multiply(RateDecimal.fromInt(_tenPow(-exponent)));
    } else if (exponent == 0) {
      continue;
    }
    final existing = latestPerCurrency[targetCurrency];
    if (existing == null || period > existing.period) {
      latestPerCurrency[targetCurrency] = (period: period, rate: rate);
    }
  }
  return _result(
    sourceId: ExchangeRateSources.switzerland,
    baseCurrency: 'CHF',
    updateTimeMs: published == null ? null : instantMs(published),
    rates: <ParsedExchangeRate?>[
      for (final entry in latestPerCurrency.entries)
        ParsedExchangeRate(entry.key, entry.value.rate),
    ],
  );
}

// -----------------------------------------------------------------------------
// National Bank of Ukraine
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseUkraine(List<String> bodies) {
  final items = _list(_json(_body(bodies, 0)));
  if (items == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  int? latestUpdateMs;
  for (final item in items) {
    final row = _map(item);
    if (row == null) {
      continue;
    }
    final currency = _text(row['CurrencyCodeL']);
    final updateMs = dottedDateMs(_text(row['StartDate']) ?? '', _ukraineZone);
    if (updateMs == null) {
      throw unparseableResponse();
    }
    if (latestUpdateMs == null || updateMs > latestUpdateMs) {
      latestUpdateMs = updateMs;
    }
    final units = positiveDecimal(row['Units']);
    final amount = positiveDecimal(row['Amount']);
    if (currency == null || units == null || amount == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, units.divideBy(amount)));
  }
  return _result(
    sourceId: ExchangeRateSources.ukraine,
    baseCurrency: 'UAH',
    updateTimeMs: latestUpdateMs,
    rates: rates,
  );
}

// -----------------------------------------------------------------------------
// Central Bank of Uzbekistan
// -----------------------------------------------------------------------------

ParsedExchangeRates _parseUzbekistan(List<String> bodies) {
  final items = _list(_json(_body(bodies, 0)));
  if (items == null) {
    throw unparseableResponse();
  }
  final rates = <ParsedExchangeRate?>[];
  int? latestUpdateMs;
  for (final item in items) {
    final row = _map(item);
    if (row == null) {
      continue;
    }
    final currency = _text(row['Ccy']);
    final updateMs = dottedDateMs(_text(row['Date']) ?? '', 'Asia/Samarkand');
    if (updateMs == null) {
      throw unparseableResponse();
    }
    if (latestUpdateMs == null || updateMs > latestUpdateMs) {
      latestUpdateMs = updateMs;
    }
    final unit = positiveDecimal(row['Nominal']);
    final rate = positiveDecimal(row['Rate']);
    if (currency == null || unit == null || rate == null) {
      continue;
    }
    rates.add(ParsedExchangeRate(currency, unit.divideBy(rate)));
  }
  return _result(
    sourceId: ExchangeRateSources.uzbekistan,
    baseCurrency: 'UZS',
    updateTimeMs: latestUpdateMs,
    rates: rates,
  );
}

int _tenPow(int exponent) {
  var value = 1;
  for (var i = 0; i < exponent; i++) {
    value *= 10;
  }
  return value;
}
