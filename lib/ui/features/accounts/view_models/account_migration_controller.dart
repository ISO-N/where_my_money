import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../../../domain/models/account.dart';
import '../../../../domain/models/account_migration.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/repositories/account_reconciliation_repository.dart';
import '../../../../domain/repositories/account_repository.dart';
import '../../../core/async_part.dart';

/// Page state of "move every transaction of this account".
///
/// The controller keeps the chosen target and the preview the user saw. A
/// preview is only committable while it is still current: the write transaction
/// re-reads both accounts and the whole row set, and a changed range replaces
/// the preview instead of silently migrating rows the user never saw.
class AccountMigrationController extends ChangeNotifier {
  AccountMigrationController({
    required this.accounts,
    required this.sourceAccountId,
    required this.migration,
  });

  final AccountRepository accounts;
  final int sourceAccountId;
  final AccountTransactionMigrationRepository migration;

  AsyncPart<({Account source, List<Account> candidates})> _part =
      const AsyncPart<({Account source, List<Account> candidates})>.loading();
  int? _targetId;
  AccountMigrationPreview? _preview;
  bool _loading = true;
  bool _submitting = false;
  String? _message;
  String? _errorMessage;
  bool _unknownResult = false;
  bool _changed = false;
  int _generation = 0;
  bool _disposed = false;

  Account? get source => _part.value?.source;

  /// Loading, failure and accounts of the page.
  AsyncPart<({Account source, List<Account> candidates})> get part => _part;

  /// Usable same currency targets: different account, not hidden.
  List<Account> get candidates => _part.value?.candidates ?? const <Account>[];

  int? get targetId => _targetId;

  AccountMigrationPreview? get preview => _preview;

  bool get loading => _loading;

  bool get submitting => _submitting;

  String? get message => _message;

  String? get errorMessage => _errorMessage;

  /// The commit feedback was interrupted; only a read may follow.
  bool get unknownResult => _unknownResult;

  /// Whether this visit changed the ledger.
  bool get changed => _changed;

  bool get canCommit =>
      !_submitting && !_loading && _preview != null && _preview!.canCommit;

  String get currencyCode => source?.currency.code ?? '';

  int get currencyMinorDigits => source?.currency.minorDigits ?? 2;

  /// Formats [minor] with the source currency, matching the ledger formatting.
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

  Future<void> initialize() async {
    final generation = ++_generation;
    _part = _part.withLoading();
    _notify();
    try {
      final loadedAccounts = await accounts.loadAccounts();
      if (_disposed || generation != _generation) {
        return;
      }
      _setLoadedAccounts(loadedAccounts);
      _loading = false;
      // Keep a still valid target across reloads, drop an invalid one.
      if (_targetId != null &&
          !candidates.any((Account account) => account.id == _targetId)) {
        _targetId = null;
        _preview = null;
      }
      _notify();
      if (_targetId != null) {
        await _loadPreview();
      }
    } on Object catch (error) {
      if (_disposed || generation != _generation) {
        return;
      }
      _part = _part.withFailure(error, keepValue: false);
      _loading = false;
      _notify();
    }
  }

  void _setLoadedAccounts(List<Account> loadedAccounts) {
    final source = loadedAccounts
        .where((Account account) => account.id == sourceAccountId)
        .firstOrNull;
    if (source == null) {
      _part = _part.withFailure(
        LedgerFailure.notFound('来源账户不存在'),
        keepValue: false,
      );
      return;
    }
    _part = AsyncPart<({Account source, List<Account> candidates})>.ready((
      source: source,
      candidates: _candidatesFor(source, loadedAccounts),
    ));
  }

  static List<Account> _candidatesFor(Account? source, List<Account> accounts) {
    if (source == null) {
      return const <Account>[];
    }
    return <Account>[
      for (final account in accounts)
        if (account.id != source.id &&
            !account.effectivelyHidden &&
            account.currency.code == source.currency.code &&
            account.currency.minorDigits == source.currency.minorDigits)
          account,
    ];
  }

  /// Selects a target and previews it. Selecting nothing clears the preview.
  Future<void> selectTarget(int? targetId) async {
    _targetId = targetId;
    _preview = null;
    _message = null;
    _errorMessage = null;
    _notify();
    if (targetId != null) {
      await _loadPreview();
    }
  }

  /// Re-reads the preview for the current selection and conditions.
  Future<void> reloadPreview() async {
    if (_targetId == null) {
      await initialize();
      return;
    }
    await _loadPreview();
  }

  Future<void> _loadPreview() async {
    final targetId = _targetId;
    if (targetId == null) {
      return;
    }
    final generation = ++_generation;
    _loading = true;
    _errorMessage = null;
    _notify();
    try {
      final preview = await migration.preview(
        sourceAccountId: sourceAccountId,
        targetAccountId: targetId,
      );
      if (_disposed || generation != _generation) {
        return;
      }
      _preview = preview;
      _loading = false;
      _notify();
    } on LedgerFailure catch (failure) {
      if (_disposed || generation != _generation) {
        return;
      }
      _loading = false;
      _preview = null;
      _errorMessage = failure.message;
      _notify();
    } on Object {
      if (_disposed || generation != _generation) {
        return;
      }
      _loading = false;
      _preview = null;
      _errorMessage = '无法生成迁移预览，请重新预览';
      _notify();
    }
  }

  /// Commits the preview the user is looking at.
  Future<void> commit() async {
    final preview = _preview;
    if (preview == null || _submitting || !preview.canCommit) {
      return;
    }
    _submitting = true;
    _message = null;
    _errorMessage = null;
    _unknownResult = false;
    _notify();
    try {
      final result = await migration.commit(preview.confirmation);
      if (_disposed) {
        return;
      }
      _submitting = false;
      switch (result.status) {
        case AccountMigrationStatus.committed:
          _changed = true;
          _message = '已迁移 ${result.migratedCount} 笔流水';
          _notify();
          await _refreshAfterCommit();
        case AccountMigrationStatus.stale:
          if (result.preview != null) {
            _preview = result.preview;
          }
          _errorMessage = '${result.message}（已刷新预览，请再次确认）';
          _notify();
        case AccountMigrationStatus.rejected:
          if (result.preview != null) {
            _preview = result.preview;
          }
          _errorMessage = result.message;
          _notify();
      }
    } on LedgerFailure catch (failure) {
      if (_disposed) {
        return;
      }
      _submitting = false;
      _errorMessage = failure.message;
      _notify();
    } on Object {
      if (_disposed) {
        return;
      }
      // The migration may have committed. Never replay it; read the ledger.
      _submitting = false;
      _unknownResult = true;
      _errorMessage = '结果无法确认，已重新读取账本，请核对两端流水与余额';
      _notify();
      await _readOnly();
    }
  }

  /// Reads the current state again without replaying anything.
  Future<void> retryRead() async {
    _unknownResult = false;
    await _refreshAfterCommit(readOnly: true);
  }

  Future<void> _refreshAfterCommit({bool readOnly = false}) async {
    try {
      final loadedAccounts = await accounts.loadAccounts();
      if (_disposed) {
        return;
      }
      _setLoadedAccounts(loadedAccounts);
      if (_targetId != null) {
        final targetId = _targetId!;
        final preview = await migration.preview(
          sourceAccountId: sourceAccountId,
          targetAccountId: targetId,
        );
        if (_disposed) {
          return;
        }
        _preview = preview;
      }
      _notify();
    } on Object {
      if (_disposed) {
        return;
      }
      // A committed migration stays committed; only the display is stale.
      _errorMessage = readOnly
          ? '账本仍无法读取，请稍后重试'
          : '${_message ?? '操作已完成'}，但刷新失败，请重新读取';
      _notify();
    }
  }

  Future<void> _readOnly() async {
    try {
      final loadedAccounts = await accounts.loadAccounts();
      if (_disposed) {
        return;
      }
      _setLoadedAccounts(loadedAccounts);
      _notify();
    } on Object {
      // Keep the unknown result message.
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
