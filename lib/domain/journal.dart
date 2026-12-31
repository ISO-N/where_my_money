import 'account.dart';
import 'category_catalog.dart';
import 'entry_template.dart';
import 'presets.dart';
import 'rates.dart';
import 'receipt.dart';
import 'recurring.dart';
import 'transaction_draft.dart';

CategoryCatalog _defaultCatalog() => CategoryCatalog(
  groups: {
    for (final category in Category.values)
      category.groupId!: CategoryGroup(
        id: category.groupId!,
        kind: category.kind,
        label: category.parent,
        iconId: category.parentIconId ?? category.iconId,
        color: category.color,
        position: Category.values.indexOf(category),
      ),
  }.values,
  categories: Category.values,
  ledgerVisibility: {
    for (final ledger in Ledger.values)
      ledger.id: {
        for (final category in Category.values)
          if (!category.visibleIn(ledger)) category.id,
      },
  },
);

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
    this.refundOf,
  }) : offset = offset ?? time.timeZoneOffset.inMinutes,
       movements = List.unmodifiable(movements),
       items = List.unmodifiable(items),
       photos = List.unmodifiable(photos),
       fx = Map.unmodifiable(fx);
  final String id;
  final int version;
  final String? refundOf;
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
  bool get isRefund => refundOf != null;
  String get typeLabel => isRefund ? '退款' : type.label;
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
    if (code == base) {
      return isRefund
          ? [for (final line in lines) (item: line.item, amount: -line.amount)]
          : lines;
    }
    final rate = fx[base];
    if (rate == null) return null;
    final converted = rate.convertLines([
      for (final line in lines) line.amount,
    ]);
    return [
      for (final (i, line) in lines.indexed)
        (item: line.item, amount: isRefund ? -converted[i] : converted[i]),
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
    if (isRefund &&
        (type != CategoryType.expense || refundOf == id || refundOf!.isEmpty)) {
      throw const FormatException('请选择有效的原支出小票');
    }
    if (isRefund && total != sumOf(items)) {
      throw const FormatException('各项退款金额之和应等于退款总额');
    }
    var paid = BigInt.zero;
    for (final (i, m) in movements.indexed) {
      final account = accounts[m.accountId];
      if (account == null || !used.add(m.accountId)) {
        throw const FormatException('请选择不同的有效账户');
      }
      final incoming = transfer
          ? i == 1
          : isRefund || type == CategoryType.income;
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
      if (isRefund
          ? item.originalItemId == null ||
                item.originalItemId!.isEmpty ||
                item.returnedQuantity == null ||
                item.returnedQuantity! < 0 ||
                item.quantity != 1000 ||
                item.fixedDiscount != null
          : item.originalItemId != null || item.returnedQuantity != null) {
        throw const FormatException('请核对退款商品、数量和金额');
      }
      if (!item.validFor(type)) {
        throw const FormatException('请核对明细的类型、金额和分类');
      }
      gross += BigInt.from(item.amount).abs();
    }
    if (!gross.isValidInt || !totals.valid) {
      throw const FormatException('明细合计与整单金额不符');
    }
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
    if (point == null || entry.time.isAfter(point!.time)) {
      _value += movement.amount;
    }
  }
}

class Report {
  Report(
    Iterable<Entry> entries,
    this.base, {
    this.ledger,
    this.gross = false,
    this.accountId,
  }) {
    final pending = <Entry>[];
    final scoped = <Entry>[];
    final included = <Entry, List<PricedItem>>{};
    var grossIncome = 0, withheld = 0, spent = 0;
    for (final entry in entries) {
      if (!entry.matches(ledger) ||
          accountId != null &&
              !entry.movements.any(
                (movement) => movement.accountId == accountId,
              )) {
        continue;
      }
      scoped.add(entry);
      if (entry.transfer) continue;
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
    this.entries = List.unmodifiable(scoped);
    missing = List.unmodifiable(pending);
    linesByEntry = Map.unmodifiable(included);
    additions = grossIncome;
    deductions = withheld;
    purchases = spent;
  }

  final String base;
  final bool gross;
  final Ledger? ledger;
  final String? accountId;
  late final List<Entry> entries;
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
    this.rateSettings = const RateSettings(),
    List<RateCheck> rateChecks = const [],
    CategoryCatalog? categories,
    List<RecurringRule> recurringRules = const [],
    List<RecurringTask> recurringTasks = const [],
  }) : accounts = Map.unmodifiable(accounts),
       books = List.unmodifiable(books),
       fixedAccounts = Map.unmodifiable(fixedAccounts),
       lastPayments = Map.unmodifiable(lastPayments),
       categories = categories ?? _defaultCatalog(),
       _templates = List.unmodifiable(templates),
       _entries = List.unmodifiable(entries),
       valuations = List.unmodifiable(valuations),
       quotes = List.unmodifiable(quotes),
       rateChecks = List.unmodifiable(rateChecks),
       recurringRules = List.unmodifiable(recurringRules),
       recurringTasks = List.unmodifiable(recurringTasks);
  final String base;
  final Map<String, Account> accounts;
  final List<Ledger> books;
  late final List<Ledger> visibleBooks = List.unmodifiable(
    books.where((book) => !book.hidden),
  );
  late final Map<String, Ledger> booksById = Map.unmodifiable({
    for (final book in books) book.id: book,
  });
  final Map<Ledger, String> fixedAccounts;
  final Map<Ledger, String> lastPayments;
  final List<EntryTemplate> _templates;
  final List<Entry> _entries;
  final List<Valuation> valuations;
  final List<Quote> quotes;
  final RateSettings rateSettings;
  final List<RateCheck> rateChecks;
  final CategoryCatalog categories;
  final List<RecurringRule> recurringRules;
  final List<RecurringTask> recurringTasks;

  late final List<EntryTemplate> templates = List.unmodifiable([
    for (final template in _templates) categories.resolvedTemplate(template),
  ]);
  late final List<EntryTemplate> visibleTemplates = List.unmodifiable(
    templates.where((template) => !template.hidden),
  );
  late final List<Entry> entries = List.unmodifiable([
    for (final entry in _entries) categories.resolvedEntry(entry),
  ]);

  Journal withSessionQuotes(List<Quote> session) => Journal(
    base: base,
    accounts: accounts,
    books: books,
    fixedAccounts: fixedAccounts,
    lastPayments: lastPayments,
    templates: _templates,
    entries: _entries,
    valuations: valuations,
    quotes: [...quotes, ...session],
    rateSettings: rateSettings,
    rateChecks: rateChecks,
    categories: categories,
    recurringRules: recurringRules,
    recurringTasks: recurringTasks,
  );

  Iterable<Quote> activeQuotes({DateTime? now}) => quotes.where(
    (q) =>
        q.manual ||
        q.provider == rateSettings.provider.id &&
            rateSettings.acceptsFetched(q.fetched, now ?? DateTime.now()),
  );

  Iterable<String> get activeAccountIds =>
      accounts.entries.where((row) => !row.value.hidden).map((row) => row.key);

  Map<String, int> bookReferences(Ledger book, Iterable<DraftRecord> drafts) =>
      {
        '交易': entries.where((entry) => entry.matches(book)).length,
        '模板': templates.where((t) => t.referencesBook(book)).length,
        '周期规则': recurringRules
            .where((r) => r.template.referencesBook(book))
            .length,
        '周期事项': recurringTasks
            .where((t) => t.rule.template.referencesBook(book))
            .length,
        '草稿': drafts.where((draft) => draft.referencesBook(book.id)).length,
      }..removeWhere((_, count) => count == 0);

  String? entryBookError(Ledger book, {Entry? original, String? itemId}) {
    final current = booksById[book.id];
    if (current == null) return '账本已删除，请重新选择账本';
    if (!current.hidden) return null;
    if (original != null &&
        itemId != null &&
        original.items.any(
          (item) => item.id == itemId && item.ledger == book,
        )) {
      return null;
    }
    return '「${current.label}」已隐藏，请重新选择账本';
  }

  void validateEntryBooks(Entry entry) {
    // Refund lines inherit their source ledger, checked by validateEntrySave.
    if (entry.isRefund) return;
    final old = entry.version == 0
        ? null
        : entries.where((row) => row.id == entry.id).firstOrNull;
    for (final item in entry.items) {
      final error = entryBookError(item.ledger, original: old, itemId: item.id);
      if (error != null) throw FormatException(error);
    }
  }

  String defaultPaymentAccount(Ledger book) {
    for (final id in [
      fixedAccounts[book],
      lastPayments[book],
      ...activeAccountIds,
    ]) {
      if (id != null && accounts[id]?.hidden == false) return id;
    }
    // Keep the editor usable so the user can restore or create an account.
    // Saving a new transaction still requires an active account.
    return accounts.keys.firstOrNull ?? '';
  }

  void validateEntryAccounts(Entry entry) {
    final old = entries.where((row) => row.id == entry.id).firstOrNull;
    for (final movement in entry.movements) {
      final account = accounts[movement.accountId];
      final retained =
          old?.movements.any((m) => m.accountId == movement.accountId) == true;
      if (account == null || account.hidden && !retained) {
        throw const FormatException('账户已停用或删除，请重新选择可用账户');
      }
    }
  }

  Map<String, int> accountReferences(String id) => {
    '交易': entries
        .where((e) => e.movements.any((m) => m.accountId == id))
        .length,
    '估值': valuations.where((v) => v.accountId == id).length,
    '默认账户': fixedAccounts.values.where((a) => a == id).length,
    '模板': templates.where((t) => t.payments.any((p) => p.account == id)).length,
    '周期规则': recurringRules
        .where((r) => r.template.payments.any((p) => p.account == id))
        .length,
    '周期事项': recurringTasks
        .where((t) => t.rule.template.payments.any((p) => p.account == id))
        .length,
  }..removeWhere((_, count) => count == 0);

  // The persisted catalog is the source of truth. This list also contains
  // categories referenced by historical records so old data never disappears.
  late final List<Category> entryCategories = _entryCategories();

  /// Options that remain selectable for a new transaction in [book].
  Iterable<Category> newCategories(CategoryType type, Ledger book) =>
      categories.newEntryOptions(type, book);

  List<Category> _entryCategories() {
    final known = {...categories.byId};
    for (final template in templates) {
      for (final category in [
        template.category,
        ...template.items.map((i) => i.category),
      ]) {
        known[category.id] = known[category.id] ?? category;
      }
    }
    for (final entry in entries) {
      for (final item in entry.items) {
        known[item.category.id] = known[item.category.id] ?? item.category;
      }
    }
    final persisted = categories.categories;
    final extras =
        known.values.where((c) => !categories.byId.containsKey(c.id)).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    return List.unmodifiable([...persisted, ...extras]);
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
      if (entry.time.isAfter(now) || entry.type != type || entry.isRefund) {
        continue;
      }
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

  final _rateBooks = <String, RateBook>{};
  List<Quote>? _rateBookQuotes;
  int? _rateBooksUntil;
  Quote? quote(String from, {DateTime? on, String? to}) {
    final now = DateTime.now();
    if (_rateBookQuotes == null ||
        _rateBooksUntil != null &&
            now.millisecondsSinceEpoch >= _rateBooksUntil!) {
      _rateBooks.clear();
      _rateBookQuotes = activeQuotes(now: now).toList();
      final expires = [
        if (rateSettings.cacheSeconds > 0)
          for (final q in _rateBookQuotes!.where(
            (q) => !q.manual && q.fetched != null,
          ))
            q.fetched! + rateSettings.cacheSeconds * 1000,
      ]..sort();
      _rateBooksUntil = expires.firstOrNull;
    }
    if (_rateBooks.length > 32) _rateBooks.clear();
    final day = dayKey(on ?? now);
    return _rateBooks
        .putIfAbsent(day, () => RateBook(_rateBookQuotes!, day))
        .find(from, to ?? base);
  }

  Set<String> get foreignCodes =>
      {for (final a in accounts.values) a.code, for (final e in entries) e.code}
        ..remove(base);

  Map<String, Position> positions({DateTime? asOf}) {
    final now = asOf ?? DateTime.now();
    final latest = <String, Valuation>{};
    for (final v in valuations) {
      if (v.time.isAfter(now)) continue;
      final previous = latest[v.accountId];
      if (previous == null || v.time.isAfter(previous.time)) {
        latest[v.accountId] = v;
      }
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
