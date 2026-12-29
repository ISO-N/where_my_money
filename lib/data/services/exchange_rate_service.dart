import 'dart:convert';
import 'dart:io';

import '../../domain/rates.dart';

class ExchangeRateService {
  const ExchangeRateService();
  // Request only a currency pair and optionally the date, never a payment amount.
  Future<Quote> fetch(String from, String to, {String? day}) async {
    final endpoint = Uri.https('api.frankfurter.dev', '/v2/rates.csv', {
      'base': from,
      'quotes': to,
      'date': ?day,
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client
          .getUrl(endpoint)
          .timeout(const Duration(seconds: 8));
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode != 200) throw const HttpException('暂无报价');
      final rows = await response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .take(2)
          .toList()
          .timeout(const Duration(seconds: 8));
      if (rows.length == 2) {
        final cells = rows.last.split(',');
        if (cells.length == 4 && cells[1] == from && cells[2] == to) {
          final quote = Quote(from, to, cells.first, cells.last, manual: false);
          if (quote.valid && (day == null || quote.day.compareTo(day) <= 0))
            return quote;
        }
      }
      throw const FormatException('无法识别报价');
    } finally {
      client.close(force: true);
    }
  }
}
