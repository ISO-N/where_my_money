import 'dart:convert';
import 'dart:io';

import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/rates.dart';

// Optional live connectivity check; never part of the deterministic test suite.
// dart run tool/check_exchange_rates.dart [provider_id ...]
Future<void> main(List<String> arguments) async {
  final providers = RateProvider.values
      .where((p) => p.online && (arguments.isEmpty || arguments.contains(p.id)))
      .toList();
  if (providers.isEmpty) {
    stderr.writeln('没有匹配的数据源');
    exitCode = 2;
    return;
  }
  const service = ExchangeRateTableService();
  final records = <Map<String, Object?>>[];
  for (var index = 0; index < providers.length; index += 4) {
    final batch = providers.skip(index).take(4);
    final checked = await Future.wait([
      for (final provider in batch)
        () async {
          try {
            final table = await service.fetch(provider);
            final quote = findQuote(
              table.quotes,
              'USD',
              'CNY',
              dayKey(DateTime.now()),
            );
            return <String, Object?>{
              'provider': provider.id,
              'ok': true,
              'currencies': table.quotes.length + 1,
              'day': table.day,
              'USD/CNY': quote?.rate,
            };
          } catch (error) {
            return <String, Object?>{
              'provider': provider.id,
              'ok': false,
              'error': error is FormatException
                  ? error.message
                  : error.runtimeType.toString(),
            };
          }
        }(),
    ]);
    records.addAll(checked);
    for (final record in checked) {
      stdout.writeln(jsonEncode(record));
    }
  }
  final output = File('build/integration/exchange-rate-sources.json');
  await output.parent.create(recursive: true);
  final result = const JsonEncoder.withIndent('  ').convert({
    'checked_at': DateTime.now().toUtc().toIso8601String(),
    'sources': records,
  });
  await output.writeAsString('$result\n');
  if (records.any((record) => record['ok'] == false)) exitCode = 1;
}
