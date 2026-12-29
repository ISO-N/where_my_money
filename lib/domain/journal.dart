import 'account.dart';
import 'entry_template.dart';
import 'presets.dart';
import 'rates.dart';
import 'receipt.dart';

// Amounts are in minor units. A positive amount increases the account balance.
class Movement {
  const Movement(this.accountId, this.amount, this.settled, {this.id});
  final String? id;
  final String accountId;
  final int amount; // Signed, account currency.
  final int settled; // Positive, receipt currency.
}

class Entry {
  Entry({
    required this.id,
    required this.type,
    required this.time,
    int? offset,
    required this.code,
    required this.total,
    required List<Movement> movements,
    required List<Item> items,
    this.title = '',
    this.note = '',
    List<String> photos = const [],
    Map<String, Quote> fx = const {},
    this.version = 0,
  }) : offset = offset ?? time.timeZoneOffset.inMinutes,
       movements = List.unmodifiable(movements),
       items = List.unmodifiable(items),
       photos = List.unmodifiable(photos),
       fx = Map.unmodifiable(fx);
  final String id;
  final int version;
  final CategoryType type;
  final DateTime time;
  final int offset;
  final String code;
  final int total;
  final String title;
  final String note;
  final List<String> photos;
  final List<Movement> movements;
  final List<Item> items;
  final Map<String, Quote> fx;
  late final DateTime localTime = time.toUtc().add(Duration(minutes: offset));
  bool get transfer => type == CategoryType.transfer;
  String get label => title.isNotEmpty
      ? title
      : items.length == 1
      ? items.first.name
      : '${items.first.name}等 ${items.length} 项';
  late final totals = ReceiptTotals(items, total);

  bool matches(Ledger? book) =>
      book == null || items.any((i) => i.ledger == book);
  int amountFor(Ledger? book) => book == null
      ? total
      : totals.lines
            .where((l) => l.item.ledger == book)
            .fold<int>(0, (value, line) => value + line.amount);

  List<PricedItem>? inCurrency(String base) {
    final lines = totals.lines;
    if (code == base) return lines;
    final rate = fx[base];
    if (rate == null) return null;
    final converted = rate.convertLines([
      for (final line in lines) line.amount,
    ]);
    return [
      for (final (i, line) in lines.indexed)
        (item: line.item, amount: converted[i]),
    ];
  }

  void validate(Map<String, Account> accounts) {
    if (total <= 0 ||
        !currencies.containsKey(code) ||
        movements.isEmpty ||
        items.isEmpty) {
      throw const FormatException('请补全金额、账户和明细');
    }
    final used = <String>{};
    var paid = BigInt.zero;
    for (final (i, m) in movements.indexed) {
      final account = accounts[m.accountId];
      if (account == null || !used.add(m.accountId))
        throw const FormatException('请选择不同的有效账户');
      final incoming = transfer ? i == 1 : type == CategoryType.income;
      if (m.amount == 0 ||
          (m.amount > 0) != incoming ||
          m.settled <= 0 ||
          (account.code == code && m.amount.abs() != m.settled)) {
        throw const FormatException('账户实际收付和结算金额有误');
      }
      paid += BigInt.from(m.settled);
    }
    if (transfer) {
      if (movements.length != 2 ||
          movements.any((m) => m.settled != total) ||
          accounts[movements.first.accountId]!.code != code ||
          items.length != 1) {
        throw const FormatException('请核对转出和转入金额');
      }
    } else if (paid != BigInt.from(total)) {
      throw const FormatException('各账户金额之和应等于整单金额');
    }
    var gross = BigInt.zero;
    for (final item in items) {
      if (!item.validFor(type)) {
        throw const FormatException('请核对明细的类型、金额和分类');
      }
      gross += BigInt.from(item.amount).abs();
    }
    if (!gross.isValidInt || !totals.valid)
      throw const FormatException('明细合计与整单金额不符');
    for (final pair in fx.entries) {
      final rate = pair.value;
      if (!rate.valid || rate.from != code || rate.to != pair.key) {
        throw const FormatException('汇率币种有误');
      }
      rate.convert(gross.toInt());
    }
  }
}

class Valuation {
  const Valuation(
    this.id,
    this.accountId,
    this.time,
    this.value, {
    this.note = '',
    this.version = 0,
    this.offset,
  });
  final String id;
  final String accountId;
  final DateTime time;
  final int? offset;
  final int value;
  final int version;
  final String note;
  DateTime get localTime => time.toUtc().add(
    Duration(minutes: offset ?? time.timeZoneOffset.inMinutes),
  );
}

class Position {
  Position(Account account, this.point)
    : _balance = account.opening,
      _value = point?.value ?? account.opening,
      _invested = account.opening;
  final Valuation? point;
  int _balance;
  int _value;
  int _invested;
  int get balance => _balance;
  int get value => _value;
  int get invested => _invested;
  int get gain => value - invested;

  void _apply(Entry entry, Movement movement) {
    _balance += movement.amount;
    if (entry.transfer) _invested += movement.amount;
    if (point == null || entry.time.isAfter(point!.time))
      _value += movement.amount;
  }
}

class Report {
  Report(
    Iterable<Entry> entries,
    String base, {
    this.ledger,
    this.gross = false,
  }) {
    final pending = <Entry>[];
    final included = <Entry, List<PricedItem>>{};
    var grossIncome = 0, withheld = 0, spent = 0;
    for (final entry in entries) {
      if (entry.transfer || !entry.matches(ledger)) continue;
      final lines = entry.inCurrency(base);
      if (lines == null) {
        pending.add(entry);
        continue;
      }
      included[entry] = lines;
      for (final (:item, :amount) in lines) {
        if (ledger != null && item.ledger != ledger) continue;
        switch (item.category.kind) {
          case LineKind.product:
            spent += amount;
          case LineKind.addition:
            grossIncome += amount;
          case LineKind.deduction:
            withheld -= amount;
          case LineKind.transfer:
            break;
        }
      }
    }
    missing = List.unmodifiable(pending);
    linesByEntry = Map.unmodifiable(included);
    additions = grossIncome;
    deductions = withheld;
    purchases = spent;
  }

  final bool gross;
  final Ledger? ledger;
  // Keep all lines of each matching receipt so split payments reconcile across ledgers.
  late final Map<Entry, List<PricedItem>> linesByEntry;
  late final List<Entry> missing;
  late final int additions, deductions, purchases;
  int get income => gross ? additions : additions - deductions;
  int get expenses => gross ? purchases + deductions : purchases;
  int get surplus => income - expenses;
  String get savingsRate =>
      income <= 0 ? '—' : '${(surplus * 100 / income).toStringAsFixed(2)}%';
}

class Journal {
  Journal({
    required this.base,
    required Map<String, Account> accounts,
    required List<Ledger> books,
    Map<Ledger, String> fixedAccounts = const {},
    Map<Ledger, String> lastPayments = const {},
    List<EntryTemplate> templates = const [],
    required List<Entry> entries,
    required List<Valuation> valuations,
    required List<Quote> quotes,
  }) : accounts = Map.unmodifiable(accounts),
       books = List.unmodifiable(books),
       fixedAccounts = Map.unmodifiable(fixedAccounts),
       lastPayments = Map.unmodifiable(lastPayments),
       templates = List.unmodifiable(templates),
       entries = List.unmodifiable(entries),
       valuations = List.unmodifiable(valuations),
       quotes = List.unmodifiable(quotes);
  final String base;
  final Map<String, Account> accounts;
  final List<Ledger> books;
  final Map<Ledger, String> fixedAccounts;
  final Map<Ledger, String> lastPayments;
  final List<EntryTemplate> templates;
  final List<Entry> entries;
  final List<Valuation> valuations;
  final List<Quote> quotes;

  String defaultPaymentAccount(Ledger book) =>
      fixedAccounts[book] ?? lastPayments[book] ?? accounts.keys.first;

  // Keep the preset order, then append categories from saved receipts and templates.
  late final List<Category> entryCategories = _entryCategories();

  List<Category> _entryCategories() {
    final presets = {
      for (final category in Category.values)
        if (category.presetKey != null) category.id: category,
    };
    final custom = <String, Category>{
      for (final template in templates)
        for (final category in [
          template.category,
          ...template.items.map((i) => i.category),
        ])
          if (!presets.containsKey(category.id)) category.id: category,
      for (final entry in entries)
        for (final item in entry.items)
          if (!presets.containsKey(item.category.id))
            item.category.id: item.category,
    };
    final ids = custom.keys.toList()..sort();
    return List.unmodifiable([
      ...presets.values,
      for (final id in ids) custom[id]!,
    ]);
  }

  List<Category> frequentCategories(
    Ledger book,
    CategoryType type,
    Iterable<Category> options,
  ) {
    final now = DateTime.now();
    final since = now.subtract(const Duration(days: 30));
    final usage = <String, ({int count, int order})>{};
    // Entries are newest first. Count a category at most once per receipt in this book.
    for (final entry in entries) {
      if (entry.time.isBefore(since)) break;
      if (entry.time.isAfter(now) || entry.type != type) continue;
      final ids = {
        for (final item in entry.items)
          if (item.ledger == book) item.category.id,
      };
      for (final id in ids) {
        final previous = usage[id];
        usage[id] = (
          count: (previous?.count ?? 0) + 1,
          order: previous?.order ?? usage.length,
        );
      }
    }
    final ranked = options
        .where((option) => usage.containsKey(option.id))
        .toList();
    ranked.sort((a, b) {
      final left = usage[a.id]!;
      final right = usage[b.id]!;
      final frequency = right.count.compareTo(left.count);
      return frequency == 0 ? left.order.compareTo(right.order) : frequency;
    });
    return List.unmodifiable(ranked.take(12));
  }

  Quote? quote(String from, {DateTime? on}) =>
      findQuote(quotes, from, base, dayKey(on ?? DateTime.now()));
  Set<String> get foreignCodes =>
      {for (final a in accounts.values) a.code, for (final e in entries) e.code}
        ..remove(base);

  Map<String, Position> positions({DateTime? asOf}) {
    final now = asOf ?? DateTime.now();
    final latest = <String, Valuation>{};
    for (final v in valuations) {
      if (v.time.isAfter(now)) continue;
      final previous = latest[v.accountId];
      if (previous == null || v.time.isAfter(previous.time))
        latest[v.accountId] = v;
    }
    final result = {
      for (final a in accounts.entries) a.key: Position(a.value, latest[a.key]),
    };
    for (final entry in entries) {
      if (entry.time.isAfter(now)) continue;
      for (final m in entry.movements) {
        result[m.accountId]!._apply(entry, m);
      }
    }
    return result;
  }
}
