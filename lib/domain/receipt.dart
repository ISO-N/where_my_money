import 'presets.dart';

class Ledger {
  const Ledger(
    this.id,
    this.label, {
    this.hidden = false,
    this.position = 0,
    this.version = 1,
  });
  static const daily = Ledger('daily', '日常生活');
  static const trip = Ledger('trip', '旅行', position: 1);
  static const work = Ledger('work', '工作', position: 2);
  static const values = [daily, trip, work];
  final String id;
  final String label;
  final bool hidden;
  final int position;
  final int version;

  @override
  bool operator ==(Object other) => other is Ledger && id == other.id;
  @override
  int get hashCode => id.hashCode;
}

enum LineKind { product, addition, deduction, transfer }

extension EntryKinds on CategoryType {
  LineKind get primaryKind => switch (this) {
    CategoryType.expense => LineKind.product,
    CategoryType.income => LineKind.addition,
    CategoryType.transfer => LineKind.transfer,
  };
}

const _keep = Object();

class Category {
  const Category(
    this.parent,
    this.label,
    this.iconId, {
    this._id,
    this.groupId,
    this.position = 0,
    this.hidden = false,
    this.ledgerVisibility = const {},
    this.kind = LineKind.product,
    this.color = 0,
    this.parentIconId,
    this.presetKey,
  });

  const Category.seeded(
    this.parent,
    this.label,
    this.iconId, {
    required String this._id,
    this.groupId,
    this.position = 0,
    this.hidden = false,
    this.ledgerVisibility = const {},
    this.kind = LineKind.product,
    this.color = 0,
    this.parentIconId,
    this.presetKey,
  });

  final String? _id;
  final String? groupId;
  final String parent;
  final String label;
  final int iconId;
  final int? parentIconId;
  final LineKind kind;
  final int color;
  final String? presetKey;
  final int position;
  final bool hidden;
  final Map<String, Set<String>> ledgerVisibility;

  CategoryType get type => switch (kind) {
    LineKind.product => CategoryType.expense,
    LineKind.addition || LineKind.deduction => CategoryType.income,
    LineKind.transfer => CategoryType.transfer,
  };

  /// A stable identifier. Legacy local examples keep their history key.
  String get id => _id ?? presetKey ?? 'local/${kind.name}/$parent/$label';

  @override
  bool operator ==(Object other) => other is Category && other.id == id;

  @override
  int get hashCode => id.hashCode;

  Category withLedgerVisibility(Map<String, Set<String>> visibility) =>
      Category(
        parent,
        label,
        iconId,
        id: id,
        groupId: groupId,
        position: position,
        hidden: hidden,
        ledgerVisibility: visibility,
        kind: kind,
        color: color,
        parentIconId: parentIconId,
        presetKey: presetKey,
      );

  Category copyWith({
    String? parent,
    String? label,
    int? iconId,
    int? parentIconId,
    LineKind? kind,
    int? color,
    int? position,
    bool? hidden,
    Object? groupId = _keep,
    Map<String, Set<String>>? ledgerVisibility,
  }) => Category(
    parent ?? this.parent,
    label ?? this.label,
    iconId ?? this.iconId,
    id: id,
    groupId: identical(groupId, _keep) ? this.groupId : groupId as String?,
    position: position ?? this.position,
    hidden: hidden ?? this.hidden,
    ledgerVisibility: ledgerVisibility ?? this.ledgerVisibility,
    kind: kind ?? this.kind,
    color: color ?? this.color,
    parentIconId: parentIconId ?? this.parentIconId,
    presetKey: presetKey,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'parent': parent,
    'label': label,
    'kind': kind.name,
    'color': color,
    'icon': iconId,
    'group_id': groupId,
    'position': position,
    'hidden': hidden ? 1 : 0,
    'preset_key': presetKey,
  };

  // These examples are user-defined categories, alongside the system presets.
  static const dairy = Category('食品', '乳品', 30);
  static const bakery = Category('食品', '面包', 13);
  static const travel = Category('出行', '旅行用品', 390);
  static const stationery = Category('办公', '文具', 1000);
  static const home = Category('生活', '日用品', 210);
  static const supplies = Category('办公', '耗材', 2000);
  static const salary = Category('薪酬', '工资', 2010, kind: LineKind.addition);
  static const bonus = Category('薪酬', '奖金', 2020, kind: LineKind.addition);
  static const allowance = Category('薪酬', '补贴', 1, kind: LineKind.addition);
  static const tax = Category('代扣', '个税', 920, kind: LineKind.deduction);
  static const insurance = Category(
    '代扣',
    '社保公积金',
    960,
    kind: LineKind.deduction,
  );

  static const seededExamples = <Category>[
    dairy,
    bakery,
    travel,
    stationery,
    home,
    supplies,
    salary,
    bonus,
    allowance,
    Category('其他收入', '其他', 3010, kind: LineKind.addition),
    tax,
    insurance,
    Category('代扣', '其他扣款', 1010, kind: LineKind.deduction),
  ];

  static final values = List<Category>.unmodifiable([
    for (final category in seededExamples)
      Category.seeded(
        category.parent,
        category.label,
        category.iconId,
        id: category.id,
        groupId: categoryGroupId(category),
        kind: category.kind,
        color: category.color,
        parentIconId: category.parentIconId,
        presetKey: category.presetKey,
        ledgerVisibility: {
          for (final ledger in Ledger.values)
            if ((category == Category.travel && ledger != Ledger.trip) ||
                (category == Category.supplies && ledger != Ledger.work))
              ledger.id: {category.id},
        },
      ),
    for (final type in CategoryType.values)
      for (final group in presetCategories[type]!)
        for (final child in group.children)
          Category.seeded(
            group.label,
            child.label,
            child.iconId,
            id: '${type.name}/${group.key}/${child.key}',
            groupId: 'preset/${type.name}/${group.key}',
            parentIconId: group.iconId,
            presetKey: '${type.name}/${group.key}/${child.key}',
            kind: switch (type) {
              CategoryType.expense => LineKind.product,
              CategoryType.income => LineKind.addition,
              CategoryType.transfer => LineKind.transfer,
            },
            color: child.color,
          ),
  ]);

  static String categoryGroupId(Category category) => switch (category) {
    Category.dairy || Category.bakery => 'legacy/expense/食品',
    Category.travel => 'legacy/expense/出行',
    Category.stationery || Category.supplies => 'legacy/expense/办公',
    Category.home => 'legacy/expense/生活',
    Category.salary ||
    Category.bonus ||
    Category.allowance => 'legacy/income/薪酬',
    Category.tax || Category.insurance => 'legacy/income/代扣',
    _ => 'legacy/${category.type.name}/${category.parent}',
  };

  static String categoryGroupIdForGroup(CategoryType type, String key) =>
      'preset/${type.name}/$key';

  static Category? preset(String id) =>
      values.where((c) => c.id == id).firstOrNull;

  /// Legacy local fixtures keep their historic book restriction. Persistent
  /// categories carry their own ledger visibility from the catalog.
  bool visibleIn(Ledger ledger) {
    return !hidden &&
        !(ledgerVisibility[ledger.id]?.contains(id) ?? false) &&
        (!legacyRestricted ||
            (id == Category.travel.id
                ? ledger == Ledger.trip
                : ledger == Ledger.work));
  }

  bool get legacyRestricted =>
      _id == null &&
      presetKey == null &&
      ((kind == LineKind.product && parent == '出行' && label == '旅行用品') ||
          (kind == LineKind.product && parent == '办公' && label == '耗材'));
}

// Parse decimal input directly so weight and money never pass through double.
int? parseUnits(String input, {int decimals = 2, int maxDigits = 8}) {
  final parts = input.trim().split('.');
  if (parts.length > 2 || parts.first.length > maxDigits) return null;
  final fraction = parts.length == 2 ? parts.last : '';
  if (fraction.length > decimals || !RegExp(r'^\d+$').hasMatch(parts.join())) {
    return null;
  }
  return int.tryParse(parts.first + fraction.padRight(decimals, '0'));
}

int precision(String code) => currencies[code]!.fraction ?? 2;
String formatAmount(int amount, String code) =>
    money(amount, decimals: precision(code));
int? parseAmount(String input, String code) =>
    parseUnits(input, decimals: precision(code), maxDigits: 12);

String money(int units, {int decimals = 2}) {
  final digits = units.abs().toString().padLeft(decimals + 1, '0');
  final split = digits.length - decimals;
  final fraction = decimals == 0 ? '' : '.${digits.substring(split)}';
  return '${units < 0 ? '-' : ''}${digits.substring(0, split)}$fraction';
}

String currency(int cents, {bool showPlus = false, String code = 'CNY'}) {
  final sign = cents < 0 ? '−' : (showPlus && cents > 0 ? '+' : '');
  return '$sign${currencies[code]!.symbol ?? code}${formatAmount(cents.abs(), code)}';
}

String units(int thousandths) {
  final fraction = (thousandths % 1000)
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  final whole = thousandths ~/ 1000;
  return fraction.isEmpty ? '$whole' : '$whole.$fraction';
}

int lineAmount(int price, int quantity) {
  final amount =
      (BigInt.from(price) * BigInt.from(quantity) + BigInt.from(500)) ~/
      BigInt.from(1000);
  if (!amount.isValidInt) throw const FormatException('明细金额过大');
  return amount.toInt();
}

class Item {
  const Item(
    this.name,
    this.price,
    this.quantity,
    this.ledger,
    this.category, {
    this.fixedDiscount,
    this.id,
    this.originalItemId,
    this.returnedQuantity,
  });

  Item.forNewEntry(Item source)
    : this(
        source.name,
        source.price,
        source.quantity,
        source.ledger,
        source.category,
        fixedDiscount: source.fixedDiscount,
      );

  final String? id;
  final String? originalItemId;
  // Thousandths of the original item's unit; zero denotes a price adjustment.
  final int? returnedQuantity;
  final String name;
  final int price;
  final int quantity;
  final Ledger ledger;
  final Category category;
  // A fixed zero excludes this item from the promotion. Null means automatic.
  final int? fixedDiscount;

  // Empty template fields use zero in an editable draft only. A posted line
  // always has a positive price and quantity.
  bool get needsInput => price == 0 || quantity == 0;

  bool validFor(CategoryType type, {bool allowBlanks = false}) {
    final deduction =
        type == CategoryType.income && category.kind == LineKind.deduction;
    if (category.kind != type.primaryKind && !deduction) {
      return false;
    }
    if (category.kind != LineKind.product &&
        (quantity != 1000 || fixedDiscount != null)) {
      return false;
    }
    if (price < 0 || quantity < 0 || (fixedDiscount ?? 0) < 0) return false;
    if (needsInput) return allowBlanks;
    return amount != 0 && (fixedDiscount ?? 0) <= amount.abs();
  }

  int get amount => switch (category.kind) {
    LineKind.product => lineAmount(price, quantity),
    LineKind.addition || LineKind.transfer => price,
    LineKind.deduction => -price,
  };

  Item withDiscount(int? value) => Item(
    name,
    price,
    quantity,
    ledger,
    category,
    fixedDiscount: value,
    id: id,
    originalItemId: originalItemId,
    returnedQuantity: returnedQuantity,
  );
}

int sumOf(Iterable<Item> items) =>
    items.fold(0, (sum, item) => sum + item.amount);

typedef PricedItem = ({Item item, int amount});

class ReceiptTotals {
  ReceiptTotals(List<Item> items, this.paid, {this.confirmedSubtotal})
    : items = List.unmodifiable(items);

  final List<Item> items;
  final int? paid;
  // Changing a line alone can create a gap even when there is no promotion.
  final int? confirmedSubtotal;
  late final bool income = items.first.category.kind != LineKind.product;
  late final int total = sumOf(items);
  late final int deductions = -sumOf(
    items.where((item) => item.category.kind == LineKind.deduction),
  );
  late final int discount = !income && (paid ?? 0) > 0 && paid! < total
      ? total - paid!
      : 0;
  bool get needsReview =>
      discount > 0 && confirmedSubtotal != null && confirmedSubtotal != total;
  late final List<int>? shares = income || needsReview
      ? null
      : splitDiscount(items, discount);

  bool get valid {
    if (items.isEmpty || paid == null || paid! <= 0) return false;
    if (income) return paid == total;
    return paid! <= total && shares != null;
  }

  late final List<PricedItem> lines = List.unmodifiable([
    for (final (index, item) in items.indexed)
      (item: item, amount: item.amount - (shares?[index] ?? 0)),
  ]);
}

// Allocate only the balance after manual entries. Return null if those entries
// cannot cover the requested discount without charging a negative line price.
List<int>? splitDiscount(List<Item> items, int discount) {
  var balance = discount;
  var weight = 0;
  final shares = List<int>.filled(items.length, 0);
  final automatic = <int>[];
  for (final (index, item) in items.indexed) {
    final fixed = item.fixedDiscount;
    if (item.category.kind != LineKind.product || item.amount <= 0) return null;
    if (fixed == null) {
      automatic.add(index);
      weight += item.amount;
    } else {
      if (fixed < 0 || fixed > item.amount) return null;
      shares[index] = fixed;
      balance -= fixed;
    }
  }
  if (balance < 0 || balance > weight) return null;
  if (balance == 0) return List.unmodifiable(shares);

  final allocated = allocateAmount(balance, [
    for (final i in automatic) items[i].amount,
  ]);
  for (final (index, i) in automatic.indexed) {
    shares[i] = allocated[index];
  }
  return List.unmodifiable(shares);
}

// Use the largest remainders for the final minor units, with input order as a tie-break.
List<int> allocateAmount(int amount, List<int> weights) {
  if (weights.length == 1) return [amount];
  if (amount < 0) {
    return [for (final share in allocateAmount(-amount, weights)) -share];
  }
  final shares = List<int>.filled(weights.length, 0);
  if (amount == 0) return shares;
  final denominator = weights.fold<BigInt>(
    BigInt.zero,
    (sum, w) => sum + BigInt.from(w),
  );
  final remainders = <BigInt>[];
  var leftover = amount;
  for (final (i, weight) in weights.indexed) {
    final numerator = BigInt.from(amount) * BigInt.from(weight);
    final remainder = numerator % denominator;
    remainders.add(remainder);
    shares[i] = ((numerator - remainder) ~/ denominator).toInt();
    leftover -= shares[i];
  }
  final indices = List.generate(weights.length, (i) => i)
    ..sort((a, b) {
      final result = remainders[b].compareTo(remainders[a]);
      return result == 0 ? a.compareTo(b) : result;
    });
  for (final i in indices.take(leftover)) {
    shares[i]++;
  }
  return shares;
}
