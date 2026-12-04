import '../models/account.dart';
import '../models/account_type.dart';
import '../money/money.dart';

/// Validation and display rules for account configuration.
abstract final class AccountRules {
  /// Field errors for a credit card configuration.
  ///
  /// Credit limit and statement day are only meaningful for credit cards.
  static Map<String, String> validateCreditCard({
    required AccountType type,
    required int? creditLimitMinor,
    required int? statementDay,
  }) {
    final errors = <String, String>{};
    if (!type.isCreditCard) {
      if (creditLimitMinor != null) {
        errors['creditLimit'] = '只有信用卡可以设置信用额度';
      }
      if (statementDay != null) {
        errors['statementDay'] = '只有信用卡可以设置账单日';
      }
      return errors;
    }
    if (creditLimitMinor != null) {
      if (creditLimitMinor < 0) {
        errors['creditLimit'] = '信用额度不能为负数';
      } else if (creditLimitMinor > kMaxMinorAmount) {
        errors['creditLimit'] = '信用额度超出可保存范围';
      }
    }
    if (statementDay != null && (statementDay < 1 || statementDay > 31)) {
      errors['statementDay'] = '账单日需在 1 至 31 之间';
    }
    return errors;
  }
}

/// Credit card display options stored in `app_settings`.
enum CreditCardDisplay {
  debt('debt', '显示欠款'),
  availableCredit('available_credit', '显示可用额度');

  const CreditCardDisplay(this.code, this.label);

  final String code;
  final String label;

  static CreditCardDisplay fromCode(String? code) {
    for (final value in CreditCardDisplay.values) {
      if (value.code == code) {
        return value;
      }
    }
    return CreditCardDisplay.debt;
  }
}

/// Formats the headline amount of an account row.
///
/// Credit cards show outstanding debt by default; when the available credit
/// display is selected and a limit is configured the available credit is
/// shown instead.
String accountHeadlineAmount(
  Account account,
  CreditCardDisplay display, {
  required String Function(BigInt minor) format,
}) {
  if (account.isCreditCard) {
    if (display == CreditCardDisplay.availableCredit) {
      final available = account.availableCreditMinor;
      if (available != null) {
        return format(available);
      }
    }
    return format(account.debtMinor);
  }
  return format(account.balanceMinor);
}
