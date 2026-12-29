import 'presets.dart';
import 'receipt.dart';

String dayKey(DateTime time) => time.toIso8601String().substring(0, 10);

class Quote {
  const Quote(this.from, this.to, this.day, this.rate, {this.manual = true});
  final String from;
  final String to;
  final String day;
  final String rate;
  final bool manual;

  String get source => manual ? '手动' : 'Frankfurter';
  bool get valid {
    final date = DateTime.tryParse(day);
    return date != null &&
        dayKey(date) == day &&
        from != to &&
        currencies.containsKey(from) &&
        currencies.containsKey(to) &&
        RegExp(r'^\d{1,12}(?:\.\d{1,18})?$').hasMatch(rate) &&
        BigInt.parse(rate.replaceAll('.', '')) > BigInt.zero;
  }

  // Keep the quote as a decimal string. A signed floor and a non-negative
  // remainder also work for negative tax and insurance lines.
  List<int> convertLines(List<int> amounts) {
    if (!valid) throw const FormatException('汇率或币种无效');
    final places = rate.contains('.') ? rate.split('.').last.length : 0;
    final factor =
        BigInt.parse(rate.replaceAll('.', '')) *
        BigInt.from(10).pow(precision(to));
    final unit = BigInt.from(10).pow(places + precision(from));
    final result = <int>[];
    final remainders = <BigInt>[];
    var residual = BigInt.zero;
    for (final amount in amounts) {
      final product = BigInt.from(amount) * factor;
      final remainder = product % unit;
      final whole = (product - remainder) ~/ unit;
      if (!whole.isValidInt || whole >= BigInt.from(0x7fffffffffffffff)) {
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

Quote? findQuote(Iterable<Quote> quotes, String from, String to, String day) {
  Quote? best;
  for (final quote in quotes) {
    if (quote.from != from || quote.to != to || quote.day.compareTo(day) > 0)
      continue;
    if (best == null ||
        quote.day.compareTo(best.day) > 0 ||
        (quote.day == best.day && quote.manual)) {
      best = quote;
    }
  }
  return best;
}
