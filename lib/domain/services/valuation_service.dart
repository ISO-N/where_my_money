import '../../core/errors/app_failure.dart';
import '../entities/exchange_rate.dart';
import '../entities/valuation.dart';
import '../repositories/exchange_rate_repository.dart';
import '../value_objects/currency.dart';

/// Local quote selection and exact integer arithmetic. Never fetches FX online.
final class ValuationService {
  const ValuationService(this.rates);
  final ExchangeRateRepository rates;

  Future<ValuationSnapshot> loadSnapshot(
    String target,
    int valuationAsOf,
  ) async {
    Currency(target);
    if (valuationAsOf < 0) {
      throw const ValidationFailure('Invalid valuation time.');
    }
    return snapshotFromRates(
      target,
      valuationAsOf,
      await rates.quotesAsOf(valuationAsOf),
    );
  }

  /// Reports use this with the quotes read inside their own SQLite snapshot.
  ValuationSnapshot snapshotFromRates(
    String target,
    int valuationAsOf,
    Iterable<ExchangeRate> rates,
  ) {
    Currency(target);
    if (valuationAsOf < 0) {
      throw const ValidationFailure('Invalid valuation time.');
    }
    final ordered =
        rates
            .where((r) => !r.metadata.isDeleted && r.quotedAt <= valuationAsOf)
            .toList()
          ..sort((a, b) {
            final quoted = b.quotedAt.compareTo(a.quotedAt);
            if (quoted != 0) return quoted;
            final updated = b.metadata.updatedAt.compareTo(
              a.metadata.updatedAt,
            );
            return updated != 0 ? updated : b.id.compareTo(a.id);
          });
    final quotes = <String, QuoteUsed>{};
    for (final rate in ordered) {
      final inverted = rate.baseCurrency == target;
      if (!inverted && rate.quoteCurrency != target) continue;
      final original = inverted ? rate.quoteCurrency : rate.baseCurrency;
      if (original == target) continue;
      Currency(original);
      quotes.putIfAbsent(
        original,
        () => QuoteUsed(
          id: rate.id,
          revision: rate.metadata.revision,
          quotedAt: rate.quotedAt,
          source: rate.source,
          inverted: inverted,
          ratio: inverted ? rate.ratio.inverted : rate.ratio,
        ),
      );
    }
    return ValuationSnapshot(
      targetCurrency: target,
      valuationAsOf: valuationAsOf,
      quotes: quotes,
    );
  }

  ValuedAmount convert(ValuationItem amount, ValuationSnapshot snapshot) {
    var known = BigInt.zero;
    final used = <QuoteUsed>[];
    final missing = <UnconvertedAmount>[];
    if (amount.amountMinor == BigInt.zero ||
        amount.currency == snapshot.targetCurrency) {
      known = amount.amountMinor;
    } else {
      final quote = snapshot.quotes[amount.currency];
      if (quote == null) {
        missing.add(
          UnconvertedAmount(
            currency: amount.currency,
            amountMinor: amount.amountMinor,
            itemIds: [amount.itemId],
          ),
        );
      } else {
        final scaled =
            amount.amountMinor.abs() * BigInt.from(quote.ratio.numerator);
        final denominator = BigInt.from(quote.ratio.denominator);
        var rounded = scaled ~/ denominator;
        if ((scaled % denominator) * BigInt.two >= denominator) {
          rounded += BigInt.one;
        }
        known = amount.amountMinor.isNegative ? -rounded : rounded;
        used.add(quote);
      }
    }
    return ValuedAmount(
      targetCurrency: snapshot.targetCurrency,
      knownSubtotalMinor: known,
      byOriginalCurrency: {amount.currency: amount.amountMinor},
      unconverted: missing,
      valuationAsOf: snapshot.valuationAsOf,
      quotesUsed: used,
    );
  }

  ValuedAmount value(
    Iterable<ValuationItem> items,
    ValuationSnapshot snapshot,
  ) => ValuedAmount.combine(
    items.map((item) => convert(item, snapshot)),
    targetCurrency: snapshot.targetCurrency,
    valuationAsOf: snapshot.valuationAsOf,
  );
}
