import 'package:material_ui/material_ui.dart';

import '../../../core/ledger_navigation.dart';

/// Opens the new entry form prefilled from [templateId].
///
/// Returns true only when the user explicitly saved the transaction. The form
/// resolves the stored draft and any unavailable reference itself; this helper
/// only keeps the navigation identical for the list, management and dependency
/// entries.
Future<bool?> pushTemplateApplication(
  BuildContext context, {
  required LedgerNavigation navigation,
  required int templateId,
}) {
  return navigation.openTransactionFormFromTemplate(context, templateId);
}
