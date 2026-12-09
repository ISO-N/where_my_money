import '../../../data/media/media_file_store.dart';
import '../../../data/platform/media_picker.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/repositories/account_reconciliation_repository.dart';
import '../../../domain/repositories/account_repository.dart';
import '../../../domain/repositories/custom_icon_repository.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/repositories/statistics_repository.dart';
import '../../../domain/repositories/transaction_repository.dart';
import '../../../domain/time/ledger_time_service.dart';
import '../../../domain/use_cases/reconcile_account_use_case.dart';
import '../../core/ledger_navigation.dart';
import '../../core/ledger_preferences.dart';

/// Everything the accounts partition and its child pages read.
///
/// The composition root builds this once; pages pass it down to their own
/// children and use [navigation] for other features. Nothing here is the whole
/// ledger, and the file stays independent of `app/`.
class AccountsDeps {
  const AccountsDeps({
    required this.accounts,
    required this.transactions,
    required this.statistics,
    required this.currencies,
    required this.preferences,
    required this.settings,
    required this.timeService,
    required this.timeSource,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    required this.reconcile,
    required this.migration,
    required this.navigation,
  });

  final AccountRepository accounts;
  final TransactionRepository transactions;
  final StatisticsRepository statistics;
  final CurrencyLookup currencies;
  final LedgerPreferences preferences;
  final SettingsRepository settings;
  final LedgerTimeService timeService;
  final TimeSource timeSource;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final ReconcileAccountUseCase reconcile;
  final AccountTransactionMigrationRepository migration;
  final LedgerNavigation navigation;
}
