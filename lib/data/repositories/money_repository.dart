import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueListenable, ValueNotifier, kDebugMode;
import 'package:sqflite/sqflite.dart' show DatabaseFactory;
import 'package:uuid/uuid.dart';

import '../../domain/account.dart';
import '../../domain/backup.dart';
import '../../domain/category_catalog.dart';
import '../../domain/entry_template.dart';
import '../../domain/journal.dart';
import '../../domain/presets.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';
import '../../domain/refund.dart';
import '../../domain/recurring.dart';
import '../../domain/transaction_draft.dart';
import '../debug/sample_data.dart';
import '../local/backup_merge.dart';
import '../local/backup_snapshot.dart';
import '../local/backup_store.dart';
import '../local/category_store.dart';
import '../local/money_database.dart';
import '../services/backup_archive.dart';
import '../services/exchange_rate_service.dart';
import 'rate_orchestration.dart';

part 'money_repository_backup.dart';

String newId() => const Uuid().v4();

class MoneyRepository extends ChangeNotifier {
  MoneyRepository._(
    this._local,
    this._exchangeRates,
    this._tableRates,
    this._data,
    DraftLibrary drafts,
  ) : _drafts = ValueNotifier(drafts);
  final MoneyDatabase _local;
  final ExchangeRateService _exchangeRates;
  final ExchangeRateTableService _tableRates;
  Journal _data;
  Journal get data => _data;
  final ValueNotifier<DraftLibrary> _drafts;
  ValueListenable<DraftLibrary> get drafts => _drafts;
  bool _closed = false;
  Future<RateRefreshResult>? _rateRefresh;
  var _rateRefreshEpoch = -1;
  var _rateRefreshIntent = const RateRefreshIntent(force: false, full: false);
  Future<RateRefreshResult>? _queuedRefresh;
  Completer<RateRefreshResult>? _queuedRefreshWaiter;
  var _queuedRefreshEpoch = -1;
  var _queuedRefreshIntent = const RateRefreshIntent(force: false, full: false);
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
        await local.loadDrafts(),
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
    _invalidateRateWork();
    await Future.wait(_backupJobs.toList());
    await _pending;
    await _backupStore.close();
    await _local.close();
    _drafts.dispose();
    dispose();
  }

  // Serialize publication too: an older save may still be cleaning up attachments.
  Future<void> _commit(Future<Journal> Function() write) {
    if (_closed) throw StateError('账本已关闭');
    return _serialize(() async {
      final snapshot = await write();
      _publish(snapshot);
    });
  }

  Future<T> _serialize<T>(Future<T> Function() work) {
    if (_closed) throw StateError('账本已关闭');
    final result = _pending.then((_) => work());
    // The original future carries the error to the caller. Keep the queue usable.
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void _publish(Journal snapshot) {
    _data = _sessionQuotes.isEmpty
        ? snapshot
        : snapshot.withSessionQuotes(_sessionQuotes);
    if (!_closed) notifyListeners();
    _scheduleBackupCheck();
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
    await _commit(() {
      _checkBookName(book.label);
      return _local.addBook(book);
    });
    return data.booksById[book.id]!;
  }

  void _checkBookName(String name, {Ledger? original}) {
    if (name.isEmpty) throw const FormatException('请填写账本名称');
    if (data.books.any((b) => b != original && b.label == name)) {
      throw const FormatException('已存在同名账本');
    }
  }

  Future<void> renameBook(Ledger book, String label) => _commit(() {
    _checkBookName(label.trim(), original: book);
    return _local.renameBook(book, label);
  });

  Future<void> setBookHidden(Ledger book, bool hidden) =>
      _commit(() => _local.setBookHidden(book, hidden));

  Future<void> reorderBooks(List<Ledger> books) {
    final order = List<Ledger>.unmodifiable(books);
    return _commit(() => _local.reorderBooks(order));
  }

  Future<void> deleteBook(Ledger book) =>
      _commit(() => _local.deleteBook(book));

  Future<void> updateAccount(String id, Account account) =>
      _commit(() => _local.updateAccount(id, account));

  Future<void> setAccountHidden(String id, bool hidden) => _commit(() {
    final account = data.accounts[id];
    if (account == null) throw const FormatException('账户已删除，请刷新后重试');
    return _local.updateAccount(id, account.copyWith(hidden: hidden));
  });

  Future<void> setAccountIncluded(String id, bool included) => _commit(() {
    final account = data.accounts[id];
    if (account == null) throw const FormatException('账户已删除，请刷新后重试');
    return _local.updateAccount(
      id,
      account.copyWith(includeInAssets: included),
    );
  });

  Future<void> reorderAccounts(List<String> ids) =>
      _commit(() => _local.reorderAccounts(List.unmodifiable(ids)));

  Future<void> deleteAccount(String id, Account account) =>
      _commit(() => _local.deleteAccount(id, account.version));

  /// Adds or edits a top-level category group. A stable ID is generated for
  /// new groups and never derived from the display name.
  Future<CategoryGroup> saveCategoryGroup({
    CategoryGroup? group,
    required CategoryType type,
    required String label,
    required int iconId,
    required int color,
    int? position,
    bool? hidden,
  }) async {
    final name = label.trim();
    if (name.isEmpty) throw const FormatException('请填写一级分类名称');
    final kind = group?.kind ?? type.primaryKind;
    final groupId = group?.id ?? newCategoryGroupId();
    if (group != null && group.type != type) {
      throw const FormatException('一级分类的业务类型不能更改');
    }
    final current =
        group ??
        CategoryGroup(
          id: groupId,
          kind: kind,
          label: name,
          iconId: iconId,
          color: color,
          position: data.categories.groupsFor(type).length,
          hidden: hidden ?? false,
        );
    final next = current.copyWith(
      label: name,
      iconId: iconId,
      color: color,
      position: position,
      hidden: hidden,
    );
    await _commit(
      () => _local.saveCategory(_asCategoryGroup(next), group: true),
    );
    return next;
  }

  /// Adds or edits a second-level category. Moving is represented by a new
  /// [groupId] of the same [CategoryType]; its stable ID is preserved.
  Future<Category> saveCategory({
    Category? category,
    required CategoryType type,
    required String groupId,
    required String label,
    required int iconId,
    required int color,
    int? position,
    bool? hidden,
  }) async {
    final name = label.trim();
    if (name.isEmpty) throw const FormatException('请填写分类名称');
    final parent = data.categories.group(groupId);
    if (parent == null || parent.type != type) {
      throw const FormatException('二级分类必须放在同业务类型的一级分类下');
    }
    final current =
        category ??
        Category.seeded(
          parent.label,
          name,
          iconId,
          id: newCategoryId(),
          groupId: groupId,
          position: data.categories.categoriesFor(type).length,
          hidden: hidden ?? false,
          kind: parent.kind,
          color: color,
          parentIconId: parent.iconId,
        );
    if (current.type != type) {
      throw const FormatException('分类的业务类型不能更改');
    }
    final next = Category(
      parent.label,
      name,
      iconId,
      id: current.id,
      groupId: groupId,
      position: position ?? current.position,
      hidden: hidden ?? current.hidden,
      ledgerVisibility: current.ledgerVisibility,
      kind: current.kind,
      color: color,
      parentIconId: parent.iconId,
      presetKey: current.presetKey,
    );
    await _commit(() => _local.saveCategory(next));
    return next;
  }

  Future<void> reorderCategoryGroups(
    CategoryType type,
    List<String> orderedIds,
  ) => _commit(() async {
    final groups = data.categories.groupsFor(type).toList();
    _validateOrder(orderedIds, groups.map((g) => g.id));
    return _local.reorderCategoryGroups(type, orderedIds);
  });

  Future<void> reorderCategories(String groupId, List<String> orderedIds) =>
      _commit(() async {
        final children = data.categories.categoriesInGroup(groupId).toList();
        _validateOrder(orderedIds, children.map((c) => c.id));
        return _local.reorderCategories(groupId, orderedIds);
      });

  void _validateOrder(List<String> ordered, Iterable<String> current) {
    final expected = current.toSet();
    if (ordered.length != expected.length ||
        ordered.toSet().length != ordered.length ||
        !expected.containsAll(ordered)) {
      throw const FormatException('排序列表与本机分类不一致，请重新打开后再试');
    }
  }

  Future<void> setCategoryHidden(Category category, bool hidden) =>
      _commit(() => _local.setCategoryHidden(category.id, hidden));

  Future<void> setCategoryGroupHidden(CategoryGroup group, bool hidden) =>
      _commit(() => _local.setCategoryGroupHidden(group.id, hidden));

  Future<void> setCategoryVisibleIn(
    Category category,
    Ledger ledger,
    bool visible,
  ) => _commit(
    () => _local.setCategoryVisibility(category.id, ledger.id, visible),
  );

  Future<void> setCategoryGroupVisibleIn(
    CategoryGroup group,
    Ledger ledger,
    bool visible,
  ) => _commit(
    () =>
        _local.setCategoryVisibility(group.id, ledger.id, visible, group: true),
  );

  Future<CategoryReferenceCounts> categoryReferences(String categoryId) async {
    if (data.categories.category(categoryId) == null) {
      throw const FormatException('分类不存在或已删除');
    }
    return _local.categoryReferences(categoryId);
  }

  Future<void> deleteCategory(Category category) => _commit(() {
    if (data.categories.category(category.id) == null) {
      throw const FormatException('分类不存在或已删除');
    }
    return _local.deleteCategoryItem(category);
  });

  Future<void> deleteCategoryGroup(CategoryGroup group) => _commit(() {
    if (data.categories.group(group.id) == null) {
      throw const FormatException('分类组不存在或已删除');
    }
    return _local.deleteCategoryItem(_asCategoryGroup(group), group: true);
  });

  Category _asCategoryGroup(CategoryGroup group) => Category.seeded(
    group.label,
    group.label,
    group.iconId,
    id: group.id,
    groupId: group.id,
    position: group.position,
    hidden: group.hidden,
    kind: group.kind,
    color: group.color,
    parentIconId: group.iconId,
  );

  Future<void> setDefaultAccount(Ledger book, String? account) => _commit(() {
    final current = data.booksById[book.id];
    if (current == null ||
        account != null && data.accounts[account]?.hidden != false) {
      throw const FormatException('请选择有效的账本和账户');
    }
    return _local.setDefaultAccount(current, account);
  });

  Future<void> changeBase(String code) => _serialize(() async {
    if (!currencies.containsKey(code)) throw const FormatException('币种无效');
    final snapshot = await _local.changeBase(code);
    _invalidateRateWork();
    _publish(snapshot);
  });

  Future<void> setDraftMode(DraftMode mode) => _serialize(() async {
    await _local.setDraftMode(mode);
    _drafts.value = DraftLibrary(mode, _drafts.value.records);
  });

  void _updateDrafts(String id, [DraftRecord? saved]) {
    final current = _drafts.value;
    _drafts.value = DraftLibrary(current.mode, [
      ?saved,
      ...current.records.where((row) => row.id != id),
    ]);
  }

  void _checkDraft(DraftRecord? draft) {
    if (draft != null && !_drafts.value.records.contains(draft)) {
      throw const FormatException('这份草稿已更新或删除，请返回记账草稿核对');
    }
  }

  Future<DraftRecord> saveDraft({
    DraftRecord? previous,
    required String title,
    required String payload,
    List<String> photos = const [],
  }) {
    final files = List<String>.unmodifiable(photos);
    return _serialize(() async {
      _checkDraft(previous);
      final saved = await _local.saveDraft(
        previous: previous,
        title: title,
        payload: payload,
        photos: files,
      );
      _updateDrafts(saved.id, saved);
      return saved;
    });
  }

  Future<void> discardDraft(DraftRecord draft) => _serialize(() async {
    _checkDraft(draft);
    await _local.discardDraft(draft);
    _updateDrafts(draft.id);
  });

  Future<void> save(
    Entry entry, {
    EntryTemplate? template,
    String? recurringKey,
    DraftRecord? draft,
    int? refundSourceVersion,
  }) => _commit(() async {
    _checkDraft(draft);
    data.validateEntrySave(entry);
    data.validateEntryBooks(entry);
    data.validateEntryAccounts(entry);
    _validateEntryCategories(entry);
    template?.validate(data.accounts, data.books);
    final snapshot = await _local.save(
      entry,
      template: template,
      recurringKey: recurringKey,
      draft: draft,
      refundSourceVersion: refundSourceVersion,
    );
    if (draft != null) _updateDrafts(draft.id);
    return snapshot;
  });

  Future<void> saveTemplate(EntryTemplate template) => _commit(() {
    data.categories
        .resolvedTemplate(template)
        .validate(data.accounts, data.books);
    return _local.saveTemplate(template);
  });

  Future<void> setTemplateHidden(EntryTemplate template, bool hidden) =>
      _commit(() => _local.setTemplateHidden(template, hidden));

  Future<void> reorderTemplates(List<EntryTemplate> templates) {
    final order = List<EntryTemplate>.unmodifiable(templates);
    return _commit(() => _local.reorderTemplates(order));
  }

  void _validateEntryCategories(Entry entry) {
    final old = data.entries.where((row) => row.id == entry.id).firstOrNull;
    for (final item in entry.items) {
      final retained =
          old?.items.any(
            (previous) =>
                previous.category.id == item.category.id &&
                previous.ledger == item.ledger,
          ) ==
          true;
      if (!entry.isRefund &&
          !retained &&
          !data.categories.visible(item.category.id, item.ledger.id)) {
        throw const FormatException('请选择当前账本可用的分类，原分类可能已隐藏');
      }
    }
  }

  Future<void> saveRecurringRule(RecurringRule rule) => _commit(() {
    final resolved = rule.copyWith(
      template: data.categories.resolvedTemplate(rule.template),
    );
    resolved.validate(data.accounts, data.books);
    return _local.saveRecurringRule(resolved);
  });

  Future<void> setRecurringEnabled(RecurringRule rule, bool enabled) =>
      _commit(() {
        final current = data.recurringRules
            .where((row) => row.id == rule.id)
            .firstOrNull;
        if (current == null || current.version != rule.version) {
          throw const FormatException('周期规则已更改，请重新打开后再试');
        }
        return _local.saveRecurringRule(current.copyWith(enabled: enabled));
      });

  Future<void> processRecurring({DateTime? now}) {
    if (data.recurringRules.isEmpty) return Future.value();
    return _commit(() => _local.processRecurring(now ?? DateTime.now()));
  }

  Future<void> skipRecurring(String key) =>
      _commit(() => _local.skipRecurring(key));
  Future<void> retryRecurring(String key) =>
      _commit(() => _local.retryRecurring(key));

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

  Future<void> delete(Entry entry, {DraftRecord? draft}) => _commit(() async {
    _checkDraft(draft);
    final current = data.entries.where((e) => e.id == entry.id).firstOrNull;
    if (current == null || current.version != entry.version) {
      throw const FormatException('这条记录已更改，请重新打开后再试');
    }
    data.validateEntryDelete(current);
    final snapshot = await _local.delete(current, draft: draft);
    if (draft != null) _updateDrafts(draft.id);
    return snapshot;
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
    return _serialize(() async {
      _validateQuotes(snapshot);
      final policy = RateCachePolicy(data.rateSettings);
      final persistent = policy.persistent(snapshot);
      final result = await _local.saveQuotes(persistent);
      final session = policy.sessionQuotes(snapshot);
      if (session.isNotEmpty) _addSession(session);
      _publish(result);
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

  Future<void> setRateSettings(RateSettings settings) => _serialize(() async {
    if (!settings.valid) throw const FormatException('缓存设置无效');
    final session = _sessionQuotes;
    final online = data.quotes.where((q) => !q.manual).toList();
    final result = await _local.setRateSettings(
      settings,
      session: RateCachePolicy(settings).sessionOnly ? const [] : session,
    );
    _invalidateRateWork();
    final willBeSessionOnly = settings.sessionOnly;
    _sessionQuotes = willBeSessionOnly
        ? {...online, ...session}.toList()
        : const [];
    _publish(result);
  });

  Future<void> clearRateCache() => _serialize(() async {
    final result = await _local.clearRateCache();
    _invalidateRateWork();
    _sessionQuotes = [];
    _publish(result);
  });

  void _invalidateRateWork() {
    _rateEpoch++;
    _rateRefresh = null;
    _rateRefreshEpoch = -1;
    _rateRefreshIntent = const RateRefreshIntent(force: false, full: false);
    final waiter = _queuedRefreshWaiter;
    _queuedRefresh = null;
    _queuedRefreshWaiter = null;
    _queuedRefreshEpoch = -1;
    _queuedRefreshIntent = const RateRefreshIntent(force: false, full: false);
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete(const RateRefreshResult(RateRefreshStatus.superseded, 0));
    }
  }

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
    } else if (provider.supportsHistorical) {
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
    await _serialize(() async {
      if (epoch != _rateEpoch) throw const FormatException('汇率设置已更改，请重新获取');
      _validateQuotes([result!]);
      final policy = RateCachePolicy(data.rateSettings);
      final session = policy.sessionQuotes([result]);
      final snapshot = await _local.saveQuotes(policy.persistent([result]));
      if (session.isNotEmpty) _addSession(session);
      _publish(snapshot);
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
    final intent = RateRefreshIntent(force: force, full: full);
    final epoch = _rateEpoch;
    _pruneStaleRateWork(epoch);
    if (_rateRefresh case final running?) {
      if (_rateRefreshIntent.dominates(intent)) return running;
      return _queueRefresh(running, intent, epoch);
    }
    return _startRefresh(intent, epoch);
  }

  void _pruneStaleRateWork(int epoch) {
    if (_rateRefresh != null && _rateRefreshEpoch != epoch) {
      _rateRefresh = null;
      _rateRefreshEpoch = -1;
      _rateRefreshIntent = const RateRefreshIntent(force: false, full: false);
    }
    if (_queuedRefresh != null && _queuedRefreshEpoch != epoch) {
      final waiter = _queuedRefreshWaiter;
      _queuedRefresh = null;
      _queuedRefreshWaiter = null;
      _queuedRefreshEpoch = -1;
      _queuedRefreshIntent = const RateRefreshIntent(force: false, full: false);
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete(
          const RateRefreshResult(RateRefreshStatus.superseded, 0),
        );
      }
    }
  }

  Future<RateRefreshResult> _startRefresh(RateRefreshIntent intent, int epoch) {
    final task = _refreshRates(
      force: intent.force,
      full: intent.full,
      epoch: epoch,
    );
    _rateRefresh = task;
    _rateRefreshEpoch = epoch;
    _rateRefreshIntent = intent;
    task.then(
      (_) {
        if (identical(_rateRefresh, task)) {
          _rateRefresh = null;
          _rateRefreshEpoch = -1;
          _rateRefreshIntent = const RateRefreshIntent(
            force: false,
            full: false,
          );
        }
      },
      onError: (Object _, StackTrace _) {
        if (identical(_rateRefresh, task)) {
          _rateRefresh = null;
          _rateRefreshEpoch = -1;
          _rateRefreshIntent = const RateRefreshIntent(
            force: false,
            full: false,
          );
        }
      },
    );
    return task;
  }

  Future<RateRefreshResult> _queueRefresh(
    Future<RateRefreshResult> running,
    RateRefreshIntent intent,
    int epoch,
  ) {
    if (_queuedRefresh case final waiting?) {
      _queuedRefreshIntent = _queuedRefreshIntent.merge(intent);
      return waiting;
    }
    final waiter = Completer<RateRefreshResult>();
    _queuedRefreshWaiter = waiter;
    final waiting = waiter.future;
    _queuedRefresh = waiting;
    _queuedRefreshEpoch = epoch;
    _queuedRefreshIntent = intent;
    running.then(
      (_) => _runQueuedRefresh(waiting, epoch),
      onError: (Object _, StackTrace _) => _runQueuedRefresh(waiting, epoch),
    );
    return waiting;
  }

  void _runQueuedRefresh(Future<RateRefreshResult> waiting, int epoch) {
    if (!identical(_queuedRefresh, waiting)) return;
    _queuedRefresh = null;
    final waiter = _queuedRefreshWaiter;
    if (identical(waiter?.future, waiting)) _queuedRefreshWaiter = null;
    _queuedRefreshEpoch = -1;
    final intent = _queuedRefreshIntent;
    _queuedRefreshIntent = const RateRefreshIntent(force: false, full: false);
    if (_closed || epoch != _rateEpoch || !data.rateSettings.provider.online) {
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete(
          const RateRefreshResult(RateRefreshStatus.superseded, 0),
        );
      }
      return;
    }
    refreshRates(force: intent.force, full: intent.full).then(
      (result) {
        if (!waiter!.isCompleted) waiter.complete(result);
      },
      onError: (Object error, StackTrace stack) {
        if (!waiter!.isCompleted) waiter.completeError(error, stack);
      },
    );
  }

  Future<RateRefreshResult> _refreshRates({
    required bool force,
    required bool full,
    required int epoch,
  }) async {
    final settings = data.rateSettings;
    final provider = settings.provider;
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
      if (!provider.supportsHistorical || full) {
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
      if (_closed || epoch != _rateEpoch) {
        return const RateRefreshResult(RateRefreshStatus.superseded, 0);
      }
      if (!_closed && epoch == _rateEpoch) {
        await _serialize(() async {
          if (epoch != _rateEpoch) return;
          final snapshot = await _local.saveQuotes(
            [],
            check: RateCheck(
              provider.id,
              now,
              check?.day ?? '',
              complete: check?.complete ?? false,
            ),
          );
          if (epoch == _rateEpoch) _publish(snapshot);
        });
      }
      if (_closed || epoch != _rateEpoch) {
        return const RateRefreshResult(RateRefreshStatus.superseded, 0);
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
    await _serialize(() async {
      if (epoch != _rateEpoch) {
        superseded = true;
        return;
      }
      final policy = RateCachePolicy(settings);
      final snapshot = await _local.saveQuotes(
        policy.persistent(dated),
        check: RateCheck(provider.id, now, latest, complete: complete),
      );
      final session = policy.sessionQuotes(dated);
      if (session.isNotEmpty) _addSession(session);
      _publish(snapshot);
      if (epoch != _rateEpoch) superseded = true;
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
