import 'package:flutter/foundation.dart' show ChangeNotifier, kDebugMode;
import 'package:sqflite/sqflite.dart' show DatabaseFactory;
import 'package:uuid/uuid.dart';

import '../../domain/account.dart';
import '../../domain/entry_template.dart';
import '../../domain/journal.dart';
import '../../domain/presets.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';
import '../debug/sample_data.dart';
import '../local/money_database.dart';
import '../services/exchange_rate_service.dart';

String newId() => const Uuid().v4();

class MoneyRepository extends ChangeNotifier {
  MoneyRepository._(this._local, this._exchangeRates, this._data);
  final MoneyDatabase _local;
  final ExchangeRateService _exchangeRates;
  Journal _data;
  Journal get data => _data;
  bool _closed = false;
  bool _refreshing = false;
  Future<void> _pending = Future.value();

  static Future<MoneyRepository> open({
    DatabaseFactory? factory,
    String? path,
    ExchangeRateService exchangeRates = const ExchangeRateService(),
  }) async {
    final local = await MoneyDatabase.open(factory: factory, path: path);
    try {
      return MoneyRepository._(local, exchangeRates, await local.load());
    } catch (_) {
      await local.close();
      rethrow;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _pending;
    await _local.close();
    dispose();
  }

  // Serialize publication too: an older save may still be cleaning up attachments.
  Future<void> _commit(Future<Journal> Function() write) {
    if (_closed) throw StateError('账本已关闭');
    final result = _pending.then((_) async {
      _data = await write();
      if (!_closed) notifyListeners();
    });
    // The original future carries the error to the caller. Keep the queue usable.
    _pending = result.catchError((Object _) {});
    return result;
  }

  Future<String> addAccount(Account account) async {
    if (account.name.trim().isEmpty ||
        !accountTypes.containsKey(account.typeId) ||
        !currencies.containsKey(account.code)) {
      throw const FormatException('请核对账户信息');
    }
    final id = newId();
    await _commit(() => _local.addAccount(id, account));
    return id;
  }

  Future<Ledger> addBook(String label) async {
    final book = Ledger(newId(), label.trim());
    if (book.label.isEmpty) throw const FormatException('请填写账本名称');
    await _commit(() => _local.addBook(book));
    return book;
  }

  Future<void> setDefaultAccount(Ledger book, String? account) => _commit(() {
    if (!data.books.contains(book) ||
        account != null && !data.accounts.containsKey(account)) {
      throw const FormatException('请选择有效的账本和账户');
    }
    return _local.setDefaultAccount(book, account);
  });

  Future<void> changeBase(String code) => _commit(() {
    if (!currencies.containsKey(code)) throw const FormatException('币种无效');
    return _local.changeBase(code);
  });

  Future<void> save(Entry entry, {EntryTemplate? template}) => _commit(() {
    entry.validate(data.accounts);
    template?.validate(data.accounts, data.books);
    return _local.save(entry, template: template);
  });

  Future<void> saveTemplate(EntryTemplate template) => _commit(() {
    template.validate(data.accounts, data.books);
    return _local.saveTemplate(template);
  });

  Future<void> deleteTemplate(EntryTemplate template) =>
      _commit(() => _local.deleteTemplate(template));

  Future<void> generateSamples() => _commit(() async {
    if (!kDebugMode) throw UnsupportedError('Debug only');
    final samples = buildSampleData(data, DateTime.now());
    if (samples.entries.isEmpty &&
        samples.accounts.isEmpty &&
        samples.valuations.isEmpty) {
      return data;
    }
    final accounts = {...data.accounts, ...samples.accounts};
    for (final entry in samples.entries) {
      entry.validate(accounts);
    }
    return _local.addSamples(samples);
  });

  Future<void> delete(Entry entry) => _commit(() {
    final current = data.entries.where((e) => e.id == entry.id).firstOrNull;
    if (current == null || current.version != entry.version) {
      throw const FormatException('这条记录已更改，请重新打开后再试');
    }
    return _local.delete(current);
  });

  Future<void> saveValue(Valuation point) => _commit(() {
    if (data.accounts[point.accountId]?.supportsValuation != true ||
        point.value < 0 ||
        point.time.isAfter(DateTime.now())) {
      throw const FormatException('请核对估值账户、日期和金额');
    }
    return _local.saveValue(point);
  });

  Future<void> deleteValue(Valuation point) =>
      _commit(() => _local.deleteValue(point));

  Future<void> saveQuotes(List<Quote> quotes) {
    final snapshot = List<Quote>.unmodifiable(quotes);
    return _commit(() {
      final today = dayKey(DateTime.now());
      if (snapshot.any((q) => !q.valid || q.day.compareTo(today) > 0)) {
        throw const FormatException('汇率或日期无效');
      }
      return _local.saveQuotes(snapshot);
    });
  }

  Future<Quote> fetchHistoricalQuote(String from, String to, String day) async {
    final quote = await _exchangeRates.fetch(from, to, day: day);
    if (!_closed) await saveQuotes([quote]);
    return quote;
  }

  Future<int> refresh({bool force = false}) async {
    if (_refreshing || _closed) return 0;
    _refreshing = true;
    try {
      final base = data.base;
      final codes = data.foreignCodes;
      if (!force) {
        final since = DateTime.now()
            .subtract(const Duration(hours: 6))
            .millisecondsSinceEpoch;
        final earliestDay = dayKey(
          DateTime.now().subtract(const Duration(days: 4)),
        );
        codes.removeAll(await _local.recentQuotes(base, since, earliestDay));
      }
      final results = <Quote>[];
      for (final code in codes) {
        if (_closed) return 0;
        try {
          results.add(await _exchangeRates.fetch(code, base));
        } on Exception {
          // Other pairs and the local cache remain usable when a quote is unavailable.
        }
      }
      if (!_closed && results.isNotEmpty) await saveQuotes(results);
      return results.length;
    } finally {
      _refreshing = false;
    }
  }
}
