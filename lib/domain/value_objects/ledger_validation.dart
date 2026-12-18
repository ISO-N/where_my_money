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

void validateAccountDetails(AccountDetails value) {
  Currency(value.currencyCode);
  validateAppearance(
    name: value.name,
    iconKey: value.iconKey,
    colorArgb: value.colorArgb,
    note: value.note,
  );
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
