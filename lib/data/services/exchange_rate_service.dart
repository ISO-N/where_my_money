import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/rates.dart';
import 'rate_provider_requests.dart';
import 'rate_table_parser.dart';

Future<String> requestRateData(RateRequest spec, {http.Client? client}) async {
  final transport = client ?? http.Client();
  try {
    final request =
        http.Request(spec.body == null ? 'GET' : 'POST', Uri.parse(spec.url))
          ..maxRedirects = 3
          ..headers.addAll(spec.headers);
    if (spec.body != null) request.body = spec.body!;
    final response = await transport
        .send(request)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw const FormatException('数据源暂时无法提供报价');
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 12),
    )) {
      if (bytes.length + chunk.length > 4 * 1024 * 1024) {
        throw const FormatException('汇率响应过大');
      }
      bytes.addAll(chunk);
    }
    // Some bank XML feeds declare legacy encodings; all financial fields are ASCII.
    return utf8.decode(bytes, allowMalformed: true);
  } finally {
    if (client == null) transport.close();
  }
}

class ExchangeRateService {
  const ExchangeRateService({this._client});
  final http.Client? _client;
  // Only pairs and dates leave the device. Amounts/accounts never enter a URL.
  Future<Quote> fetch(String from, String to, {String? day}) async {
    final text = await requestRateData(
      frankfurterRequest(base: from, quote: to, day: day),
      client: _client,
    );
    return parseFrankfurterQuote(from, to, text, day: day);
  }
}

class ExchangeRateTableService {
  const ExchangeRateTableService({this.client});
  final http.Client? client;

  Future<RateTable> fetch(RateProvider provider) async {
    if (!provider.suppliesLatestTable) {
      throw const FormatException('自定义汇率不需要联网');
    }
    final documents = await Future.wait([
      for (final spec in rateRequests(provider))
        requestRateData(spec, client: client),
    ]);
    try {
      return parseRateTable(provider, documents);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('无法识别数据源报价，请稍后重试或改用手工汇率');
    }
  }
}
