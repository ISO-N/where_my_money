import 'package:material_ui/material_ui.dart';

import '../domain/models/ledger_time.dart';
import '../domain/models/statistics.dart';
import '../domain/models/template_dependency.dart';
import '../domain/models/transaction_filter.dart';
import '../domain/models/transaction_kind.dart';
import '../ui/core/ledger_navigation.dart';
import '../ui/core/motion.dart';
import '../ui/features/accounts/views/account_form_page.dart';
import '../ui/features/plans/views/scheduled_plan_detail_page.dart';
import '../ui/features/exchange_rates/views/exchange_rates_page.dart';
import '../ui/features/exchange_rates/views/net_worth_page.dart';
import '../ui/features/ledger/views/ledger_page.dart';
import '../ui/features/ledger/views/transaction_detail_page.dart';
import '../ui/features/ledger/views/transaction_form_page.dart';
import '../ui/features/plans/views/template_dependency_page.dart' as plans;
import '../ui/features/statistics/views/statistics_page.dart';
import 'ledger_store.dart';
import 'ledger_wiring.dart';

/// The single implementation of [LedgerNavigation] over an opened ledger.
///
/// Pages receive this instead of the whole store, so pushing another feature
/// never widens their interface.
class AppLedgerNavigation implements LedgerNavigation {
  AppLedgerNavigation(this.store);

  final LedgerStore store;

  @override
  Future<void> openLedger(
    BuildContext context, {
    String? title,
    TransactionFilter? initialFilter,
  }) {
    return Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => LedgerPage(
          deps: buildLedgerDeps(store, this),
          title: title ?? '流水',
          initialFilter: initialFilter ?? TransactionFilter.empty,
        ),
      ),
    );
  }

  @override
  Future<void> openStatistics(
    BuildContext context, {
    StatisticsAnalysis? analysis,
    StatisticsRange? range,
  }) {
    return Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => StatisticsPage(
          statistics: store.statistics,
          accounts: store.accounts,
          categories: store.categories,
          tags: store.tags,
          currencies: store.currencies,
          icons: store.icons,
          mediaFiles: store.mediaFiles,
          preferences: store.preferences,
          timeService: store.timeService,
          navigation: this,
          initialAnalysis: analysis,
          initialRange: range,
        ),
      ),
    );
  }

  @override
  Future<void> openExchangeRates(BuildContext context) {
    return Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => ExchangeRatesPage(
          accounts: store.accounts,
          currencies: store.currencies,
          exchangeRates: store.exchangeRates,
          refreshExchangeRates: store.refreshExchangeRates,
          settings: store.settings,
        ),
      ),
    );
  }

  @override
  Future<void> openNetWorth(BuildContext context) {
    return Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => NetWorthPage(
          accounts: store.accounts,
          exchangeRates: store.exchangeRates,
          currencies: store.currencies,
        ),
      ),
    );
  }

  @override
  Future<void> openTransactionDetail(BuildContext context, int transactionId) {
    return Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => TransactionDetailPage(
          deps: buildLedgerDeps(store, this),
          transactionId: transactionId,
        ),
      ),
    );
  }

  @override
  Future<bool?> openTransactionForm(
    BuildContext context, {
    TransactionKind? initialKind,
    int? initialAccountId,
    LedgerTime? initialOccurredAt,
  }) {
    return Navigator.of(context).push<bool>(
      ledgerFormRoute<bool>(
        builder: (BuildContext context) => TransactionFormPage(
          deps: buildLedgerDeps(store, this),
          initialKind: initialKind,
          initialAccountId: initialAccountId,
          initialOccurredAt: initialOccurredAt,
        ),
      ),
    );
  }

  @override
  Future<bool?> openTransactionFormFromTemplate(
    BuildContext context,
    int templateId,
  ) {
    return Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => TransactionFormPage(
          deps: buildLedgerDeps(store, this),
          templateApplicationId: templateId,
        ),
      ),
    );
  }

  @override
  Future<bool?> openAccountForm(
    BuildContext context, {
    int? accountId,
    int? initialGroupId,
  }) {
    return Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => AccountFormPage(
          accounts: store.accounts,
          currencies: store.currencies,
          icons: store.icons,
          mediaFiles: store.mediaFiles,
          picker: store.picker,
          timeService: store.timeService,
          timeSource: store.timeSource,
          accountId: accountId,
          initialGroupId: initialGroupId,
        ),
      ),
    );
  }

  @override
  Future<void> openScheduledPlanDetail(BuildContext context, int planId) {
    return Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => ScheduledPlanDetailPage(
          deps: buildPlansDeps(store, this),
          planId: planId,
        ),
      ),
    );
  }

  @override
  Future<void> openTemplateDependency(
    BuildContext context,
    TemplateDependency dependency,
  ) {
    return plans.openTemplateDependency(
      context,
      deps: buildPlansDeps(store, this),
      dependency: dependency,
    );
  }
}
