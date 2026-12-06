/// The nine supported funding account types.
///
/// The declaration order is the initial display order and matches the order
/// initialized in the database.
enum AccountType {
  cash('cash', '现金', false, 'wallet'),
  checking('checking', '活期账户', false, 'bank'),
  creditCard('credit_card', '信用卡', true, 'credit_card'),
  virtual('virtual', '虚拟账户', false, 'virtual'),
  debt('debt', '债务', true, 'debt'),
  receivable('receivable', '应收款', false, 'receivable'),
  investment('investment', '投资', false, 'investment'),
  savings('savings', '储蓄账户', false, 'savings'),
  certificateOfDeposit('certificate_of_deposit', '存单', false, 'deposit');

  const AccountType(this.code, this.label, this.isLiability, this.iconKey);

  final String code;
  final String label;
  final bool isLiability;
  final String iconKey;

  bool get isCreditCard => this == AccountType.creditCard;

  static AccountType? fromCode(String code) {
    for (final type in AccountType.values) {
      if (type.code == code) {
        return type;
      }
    }
    return null;
  }
}
