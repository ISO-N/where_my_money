import '../../domain/rates.dart';

class RateRequest {
  const RateRequest(this.url, {this.body, this.headers = const {}});
  final String url;
  final String? body;
  final Map<String, String> headers;
}

RateRequest frankfurterRequest({
  String base = 'EUR',
  String? quote,
  String? day,
}) {
  final endpoint = Uri.https('api.frankfurter.dev', '/v2/rates.csv', {
    'base': base,
    'quotes': ?quote,
    'date': ?day,
  });
  return RateRequest(endpoint.toString());
}

List<RateRequest> rateRequests(RateProvider provider) => switch (provider) {
  RateProvider.frankfurter => [frankfurterRequest()],
  RateProvider.custom => const [],
  RateProvider.argentina => const [
    RateRequest(
      "https://api.bcra.gob.ar/estadisticascambiarias/v1.0/Cotizaciones",
    ),
  ],
  RateProvider.belarus => const [
    RateRequest("https://api.nbrb.by/exrates/rates?periodicity=0"),
  ],
  RateProvider.canada => const [
    RateRequest(
      "https://www.bankofcanada.ca/valet/observations/group/FX_RATES_DAILY/json?recent=1",
    ),
  ],
  RateProvider.czech => const [
    RateRequest(
      "https://www.cnb.cz/en/financial-markets/foreign-exchange-market/central-bank-exchange-rate-fixing/central-bank-exchange-rate-fixing/daily.txt",
    ),
    RateRequest(
      "https://www.cnb.cz/en/financial-markets/foreign-exchange-market/fx-rates-of-other-currencies/fx-rates-of-other-currencies/fx_rates.txt",
    ),
  ],
  RateProvider.denmark => const [
    RateRequest("https://www.nationalbanken.dk/api/currencyratesxml?lang=en"),
  ],
  RateProvider.ecb => const [
    RateRequest(
      "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml",
    ),
  ],
  RateProvider.georgia => const [
    RateRequest(
      "https://nbg.gov.ge/gw/api/ct/monetarypolicy/currencies/en/json",
    ),
  ],
  RateProvider.hungary => const [
    // The published SOAP service address uses HTTP.
    RateRequest(
      "http://www.mnb.hu/arfolyamok.asmx",
      headers: {
        "Content-Type": "text/xml; charset=utf-8",
        "SOAPAction": "http://www.mnb.hu/webservices/MNBArfolyamServiceSoap/GetCurrentExchangeRates",
      },
      body: "<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\"><s:Body><GetCurrentExchangeRates xmlns=\"http://www.mnb.hu/webservices/\"/></s:Body></s:Envelope>",
    ),
  ],
  RateProvider.israel => const [
    RateRequest("https://boi.org.il/PublicApi/GetExchangeRates?asXml=true"),
  ],
  RateProvider.italy => const [
    RateRequest(
      "https://tassidicambio.bancaditalia.it/terzevalute-wf-web/rest/v1.0/latestRates?lang=en",
      headers: {'Accept': 'application/json'},
    ),
  ],
  RateProvider.kazakhstan => const [
    RateRequest("https://www.nationalbank.kz/rss/rates_all.xml"),
  ],
  RateProvider.malaysia => const [
    RateRequest(
      "https://api.bnm.gov.my/public/exchange-rate?quote=rm",
      headers: {"Accept": "application/vnd.BNM.API.v1+json"},
    ),
  ],
  RateProvider.myanmar => const [
    RateRequest("https://forex.cbm.gov.mm/api/latest"),
  ],
  RateProvider.norway => const [
    RateRequest(
      "https://data.norges-bank.no/api/data/EXR/B..NOK.SP?format=sdmx-compact-2.1&lastNObservations=1",
    ),
  ],
  RateProvider.poland => const [
    RateRequest("https://api.nbp.pl/api/exchangerates/tables/A?format=xml"),
    RateRequest("https://api.nbp.pl/api/exchangerates/tables/B?format=xml"),
  ],
  RateProvider.romania => const [
    RateRequest("https://curs.bnr.ro/nbrfxrates.xml"),
  ],
  RateProvider.russia => const [
    RateRequest("https://cbr.ru/scripts/XML_daily_eng.asp"),
  ],
  RateProvider.switzerland => const [
    RateRequest("https://www.snb.ch/public/en/rss/exchangeRates"),
  ],
  RateProvider.ukraine => const [
    RateRequest("https://bank.gov.ua/NBU_Exchange/exchange?json"),
  ],
  RateProvider.uzbekistan => const [
    RateRequest("https://cbu.uz/ru/arkhiv-kursov-valyut/json/"),
  ],
};
