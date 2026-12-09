import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/domain/models/batch_transaction.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/ui/features/ledger/view_models/batch_entry_view_model.dart';
import 'package:where_my_money/ui/features/ledger/view_models/transaction_form_controller.dart';

/// Builds the batch session from a test ledger's narrow dependencies.
///
/// Production constructs the same dependencies explicitly; this helper keeps
/// test call sites short without widening the controller interface.
BatchEntryViewModel newBatchEntryViewModel(LedgerStore store) {
  return BatchEntryViewModel(
    media: store.media,
    drafts: store.drafts,
    timeService: store.timeService,
    batch: store.batch,
    timeSource: store.timeSource,
    settings: store.settings,
    mediaFiles: store.mediaFiles,
    currencies: store.currencies,
    accounts: store.accounts,
  );
}

/// Builds the single form controller from a test ledger's dependencies.
TransactionFormController newTransactionFormController(
  LedgerStore store, {
  int? transactionId,
  TransactionKind? initialKind,
  int? initialAccountId,
  LedgerTime? initialOccurredAt,
  BatchPendingItem? pendingItem,
  bool collectOnly = false,
}) {
  return TransactionFormController(
    transactions: store.transactions,
    categories: store.categories,
    tags: store.tags,
    drafts: store.drafts,
    timeService: store.timeService,
    mediaFiles: store.mediaFiles,
    currencies: store.currencies,
    accountRepository: store.accounts,
    settings: store.settings,
    picker: store.picker,
    media: store.media,
    exchangeRates: store.exchangeRates,
    transactionId: transactionId,
    initialKind: initialKind,
    initialAccountId: initialAccountId,
    initialOccurredAt: initialOccurredAt,
    pendingItem: pendingItem,
    collectOnly: collectOnly,
  );
}
