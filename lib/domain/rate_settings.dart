// Provider identifiers follow the local ezBookkeeping reference.
enum RateProvider {
  frankfurter('frankfurter', 'Frankfurter', 'https://frankfurter.dev/'),
  custom('user_custom', '用户自定义', ''),
  argentina(
    'central_bank_of_argentina',
    '阿根廷中央银行',
    'https://www.bcra.gob.ar/en/quotes-by-date/',
  ),
  belarus(
    'national_bank_of_belarus',
    '白俄罗斯国家银行',
    'https://www.nbrb.by/engl/statistics/rates/ratesdaily',
  ),
  canada(
    'bank_of_canada',
    '加拿大银行',
    'https://www.bankofcanada.ca/rates/exchange/daily-exchange-rates/',
  ),
  czech(
    'czech_national_bank',
    '捷克国家银行',
    'https://www.cnb.cz/en/financial-markets/foreign-exchange-market/central-bank-exchange-rate-fixing/central-bank-exchange-rate-fixing/',
  ),
  denmark(
    'danmarks_national_bank',
    '丹麦国家银行',
    'https://www.nationalbanken.dk/en/what-we-do/stable-prices-monetary-policy-and-the-danish-economy/exchange-rates',
  ),
  ecb(
    'euro_central_bank',
    '欧洲中央银行',
    'https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html',
  ),
  georgia(
    'national_bank_of_georgia',
    '格鲁吉亚国家银行',
    'https://nbg.gov.ge/en/monetary-policy/currency',
  ),
  hungary(
    'central_bank_of_hungary',
    '匈牙利国家银行',
    'https://www.mnb.hu/en/arfolyamok',
  ),
  israel(
    'bank_of_israel',
    '以色列银行',
    'https://www.boi.org.il/en/economic-roles/financial-markets/exchange-rates/',
  ),
  italy(
    'bank_of_italy',
    '意大利银行',
    'https://tassidicambio.bancaditalia.it/terzevalute-wf-ui-web/latestRates',
  ),
  kazakhstan(
    'national_bank_of_kazakhstan',
    '哈萨克斯坦国家银行',
    'https://nationalbank.kz/en/exchangerates/ezhednevnye-oficialnye-rynochnye-kursy-valyut',
  ),
  malaysia(
    'central_bank_of_malaysia',
    '马来西亚国家银行',
    'https://www.bnm.gov.my/exchange-rates',
  ),
  myanmar(
    'central_bank_of_myanmar',
    '缅甸中央银行',
    'https://forex.cbm.gov.mm/index.php/fxrate',
  ),
  norway(
    'norges_bank',
    '挪威银行',
    'https://www.norges-bank.no/en/topics/Statistics/exchange_rates/',
  ),
  poland(
    'national_bank_of_poland',
    '波兰国家银行',
    'https://nbp.pl/en/statistic-and-financial-reporting/rates/',
  ),
  romania(
    'national_bank_of_romania',
    '罗马尼亚国家银行',
    'https://www.bnr.ro/en/561-exchange-rates',
  ),
  russia(
    'bank_of_russia',
    '俄罗斯银行',
    'https://www.cbr.ru/eng/currency_base/daily/',
  ),
  switzerland(
    'swiss_national_bank',
    '瑞士国家银行',
    'https://www.snb.ch/en/the-snb/mandates-goals/statistics/statistics-pub/current_interest_exchange_rates',
  ),
  ukraine(
    'national_bank_of_ukraine',
    '乌克兰国家银行',
    'https://bank.gov.ua/en/markets/exchangerates',
  ),
  uzbekistan(
    'central_bank_of_uzbekistan',
    '乌兹别克斯坦中央银行',
    'https://cbu.uz/en/arkhiv-kursov-valyut/',
  );

  const RateProvider(this.id, this.label, this.referenceUrl);
  final String id, label, referenceUrl;
  bool get supportsHistorical => this == RateProvider.frankfurter;
  bool get suppliesLatestTable => this != custom;
  bool get online => supportsHistorical || suppliesLatestTable;

  static RateProvider? byId(String id) =>
      values.where((provider) => provider.id == id).firstOrNull;
}

class RateSettings {
  const RateSettings({
    this.provider = RateProvider.frankfurter,
    this.autoUpdate = true,
    this.cacheSeconds = 0,
  });
  final RateProvider provider;
  final bool autoUpdate;
  // -1: session only; 0: no expiration. Manual rates and saved FX never expire.
  final int cacheSeconds;
  bool get sessionOnly => cacheSeconds < 0;
  static const cacheOptions = {
    -1: '不缓存',
    86400: '1 天',
    604800: '7 天',
    2592000: '30 天',
    0: '不过期',
  };
  bool get valid => cacheOptions.containsKey(cacheSeconds);
  RateSettings copyWith({
    RateProvider? provider,
    bool? autoUpdate,
    int? cacheSeconds,
  }) => RateSettings(
    provider: provider ?? this.provider,
    autoUpdate: autoUpdate ?? this.autoUpdate,
    cacheSeconds: cacheSeconds ?? this.cacheSeconds,
  );

  bool acceptsFetched(int? fetched, DateTime now) =>
      cacheSeconds <= 0 ||
      fetched == null ||
      now.millisecondsSinceEpoch - fetched < cacheSeconds * 1000;
}

class RateCheck {
  const RateCheck(
    this.provider,
    this.checked,
    this.day, {
    this.complete = false,
  });
  final String provider, day;
  final DateTime checked;
  final bool complete;
}

enum RateRefreshStatus { updated, unchanged, cached, superseded }

class RateRefreshResult {
  const RateRefreshResult(this.status, this.count);
  final RateRefreshStatus status;
  final int count;
}
