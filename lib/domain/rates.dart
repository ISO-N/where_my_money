import 'presets.dart';
import 'rate_ratio.dart';
import 'rate_settings.dart';
import 'receipt.dart';

export 'rate_ratio.dart';
export 'rate_settings.dart';

String dayKey(DateTime time) => time.toIso8601String().substring(0, 10);

class Quote {
  const Quote(
    this.from,
    this.to,
    this.day,
    this.rate, {
    this.manual = true,
    this.providerId,
    this.numerator,
    this.denominator,
    this.fetched,
  });
  final String from;
  final String to;
  final String day;
  final String rate;
  final bool manual;
  final String? providerId, numerator, denominator;
  final int? fetched;
  String get provider =>
      providerId ??
      (manual ? RateProvider.custom.id : RateProvider.frankfurter.id);
  RateRatio get ratio => numerator == null
      ? RateRatio.decimal(rate)
      : RateRatio(BigInt.parse(numerator!), BigInt.parse(denominator!));

  factory Quote.ratio(
    String from,
    String to,
    String day,
    RateRatio value, {
    bool manual = true,
    String? provider,
    int? fetched,
  }) => Quote(
    from,
    to,
    day,
    value.decimal(),
    manual: manual,
    providerId: provider,
    numerator: value.numerator.toString(),
    denominator: value.denominator.toString(),
    fetched: fetched,
  );

  String get source =>
      manual ? '手动' : (RateProvider.byId(provider)?.label ?? provider);
  bool get valid {
    final date = DateTime.tryParse(day);
    final numbersValid =
        (numerator == null && denominator == null) ||
        (numerator != null &&
            denominator != null &&
            RegExp(r'^\d{1,180}$').hasMatch(numerator!) &&
            RegExp(r'^\d{1,180}$').hasMatch(denominator!) &&
            BigInt.parse(numerator!) > BigInt.zero &&
            BigInt.parse(denominator!) > BigInt.zero);
    final decimalValid =
        RegExp(r'^\d{1,12}(?:\.\d{1,18})?$').hasMatch(rate) &&
        BigInt.parse(rate.replaceAll('.', '')) > BigInt.zero;
    return numbersValid &&
        decimalValid &&
        date != null &&
        dayKey(date) == day &&
        from != to &&
        currencies.containsKey(from) &&
        currencies.containsKey(to) &&
        (numerator == null ||
            ratio.decimal() == RateRatio.decimal(rate).decimal());
  }

  // Keep the quote as a decimal string. A signed floor and a non-negative
  // remainder also work for negative tax and insurance lines.
  List<int> convertLines(List<int> amounts) {
    if (!valid) throw const FormatException('汇率或币种无效');
    final value = ratio;
    final factor = value.numerator * BigInt.from(10).pow(precision(to));
    final unit = value.denominator * BigInt.from(10).pow(precision(from));
    final result = <int>[];
    final remainders = <BigInt>[];
    var residual = BigInt.zero;
    for (final amount in amounts) {
      final product = BigInt.from(amount) * factor;
      final remainder = product % unit;
      final whole = (product - remainder) ~/ unit;
      if (!whole.isValidInt || whole.abs() >= BigInt.from(0x7fffffffffffffff)) {
        throw const FormatException('折算金额过大，请核对汇率');
      }
      result.add(whole.toInt());
      remainders.add(remainder);
      residual += remainder;
    }
    final extra = ((residual + unit ~/ BigInt.two) ~/ unit).toInt();
    final indices = List.generate(result.length, (i) => i)
      ..sort((a, b) {
        final order = remainders[b].compareTo(remainders[a]);
        return order == 0 ? a.compareTo(b) : order;
      });
    for (final i in indices.take(extra)) {
      result[i]++;
    }
    return result;
  }

  int convert(int amount) => amount < 0
      ? -convertLines([-amount]).single
      : convertLines([amount]).single;
}

Quote? findQuote(Iterable<Quote> quotes, String from, String to, String day) =>
    RateBook(quotes, day).find(from, to);

class RateBook {
  RateBook(Iterable<Quote> quotes, String day) {
    for (final quote in quotes) {
      if (!quote.valid || quote.day.compareTo(day) > 0) continue;
      _add(quote);
      final inverse = Quote.ratio(
        quote.to,
        quote.from,
        quote.day,
        quote.ratio.inverse,
        manual: quote.manual,
        provider: quote.provider,
        fetched: quote.fetched,
      );
      if (inverse.valid) _add(inverse);
    }
  }
  final edges = <(String, String), Quote>{};
  final _results = <(String, String), Quote?>{};
  bool newer(Quote value, Quote? previous) =>
      previous == null ||
      value.day.compareTo(previous.day) > 0 ||
      value.day == previous.day &&
          (value.manual && !previous.manual ||
              value.manual == previous.manual &&
                  (value.fetched ?? 0) > (previous.fetched ?? 0));
  void _add(Quote quote) {
    final key = (quote.from, quote.to);
    if (newer(quote, edges[key])) edges[key] = quote;
  }

  Quote? find(String from, String to) {
    if (from == to) return null;
    if (_results.containsKey((from, to))) return _results[(from, to)];
    Quote? best = edges[(from, to)];
    for (final left in edges.values.where((q) => q.from == from)) {
      final right = edges[(left.to, to)];
      if (right == null) continue;
      final effectiveDay = left.day.compareTo(right.day) <= 0
          ? left.day
          : right.day;
      final result = Quote.ratio(
        from,
        to,
        effectiveDay,
        left.ratio * right.ratio,
        manual: left.manual && right.manual,
        provider: !left.manual ? left.provider : right.provider,
        fetched: left.fetched == null
            ? right.fetched
            : right.fetched == null
            ? left.fetched
            : (left.fetched! < right.fetched! ? left.fetched : right.fetched),
      );
      if (result.valid && newer(result, best)) best = result;
    }
    _results[(from, to)] = best;
    return best;
  }
}

class RateTable {
  RateTable({
    required this.provider,
    required this.base,
    required List<Quote> quotes,
  }) : quotes = List.unmodifiable(quotes) {
    if (!provider.online ||
        !currencies.containsKey(base) ||
        quotes.isEmpty ||
        quotes.any(
          (q) =>
              !q.valid ||
              q.from != base ||
              q.provider != provider.id ||
              q.manual,
        )) {
      throw const FormatException('汇率数据为空或格式不正确');
    }
  }
  final RateProvider provider;
  final String base;
  final List<Quote> quotes;
  String get day =>
      quotes.map((q) => q.day).reduce((a, b) => a.compareTo(b) > 0 ? a : b);
}
