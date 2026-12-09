import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../../../domain/models/account_reconciliation.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/use_cases/reconcile_account_use_case.dart';
import '../../../core/async_part.dart';

/// Page state of one account reconciliation.
///
/// The controller owns the user's conditions (dates and zone) and the preview
/// they produced. Every date or zone change drops the old confirmation token and
/// reloads; asynchronous results carry a generation number so a slower, older
/// request can never overwrite a newer condition.
///
/// It also distinguishes the three failure shapes the product requires: the
/// confirmation was not saved, it was saved but the refresh failed, and the
/// result is unknown because the feedback was interrupted. Only the latter two
/// trigger a read, never a replay.
class AccountReconciliationController extends ChangeNotifier {
  AccountReconciliationController({
    required this.timeService,
    required this.accountId,
    required this.reconcile,
  }) {
    final today = timeService.deviceNow();
    final date = parseLocalDate(today.localDate);
    _startDateText = formatLocalDate(DateTime.utc(date.year, date.month, 1));
    _endDateText = formatLocalDate(date);
    _timezoneId = today.timezoneId;
  }

  final LedgerTimeService timeService;
  final int accountId;
  final ReconcileAccountUseCase reconcile;

  late String _startDateText;
  late String _endDateText;
  late String _timezoneId;

  ReconciliationPreview? _preview;
  AsyncPart<AccountReconciliationSummary> _part =
      const AsyncPart<AccountReconciliationSummary>.loading();
  bool _loading = true;
  bool _submitting = false;
  String? _message;
  String? _errorMessage;
  Map<String, String> _fieldErrors = const <String, String>{};
  bool _savedButRefreshFailed = false;
  bool _unknownResult = false;
  bool _initialized = false;
  int _generation = 0;
  bool _disposed = false;

  String get startDateText => _startDateText;
  String get endDateText => _endDateText;
  String get timezoneId => _timezoneId;

  ReconciliationPreview? get preview => _preview;
  AccountReconciliationSummary? get summary => _part.value;
  bool get loading => _loading;

  /// Loading, failure and last summary of the page.
  AsyncPart<AccountReconciliationSummary> get part => _part;
  bool get submitting => _submitting;

  /// Informational feedback of the last action.
  String? get message => _message;

  /// Error of the last action that did not change the ledger.
  String? get errorMessage => _errorMessage;

  Map<String, String> get fieldErrors => _fieldErrors;

  /// The confirmation was committed but reloading the display failed.
  bool get savedButRefreshFailed => _savedButRefreshFailed;

  /// The outcome could not be determined; the ledger must be read again.
  bool get unknownResult => _unknownResult;

  bool get canConfirm =>
      !_submitting && !_loading && _preview != null && _preview!.canConfirm;

  bool get needsReview => summary?.state?.needsReview ?? false;

  /// Earliest instant still needing a review, null when clean.
  int? get reviewFromMs => summary?.state?.reviewFromMs;

  /// Original cutoff a review must cover, null when clean.
  int? get reviewCutoffAtMs => summary?.state?.cutoffAtMs;

  /// Last confirmed day text, null when never reconciled.
  String? get confirmedLocalDate => summary?.state?.confirmedLocalDate;

  String? get confirmedTimezoneId => summary?.state?.timezoneId;

  String get currencyCode =>
      _preview?.currencyCode ?? summary?.currencyCode ?? '';

  int get currencyMinorDigits =>
      _preview?.currencyMinorDigits ?? summary?.currencyMinorDigits ?? 2;

  /// Formats [minor] with the account currency, matching the ledger formatting.
  String formatAmount(BigInt minor) {
    return Money.formatWithCode(
      minor,
      Currency(
        code: currencyCode,
        minorDigits: currencyMinorDigits,
        name: currencyCode,
        symbol: '',
      ),
    );
  }

  /// Renders [instantMs] in the selected reconciliation zone.
  LedgerTime wallClockAt(int instantMs) =>
      timeService.wallClockAt(instantMs: instantMs, timezoneId: _timezoneId);

  Future<void> initialize() async {
    await load();
  }

  /// Reads the summary and previews the current conditions.
  ///
  /// On the first successful read the default conditions follow the ledger: a
  /// clean account continues after its last confirmation, a never reconciled
  /// account starts at the beginning of the current month.
  Future<void> load() async {
    final generation = ++_generation;
    _loading = true;
    _errorMessage = null;
    _fieldErrors = const <String, String>{};
    _notify();
    try {
      final summary = await reconcile.loadSummary(accountId);
      if (_disposed || generation != _generation) {
        return;
      }
      if (!_initialized) {
        _initialized = true;
        _applyInitialConditions(summary);
      }
      final preview = await reconcile.preview(
        accountId: accountId,
        startDate: _startDateText,
        endDate: _endDateText,
        timezoneId: _timezoneId,
      );
      if (_disposed || generation != _generation) {
        return;
      }
      _preview = preview;
      _part = AsyncPart<AccountReconciliationSummary>.ready(summary);
      _loading = false;
      _notify();
    } on LedgerFailure catch (failure) {
      if (_disposed || generation != _generation) {
        return;
      }
      _loading = false;
      _preview = null;
      _part = _part.withFailure(failure);
      _errorMessage = failure.message;
      _fieldErrors = failure.fieldErrors;
      _notify();
    } on Object catch (error) {
      if (_disposed || generation != _generation) {
        return;
      }
      _loading = false;
      _preview = null;
      _part = _part.withFailure(error);
      _errorMessage = '无法读取对账数据，请重试';
      _notify();
    }
  }

  void _applyInitialConditions(AccountReconciliationSummary summary) {
    final state = summary.state;
    if (state == null) {
      return;
    }
    final confirmed = parseLocalDate(state.confirmedLocalDate);
    _startDateText = formatLocalDate(
      DateTime.utc(confirmed.year, confirmed.month, confirmed.day + 1),
    );
    _timezoneId = state.timezoneId;
  }

  /// Changes the start date text and drops the old confirmation token.
  Future<void> setStartDate(String value) async {
    _startDateText = value;
    _preview = null;
    await load();
  }

  Future<void> setEndDate(String value) async {
    _endDateText = value;
    _preview = null;
    await load();
  }

  Future<void> setTimezone(String value) async {
    _timezoneId = value;
    _preview = null;
    await load();
  }

  /// Sets the start day from a picker and refreshes.
  Future<void> setStartDay(DateTime date) =>
      setStartDate(formatLocalDate(date));

  Future<void> setEndDay(DateTime date) => setEndDate(formatLocalDate(date));

  /// Confirms the current preview.
  ///
  /// A stale preview or an insufficient review range replaces the preview and
  /// keeps the user's conditions; a storage failure keeps everything for a
  /// retry; a save whose feedback cannot be trusted only reads the ledger back.
  Future<void> confirm() async {
    final current = _preview;
    if (current == null || _submitting || !current.canConfirm) {
      return;
    }
    _submitting = true;
    _message = null;
    _errorMessage = null;
    _fieldErrors = const <String, String>{};
    _savedButRefreshFailed = false;
    _unknownResult = false;
    _notify();
    try {
      final result = await reconcile.confirm(current.token);
      if (_disposed) {
        return;
      }
      _submitting = false;
      switch (result) {
        case ReconciliationConfirmed(:final state):
          _message = '已确认至 ${state.confirmedLocalDate}';
          _notify();
          await _refreshAfterSave();
        case ReconciliationStale(:final preview, :final message):
          _preview = preview;
          _message = message;
          _notify();
        case ReconciliationCoverageInsufficient(:final preview, :final message):
          _preview = preview;
          _errorMessage = message;
          _notify();
        case ReconciliationAccountRejected(:final message):
          _preview = null;
          _errorMessage = message;
          _notify();
      }
    } on LedgerFailure catch (failure) {
      if (_disposed) {
        return;
      }
      _submitting = false;
      _errorMessage = failure.message;
      _fieldErrors = failure.fieldErrors;
      _notify();
    } on Object {
      if (_disposed) {
        return;
      }
      // The write may or may not have committed. Never replay it; read the
      // persisted state instead.
      _submitting = false;
      _unknownResult = true;
      _errorMessage = '结果无法确认，已重新读取账本，请核对最近确认状态';
      _notify();
      await _readStateOnly();
    }
  }

  /// Retries only the read after a saved confirmation could not refresh.
  Future<void> retryRead() async {
    if (_savedButRefreshFailed) {
      _savedButRefreshFailed = false;
      await _refreshAfterSave();
      return;
    }
    if (_unknownResult) {
      _unknownResult = false;
      await _readStateOnly();
      return;
    }
    await load();
  }

  Future<void> _refreshAfterSave() async {
    try {
      final summary = await reconcile.loadSummary(accountId);
      if (_disposed) {
        return;
      }
      _part = AsyncPart<AccountReconciliationSummary>.ready(summary);
      final preview = await reconcile.preview(
        accountId: accountId,
        startDate: _startDateText,
        endDate: _endDateText,
        timezoneId: _timezoneId,
      );
      if (_disposed) {
        return;
      }
      _preview = preview;
      _savedButRefreshFailed = false;
      _notify();
    } on Object {
      if (_disposed) {
        return;
      }
      // The confirmation is committed; only the display is stale.
      _savedButRefreshFailed = true;
      _errorMessage = '$_message，但刷新失败';
      _notify();
    }
  }

  Future<void> _readStateOnly() async {
    try {
      final summary = await reconcile.loadSummary(accountId);
      if (_disposed) {
        return;
      }
      _part = AsyncPart<AccountReconciliationSummary>.ready(summary);
      _notify();
    } on Object {
      // The ledger still cannot be read; keep the unknown result message.
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
