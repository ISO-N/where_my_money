import 'package:where_my_money/app/ledger_navigation.dart';
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/app/ledger_wiring.dart';
import 'package:where_my_money/ui/features/accounts/accounts_deps.dart';
import 'package:where_my_money/ui/features/ledger/ledger_deps.dart';
import 'package:where_my_money/ui/features/plans/plans_deps.dart';

/// Builds the accounts partition dependencies for a page level widget test.
///
/// Production builds the same record in the shell; tests use the real
/// navigation implementation so page pushes still work.
AccountsDeps accountsDepsFor(LedgerStore store) {
  return buildAccountsDeps(store, AppLedgerNavigation(store));
}


/// Builds the ledger partition dependencies for a page level widget test.
LedgerDeps ledgerDepsFor(LedgerStore store) {
  return buildLedgerDeps(store, store.navigation);
}


/// Builds the plans partition dependencies for a page level widget test.
PlansDeps plansDepsFor(LedgerStore store) {
  return buildPlansDeps(store, store.navigation);
}
