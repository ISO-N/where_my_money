import '../../domain/rates.dart';

/// The user-visible intent of one rate refresh request.
///
/// A full/forced request can satisfy a smaller/non-forced waiter. The reverse
/// is not true, so the repository keeps stronger intents queued instead of
/// silently joining a weaker in-flight request.
class RateRefreshIntent {
  const RateRefreshIntent({required this.force, required this.full});

  final bool force;
  final bool full;

  bool dominates(RateRefreshIntent other) =>
      (force || !other.force) && (full || !other.full);

  RateRefreshIntent merge(RateRefreshIntent other) =>
      RateRefreshIntent(force: force || other.force, full: full || other.full);
}

/// One interpretation of the cache setting for every quote-writing path.
class RateCachePolicy {
  const RateCachePolicy(this.settings);

  final RateSettings settings;

  bool get sessionOnly => settings.cacheSeconds < 0;

  List<Quote> persistent(Iterable<Quote> quotes) => [
    for (final quote in quotes)
      if (quote.manual || !sessionOnly) quote,
  ];

  List<Quote> sessionQuotes(Iterable<Quote> quotes) => sessionOnly
      ? [
          for (final quote in quotes)
            if (!quote.manual) quote,
        ]
      : const [];
}
