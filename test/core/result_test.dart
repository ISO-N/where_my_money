import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/errors/result.dart';

void main() {
  test('success supports exhaustive handling, fold and map', () {
    const Result<int, AppFailure> result = Result.success(1234);
    expect(result.isSuccess, isTrue);
    expect(result.isFailure, isFalse);
    expect(result.fold(success: (v) => '$v', failure: (e) => e.code), '1234');
    expect(
      (result.map((v) => '$v') as Success<String, AppFailure>).value,
      '1234',
    );
    expect(switch (result) {
      Success(:final value) => value,
      Failure() => -1,
    }, 1234);
  });

  test(
    'failure preserves the typed error and never executes success callbacks',
    () {
      const error = ValidationFailure('Invalid amount', field: 'amount');
      const Result<int, AppFailure> result = Result.failure(error);
      expect(result.isFailure, isTrue);
      expect(result.isSuccess, isFalse);
      expect(
        result.fold(
          success: (_) => fail('Unexpected success'),
          failure: (e) => e.field,
        ),
        'amount',
      );
      expect(
        (result.map<String>(
          (_) => fail('Unexpected map'),
        ) as Failure<String, AppFailure>).error,
        same(error),
      );
      expect(error.toString(), contains('validation'));
    },
  );

  test(
    'nullable values are valid successes and storage cause remains available',
    () {
      const Result<String?, AppFailure> nullable = Result.success(null);
      expect(nullable.isSuccess, isTrue);
      final cause = StateError('disk');
      final error = StorageFailure('Write failed', cause: cause);
      expect(error.cause, same(cause));
      LedgerFailure domainFailure = error;
      expect(domainFailure.code, 'storage');
    },
  );
}
