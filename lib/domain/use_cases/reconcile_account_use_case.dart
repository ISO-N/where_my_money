import '../models/account_reconciliation.dart';
import '../repositories/account_reconciliation_repository.dart';
import '../time/ledger_time_service.dart';

/// Reconciliation entry point used by the UI.
///
/// The use case owns the conversion from the user's date and zone input to an
/// explicit [ReconciliationRange] and delegates every read and write to the
/// repository. It never builds SQL and never holds a database transaction open
/// across user interaction.
class ReconcileAccountUseCase {
  const ReconcileAccountUseCase({
    required this.repository,
    required this.timeService,
  });

  final AccountReconciliationRepository repository;
  final LedgerTimeService timeService;

  /// Account, balance, last confirmation and unreconciled count of one
  /// snapshot.
  Future<AccountReconciliationSummary> loadSummary(int accountId) =>
      repository.loadSummary(accountId);

  /// Strictly resolves [startDate] and [endDate] in [timezoneId].
  ///
  /// Throws `LedgerFailure.validation` with a located error for an impossible
  /// date, an inverted range or an unidentifiable zone.
  ReconciliationRange resolveRange({
    required String startDate,
    required String endDate,
    required String timezoneId,
  }) {
    return timeService.resolveReconciliationRange(
      startDate: startDate,
      endDate: endDate,
      timezoneId: timezoneId,
    );
  }

  /// Previews the user's text input after strict validation.
  Future<ReconciliationPreview> preview({
    required int accountId,
    required String startDate,
    required String endDate,
    required String timezoneId,
  }) {
    final range = resolveRange(
      startDate: startDate,
      endDate: endDate,
      timezoneId: timezoneId,
    );
    return repository.preview(accountId: accountId, range: range);
  }

  /// Previews an already resolved range, e.g. after restoring page state.
  Future<ReconciliationPreview> previewRange({
    required int accountId,
    required ReconciliationRange range,
  }) {
    return repository.preview(accountId: accountId, range: range);
  }

  /// Confirms a preview token; stale or uncovered ranges write nothing.
  Future<ReconciliationConfirmResult> confirm(
    ReconciliationPreviewToken token,
  ) => repository.confirm(token);
}
