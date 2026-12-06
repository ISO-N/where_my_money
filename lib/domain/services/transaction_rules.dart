import '../models/account.dart';
import '../models/category.dart';
import '../models/transaction_record.dart';
import 'transaction_field_rules.dart';

/// Everything the shared transaction validator needs to look at.
class TransactionValidationContext {
  const TransactionValidationContext({
    required this.input,
    required this.source,
    required this.destination,
    required this.category,
    required this.categoryParent,
    required this.existing,
  });

  final TransactionInput input;
  final Account source;
  final Account? destination;
  final Category? category;
  final Category? categoryParent;

  /// The record being edited, or null when creating.
  final TransactionRecord? existing;
}

/// Shared validation for incident, expense, transfer and adjustment writes.
///
/// The field decisions live in [TransactionFieldRules] so templates can reuse
/// them without constructing a fake [TransactionRecord]; this adapter only maps
/// the saved record to the role based retention context.
abstract final class TransactionRules {
  static Map<String, String> validate(TransactionValidationContext context) {
    final input = context.input;
    final existing = context.existing;
    return TransactionFieldRules.validate(
      kind: input.kind,
      amountMinor: input.amountMinor,
      destinationAmountMinor: input.destinationAmountMinor,
      requestedDestinationAccountId: input.destinationAccountId,
      isOpeningBalance: input.isOpeningBalance,
      source: context.source,
      destination: context.destination,
      category: context.category,
      categoryParent: context.categoryParent,
      saved: existing == null
          ? ReferenceRetention.none
          : ReferenceRetention(
              sourceAccountId: existing.sourceAccountId,
              destinationAccountId: existing.destinationAccountId,
              categoryId: existing.categoryId,
            ),
    );
  }
}
