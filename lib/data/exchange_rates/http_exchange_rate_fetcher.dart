import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../../domain/models/exchange_rate_settings.dart';
import '../../domain/models/exchange_rate_source.dart';
import '../../domain/repositories/exchange_rate_fetcher.dart';

/// Sends the fixed requests of a source over HTTP.
///
/// Only the public address declared by the request is used: no ledger value,
/// account, category, tag, draft or media metadata is ever added. A device
/// proxy, a direct connection or one explicit proxy URL is supported, TLS
/// verification is on unless the user turns it off, and every request fails
/// fast instead of blocking a page.
class HttpExchangeRateFetcher implements ExchangeRateFetcher {
  HttpExchangeRateFetcher({
    this.timeout = const Duration(seconds: 10),
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  /// Per request timeout, matching the reference product.
  final Duration timeout;

  final HttpClient Function() _httpClientFactory;

  @override
  Future<List<String>> fetch(
    ExchangeRateSourceDefinition source, {
    required String proxy,
    required bool skipTlsVerify,
  }) async {
    if (source.isManual) {
      return const <String>[];
    }
    final configuration = exchangeRateNetworkConfiguration(
      proxy: proxy,
      skipTlsVerify: skipTlsVerify,
    );
    final httpClient = _httpClientFactory()
      ..connectionTimeout = timeout
      ..findProxy = configuration.proxyRule;
    if (configuration.acceptAnyCertificate) {
      httpClient.badCertificateCallback = (
        X509Certificate certificate,
        String host,
        int port,
      ) => true;
    }
    final client = IOClient(httpClient);
    try {
      final bodies = <String>[];
      for (final request in source.requests) {
        bodies.add(await _send(client, request));
      }
      return bodies;
    } finally {
      client.close();
    }
  }

  Future<String> _send(
    http.Client client,
    ExchangeRateSourceRequest request,
  ) async {
    final uri = Uri.parse(request.url);
    final http.Response response;
    try {
      final pending = switch (request.method) {
        ExchangeRateRequestMethod.get => client.get(
          uri,
          headers: request.headers,
        ),
        ExchangeRateRequestMethod.post => client.post(
          uri,
          headers: request.headers,
          body: request.body,
        ),
      };
      response = await pending.timeout(timeout);
    } on TimeoutException {
      throw const ExchangeRateSourceFailure('请求数据源超时，已保留原有汇率');
    } on Object {
      throw const ExchangeRateSourceFailure('无法连接所选数据源，已保留原有汇率');
    }
    if (response.statusCode != HttpStatus.ok) {
      throw ExchangeRateSourceFailure('数据源返回状态 ${response.statusCode}，已保留原有汇率');
    }
    // Rate documents are UTF-8 in every bundled source; malformed bytes must
    // not abort the refresh with a decoding error.
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }
}

/// How one fetch reaches the network.
class ExchangeRateNetworkConfiguration {
  const ExchangeRateNetworkConfiguration({
    required this.proxyRule,
    required this.acceptAnyCertificate,
  });

  /// `findProxy` rule handed to the HTTP client.
  final String Function(Uri target) proxyRule;

  /// Whether TLS certificates are accepted unchecked.
  final bool acceptAnyCertificate;
}

/// Maps the stored proxy and TLS preferences to a network configuration.
///
/// [ExchangeRateProxy.none] connects directly, [ExchangeRateProxy.system] asks
/// the platform environment and any other value is read as a proxy URL
/// (defaulting to port 8080). Certificate checks are on unless the user
/// explicitly turned them off.
ExchangeRateNetworkConfiguration exchangeRateNetworkConfiguration({
  required String proxy,
  required bool skipTlsVerify,
}) {
  final value = proxy.trim();
  String Function(Uri target) rule;
  if (value == ExchangeRateProxy.none) {
    rule = (Uri target) => 'DIRECT';
  } else {
    final parsed = value == ExchangeRateProxy.system
        ? null
        : Uri.tryParse(value);
    final host = parsed?.host ?? '';
    if (parsed != null && host.isNotEmpty) {
      final port = parsed.hasPort ? parsed.port : 8080;
      rule = (Uri target) => 'PROXY $host:$port';
    } else {
      rule = (Uri target) => HttpClient.findProxyFromEnvironment(target);
    }
  }
  return ExchangeRateNetworkConfiguration(
    proxyRule: rule,
    acceptAnyCertificate: skipTlsVerify,
  );
}
