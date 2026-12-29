import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier, kDebugMode;
import 'package:sqflite/sqflite.dart' show DatabaseFactory;
import 'package:uuid/uuid.dart';

import '../../domain/account.dart';
import '../../domain/backup.dart';
import '../../domain/entry_template.dart';
import '../../domain/journal.dart';
import '../../domain/presets.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';
import '../../domain/refund.dart';
import '../debug/sample_data.dart';
import '../local/backup_merge.dart';
import '../local/backup_snapshot.dart';
import '../local/backup_store.dart';
import '../local/money_database.dart';
import '../services/backup_archive.dart';
import '../services/exchange_rate_service.dart';

part 'money_repository_backup.dart';

String newId() => const Uuid().v4();

class MoneyRepository extends ChangeNotifier {
  MoneyRepository._(
    this._local,
    this._exchangeRates,
    this._tableRates,
    this._data,
  );
  final MoneyDatabase _local;
  final ExchangeRateService _exchangeRates;
  final ExchangeRateTableService _tableRates;
  Journal _data;
  Journal get data => _data;
  bool _closed = false;
  Future<RateRefreshResult>? _rateRefresh;
  var _rateEpoch = 0;
  List<Quote> _sessionQuotes = [];
  Future<void> _pending = Future.value();
  late final _backupStore = BackupStore(Directory('${_local.path}.backups'));
  final _backupJobs = <Future<void>>{};
  Future<void>? _automaticBackup;
  bool _backupForeground = false;
  DateTime Function() _backupClock = DateTime.now;
  int _restoreGeneration = 0;
  void _publishRestore(Journal snapshot) {
    _data = snapshot;
    _restoreGeneration++;
    if (!_closed) notifyListeners();
  }

  static Future<MoneyRepository> open({
    DatabaseFactory? factory,
    String? path,
    ExchangeRateService exchangeRates = const ExchangeRateService(),
    ExchangeRateTableService tableRates = const ExchangeRateTableService(),
    DateTime Function()? backupClock,
  }) async {
    final local = await MoneyDatabase.open(factory: factory, path: path);
    try {
      final repository = MoneyRepository._(
        local,
        exchangeRates,
        tableRates,
        await local.load(),
      );
      await repository._backupStore.cleanTemporaryFiles();
      repository._backupClock = backupClock ?? DateTime.now;
      return repository;
    } catch (_) {
      await local.close();
      rethrow;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await Future.wait(_backupJobs.toList());
    await _pending;
    await _backupStore.close();
    await _local.close();
    dispose();
  }

  // Serialize publication too: an older save may still be cleaning up attachments.
  Future<void> _commit(Future<Journal> Function() write) {
    if (_closed) throw StateError('账本已关闭');
    final result = _pending.then((_) async {
      final snapshot = await write();
      _data = _sessionQuotes.isEmpty
          ? snapshot
          : snapshot.withSessionQuotes(_sessionQuotes);
      if (!_closed) notifyListeners();
      _scheduleBackupCheck();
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
    data.validateEntrySave(entry);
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
    data.validateEntryDelete(current);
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
    return _commit(() async {
      _validateQuotes(snapshot);
      final persistent = snapshot
          .where((q) => q.manual || data.rateSettings.cacheSeconds >= 0)
          .toList();
      final result = await _local.saveQuotes(persistent);
      if (data.rateSettings.cacheSeconds < 0) {
        _addSession(snapshot.where((q) => !q.manual));
      }
      return result;
    });
  }

  void _validateQuotes(List<Quote> quotes) {
    final today = dayKey(DateTime.now());
    if (quotes.any(
      (q) =>
          !q.valid ||
          q.day.compareTo(today) > 0 ||
          RateProvider.byId(q.provider) == null ||
          q.manual != (q.provider == RateProvider.custom.id),
    )) {
      throw const FormatException('汇率、来源或日期无效');
    }
  }

  void _addSession(Iterable<Quote> quotes) {
    final values = {
      for (final q in _sessionQuotes) (q.from, q.to, q.day, q.provider): q,
    };
    for (final q in quotes) {
      values[(q.from, q.to, q.day, q.provider)] = q;
    }
    _sessionQuotes = values.values.toList();
  }

  Future<void> setRateSettings(RateSettings settings) => _commit(() async {
    if (!settings.valid) throw const FormatException('缓存设置无效');
    final online = data.quotes.where((q) => !q.manual).toList();
    final result = await _local.setRateSettings(
      settings,
      session: _sessionQuotes,
    );
    _rateEpoch++;
    _rateRefresh = null;
    _sessionQuotes = settings.cacheSeconds < 0 ? online : [];
    return result;
  });

  Future<void> clearRateCache() => _commit(() async {
    final result = await _local.clearRateCache();
    _rateEpoch++;
    _rateRefresh = null;
    _sessionQuotes = [];
    return result;
  });

  Future<void> deleteQuote(Quote quote) =>
      _commit(() => _local.deleteQuote(quote));

  Future<void> deleteCustomCurrency(String code) =>
      _commit(() => _local.deleteCustomCurrency(code));

  Future<void> saveCustomRate(
    String currency,
    String baseAmount,
    String targetAmount, {
    required String expectedBase,
  }) => _commit(() {
    if (data.base != expectedBase) {
      throw const FormatException('本位币已更改，请重新打开编辑');
    }
    if (!currencies.containsKey(currency)) throw const FormatException('币种无效');
    for (final text in [baseAmount, targetAmount]) {
      if (!RegExp(r'^\d{1,9}(?:\.\d{1,4})?$').hasMatch(text) ||
          BigInt.parse(text.replaceAll('.', '')) <= BigInt.zero) {
        throw const FormatException('金额须为正数，最多 9 位整数和 4 位小数');
      }
    }
    final ratio =
        RateRatio.decimal(targetAmount) / RateRatio.decimal(baseAmount);
    final today = dayKey(DateTime.now());
    final List<Quote> quotes;
    if (currency == data.base) {
      final manual = data.quotes.where((q) => q.manual).toList();
      final codes = {
        for (final q in manual) ...[q.from, q.to],
      }..remove(data.base);
      quotes = [
        for (final code in codes)
          if (findQuote(manual, data.base, code, today) case final previous?)
            Quote.ratio(data.base, code, today, previous.ratio / ratio),
      ];
    } else {
      quotes = [Quote.ratio(data.base, currency, today, ratio)];
    }
    _validateQuotes(quotes);
    return _local.saveQuotes(quotes);
  });

  Future<Quote> fetchHistoricalQuote(String from, String to, String day) async {
    if (_closed) throw StateError('账本已关闭');
    final provider = data.rateSettings.provider;
    final epoch = _rateEpoch;
    final Quote? result;
    if (provider == RateProvider.custom) {
      result = findQuote(data.activeQuotes(), from, to, day);
    } else if (provider == RateProvider.frankfurter) {
      result = await _exchangeRates.fetch(from, to, day: day);
    } else {
      final table = await _tableRates.fetch(provider);
      result = findQuote(table.quotes, from, to, day);
    }
    if (result == null ||
        result.from != from ||
        result.to != to ||
        result.day.compareTo(day) > 0) {
      throw const FormatException('该数据源没有所选日期的报价，可使用历史缓存或手工填写');
    }
    if (_closed || epoch != _rateEpoch) {
      throw const FormatException('汇率设置已更改，请重新获取');
    }
    await _commit(() async {
      if (epoch != _rateEpoch) throw const FormatException('汇率设置已更改，请重新获取');
      _validateQuotes([result!]);
      if (data.rateSettings.cacheSeconds < 0 && !result.manual) {
        _addSession([result]);
        return _local.saveQuotes([]);
      }
      return _local.saveQuotes([result]);
    });
    return result;
  }

  Future<int> refresh({bool force = false}) async {
    try {
      final result = await refreshRates(
        force: force,
        full: false,
        automatic: !force,
      );
      return result.count;
    } on Exception {
      if (force) rethrow;
      return 0;
    }
  }

  Future<RateRefreshResult> refreshRates({
    bool force = true,
    bool full = true,
    bool automatic = false,
  }) {
    if (_closed ||
        !data.rateSettings.provider.online ||
        automatic && !data.rateSettings.autoUpdate) {
      return Future.value(const RateRefreshResult(RateRefreshStatus.cached, 0));
    }
    if (_rateRefresh case final running?) return running;
    final task = _refreshRates(force: force, full: full);
    _rateRefresh = task;
    task.then(
      (_) {
        if (identical(_rateRefresh, task)) _rateRefresh = null;
      },
      onError: (Object _, StackTrace _) {
        if (identical(_rateRefresh, task)) _rateRefresh = null;
      },
    );
    return task;
  }

  Future<RateRefreshResult> _refreshRates({
    required bool force,
    required bool full,
  }) async {
    final settings = data.rateSettings;
    final provider = settings.provider;
    final epoch = _rateEpoch;
    final now = DateTime.now();
    final base = data.base;
    final codes = {
      ...data.foreignCodes,
      for (final q in data.quotes.where((q) => q.manual)) ...[q.from, q.to],
    }..remove(base);
    if (!full && codes.isEmpty) {
      return const RateRefreshResult(RateRefreshStatus.cached, 0);
    }
    final check = data.rateChecks
        .where((c) => c.provider == provider.id)
        .firstOrNull;
    final online = data.activeQuotes().where((q) => !q.manual).toList();
    final covered = full
        ? check?.complete == true && online.isNotEmpty
        : codes.every(
            (code) => findQuote(online, code, base, dayKey(now)) != null,
          );
    if (!force &&
        check != null &&
        covered &&
        (check.day == dayKey(now) ||
            dayKey(check.checked) == dayKey(now) &&
                check.checked.hour == now.hour)) {
      return const RateRefreshResult(RateRefreshStatus.cached, 0);
    }
    final results = <Quote>[];
    var complete = false;
    try {
      if (provider != RateProvider.frankfurter || full) {
        final table = await _tableRates.fetch(provider);
        results.addAll(table.quotes);
        complete = true;
      } else {
        for (final code in codes) {
          if (_closed || epoch != _rateEpoch) {
            return const RateRefreshResult(RateRefreshStatus.superseded, 0);
          }
          try {
            results.add(await _exchangeRates.fetch(code, base));
          } on Exception {
            /* Other pairs and the local cache remain usable. */
          }
        }
      }
      if (results.isEmpty) {
        throw const FormatException('暂时无法获取报价，已保留本地缓存，可重试或手工填写');
      }
      _validateQuotes(results);
      if (results.any((q) => q.provider != provider.id || q.manual)) {
        throw const FormatException('数据源返回的报价来源不一致');
      }
    } catch (_) {
      if (!_closed && epoch == _rateEpoch) {
        await _commit(
          () => epoch != _rateEpoch
              ? Future.value(data)
              : _local.saveQuotes(
                  [],
                  check: RateCheck(
                    provider.id,
                    now,
                    check?.day ?? '',
                    complete: check?.complete ?? false,
                  ),
                ),
        );
      }
      rethrow;
    }
    if (_closed || epoch != _rateEpoch) {
      return const RateRefreshResult(RateRefreshStatus.superseded, 0);
    }
    final updated = results.any(
      (q) => !data.quotes.any(
        (old) =>
            old.from == q.from &&
            old.to == q.to &&
            old.provider == q.provider &&
            old.day == q.day &&
            old.ratio.numerator == q.ratio.numerator &&
            old.ratio.denominator == q.ratio.denominator,
      ),
    );
    final dated = [
      for (final q in results)
        Quote(
          q.from,
          q.to,
          q.day,
          q.rate,
          manual: false,
          providerId: q.provider,
          numerator: q.numerator,
          denominator: q.denominator,
          fetched: now.millisecondsSinceEpoch,
        ),
    ];
    final latest = results
        .map((q) => q.day)
        .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    var superseded = false;
    await _commit(() async {
      if (epoch != _rateEpoch) {
        superseded = true;
        return data;
      }
      final result = await _local.saveQuotes(
        settings.cacheSeconds < 0 ? [] : dated,
        check: RateCheck(provider.id, now, latest, complete: complete),
      );
      if (settings.cacheSeconds < 0) _addSession(dated);
      return result;
    });
    return RateRefreshResult(
      superseded
          ? RateRefreshStatus.superseded
          : updated
          ? RateRefreshStatus.updated
          : RateRefreshStatus.unchanged,
      superseded ? 0 : results.length,
    );
  }
}
