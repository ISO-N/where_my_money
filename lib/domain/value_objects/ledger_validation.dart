import '../../core/errors/app_failure.dart';
import '../../core/money/money_parser.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/account.dart';
import '../entities/category.dart';
import 'currency.dart';
import 'revision.dart';

const maxInt64 = 9223372036854775807;
final _maxInt64Big = BigInt.from(maxInt64);
final _minInt64Big = -_maxInt64Big - BigInt.one;

int checkedBalance(BigInt value) {
  if (value < _minInt64Big || value > _maxInt64Big) {
    throw const BalanceOverflow('Balance exceeds signed int64.');
  }
  return value.toInt();
}

void validateAmount(int value) {
  if (BigInt.from(value).abs() > BigInt.from(MoneyParser.maxAmountMinor)) {
    throw const AmountOverflow(
      'Amount exceeds the single-amount limit.',
      field: 'amount',
    );
  }
}

void validateAppearance({
  required String name,
  required String iconKey,
  required int colorArgb,
  required String note,
}) {
  validateName(name);
  if (iconKey.isEmpty ||
      iconKey.runes.length > 128 ||
      iconKey.contains(String.fromCharCode(0))) {
    throw const ValidationFailure('Invalid icon key.', field: 'icon');
  }
  if (colorArgb < 0 || colorArgb > 4294967295) {
    throw const ValidationFailure('Invalid ARGB color.', field: 'color');
  }
  if (note.runes.length > 1000 || note.contains(String.fromCharCode(0))) {
    throw const ValidationFailure(
      'Note exceeds 1000 characters or contains NUL.',
      field: 'note',
    );
  }
}

void validateAccountDetails(AccountDetails value, {String kind = 'leaf'}) {
  if (kind != 'leaf' && kind != 'group') {
    throw const ValidationFailure('Unknown account kind.', field: 'kind');
  }
  validateAppearance(
    name: value.name,
    iconKey: value.iconKey,
    colorArgb: value.colorArgb,
    note: value.note,
  );
  if (kind == 'group') {
    if (value.currencyCode.isNotEmpty) {
      throw const ValidationFailure(
        '组合账户不保存自身币种，币种由各子账户独立设置。',
        field: 'currencyCode',
      );
    }
  } else {
    if (value.currencyCode.isEmpty) {
      throw const ValidationFailure(
        '叶子账户（独立账户或组合子账户）必须设置币种。',
        field: 'currencyCode',
      );
    }
    Currency(value.currencyCode);
  }
  if (value.accountType != AccountType.creditCard) {
    if (value.statementDay != null || value.creditLimitMinor != null) {
      throw const ValidationFailure(
        '只有信用卡叶子账户可以设置账单日或信用额度。',
        field: 'creditCard',
      );
    }
    return;
  }
  if (kind == 'group') {
    if (value.statementDay != null || value.creditLimitMinor != null) {
      throw const ValidationFailure(
        '组合账户不保存自身信用卡账单日或额度，请在信用卡子账户分别设置。',
        field: 'creditCard',
      );
    }
    return;
  }
  final statementDay = value.statementDay;
  if (statementDay != null && (statementDay < 1 || statementDay > 31)) {
    throw const ValidationFailure(
      '账单日必须为 1～31；29～31 日在短月按当月最后一天处理。',
      field: 'statementDay',
    );
  }
  final creditLimit = value.creditLimitMinor;
  if (creditLimit != null) {
    final valueBig = BigInt.from(creditLimit);
    if (valueBig.isNegative ||
        valueBig > BigInt.from(MoneyParser.maxAmountMinor)) {
      throw const ValidationFailure(
        '信用额度必须为非负整数且不超过单笔金额上限。',
        field: 'creditLimitMinor',
      );
    }
  }
}

void validateCategoryDetails(CategoryDetails value) => validateAppearance(
  name: value.name,
  iconKey: value.iconKey,
  colorArgb: value.colorArgb,
  note: value.note,
);

void requireRevision(RowMetadata row, Revision expected) {
  if (row.isDeleted || row.revision != expected.value) {
    throw const RevisionConflict('The row has changed or was deleted.');
  }
}
