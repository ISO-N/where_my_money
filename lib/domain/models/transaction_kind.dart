/// The four transaction kinds supported by one ledger.
enum TransactionKind {
  income('income', '收入'),
  expense('expense', '支出'),
  transfer('transfer', '转账'),
  adjustment('adjustment', '余额调整');

  const TransactionKind(this.code, this.label);

  final String code;
  final String label;

  bool get requiresCategory => this != TransactionKind.adjustment;

  bool get isTransfer => this == TransactionKind.transfer;

  static TransactionKind? fromCode(String code) {
    for (final kind in TransactionKind.values) {
      if (kind.code == code) {
        return kind;
      }
    }
    return null;
  }
}
