import '../models/batch_transaction.dart';
import '../money/money.dart';
import 'mock_data_rules.dart';

/// Adapts generated drafts to pending batch items.
///
/// The batch insert is the only write path that maintains balances, account
/// revisions and reconciliation review markers inside one transaction, so a
/// generated entry becomes an ordinary pending item instead of a second writer.
List<BatchPendingItem> buildMockBatchItems(List<MockTransactionDraft> drafts) {
  final items = <BatchPendingItem>[];
  for (var index = 0; index < drafts.length; index++) {
    final draft = drafts[index];
    final source = draft.sourceCurrency;
    final destination = draft.destinationCurrency;
    final destinationAmountMinor = draft.destinationAmountMinor;
    final targetBalance = draft.targetBalanceMinor;
    items.add(
      BatchPendingItem(
        itemKey: 'mock-${index + 1}',
        joinSequence: index,
        kind: draft.kind,
        sourceAccountId: draft.sourceAccountId,
        destinationAccountId: draft.destinationAccountId,
        categoryId: draft.categoryId,
        sourceCurrencyCode: source.code,
        sourceCurrencyMinorDigits: source.minorDigits,
        destinationCurrencyCode: destination?.code,
        destinationCurrencyMinorDigits: destination?.minorDigits,
        amountMinor: draft.amountMinor,
        destinationAmountMinor: destinationAmountMinor,
        targetBalance: targetBalance,
        occurredAt: draft.occurredAt,
        note: draft.note,
        amountText: draft.amountMinor == 0
            ? ''
            : Money.format(BigInt.from(draft.amountMinor), source),
        destinationAmountText:
            destinationAmountMinor == null || destination == null
            ? ''
            : Money.format(BigInt.from(destinationAmountMinor), destination),
        targetText: targetBalance == null
            ? ''
            : Money.format(targetBalance, source),
        tagIds: const <int>{},
      ),
    );
  }
  return items;
}
