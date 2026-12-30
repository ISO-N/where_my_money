import 'dart:convert';

import 'package:xml/xml.dart';

import '../../domain/presets.dart';
import '../../domain/rates.dart';

// Provider formats and unit directions follow reference/ezbookkeeping/pkg/exchangerates.
// JSON number tokens stay strings, so a provider's decimal never passes through double.
dynamic decodeRateJson(String text) {
  final output = StringBuffer();
  var quoted = false, escaped = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      output.write(c);
      if (escaped) {
        escaped = false;
      } else if (c == r'\') {
        escaped = true;
      } else if (c == '"') {
        quoted = false;
      }
    } else if (c == '"') {
      quoted = true;
      output.write(c);
    } else if (RegExp(r'[-0-9]').hasMatch(c)) {
      var end = i + 1;
      while (end < text.length && RegExp(r'[0-9.eE+\-]').hasMatch(text[end])) {
        end++;
      }
      output.write(jsonEncode(text.substring(i, end)));
      i = end - 1;
    } else {
      output.write(c);
    }
  }
  return jsonDecode(output.toString());
}

String _number(Object? value, {bool comma = false}) {
  var text = (value ?? '').toString().trim().replaceAll(' ', '');
  text = comma ? text.replaceAll(',', '.') : text.replaceAll(',', '');
  final scientific = RegExp(r'^(\d+)(?:\.(\d+))?[eE]([+-]?\d+)$')
      .firstMatch(text);
  if (scientific != null) {
    final exponent = int.parse(scientific[3]!);
    if (exponent.abs() > 30) throw const FormatException('汇率超出范围');
    final digits = scientific[1]! + (scientific[2] ?? '');
    final point = scientific[1]!.length + exponent;
    if (point <= 0) {
      text = '0.${'0' * -point}$digits';
    } else if (point >= digits.length) {
      text = digits + '0' * (point - digits.length);
    } else {
      text = '${digits.substring(0, point)}.${digits.substring(point)}';
    }
  }
  return text;
}

String _day(Object? value) {
  final text = (value ?? '').toString().trim();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) {
    final day = text.substring(0, 10);
    if (DateTime.tryParse(day) != null && dayKey(DateTime.parse(day)) == day) {
      return day;
    }
  }
  final dotted = RegExp(r'^(\d{2})[./](\d{2})[./](\d{4})').firstMatch(text);
  if (dotted != null) {
    return _day('${dotted[3]!}-${dotted[2]!}-${dotted[1]!}');
  }
  const months = [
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
  final named = RegExp(r'(\d{1,2}) ([A-Z][a-z]{2}) (\d{4})').firstMatch(text);
  if (named != null && months.contains(named[2])) {
    return _day(
      '${named[3]!}-${(months.indexOf(named[2]!) + 1).toString().padLeft(2, '0')}-${named[1]!.padLeft(2, '0')}',
    );
  }
  if (RegExp(r'^\d{10}$').hasMatch(text)) {
    return dayKey(
      DateTime.fromMillisecondsSinceEpoch(int.parse(text) * 1000, isUtc: true),
    );
  }
  throw const FormatException('无法识别报价日期');
}

Iterable<XmlElement> _elements(XmlNode node, String name) =>
    node.descendants.whereType<XmlElement>().where((e) => e.name.local == name);
String _text(XmlNode node, String name) =>
    _elements(node, name).firstOrNull?.innerText.trim() ?? '';
String _attribute(XmlElement node, String name) =>
    node.getAttribute(name) ?? '';

class _Collector {
  _Collector(this.provider, this.base);
  final RateProvider provider;
  final String base;
  final rows = <String, Quote>{};

  void add(
    Object? currency,
    Object? value,
    Object? date, {
    Object? unit = '1',
    bool inverse = true,
    bool comma = false,
  }) {
    final code = currency?.toString().trim();
    if (code == null || code == base || !currencies.containsKey(code)) return;
    try {
      final rate = RateRatio.decimal(_number(value, comma: comma));
      final scale = RateRatio.decimal(_number(unit));
      final quote = Quote.ratio(
        base,
        code,
        _day(date),
        inverse ? scale / rate : rate / scale,
        manual: false,
        provider: provider.id,
      );
      if (!quote.valid || quote.day.compareTo(dayKey(DateTime.now())) > 0) {
        return;
      }
      final previous = rows[code];
      if (previous == null || quote.day.compareTo(previous.day) >= 0) {
        rows[code] = quote;
      }
    } on FormatException {
      /* A malformed row must not hide other supported currencies. */
    }
  }

  RateTable finish() =>
      RateTable(provider: provider, base: base, quotes: rows.values.toList());
}

Iterable<({String from, String to, String day, String rate})> _frankfurterRows(
  String document,
) sync* {
  for (final line in const LineSplitter().convert(document).skip(1)) {
    final cells = line.trim().split(',');
    if (cells.length == 4) {
      yield (
        day: cells[0].trim(),
        from: cells[1].trim(),
        to: cells[2].trim(),
        rate: cells[3].trim(),
      );
    }
  }
}

Quote parseFrankfurterQuote(
  String from,
  String to,
  String document, {
  String? day,
}) {
  if (!currencies.containsKey(from) ||
      !currencies.containsKey(to) ||
      from == to) {
    throw const FormatException('暂无该币对或日期的报价');
  }
  final collector = _Collector(RateProvider.frankfurter, from);
  for (final row in _frankfurterRows(document)) {
    if (row.from != from || row.to != to) continue;
    try {
      final parsed = _day(row.day);
      if (day != null && parsed.compareTo(day) > 0) continue;
      collector.add(row.to, row.rate, parsed, inverse: false);
    } on FormatException {
      /* Ignore malformed rows; a missing match is reported below. */
    }
  }
  final quote = collector.rows[to];
  if (quote == null) throw const FormatException('暂无该币对或日期的报价');
  return quote;
}

RateTable parseRateTable(RateProvider provider, List<String> documents) {
  if (documents.isEmpty || !provider.online) {
    throw const FormatException('暂无汇率数据');
  }
  if (provider == RateProvider.frankfurter) {
    final collector = _Collector(provider, 'EUR');
    for (final row in _frankfurterRows(documents.single)) {
      if (row.from == 'EUR') {
        collector.add(row.to, row.rate, row.day, inverse: false);
      }
    }
    return collector.finish();
  }
  const pivots = {
    RateProvider.argentina: 'ARS',
    RateProvider.belarus: 'BYN',
    RateProvider.canada: 'CAD',
    RateProvider.czech: 'CZK',
    RateProvider.denmark: 'DKK',
    RateProvider.ecb: 'EUR',
    RateProvider.georgia: 'GEL',
    RateProvider.hungary: 'HUF',
    RateProvider.israel: 'ILS',
    RateProvider.italy: 'EUR',
    RateProvider.kazakhstan: 'KZT',
    RateProvider.malaysia: 'MYR',
    RateProvider.myanmar: 'MMK',
    RateProvider.norway: 'NOK',
    RateProvider.poland: 'PLN',
    RateProvider.romania: 'RON',
    RateProvider.russia: 'RUB',
    RateProvider.switzerland: 'CHF',
    RateProvider.ukraine: 'UAH',
    RateProvider.uzbekistan: 'UZS',
  };
  final collector = _Collector(provider, pivots[provider]!);
  for (final document in documents) {
    switch (provider) {
      case RateProvider.argentina:
        final json = decodeRateJson(document) as Map<String, dynamic>;
        if (json['status'] != '200') throw const FormatException('数据源返回失败');
        final results = json['results'] as Map<String, dynamic>;
        for (final row in results['detalle'] as List) {
          collector.add(
            row['codigoMoneda'],
            row['tipoCotizacion'],
            results['fecha'],
          );
        }
      case RateProvider.belarus:
        for (final row in decodeRateJson(document) as List) {
          collector.add(
            row['Cur_Abbreviation'],
            row['Cur_OfficialRate'],
            row['Date'],
            unit: row['Cur_Scale'],
          );
        }
      case RateProvider.canada:
        final json = decodeRateJson(document) as Map<String, dynamic>;
        for (final observation in json['observations'] as List) {
          for (final entry in (observation as Map<String, dynamic>).entries) {
            if (RegExp(r'^FX[A-Z]{3}CAD$').hasMatch(entry.key) &&
                entry.value is Map) {
              collector.add(
                entry.key.substring(2, 5),
                entry.value['v'],
                observation['d'],
              );
            }
          }
        }
      case RateProvider.georgia:
        for (final date in decodeRateJson(document) as List) {
          for (final row in date['currencies'] as List) {
            collector.add(
              row['code'],
              row['rate'],
              row['date'] ?? date['date'],
              unit: row['quantity'],
            );
          }
        }
      case RateProvider.italy:
        final json = decodeRateJson(document) as Map<String, dynamic>;
        for (final row in json['latestRates'] as List) {
          collector.add(
            row['isoCode'],
            row['eurRate'],
            row['referenceDate'],
            inverse: false,
          );
        }
      case RateProvider.malaysia:
        final json = decodeRateJson(document) as Map<String, dynamic>;
        for (final row in json['data'] as List) {
          if (row['rate'] is Map) {
            collector.add(
              row['currency_code'],
              row['rate']['middle_rate'],
              row['rate']['date'],
              unit: row['unit'],
            );
          }
        }
      case RateProvider.myanmar:
        final json = decodeRateJson(document) as Map<String, dynamic>;
        for (final row in (json['rates'] as Map<String, dynamic>).entries) {
          collector.add(
            row.key,
            row.value,
            json['timestamp'],
            unit:
                const {
                  'JPY',
                  'KHR',
                  'IDR',
                  'KRW',
                  'LAK',
                  'VND',
                }.contains(row.key)
                ? '100'
                : '1',
          );
        }
      case RateProvider.ukraine:
        for (final row in decodeRateJson(document) as List) {
          collector.add(
            row['CurrencyCodeL'],
            row['Amount'],
            row['StartDate'],
            unit: row['Units'],
          );
        }
      case RateProvider.uzbekistan:
        for (final row in decodeRateJson(document) as List) {
          collector.add(
            row['Ccy'],
            row['Rate'],
            row['Date'],
            unit: row['Nominal'],
          );
        }
      case RateProvider.czech:
        final lines = const LineSplitter().convert(document);
        if (lines.length < 3) throw const FormatException('无法识别报价');
        final date = lines.first.split('#').first.trim();
        final columns = lines[1].split('|');
        final code = columns.indexOf('Code'),
            unit = columns.indexOf('Amount'),
            rate = columns.indexOf('Rate');
        if (code < 0 || unit < 0 || rate < 0) {
          throw const FormatException('无法识别报价列');
        }
        for (final line in lines.skip(2)) {
          final values = line.trim().split('|');
          if (values.length != columns.length) continue;
          collector.add(values[code], values[rate], date, unit: values[unit]);
        }
      case RateProvider.ecb:
        final xml = XmlDocument.parse(document);
        for (final date in _elements(
          xml,
          'Cube',
        ).where((e) => e.getAttribute('time') != null)) {
          for (final row in date.childElements) {
            collector.add(
              _attribute(row, 'currency'),
              _attribute(row, 'rate'),
              _attribute(date, 'time'),
              inverse: false,
            );
          }
        }
      case RateProvider.denmark:
        final xml = XmlDocument.parse(document);
        if (xml.rootElement.getAttribute('refcur') != 'DKK') {
          throw const FormatException('报价基准币种无效');
        }
        for (final day in _elements(xml, 'dailyrates')) {
          for (final row in day.childElements) {
            collector.add(
              _attribute(row, 'code'),
              _attribute(row, 'rate'),
              _attribute(day, 'id'),
              unit: '100',
            );
          }
        }
      case RateProvider.hungary:
        var xml = XmlDocument.parse(document);
        final soap = _text(xml, 'GetCurrentExchangeRatesResult');
        if (soap.isNotEmpty) xml = XmlDocument.parse(soap);
        for (final day in _elements(xml, 'Day')) {
          for (final row in day.childElements) {
            collector.add(
              _attribute(row, 'curr'),
              row.innerText,
              _attribute(day, 'date'),
              unit: _attribute(row, 'unit'),
              comma: true,
            );
          }
        }
      case RateProvider.israel:
        final xml = XmlDocument.parse(document);
        for (final row in _elements(xml, 'ExchangeRateResponseDTO')) {
          collector.add(
            _text(row, 'Key'),
            _text(row, 'CurrentExchangeRate'),
            _text(row, 'LastUpdate'),
            unit: _text(row, 'Unit'),
          );
        }
      case RateProvider.kazakhstan:
        final xml = XmlDocument.parse(document);
        for (final row in _elements(xml, 'item')) {
          collector.add(
            _text(row, 'title'),
            _text(row, 'description'),
            _text(row, 'pubDate'),
            unit: _text(row, 'quant'),
          );
        }
      case RateProvider.poland:
        final xml = XmlDocument.parse(document);
        for (final table in _elements(xml, 'ExchangeRatesTable')) {
          for (final row in _elements(table, 'Rate')) {
            collector.add(
              _text(row, 'Code'),
              _text(row, 'Mid'),
              _text(table, 'EffectiveDate'),
            );
          }
        }
      case RateProvider.romania:
        final xml = XmlDocument.parse(document);
        if (_text(xml, 'OrigCurrency') != 'RON') {
          throw const FormatException('报价基准币种无效');
        }
        for (final day in _elements(xml, 'Cube')) {
          for (final row in day.childElements) {
            collector.add(
              _attribute(row, 'currency'),
              row.innerText,
              _attribute(day, 'date'),
              unit: row.getAttribute('multiplier') ?? '1',
            );
          }
        }
      case RateProvider.russia:
        final xml = XmlDocument.parse(document);
        for (final row in _elements(xml, 'Valute')) {
          final perUnit = _text(row, 'VunitRate');
          collector.add(
            _text(row, 'CharCode'),
            perUnit.isEmpty ? _text(row, 'Value') : perUnit,
            _attribute(xml.rootElement, 'Date'),
            unit: perUnit.isEmpty ? _text(row, 'Nominal') : '1',
            comma: true,
          );
        }
      case RateProvider.norway:
        final xml = XmlDocument.parse(document);
        for (final row in _elements(xml, 'Series')) {
          if (_attribute(row, 'QUOTE_CUR') != 'NOK') continue;
          final power = int.tryParse(_attribute(row, 'UNIT_MULT'));
          if (power == null || power < 0 || power > 12) continue;
          for (final obs in row.childElements) {
            collector.add(
              _attribute(row, 'BASE_CUR'),
              _attribute(obs, 'OBS_VALUE'),
              _attribute(obs, 'TIME_PERIOD'),
              unit: BigInt.from(10).pow(power).toString(),
            );
          }
        }
      case RateProvider.switzerland:
        final xml = XmlDocument.parse(document);
        for (final row in _elements(xml, 'exchangeRate')) {
          if (_text(row, 'baseCurrency') != 'CHF' ||
              _text(row, 'unit') != 'CHF') {
            continue;
          }
          final power = int.tryParse(_text(row, 'unit_mult'));
          if (power == null || power == 0 || power.abs() > 12) continue;
          // The SNB feed uses 1 for unit values and -2 for a 100-unit quote.
          final scale = power > 1
              ? '0.${'0' * (power - 2)}1'
              : power < 0
              ? BigInt.from(10).pow(-power).toString()
              : '1';
          collector.add(
            _text(row, 'targetCurrency'),
            _text(row, 'value'),
            _text(row, 'period'),
            unit: scale,
          );
        }
      case RateProvider.frankfurter || RateProvider.custom:
        throw const FormatException('汇率数据源无效');
    }
  }
  return collector.finish();
}
