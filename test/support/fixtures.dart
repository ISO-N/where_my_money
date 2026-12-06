import 'package:where_my_money/domain/models/account.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/category.dart';
import 'package:where_my_money/domain/models/currency.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';

const Currency cny = Currency(
  code: 'CNY',
  minorDigits: 2,
  name: '人民币',
  symbol: '¥',
);
const Currency usd = Currency(
  code: 'USD',
  minorDigits: 2,
  name: '美元',
  symbol: r'$',
);
const Currency jpy = Currency(
  code: 'JPY',
  minorDigits: 0,
  name: '日元',
  symbol: '¥',
);
const Currency kwd = Currency(
  code: 'KWD',
  minorDigits: 3,
  name: '科威特第纳尔',
  symbol: 'KD',
);

LedgerTime testTime({
  int occurredAtMs = 1790000000000,
  String timezoneId = 'Asia/Shanghai',
  int utcOffsetMinutes = 480,
  DateTime? localWall,
}) {
  return LedgerTime(
    occurredAtMs: occurredAtMs,
    timezoneId: timezoneId,
    utcOffsetMinutes: utcOffsetMinutes,
    localWall:
        localWall ??
        DateTime.fromMillisecondsSinceEpoch(
          occurredAtMs + utcOffsetMinutes * Duration.millisecondsPerMinute,
          isUtc: true,
        ),
  );
}

Account testAccount({
  int id = 1,
  int? groupId,
  String? groupName,
  AccountType type = AccountType.cash,
  Currency currency = cny,
  String name = '现金',
  int sortOrder = 0,
  bool hidden = false,
  int ledgerRevision = 0,
  BigInt? balance,
  bool groupHidden = false,
  int? creditLimitMinor,
  int? statementDay,
}) {
  return Account(
    id: id,
    groupId: groupId,
    groupName: groupName,
    type: type,
    currency: currency,
    name: name,
    sortOrder: sortOrder,
    hidden: hidden,
    builtinIconKey: null,
    creditLimitMinor: creditLimitMinor,
    statementDay: statementDay,
    ledgerRevision: ledgerRevision,
    balanceMinor: balance ?? BigInt.zero,
    groupHidden: groupHidden,
  );
}

Category testCategory({
  int id = 1,
  int? parentId,
  TransactionKind kind = TransactionKind.expense,
  String name = '分类',
  int colorRgb = 0xFF6B22,
  int sortOrder = 0,
  bool hidden = false,
  bool parentHidden = false,
}) {
  return Category(
    id: id,
    parentId: parentId,
    kind: kind,
    name: name,
    nameKey: name,
    colorRgb: colorRgb,
    sortOrder: sortOrder,
    hidden: hidden,
    builtinIconKey: null,
    parentHidden: parentHidden,
  );
}

TransactionInput testInput({
  TransactionKind kind = TransactionKind.expense,
  int sourceAccountId = 1,
  int? destinationAccountId,
  int amountMinor = 1000,
  int? destinationAmountMinor,
  int? categoryId = 1,
  LedgerTime? occurredAt,
  String note = '',
  bool isOpeningBalance = false,
  Set<int> tagIds = const <int>{},
}) {
  return TransactionInput(
    kind: kind,
    sourceAccountId: sourceAccountId,
    destinationAccountId: destinationAccountId,
    amountMinor: amountMinor,
    destinationAmountMinor: destinationAmountMinor,
    categoryId: categoryId,
    occurredAt: occurredAt ?? testTime(),
    note: note,
    isOpeningBalance: isOpeningBalance,
    tagIds: tagIds,
  );
}
