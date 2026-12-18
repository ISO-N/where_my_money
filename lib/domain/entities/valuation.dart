import '../../core/errors/app_failure.dart';
import '../value_objects/currency.dart';
import '../value_objects/positive_rational.dart';

final class QuoteUsed {
  const QuoteUsed({
    required this.id,
    required this.revision,
    required this.quotedAt,
    required this.source,
    required this.inverted,
    required this.ratio,
  });
  final String id;
  final int revision;
  final int quotedAt;
  final String source;
  final bool inverted;

  /// Actual original -> target ratio, after taking an inverse when necessary.
  final PositiveRational ratio;
  String get identity => '$id:$revision:$inverted';
}

final class ValuationSnapshot {
  ValuationSnapshot({
    required this.targetCurrency,
    required this.valuationAsOf,
    required Map<String, QuoteUsed> quotes,
  }) : quotes = Map.unmodifiable(quotes);
  final String targetCurrency;
  final int valuationAsOf;
  final Map<String, QuoteUsed> quotes;
}

final class ValuationItem {
  ValuationItem({
    required this.itemId,
    required this.currency,
    required this.amountMinor,
  }) {
    Currency(currency);
  }
  final String itemId;
  final String currency;
  final BigInt amountMinor;
}

final class UnconvertedAmount {
  UnconvertedAmount({
    required this.currency,
    required this.amountMinor,
    required Iterable<String> itemIds,
    this.reason = 'missing_currency_pair',
  }) : itemIds = Set<String>.unmodifiable(itemIds);
  final String currency;
  final BigInt amountMinor;
  final Set<String> itemIds;
  final String reason;
}

final class ValuedAmount {
  ValuedAmount({
    required this.targetCurrency,
    required this.knownSubtotalMinor,
    required Map<String, BigInt> byOriginalCurrency,
    required Iterable<UnconvertedAmount> unconverted,
    required this.valuationAsOf,
    required Iterable<QuoteUsed> quotesUsed,
  }) : byOriginalCurrency = Map.unmodifiable(byOriginalCurrency),
       unconverted = List.unmodifiable(unconverted),
       quotesUsed = List.unmodifiable(quotesUsed);
  final String targetCurrency;
  final BigInt knownSubtotalMinor;
  final Map<String, BigInt> byOriginalCurrency;
  final List<UnconvertedAmount> unconverted;
  bool get isComplete => unconverted.isEmpty;
  final int valuationAsOf;
  final List<QuoteUsed> quotesUsed;

  ValuedAmount negated() => ValuedAmount(
    targetCurrency: targetCurrency,
    knownSubtotalMinor: -knownSubtotalMinor,
    byOriginalCurrency: {
      for (final e in byOriginalCurrency.entries) e.key: -e.value,
    },
    unconverted: unconverted.map(
      (u) => UnconvertedAmount(
        currency: u.currency,
        amountMinor: -u.amountMinor,
        itemIds: u.itemIds,
        reason: u.reason,
      ),
    ),
    valuationAsOf: valuationAsOf,
    quotesUsed: quotesUsed,
  );

  /// Does not drop missing items when their original signed amounts cancel.
  static ValuedAmount combine(
    Iterable<ValuedAmount> values, {
    required String targetCurrency,
    required int valuationAsOf,
  }) {
    var known = BigInt.zero;
    final originals = <String, BigInt>{};
    final missing = <String, UnconvertedAmount>{};
    final used = <String, QuoteUsed>{};
    for (final value in values) {
      if (value.targetCurrency != targetCurrency ||
          value.valuationAsOf != valuationAsOf) {
        throw const ValidationFailure(
          'Cannot combine different valuation snapshots.',
        );
      }
      known += value.knownSubtotalMinor;
      for (final e in value.byOriginalCurrency.entries) {
        originals[e.key] = (originals[e.key] ?? BigInt.zero) + e.value;
      }
      for (final u in value.unconverted) {
        final key = '${u.currency}:${u.reason}';
        final old = missing[key];
        missing[key] = UnconvertedAmount(
          currency: u.currency,
          amountMinor: (old?.amountMinor ?? BigInt.zero) + u.amountMinor,
          itemIds: {...?old?.itemIds, ...u.itemIds},
          reason: u.reason,
        );
      }
      for (final quote in value.quotesUsed) {
        final previous = used[quote.identity];
        if (previous != null &&
            (previous.ratio.numerator != quote.ratio.numerator ||
                previous.ratio.denominator != quote.ratio.denominator)) {
          throw const IntegrityFailure(
            'A quote revision has conflicting values.',
          );
        }
        used[quote.identity] = quote;
      }
    }
    return ValuedAmount(
      targetCurrency: targetCurrency,
      knownSubtotalMinor: known,
      byOriginalCurrency: originals,
      unconverted: missing.values,
      valuationAsOf: valuationAsOf,
      quotesUsed: used.values,
    );
  }
}
