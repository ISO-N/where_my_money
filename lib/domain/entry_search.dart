import 'journal.dart';
import 'presets.dart';
import 'receipt.dart';

/// Amount filter semantics for search results.
enum EntryAmountTarget {
  matchedLines('匹配明细原币绝对值'),
  entryTotal('整单原币绝对值');

  const EntryAmountTarget(this.label);
  final String label;
}

/// Immutable filter input. Whitespace and case are normalized at match time.
class EntrySearchQuery {
  const EntrySearchQuery({
    this.text = '',
    this.from,
    this.to,
    this.bookId,
    this.accountId,
    this.categoryId,
    this.type,
    this.currency,
    this.amountTarget = EntryAmountTarget.matchedLines,
    this.minAmount = '',
    this.maxAmount = '',
  });

  final String text;
  final DateTime? from;
  final DateTime? to;
  final String? bookId;
  final String? accountId;
  final String? categoryId;
  final CategoryType? type;
  final String? currency;
  final EntryAmountTarget amountTarget;
  final String minAmount;
  final String maxAmount;

  bool get hasAmountRange =>
      minAmount.trim().isNotEmpty || maxAmount.trim().isNotEmpty;

  bool get hasFilters =>
      from != null ||
      to != null ||
      bookId != null ||
      accountId != null ||
      categoryId != null ||
      type != null ||
      currency != null ||
      hasAmountRange;

  bool get isEmpty => text.trim().isEmpty && !hasFilters;

  int get filterCount => [
    from != null || to != null,
    bookId != null,
    accountId != null,
    categoryId != null,
    type != null,
    currency != null,
    hasAmountRange,
  ].where((active) => active).length;

  static const Object _keep = Object();

  EntrySearchQuery copyWith({
    String? text,
    Object? from = _keep,
    Object? to = _keep,
    Object? bookId = _keep,
    Object? accountId = _keep,
    Object? categoryId = _keep,
    Object? type = _keep,
    Object? currency = _keep,
    EntryAmountTarget? amountTarget,
    String? minAmount,
    String? maxAmount,
  }) => EntrySearchQuery(
    text: text ?? this.text,
    from: identical(from, _keep) ? this.from : from as DateTime?,
    to: identical(to, _keep) ? this.to : to as DateTime?,
    bookId: identical(bookId, _keep) ? this.bookId : bookId as String?,
    accountId: identical(accountId, _keep)
        ? this.accountId
        : accountId as String?,
    categoryId: identical(categoryId, _keep)
        ? this.categoryId
        : categoryId as String?,
    type: identical(type, _keep) ? this.type : type as CategoryType?,
    currency: identical(currency, _keep) ? this.currency : currency as String?,
    amountTarget: amountTarget ?? this.amountTarget,
    minAmount: minAmount ?? this.minAmount,
    maxAmount: maxAmount ?? this.maxAmount,
  );
}

class EntrySearchValidation {
  const EntrySearchValidation({this.amountError, this.dateError});
  final String? amountError, dateError;
  bool get valid => amountError == null && dateError == null;
  String? get firstError => amountError ?? dateError;
}

EntrySearchValidation validateEntrySearchQuery(EntrySearchQuery query) {
  final from = query.from == null ? null : _day(query.from!);
  final to = query.to == null ? null : _day(query.to!);
  final dateError = from != null && to != null && from.isAfter(to)
      ? '开始日期不能晚于结束日期'
      : null;
  String? amountError;
  final code = query.currency;
  if (query.hasAmountRange && code == null) {
    amountError = '填写金额范围前请先选择币种，避免跨币种误比较';
  } else if (code != null && !currencies.containsKey(code)) {
    amountError = '请选择有效的币种';
  } else if (query.hasAmountRange && code != null) {
    final minText = query.minAmount.trim();
    final maxText = query.maxAmount.trim();
    final min = minText.isEmpty ? null : parseAmount(minText, code);
    final max = maxText.isEmpty ? null : parseAmount(maxText, code);
    if (minText.isNotEmpty && min == null) {
      amountError = '最低金额格式无效，请按 $code 精度填写非负金额';
    } else if (maxText.isNotEmpty && max == null) {
      amountError = '最高金额格式无效，请按 $code 精度填写非负金额';
    } else if (min != null && max != null && min > max) {
      amountError = '最低金额不能大于最高金额';
    }
  }
  return EntrySearchValidation(amountError: amountError, dateError: dateError);
}

/// One receipt result with the lines that satisfied all line-level filters.
class EntrySearchHit {
  EntrySearchHit({
    required this.entry,
    required List<PricedItem> lines,
    required this.titleOrNoteMatch,
    required this.amountBasis,
    Map<String, Category> categoryById = const {},
  }) : lines = List.unmodifiable(lines),
       categoryById = Map.unmodifiable(categoryById),
       matchedAmount =
           (entry.isRefund ? -1 : 1) *
           lines.fold<int>(0, (sum, line) => sum + line.amount),
       matchedAbsoluteAmount = lines.fold<int>(
         0,
         (sum, line) => sum + line.amount.abs(),
       );

  final Entry entry;
  final List<PricedItem> lines;
  final bool titleOrNoteMatch;
  final EntryAmountTarget amountBasis;
  final int matchedAmount;
  final int matchedAbsoluteAmount;
  final Map<String, Category> categoryById;

  bool get allLinesMatch => lines.length == entry.items.length;
  int get signedEntryTotal => entry.isRefund ? -entry.total : entry.total;
  bool get arrives => entry.type == CategoryType.income || entry.isRefund;
  int signedLineAmount(PricedItem line) =>
      (entry.isRefund ? -1 : 1) * line.amount;
  Category resolvedCategory(PricedItem line) =>
      categoryById[line.item.category.id] ?? line.item.category;
}

/// Resolve every receipt line against the current catalogue while keeping the
/// stored item order and original-currency allocated amounts.
List<PricedItem> resolveEntrySearchLines(
  Entry entry,
  Iterable<Category> categories,
) {
  final list = categories.toList(growable: false);
  if (list.isEmpty) return entry.totals.lines;
  final byId = {for (final category in list) category.id: category};
  return List.unmodifiable([
    for (final line in entry.totals.lines)
      (
        item: Item(
          line.item.name,
          line.item.price,
          line.item.quantity,
          line.item.ledger,
          byId[line.item.category.id] ?? line.item.category,
          fixedDiscount: line.item.fixedDiscount,
          id: line.item.id,
          originalItemId: line.item.originalItemId,
          returnedQuantity: line.item.returnedQuantity,
        ),
        amount: line.amount,
      ),
  ]);
}

/// Pure, offline search over an immutable journal snapshot.
class EntrySearch {
  const EntrySearch._();

  static List<EntrySearchHit> run(Journal data, EntrySearchQuery query) {
    final validation = validateEntrySearchQuery(query);
    if (!validation.valid) {
      throw FormatException(validation.firstError ?? '筛选条件无效');
    }
    final terms = query.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
    final categories = data.entryCategories;
    final categoryById = {
      for (final category in categories) category.id: category,
    };
    final from = query.from == null ? null : _day(query.from!);
    final to = query.to == null ? null : _day(query.to!);
    final code = query.currency;
    final min = query.minAmount.trim().isEmpty || code == null
        ? null
        : parseAmount(query.minAmount.trim(), code);
    final max = query.maxAmount.trim().isEmpty || code == null
        ? null
        : parseAmount(query.maxAmount.trim(), code);
    final hits = <EntrySearchHit>[];

    for (final entry in data.entries) {
      if (query.type != null && entry.type != query.type) continue;
      if (code != null && entry.code != code) continue;
      if (query.accountId != null &&
          !entry.movements.any((move) => move.accountId == query.accountId)) {
        continue;
      }
      final date = _day(entry.localTime);
      if (from != null && date.isBefore(from)) continue;
      if (to != null && date.isAfter(to)) continue;

      final titleNote = [
        entry.title,
        entry.note,
      ].map(_fold).where((value) => value.isNotEmpty).toList(growable: false);
      final titleOrNoteMatch =
          terms.isNotEmpty &&
          terms.any((term) => titleNote.any((value) => value.contains(term)));

      final selected = <PricedItem>[];
      final allocated = resolveEntrySearchLines(entry, categories);
      final selectedIndexes = <int>[];
      final lineTexts = <List<String>>[];
      for (final (index, line) in allocated.indexed) {
        final item = line.item;
        final category = item.category;
        if (query.bookId != null && item.ledger.id != query.bookId) {
          continue;
        }
        if (query.categoryId != null && category.id != query.categoryId) {
          continue;
        }
        final lineText = [
          item.name,
          item.ledger.label,
          category.parent,
          category.label,
        ].map(_fold).where((value) => value.isNotEmpty).toList(growable: false);
        lineTexts.add(lineText);
        selectedIndexes.add(index);
      }

      if (terms.isNotEmpty) {
        final keepIndexes = <int>[];
        final keepTexts = <List<String>>[];
        for (final (position, lineText) in lineTexts.indexed) {
          final matched = terms.every((term) {
            if (titleNote.any((value) => value.contains(term))) return true;
            return lineText.any((value) => value.contains(term));
          });
          if (!matched) continue;
          keepIndexes.add(selectedIndexes[position]);
          keepTexts.add(lineText);
        }
        selectedIndexes
          ..clear()
          ..addAll(keepIndexes);
        lineTexts
          ..clear()
          ..addAll(keepTexts);
      }
      for (final index in selectedIndexes) {
        selected.add(allocated[index]);
      }

      if (selected.isEmpty) continue;
      final matchedAbsolute = selected.fold<int>(
        0,
        (sum, line) => sum + line.amount.abs(),
      );
      final filterAmount = query.amountTarget == EntryAmountTarget.matchedLines
          ? matchedAbsolute
          : entry.total.abs();
      if (min != null && filterAmount < min) continue;
      if (max != null && filterAmount > max) continue;
      hits.add(
        EntrySearchHit(
          entry: entry,
          lines: selected,
          titleOrNoteMatch: titleOrNoteMatch,
          amountBasis: query.amountTarget,
          categoryById: categoryById,
        ),
      );
    }

    hits.sort((a, b) {
      final time = b.entry.time.compareTo(a.entry.time);
      return time == 0 ? b.entry.id.compareTo(a.entry.id) : time;
    });
    return List.unmodifiable(hits);
  }

  static String _fold(String value) => value.trim().toLowerCase();
}

DateTime _day(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);
