import '../ui/core/ledger_navigation.dart';
import '../ui/features/accounts/accounts_deps.dart';
import '../ui/features/ledger/ledger_deps.dart';
import '../ui/features/plans/plans_deps.dart';
import 'ledger_store.dart';

/// Builds the accounts partition dependencies from one opened ledger.
AccountsDeps buildAccountsDeps(
  LedgerStore store,
  LedgerNavigation navigation,
) {
  return AccountsDeps(
    accounts: store.accounts,
    transactions: store.transactions,
    statistics: store.statistics,
    currencies: store.currencies,
    preferences: store.preferences,
    settings: store.settings,
    timeService: store.timeService,
    timeSource: store.timeSource,
    icons: store.icons,
    mediaFiles: store.mediaFiles,
    picker: store.picker,
    reconcile: store.reconcile,
    migration: store.migration,
    navigation: navigation,
  );
}


/// Builds the ledger partition dependencies from one opened ledger.
LedgerDeps buildLedgerDeps(LedgerStore store, LedgerNavigation navigation) {
  return LedgerDeps(
    accounts: store.accounts,
    categories: store.categories,
    tags: store.tags,
    transactions: store.transactions,
    drafts: store.drafts,
    timeService: store.timeService,
    timeSource: store.timeSource,
    currencies: store.currencies,
    mediaFiles: store.mediaFiles,
    media: store.media,
    picker: store.picker,
    exchangeRates: store.exchangeRates,
    settings: store.settings,
    batch: store.batch,
    scheduledOccurrences: store.scheduledOccurrences,
    icons: store.icons,
    templates: store.templates,
    templateApplication: store.templateApplication,
    navigation: navigation,
  );
}


/// Builds the plans partition dependencies from one opened ledger.
PlansDeps buildPlansDeps(LedgerStore store, LedgerNavigation navigation) {
  return PlansDeps(
    templates: store.templates,
    scheduledPlans: store.scheduledPlans,
    scheduledOccurrences: store.scheduledOccurrences,
    scheduledCalendar: store.scheduledCalendar,
    scheduler: store.scheduler,
    settings: store.settings,
    timeService: store.timeService,
    timeSource: store.timeSource,
    currencies: store.currencies,
    accounts: store.accounts,
    categories: store.categories,
    tags: store.tags,
    icons: store.icons,
    mediaFiles: store.mediaFiles,
    picker: store.picker,
    navigation: navigation,
  );
}
