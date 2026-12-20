import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../shared/appearance_catalog.dart';
import '../../shared/formatting.dart';

const transactionLabels = {
  TransactionKind.opening: '期初',
  TransactionKind.income: '收入',
  TransactionKind.expense: '支出',
  TransactionKind.transfer: '转账',
};
String localTimestamp(
  int ms,
  String zone, {
  String dateFormat = 'yyyy-MM-dd',
}) => formatLocalDateTime(
  ms,
  zone,
  dateFormat: dateFormat,
  includeMilliseconds: true,
);

String bigMoney(BigInt value, {bool grouping = true}) =>
    formatMinor(value, grouping: grouping);

String transactionMoney(
  LogicalTransaction t, {
  bool hide = false,
  bool reveal = false,
  bool grouping = true,
}) {
  final d = t.details;
  String amount(String currency, int value) =>
      '$currency ${visibleMinor(BigInt.from(value), hidden: !reveal && (hide || d.hideAmount), grouping: grouping)}';
  return d.kind == TransactionKind.transfer
      ? '${amount(d.currencyCode, d.amountMinor)} → ${amount(d.counterCurrencyCode!, d.counterAmountMinor!)}'
      : amount(d.currencyCode, d.amountMinor);
}

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.timezone,
    required this.hideAmounts,
    this.posting,
    this.dateFormat = 'yyyy-MM-dd',
    this.useGrouping = true,
    this.revealAmounts = false,
    this.category,
    this.account,
    this.selectionMode = false,
    this.selected = false,
    this.selectable = true,
    this.attachmentCount = 0,
    this.onSelectionChanged,
  });
  final LogicalTransaction transaction;
  final String timezone;
  final bool hideAmounts;
  final AccountPosting? posting;
  final String dateFormat;
  final bool useGrouping;
  final bool revealAmounts;
  final Category? category;
  final Account? account;
  final bool selectionMode;
  final bool selected;
  final bool selectable;
  final int attachmentCount;
  final ValueChanged<bool>? onSelectionChanged;
  @override
  Widget build(BuildContext context) {
    final kind = transaction.details.kind;
    final fallbackIconKey = switch (kind) {
      TransactionKind.income => 'work',
      TransactionKind.expense => 'other',
      TransactionKind.transfer => 'transfer',
      TransactionKind.opening => account?.details.iconKey ?? 'wallet',
    };
    final fallbackColor = switch (kind) {
      TransactionKind.income => 0xFF4CAF50,
      TransactionKind.expense => 0xFF757575,
      TransactionKind.transfer => 0xFF3949AB,
      TransactionKind.opening =>
        account?.details.colorArgb ?? defaultAppearanceColorArgb,
    };
    final iconKey = category?.details.iconKey ?? fallbackIconKey;
    final colorArgb = category?.details.colorArgb ?? fallbackColor;
    final direction = posting == null
        ? transactionLabels[transaction.details.kind]!
        : switch (posting!.direction) {
            PostingDirection.transferOut => '转出',
            PostingDirection.transferIn => '转入',
            _ => transactionLabels[transaction.details.kind]!,
          };
    final amount = posting == null
        ? transactionMoney(
            transaction,
            hide: hideAmounts,
            reveal: revealAmounts,
            grouping: useGrouping,
          )
        : '${posting!.currencyCode} ${visibleMinor(BigInt.from(posting!.deltaMinor), hidden: !revealAmounts && (hideAmounts || transaction.details.hideAmount), grouping: useGrouping)}';
    final subtitle =
        localTimestamp(
          transaction.details.occurredAt,
          timezone,
          dateFormat: dateFormat,
        ) +
        (posting != null && transaction.details.kind == TransactionKind.transfer
            ? '\n${transactionMoney(transaction, hide: hideAmounts, reveal: revealAmounts, grouping: useGrouping)}'
            : '') +
        (transaction.details.note.isEmpty
            ? ''
            : String.fromCharCode(10) + transaction.details.note) +
        (selectionMode && !selectable ? '\n期初记录不参与批量整理' : '');
    return Card(
      child: ListTile(
        key: Key('transaction-${transaction.id}'),
        selected: selectionMode && selected,
        leading: AppearanceIconBadge(
          key: Key('transaction-badge-${transaction.id}'),
          iconKey: iconKey,
          colorArgb: colorArgb,
        ),
        title: Row(
          children: [
            Expanded(child: Text('$direction · $amount')),
            if (attachmentCount > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Badge(
                  key: Key('transaction-attachment-badge-${transaction.id}'),
                  label: Text('$attachmentCount'),
                  child: const Icon(Icons.attach_file, size: 16),
                ),
              ),
          ],
        ),
        subtitle: Text(subtitle),
        trailing: selectionMode
            ? selectable
                  ? Checkbox(
                      key: Key('transaction-checkbox-${transaction.id}'),
                      value: selected,
                      onChanged: onSelectionChanged == null
                          ? null
                          : (value) => onSelectionChanged!(value ?? false),
                    )
                  : const Icon(Icons.lock_outline, size: 18)
            : const Icon(Icons.chevron_right),
        onTap: selectionMode
            ? selectable
                  ? () => onSelectionChanged?.call(!selected)
                  : null
            : () => context.push('/transactions/${transaction.id}'),
      ),
    );
  }
}
