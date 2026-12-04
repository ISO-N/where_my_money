import '../models/account.dart';
import '../models/category.dart';
import '../models/transaction_kind.dart';
import '../models/transaction_record.dart';
import '../money/money.dart';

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
abstract final class TransactionRules {
  static Map<String, String> validate(TransactionValidationContext context) {
    final errors = <String, String>{};
    final input = context.input;
    final source = context.source;
    final existing = context.existing;

    final sourceIsNewReference = existing?.sourceAccountId != source.id;
    if (sourceIsNewReference && source.effectivelyHidden) {
      errors['sourceAccountId'] = '该账户已隐藏，不能用于新记账';
    }

    if (input.amountMinor.abs() > kMaxMinorAmount) {
      errors['amount'] = '金额超出可保存范围';
    }
    final destinationAmount = input.destinationAmountMinor;
    if (destinationAmount != null &&
        destinationAmount.abs() > kMaxMinorAmount) {
      errors['destinationAmount'] = '金额超出可保存范围';
    }

    if (input.isOpeningBalance && input.kind != TransactionKind.adjustment) {
      errors['isOpeningBalance'] = '只有余额调整可以标记为起始余额';
    }

    switch (input.kind) {
      case TransactionKind.income:
      case TransactionKind.expense:
      case TransactionKind.transfer:
        if (input.amountMinor <= 0) {
          errors['amount'] = '金额必须大于零';
        }
        if (input.destinationAccountId != null &&
            input.kind != TransactionKind.transfer) {
          errors['destinationAccountId'] = '只有转账需要转入账户';
        }
        if (input.isOpeningBalance) {
          errors['isOpeningBalance'] = '只有余额调整可以标记为起始余额';
        }
      case TransactionKind.adjustment:
        if (input.destinationAccountId != null) {
          errors['destinationAccountId'] = '只有转账需要转入账户';
        }
        if (context.category != null) {
          errors['categoryId'] = '余额调整不选择分类';
        }
    }

    if (input.kind.requiresCategory) {
      final category = context.category;
      if (category == null) {
        errors['categoryId'] = '请选择分类';
      } else {
        if (category.kind != input.kind) {
          errors['categoryId'] = '分类与交易类型不一致';
        }
        if (category.parentId != null &&
            (context.categoryParent == null ||
                context.categoryParent!.kind != input.kind ||
                context.categoryParent!.id != category.parentId)) {
          errors['categoryId'] = '分类层级无效';
        }
        final categoryIsNewReference = existing?.categoryId != category.id;
        if (categoryIsNewReference && category.effectivelyHidden) {
          errors['categoryId'] = '该分类已隐藏，不能用于新记账';
        }
      }
    }

    if (input.kind == TransactionKind.transfer) {
      final destination = context.destination;
      if (destination == null) {
        errors['destinationAccountId'] = '请选择转入账户';
      } else {
        if (destination.id == source.id) {
          errors['destinationAccountId'] = '转出与转入账户不能相同';
        }
        final destinationIsNewReference =
            existing?.destinationAccountId != destination.id;
        if (destinationIsNewReference && destination.effectivelyHidden) {
          errors['destinationAccountId'] = '该账户已隐藏，不能用于新记账';
        }
        if (destination.currency.code == source.currency.code) {
          if (destinationAmount != null &&
              destinationAmount != input.amountMinor) {
            errors['destinationAmount'] = '同币种转账两侧金额必须相等';
          }
        } else if (destinationAmount == null || destinationAmount <= 0) {
          errors['destinationAmount'] = '请填写实收金额';
        }
      }
    }

    return errors;
  }
}
