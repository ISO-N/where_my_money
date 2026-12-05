import '../../domain/models/account.dart';
import '../../domain/models/account_type.dart';
import '../../domain/models/category.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/ledger_time.dart';
import '../../domain/models/transaction_kind.dart';
import '../database/app_database.dart';

/// Rebuilds the recorded wall clock from the stored instant and offset.
///
/// This deliberately does not consult the device time zone: history keeps the
/// date and time it was saved with, even after the device zone changes.
LedgerTime ledgerTimeFromValues({
  required int occurredAtMs,
  required String timezoneId,
  required int utcOffsetMinutes,
}) {
  return LedgerTime(
    occurredAtMs: occurredAtMs,
    timezoneId: timezoneId,
    utcOffsetMinutes: utcOffsetMinutes,
    localWall: DateTime.fromMillisecondsSinceEpoch(
      occurredAtMs + utcOffsetMinutes * Duration.millisecondsPerMinute,
      isUtc: true,
    ),
  );
}

Account accountFromRow({
  required AccountRow row,
  required AccountGroupRow? group,
  required Currency currency,
  required BigInt balance,
}) {
  return Account(
    id: row.id,
    groupId: row.groupId,
    groupName: group?.name,
    type: AccountType.fromCode(row.typeCode) ?? AccountType.cash,
    currency: currency,
    name: row.name,
    sortOrder: row.sortOrder,
    hidden: row.hidden,
    builtinIconKey: row.builtinIconKey,
    customIconId: row.customIconId,
    creditLimitMinor: row.creditLimitMinor,
    statementDay: row.statementDay,
    ledgerRevision: row.ledgerRevision,
    balanceMinor: balance,
    groupHidden: group?.hidden ?? false,
  );
}

AccountGroup accountGroupFromRow(AccountGroupRow row) {
  return AccountGroup(
    id: row.id,
    name: row.name,
    sortOrder: row.sortOrder,
    hidden: row.hidden,
    builtinIconKey: row.builtinIconKey,
    customIconId: row.customIconId,
  );
}

Category categoryFromRow(CategoryRow row, {required bool parentHidden}) {
  return Category(
    id: row.id,
    parentId: row.parentId,
    kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
    name: row.name,
    nameKey: row.nameKey,
    colorRgb: row.colorRgb,
    sortOrder: row.sortOrder,
    hidden: row.hidden,
    builtinIconKey: row.builtinIconKey,
    customIconId: row.customIconId,
    parentHidden: parentHidden,
  );
}
