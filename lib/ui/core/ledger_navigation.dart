import 'package:material_ui/material_ui.dart';

import '../../domain/models/ledger_time.dart';
import '../../domain/models/statistics.dart';
import '../../domain/models/template_dependency.dart';
import '../../domain/models/transaction_filter.dart';
import '../../domain/models/transaction_kind.dart';

/// Cross-feature page openings a screen needs.
///
/// A page never receives the composition root just to push another feature: it
/// asks this narrow seam instead. `app` implements it once with the opened
/// ledger, and the pages stay independent of the dependency graph.
abstract interface class LedgerNavigation {
  Future<void> openLedger(
    BuildContext context, {
    String? title,
    TransactionFilter? initialFilter,
  });

  Future<void> openStatistics(
    BuildContext context, {
    StatisticsAnalysis? analysis,
    StatisticsRange? range,
  });

  Future<void> openExchangeRates(BuildContext context);

  Future<void> openNetWorth(BuildContext context);

  Future<void> openTransactionDetail(
    BuildContext context,
    int transactionId,
  );

  Future<bool?> openTransactionForm(
    BuildContext context, {
    TransactionKind? initialKind,
    int? initialAccountId,
    LedgerTime? initialOccurredAt,
  });

  Future<bool?> openTransactionFormFromTemplate(
    BuildContext context,
    int templateId,
  );

  Future<bool?> openAccountForm(
    BuildContext context, {
    int? accountId,
    int? initialGroupId,
  });

  Future<void> openScheduledPlanDetail(BuildContext context, int planId);

  Future<void> openTemplateDependency(
    BuildContext context,
    TemplateDependency dependency,
  );
}
