import '../../../data/media/media_file_store.dart';
import '../../../data/platform/media_picker.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/repositories/account_repository.dart';
import '../../../domain/repositories/category_repository.dart';
import '../../../domain/repositories/custom_icon_repository.dart';
import '../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../domain/repositories/settings_repository.dart';
import '../../../domain/repositories/tag_repository.dart';
import '../../../domain/repositories/transaction_template_repository.dart';
import '../../../domain/time/ledger_time_service.dart';
import '../../../domain/use_cases/scheduled_transaction_scheduler.dart';
import '../../core/ledger_navigation.dart';

/// Everything the plans partition and its child pages read.
///
/// Ordinary templates, plan owned templates, occurrence recovery and the month
/// calendar share this record; the ledger form is reached through
/// [navigation] so a plan page never holds the whole composition root.
class PlansDeps {
  const PlansDeps({
    required this.templates,
    required this.scheduledPlans,
    required this.scheduledOccurrences,
    required this.scheduledCalendar,
    required this.scheduler,
    required this.settings,
    required this.timeService,
    required this.timeSource,
    required this.currencies,
    required this.accounts,
    required this.categories,
    required this.tags,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    required this.navigation,
  });

  final TransactionTemplateRepository templates;
  final ScheduledPlanRepository scheduledPlans;
  final ScheduledOccurrenceRepository scheduledOccurrences;
  final ScheduledCalendarRepository scheduledCalendar;
  final ScheduledTransactionScheduler scheduler;
  final SettingsRepository settings;
  final LedgerTimeService timeService;
  final TimeSource timeSource;
  final CurrencyLookup currencies;
  final AccountRepository accounts;
  final CategoryRepository categories;
  final TagRepository tags;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final LedgerNavigation navigation;
}
