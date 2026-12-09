import '../../../data/media/media_coordinator.dart';
import '../../../data/media/media_file_store.dart';
import '../../../data/platform/media_picker.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/repositories/account_repository.dart';
import '../../../domain/repositories/category_repository.dart';
import '../../../domain/repositories/custom_icon_repository.dart';
import '../../../domain/repositories/exchange_rate_repository.dart';
import '../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/repositories/tag_repository.dart';
import '../../../domain/repositories/transaction_draft_repository.dart';
import '../../../domain/repositories/transaction_repository.dart';
import '../../../domain/repositories/transaction_template_repository.dart';
import '../../../domain/time/ledger_time_service.dart';
import '../../../domain/use_cases/batch_transaction_use_case.dart';
import '../../core/ledger_navigation.dart';

/// Everything the ledger partition and its entry pages read.
///
/// The batch session, the single form, the detail page and the attachment
/// manager share this record; other features are reached through
/// [navigation], never through the composition root.
class LedgerDeps {
  const LedgerDeps({
    required this.accounts,
    required this.categories,
    required this.tags,
    required this.transactions,
    required this.drafts,
    required this.timeService,
    required this.timeSource,
    required this.currencies,
    required this.mediaFiles,
    required this.media,
    required this.picker,
    required this.exchangeRates,
    required this.settings,
    required this.batch,
    required this.scheduledOccurrences,
    required this.icons,
    required this.templates,
    required this.templateApplication,
    required this.navigation,
  });

  final AccountRepository accounts;
  final CategoryRepository categories;
  final TagRepository tags;
  final TransactionRepository transactions;
  final TransactionDraftRepository drafts;
  final LedgerTimeService timeService;
  final TimeSource timeSource;
  final CurrencyLookup currencies;
  final MediaFileStore mediaFiles;
  final MediaCoordinator media;
  final MediaPicker picker;
  final ExchangeRateRepository exchangeRates;
  final SettingsRepository settings;
  final BatchTransactionUseCase batch;
  final ScheduledOccurrenceRepository scheduledOccurrences;
  final CustomIconRepository icons;
  final TransactionTemplateRepository templates;
  final TemplateApplicationRepository templateApplication;
  final LedgerNavigation navigation;
}
