import '../models/account.dart';
import '../models/category.dart';
import '../models/currency.dart';
import '../models/currency_review.dart';
import '../models/transaction_kind.dart';
import '../models/transaction_record.dart';
import '../money/money.dart';

/// The already saved references a write may keep unchanged.
///
/// References are kept per role: a saved source account never exempts a newly
/// chosen destination account, and a saved category never exempts a newly
/// chosen tag. Creating a record passes [none], so a brand new reference must
/// always be available.
class ReferenceRetention {
  const ReferenceRetention({
    this.sourceAccountId,
    this.destinationAccountId,
    this.categoryId,
    this.tagIds = const <int>{},
  });

  /// Nothing was saved yet: every reference is new.
  static const ReferenceRetention none = ReferenceRetention();

  /// Retention of an edited record, or [none] when creating.
  ///
  /// Kept here so the write paths map a saved row to the role based retention
  /// without a second adapter.
  factory ReferenceRetention.fromRecord(TransactionRecord? record) {
    if (record == null) {
      return none;
    }
    return ReferenceRetention(
      sourceAccountId: record.sourceAccountId,
      destinationAccountId: record.destinationAccountId,
      categoryId: record.categoryId,
    );
  }

  final int? sourceAccountId;
  final int? destinationAccountId;
  final int? categoryId;
  final Set<int> tagIds;

  bool keepsSourceAccount(int id) => sourceAccountId == id;

  bool keepsDestinationAccount(int? id) =>
      id != null && destinationAccountId == id;

  bool keepsCategory(int id) => categoryId == id;
}

/// Side effect free field validation shared by transactions and templates.
///
/// The rules only look at already loaded rows, so the single write, the batch
/// writer and the template repository can reuse exactly the same decisions
/// without creating fake records or touching the ledger.
abstract final class TransactionFieldRules {
  /// Message when a reviewed currency no longer matches the account read now.
  ///
  /// The message never rewrites the amount: the user has to review the amount
  /// under the current currency before it is stored.
  static String? currencyReviewError({
    required CurrencyReview? reviewed,
    required Currency current,
    String field = 'amount',
  }) {
    if (reviewed == null || reviewed.matches(current)) {
      return null;
    }
    return field == 'destinationAmount'
        ? '转入账户币种已变化，请重新核对实收金额'
        : '账户币种已变化，请重新核对金额';
  }

  /// Storage limits of one write, separate from the input shape.
  ///
  /// The batch list checks structure before a row exists; the storage bound is
  /// reported by the write preflight so a value that is merely too large still
  /// comes back as a located issue instead of a list level rejection.
  static Map<String, String> validateStorageBounds({
    required int amountMinor,
    required int? destinationAmountMinor,
  }) {
    final errors = <String, String>{};
    if (amountMinor.abs() > kMaxMinorAmount) {
      errors['amount'] = '金额超出可保存范围';
    }
    if (destinationAmountMinor != null &&
        destinationAmountMinor.abs() > kMaxMinorAmount) {
      errors['destinationAmount'] = '金额超出可保存范围';
    }
    return errors;
  }

  /// Rules that only need the pending input, not the loaded rows.
  ///
  /// The batch list renders these before references are resolved, and the
  /// single write reuses them, so both paths report exactly the same messages.
  static Map<String, String> validateShape({
    required TransactionKind kind,
    required int amountMinor,
    required int? destinationAmountMinor,
    required int? requestedSourceAccountId,
    required int? requestedDestinationAccountId,
    required bool isOpeningBalance,
    int? requestedCategoryId,
  }) {
    final errors = <String, String>{};

    if (isOpeningBalance && kind != TransactionKind.adjustment) {
      errors['isOpeningBalance'] = '只有余额调整可以标记为起始余额';
    }

    switch (kind) {
      case TransactionKind.income:
      case TransactionKind.expense:
      case TransactionKind.transfer:
        if (amountMinor <= 0) {
          errors['amount'] = '金额必须大于零';
        }
        if (requestedDestinationAccountId != null &&
            kind != TransactionKind.transfer) {
          errors['destinationAccountId'] = '只有转账需要转入账户';
        }
        if (isOpeningBalance) {
          errors['isOpeningBalance'] = '只有余额调整可以标记为起始余额';
        }
      case TransactionKind.adjustment:
        if (requestedDestinationAccountId != null) {
          errors['destinationAccountId'] = '只有转账需要转入账户';
        }
        if (requestedCategoryId != null) {
          errors['categoryId'] = '余额调整不选择分类';
        }
    }

    if (kind == TransactionKind.transfer) {
      if (requestedSourceAccountId != null &&
          requestedDestinationAccountId == requestedSourceAccountId) {
        errors['destinationAccountId'] = '转出与转入账户不能相同';
      }
    } else if (destinationAmountMinor != null) {
      errors['destinationAmount'] = '只有转账需要实收金额';
    }

    return errors;
  }

  static Map<String, String> validate({
    required TransactionKind kind,
    required int amountMinor,
    required int? destinationAmountMinor,
    required int? requestedDestinationAccountId,
    required bool isOpeningBalance,
    required Account source,
    required Account? destination,
    required Category? category,
    required Category? categoryParent,
    required ReferenceRetention saved,
  }) {
    final errors =
        validateShape(
          kind: kind,
          amountMinor: amountMinor,
          destinationAmountMinor: destinationAmountMinor,
          requestedSourceAccountId: source.id,
          requestedDestinationAccountId: requestedDestinationAccountId,
          isOpeningBalance: isOpeningBalance,
          requestedCategoryId: category?.id,
        )..addAll(
          validateStorageBounds(
            amountMinor: amountMinor,
            destinationAmountMinor: destinationAmountMinor,
          ),
        );

    if (!saved.keepsSourceAccount(source.id) && source.effectivelyHidden) {
      errors['sourceAccountId'] = '该账户已隐藏，不能用于新记账';
    }

    if (kind.requiresCategory) {
      if (category == null) {
        errors['categoryId'] = '请选择分类';
      } else {
        if (category.kind != kind) {
          errors['categoryId'] = '分类与交易类型不一致';
        }
        if (category.parentId != null &&
            (categoryParent == null ||
                categoryParent.kind != kind ||
                categoryParent.id != category.parentId)) {
          errors['categoryId'] = '分类层级无效';
        }
        if (!saved.keepsCategory(category.id) && category.effectivelyHidden) {
          errors['categoryId'] = '该分类已隐藏，不能用于新记账';
        }
      }
    }

    if (kind == TransactionKind.transfer) {
      if (destination == null) {
        errors['destinationAccountId'] = '请选择转入账户';
      } else {
        if (!saved.keepsDestinationAccount(destination.id) &&
            destination.effectivelyHidden) {
          errors['destinationAccountId'] = '该账户已隐藏，不能用于新记账';
        }
        if (destination.currency.code == source.currency.code) {
          if (destinationAmountMinor != null &&
              destinationAmountMinor != amountMinor) {
            errors['destinationAmount'] = '同币种转账两侧金额必须相等';
          }
        } else if (destinationAmountMinor == null ||
            destinationAmountMinor <= 0) {
          errors['destinationAmount'] = '请填写实收金额';
        }
      }
    }

    return errors;
  }
}
