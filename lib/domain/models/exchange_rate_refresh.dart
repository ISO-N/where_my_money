/// What one refresh attempt did.
enum ExchangeRateRefreshStatus {
  /// The source answered and its rates were written.
  updated,

  /// Nothing was requested because the stored rates are fresh enough.
  cached,

  /// A forced refresh returned exactly the stored values.
  upToDate,

  /// The selected source maintains its rates manually, so nothing is fetched.
  manual,

  /// Automatic refresh is disabled; opening the page requested nothing.
  idle,

  /// The attempt failed and every stored rate was kept.
  failed,
}

/// Outcome of one refresh attempt.
class ExchangeRateRefreshResult {
  const ExchangeRateRefreshResult({
    required this.status,
    this.message,
    this.rejected = const <String>[],
  });

  const ExchangeRateRefreshResult.updated({
    String message = '汇率已更新',
    List<String> rejected = const <String>[],
  }) : this(
         status: ExchangeRateRefreshStatus.updated,
         message: message,
         rejected: rejected,
       );

  const ExchangeRateRefreshResult.failed(String message)
    : this(status: ExchangeRateRefreshStatus.failed, message: message);

  final ExchangeRateRefreshStatus status;

  /// Message for the user, null when there is nothing to say.
  final String? message;

  /// Currencies dropped because their rate could not be represented.
  final List<String> rejected;

  bool get isFailure => status == ExchangeRateRefreshStatus.failed;

  /// Whether anything was written.
  bool get didWrite => status == ExchangeRateRefreshStatus.updated;
}
