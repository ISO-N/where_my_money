import 'package:sqflite/sqflite.dart';

import '../../domain/account.dart';
import '../../domain/journal.dart';
import '../../domain/presets.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';
import '../../domain/recurring.dart';
import 'category_store.dart';
import 'journal_validation.dart';
import 'recurring_codec.dart';
import 'template_store.dart';

typedef RowData = Map<String, Object?>;

DateTime _time(RowData row) =>
    DateTime.fromMillisecondsSinceEpoch(row['occurred'] as int, isUtc: true);
Quote _quote(RowData r) => Quote(
  r['source'] as String,
  r['target'] as String,
  r['day'] as String,
  r['rate'] as String,
  manual: r['manual'] == 1,
  providerId: r['provider'] as String?,
  numerator: r['numerator'] as String?,
  denominator: r['denominator'] as String?,
  fetched: r['fetched'] as int?,
);

Future<Journal> readJournal(Transaction db, String photoDirectory) async {
  try {
    return await _readJournal(db, photoDirectory);
  } on TypeError {
    throw const FormatException('本地记录格式不正确，请从备份恢复后重试');
  } on ArgumentError {
    throw const FormatException('本地记录格式不正确，请从备份恢复后重试');
  } on StateError {
    throw const FormatException('本地关联记录不完整，请从备份恢复后重试');
  }
}

Future<Journal> _readJournal(Transaction db, String photoDirectory) async {
  final profile = (await db.query('profile')).single;
  final accounts = <String, Account>{};
  for (final r in await db.query('accounts', orderBy: 'position,rowid')) {
    accounts[r['id'] as String] = Account(
      r['name'] as String,
      r['type'] as String,
      r['opening'] as int,
      group: r['group_name'] as String,
      code: r['currency'] as String,
      customIcon: r['icon'] as int?,
      color: r['color'] as int,
      hidden: r['hidden'] == 1,
      includeInAssets: r['include_in_assets'] == 1,
      position: r['position'] as int,
      version: r['version'] as int,
    );
  }
  final books = <String, Ledger>{};
  final fixedAccounts = <Ledger, String>{};
  for (final row in await db.query('ledgers', orderBy: 'position,rowid')) {
    final book = Ledger(
      row['id'] as String,
      row['label'] as String,
      hidden: row['hidden'] == 1,
      position: row['position'] as int,
      version: row['version'] as int,
    );
    books[book.id] = book;
    if (row['default_account'] case final String account) {
      fixedAccounts[book] = account;
    }
  }
  final catalog = await readCategoryCatalog(db);
  final recurringRules = [
    for (final row in await db.query('recurring_rule', orderBy: 'rowid'))
      decodeRecurringRule(
        row['snapshot'] as String,
        row['version'] as int,
        books.values.toList(),
        catalog,
      ),
  ];
  final recurringTasks = <RecurringTask>[];
  for (final row in await db.query(
    'recurring_occurrence',
    orderBy: 'planned DESC,id',
  )) {
    final rule = decodeRecurringRule(
      row['snapshot'] as String,
      0,
      books.values.toList(),
      catalog,
    );
    final planned = DateTime.fromMillisecondsSinceEpoch(
      row['planned'] as int,
      isUtc: true,
    );
    final occurrence = RecurringOccurrence.fromRule(
      rule,
      planned.add(Duration(minutes: rule.utcOffsetMinutes)),
    );
    final state = RecurringOccurrenceState(
      key: row['id'] as String,
      ruleId: row['rule_id'] as String,
      plannedTime: planned,
      status: RecurringOccurrenceStatus.values.byName(row['status'] as String),
      entryId: row['entry_id'] as String?,
      error: row['error'] as String?,
    );
    state.validate();
    if (occurrence.key != state.key) {
      throw const FormatException('周期交易的期次和计划时间不一致');
    }
    recurringTasks.add(RecurringTask(occurrence, state));
  }
  final categories = {
    for (final category in catalog.categories)
      category.id: catalog.resolve(category),
  };
  final payments = <String, List<Movement>>{};
  for (final r in await db.query('account_movement', orderBy: 'tx,position')) {
    (payments[r['tx'] as String] ??= []).add(
      Movement(
        r['account'] as String,
        r['amount'] as int,
        r['settled'] as int,
        id: r['id'] as String,
      ),
    );
  }
  final lines = <String, List<Item>>{};
  final actuals = <String, int>{};
  for (final r in await db.query('line_item', orderBy: 'tx,position')) {
    actuals[r['id'] as String] = r['actual'] as int;
    (lines[r['tx'] as String] ??= []).add(
      Item(
        r['name'] as String,
        r['price'] as int,
        r['quantity'] as int,
        books[r['ledger']]!,
        categories[r['category']] ??
            (throw FormatException('本地分类 ${r['category']} 不存在，请从备份恢复后重试')),
        fixedDiscount: r['fixed_discount'] as int?,
        id: r['id'] as String,
        originalItemId: r['original_item'] as String?,
        returnedQuantity: r['returned_quantity'] as int?,
      ),
    );
  }
  final snapshots = <String, Map<String, Quote>>{};
  for (final r in await db.query('transaction_fx')) {
    (snapshots[r['tx'] as String] ??= {})[r['target'] as String] = _quote(r);
  }
  final photos = <String, List<String>>{};
  for (final r in await db.query('attachments', orderBy: 'rowid')) {
    (photos[r['tx'] as String] ??= []).add('$photoDirectory/${r['file']}');
  }
  final entries = <Entry>[];
  final lastPayments = <Ledger, ({int sequence, String account})>{};
  final transactions = await db.rawQuery(
    'SELECT *, rowid AS sequence FROM transactions ORDER BY occurred DESC,rowid DESC',
  );
  for (final row in transactions) {
    final id = row['id'] as String;
    final entry = Entry(
      id: id,
      type: CategoryType.values.byName(row['type'] as String),
      version: row['version'] as int,
      refundOf: row['refund_of'] as String?,
      time: _time(row),
      offset: row['offset_minutes'] as int,
      code: row['currency'] as String,
      total: row['total'] as int,
      title: row['title'] as String,
      note: row['note'] as String,
      items: lines[id]!,
      movements: payments[id]!,
      fx: snapshots[id] ?? const {},
      photos: photos[id] ?? const [],
    );
    entries.add(entry);
    // Use insertion order so backdated expenses count and editing an old receipt
    // doesn't displace the last payment. Each book shares the first payment.
    if (entry.type == CategoryType.expense && !entry.isRefund) {
      final sequence = row['sequence'] as int;
      for (final item in entry.items) {
        final previous = lastPayments[item.ledger];
        if (previous == null || previous.sequence < sequence) {
          lastPayments[item.ledger] = (
            sequence: sequence,
            account: entry.movements.first.accountId,
          );
        }
      }
    }
  }
  final valuations = [
    for (final r in await db.query('asset_valuation', orderBy: 'occurred DESC'))
      Valuation(
        r['id'] as String,
        r['account'] as String,
        _time(r),
        r['value'] as int,
        offset: r['offset_minutes'] as int,
        note: r['note'] as String,
        version: r['version'] as int,
      ),
  ];
  final journal = Journal(
    base: profile['base'] as String,
    rateSettings: RateSettings(
      provider:
          RateProvider.byId(profile['rate_provider'] as String) ??
          (throw const FormatException('汇率数据源设置无效')),
      autoUpdate: profile['rate_auto_update'] == 1,
      cacheSeconds: profile['rate_cache_seconds'] as int,
    ),
    rateChecks: [
      for (final row in await db.query('rate_refresh'))
        RateCheck(
          row['provider'] as String,
          DateTime.fromMillisecondsSinceEpoch(row['checked'] as int),
          row['day'] as String,
          complete: row['complete'] == 1,
        ),
    ],
    accounts: accounts,
    books: books.values.toList(),
    fixedAccounts: fixedAccounts,
    templates: await readTemplates(db, books, categories, catalog),
    lastPayments: lastPayments.map(
      (book, last) => MapEntry(book, last.account),
    ),
    entries: entries,
    valuations: valuations,
    quotes: (await db.query(
      'exchange_rate',
      orderBy: 'day DESC, manual DESC',
    )).map(_quote).toList(),
    categories: catalog,
    recurringRules: recurringRules,
    recurringTasks: recurringTasks,
  );
  validateStoredJournal(journal, actuals);
  return journal;
}
