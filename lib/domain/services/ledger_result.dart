import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';

/// Catch only after UoW completion: a failure must unwind and roll back first.
Future<Result<T, LedgerFailure>> ledgerResult<T>(
  Future<T> Function() action,
) async {
  try {
    return Success(await action());
  } on AppFailure catch (error) {
    return Failure(error);
  } catch (error) {
    return Failure(StorageFailure('Ledger command failed.', cause: error));
  }
}
