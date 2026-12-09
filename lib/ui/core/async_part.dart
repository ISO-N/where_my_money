import '../../domain/models/ledger_failure.dart';

/// The last good value, the current failure and the one loading policy.
///
/// A screen holds one part instead of three booleans, so "first load", "a
/// refresh that kept the old value" and "a failure that kept the old value"
/// mean the same thing everywhere. Rendering is AsyncSection's job.
class AsyncPart<T> {
  const AsyncPart._({this.value, this.error, required this.isLoading});

  /// Nothing has been requested yet.
  const AsyncPart.idle() : this._(isLoading: false);

  /// A request is in flight; [value] is the last good value when present.
  const AsyncPart.loading({T? value}) : this._(value: value, isLoading: true);

  /// The request finished with [value].
  const AsyncPart.ready(T value) : this._(value: value, isLoading: false);

  /// The request failed; [value] is the last good value when present.
  const AsyncPart.failed(Object error, {T? value})
    : this._(value: value, error: error, isLoading: false);

  final T? value;
  final Object? error;
  final bool isLoading;

  bool get hasValue => value != null;

  bool get hasError => error != null;

  /// Nothing is on screen yet and a request is in flight.
  bool get isInitialLoad => isLoading && !hasValue;

  /// A request is in flight while the previous value stays visible.
  bool get isRefreshing => isLoading && hasValue;

  AsyncPart<T> withLoading({bool keepValue = true}) =>
      AsyncPart<T>.loading(value: keepValue ? value : null);

  AsyncPart<T> withValue(T next) => AsyncPart<T>.ready(next);

  AsyncPart<T> withFailure(Object failure, {bool keepValue = true}) =>
      AsyncPart<T>.failed(failure, value: keepValue ? value : null);

  /// User facing text of the current failure.
  String failureText(String fallback) => ledgerFailureMessage(error, fallback);
}

/// Message of a domain failure, or [fallback] for any other object.
///
/// One mapping for every screen, so a storage error never leaks a raw exception
/// string while a validation failure keeps its located message.
String ledgerFailureMessage(Object? error, String fallback) {
  if (error is LedgerFailure) {
    return error.message;
  }
  if (error is String && error.isNotEmpty) {
    return error;
  }
  return fallback;
}
