import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/logical_transaction.dart';
import 'currency.dart';
import 'ledger_validation.dart';

void validateTransactionDetails(TransactionDetails d) {
  UuidV7.parse(d.accountId);
  Currency(d.currencyCode);
  validateAmount(d.amountMinor);
  if (d.occurredAt < 0 ||
      d.utcOffsetMinutes < -840 ||
      d.utcOffsetMinutes > 840) {
    throw const ValidationFailure(
      'Invalid occurrence time or offset.',
      field: 'occurredAt',
    );
  }
  if (d.note.runes.length > 1000 || d.note.contains(String.fromCharCode(0))) {
    throw const ValidationFailure(
      'Note exceeds 1000 characters or contains NUL.',
      field: 'note',
    );
  }
  if (d.scheduledOccurrenceId != null) UuidV7.parse(d.scheduledOccurrenceId!);
  if (d.kind == TransactionKind.opening) {
    if (d.categoryId != null || d.scheduledOccurrenceId != null) {
      throw const ValidationFailure(
        'Opening cannot have a category or occurrence.',
      );
    }
  } else {
    if (d.categoryId == null) {
      throw const InvalidCategory(
        'A matching second-level category is required.',
      );
    }
    UuidV7.parse(d.categoryId!);
  }
  if (d.kind == TransactionKind.transfer) {
    if (d.counterAccountId == null ||
        d.counterCurrencyCode == null ||
        d.counterAmountMinor == null) {
      throw const ValidationFailure(
        'Transfer requires both original-currency legs.',
      );
    }
    UuidV7.parse(d.counterAccountId!);
    Currency(d.counterCurrencyCode!);
    validateAmount(d.counterAmountMinor!);
    if (d.accountId == d.counterAccountId) {
      throw const SameAccountTransfer('Source and destination must differ.');
    }
    if (d.amountMinor < 0 || d.counterAmountMinor! < 0) {
      throw const ValidationFailure(
        'Transfer amounts must be nonnegative.',
        field: 'amount',
      );
    }
    if (d.currencyCode == d.counterCurrencyCode &&
        d.amountMinor != d.counterAmountMinor) {
      throw const CurrencyMismatch(
        'Same-currency transfer amounts must be equal.',
      );
    }
  } else if (d.counterAccountId != null ||
      d.counterCurrencyCode != null ||
      d.counterAmountMinor != null) {
    throw const ValidationFailure('Only transfers may contain a counter leg.');
  }
}
