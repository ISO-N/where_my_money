import 'journal.dart';
import 'presets.dart';
import 'receipt.dart';

class RefundedItem {
  const RefundedItem(this.item, this.paid, this.quantity, this.amount);

  final Item item;
  final int paid;
  final int quantity;
  final int amount;
  int get remainingQuantity => item.quantity - quantity;
  int get remainingAmount => (paid - amount).clamp(0, paid);

  // Round cumulative quantities, so splitting a return cannot invent a cent.
  int suggestedAmount(int returned) {
    if (returned <= 0 || returned > remainingQuantity) return 0;
    if (returned == remainingQuantity) return remainingAmount;
    final divisor = BigInt.from(item.quantity);
    int through(int count) =>
        ((BigInt.from(paid) * BigInt.from(count) + divisor ~/ BigInt.two) ~/
                divisor)
            .toInt();
    return (through(quantity + returned) - through(quantity)).clamp(
      0,
      remainingAmount,
    );
  }
}

class RefundSummary {
  RefundSummary(this.original, Iterable<Entry> entries, {String? excluding}) {
    refunds = List.unmodifiable(
      entries.where((e) => e.refundOf == original.id && e.id != excluding),
    );
    final quantities = <String, int>{};
    final amounts = <String, int>{};
    for (final refund in refunds) {
      for (final item in refund.items) {
        final id = item.originalItemId!;
        quantities[id] = (quantities[id] ?? 0) + item.returnedQuantity!;
        amounts[id] = (amounts[id] ?? 0) + item.price;
      }
    }
    items = List.unmodifiable([
      for (final line in original.totals.lines)
        RefundedItem(
          line.item,
          line.amount,
          quantities[line.item.id] ?? 0,
          amounts[line.item.id] ?? 0,
        ),
    ]);
  }

  final Entry original;
  late final List<Entry> refunds;
  late final List<RefundedItem> items;
  int get amount => refunds.fold(0, (sum, refund) => sum + refund.total);
  int get net => original.total - amount;
  RefundedItem? item(String id) =>
      items.where((row) => row.item.id == id).firstOrNull;
}

extension JournalRefunds on Journal {
  Entry? entryById(String id) => entries.where((e) => e.id == id).firstOrNull;

  RefundSummary refundsFor(Entry original, {String? excluding}) =>
      RefundSummary(original, entries, excluding: excluding);

  bool hasRefunds(String id) => entries.any((e) => e.refundOf == id);

  void validateEntrySave(Entry entry) {
    entry.validate(accounts);
    final previous = entryById(entry.id);
    if (previous != null && previous.refundOf != entry.refundOf) {
      throw const FormatException('已保存交易的退款关联不能更改');
    }
    if (hasRefunds(entry.id) &&
        (previous == null || !_samePurchase(previous, entry))) {
      throw const FormatException('这张小票已有退款，原金额、数量、账户和归属需保留；请先处理关联退款');
    }
    if (!entry.isRefund) return;
    final original = entryById(entry.refundOf!);
    if (original == null ||
        original.isRefund ||
        original.type != CategoryType.expense) {
      throw const FormatException('原支出小票不存在或不可退款');
    }
    if (entry.code != original.code || entry.time.isBefore(original.time)) {
      throw const FormatException('退款币种须与原小票一致，到账时间不能早于消费');
    }
    final summary = refundsFor(original, excluding: entry.id);
    final used = <String>{};
    for (final item in entry.items) {
      final id = item.originalItemId!;
      final source = summary.item(id);
      if (!used.add(id) ||
          source == null ||
          source.item.name != item.name ||
          source.item.ledger != item.ledger ||
          source.item.category.id != item.category.id) {
        throw const FormatException('请选择原小票中的不同商品，并保留原账本和分类');
      }
      if (item.returnedQuantity! > source.remainingQuantity) {
        throw FormatException(
          '「${item.name}」退货数量超出剩余可退数量 ${units(source.remainingQuantity)}',
        );
      }
    }
  }

  void validateEntryDelete(Entry entry) {
    if (hasRefunds(entry.id)) {
      throw const FormatException('这张小票有关联退款，请先删除退款后再删除原小票');
    }
  }
}

bool _samePurchase(Entry before, Entry after) {
  if (before.type != after.type ||
      before.total != after.total ||
      before.code != after.code ||
      before.time != after.time ||
      before.offset != after.offset ||
      before.items.length != after.items.length ||
      before.movements.length != after.movements.length ||
      before.fx.length != after.fx.length) {
    return false;
  }
  for (final (i, a) in before.items.indexed) {
    final b = after.items[i];
    if ((
          a.id,
          a.name,
          a.price,
          a.quantity,
          a.ledger,
          a.category.id,
          a.fixedDiscount,
        ) !=
        (
          b.id,
          b.name,
          b.price,
          b.quantity,
          b.ledger,
          b.category.id,
          b.fixedDiscount,
        )) {
      return false;
    }
  }
  for (final (i, a) in before.movements.indexed) {
    final b = after.movements[i];
    if ((a.id, a.accountId, a.amount, a.settled) !=
        (b.id, b.accountId, b.amount, b.settled)) {
      return false;
    }
  }
  for (final row in before.fx.entries) {
    final a = row.value;
    final b = after.fx[row.key];
    if (b == null ||
        (a.from, a.to, a.day, a.rate, a.manual) !=
            (b.from, b.to, b.day, b.rate, b.manual)) {
      return false;
    }
  }
  return true;
}
