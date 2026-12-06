import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../ledger/views/transaction_form_page.dart';
import '../../../core/motion.dart';

/// Opens the new entry form prefilled from [templateId].
///
/// Returns true only when the user explicitly saved the transaction. The form
/// resolves the stored draft and any unavailable reference itself; this helper
/// only keeps the navigation identical for the list, management and dependency
/// entries.
Future<bool?> pushTemplateApplication(
  BuildContext context, {
  required LedgerStore store,
  required int templateId,
}) {
  return Navigator.of(context).push<bool>(
    ledgerPageRoute<bool>(
      builder: (BuildContext context) =>
          TransactionFormPage(store: store, templateApplicationId: templateId),
    ),
  );
}
