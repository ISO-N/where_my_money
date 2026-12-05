import '../models/account.dart';
import '../models/category.dart';
import '../models/currency.dart';
import '../models/currency_review.dart';
import '../models/transaction_kind.dart';
import 'transaction_field_rules.dart';

/// Side effect free rules of ordinary transaction templates.
///
/// Only income, expense and transfer templates exist. A template save never
/// writes a transaction, so no opening balance, occurrence time or adjustment
/// field takes part.
abstract final class TemplateRules {
  /// Shared field validation of one template save.
  ///
  /// [saved] carries the references the edited template may keep unchanged; a
  /// create passes [ReferenceRetention.none] so every reference must be
  /// available. Hidden references therefore stay usable only when they are the
  /// template's already saved ones.
  static Map<String, String> validate({
    required String name,
    required TransactionKind kind,
    required int amountMinor,
    required int? destinationAmountMinor,
    required int? requestedDestinationAccountId,
    required Account source,
    required Account? destination,
    required Category? category,
    required Category? categoryParent,
    required ReferenceRetention saved,
  }) {
    if (kind == TransactionKind.adjustment) {
      return <String, String>{'kind': '模板仅支持收入、支出或转账'};
    }
    final errors = <String, String>{};
    if (name.trim().isEmpty) {
      errors['name'] = '请填写模板名称';
    }
    errors.addAll(
      TransactionFieldRules.validate(
        kind: kind,
        amountMinor: amountMinor,
        destinationAmountMinor: destinationAmountMinor,
        requestedDestinationAccountId: requestedDestinationAccountId,
        isOpeningBalance: false,
        source: source,
        destination: destination,
        category: category,
        categoryParent: categoryParent,
        saved: saved,
      ),
    );
    return errors;
  }

  /// Message when the reviewed currency no longer matches [current].
  ///
  /// Returns null when the user may keep the amount, which includes a form that
  /// carries no snapshot at all.
  static String? currencyReviewError({
    required CurrencyReview? reviewed,
    required Currency current,
    String field = 'amount',
  }) {
    return TransactionFieldRules.currencyReviewError(
      reviewed: reviewed,
      current: current,
      field: field,
    );
  }
}
