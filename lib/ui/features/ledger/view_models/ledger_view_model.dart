import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_record.dart';

/// State for the ledger list.
class LedgerViewModel extends ChangeNotifier {
  LedgerViewModel({
    required this.store,
    TransactionFilter initialFilter = TransactionFilter.empty,
  }) : _filter = initialFilter;

  static const int pageSize = 30;

  final LedgerStore store;

  final List<TransactionListItem> _items = <TransactionListItem>[];
  TransactionFilter _filter;
  TransactionCursor? _cursor;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _initialized = false;
  bool _hasAccounts = false;
  Map<int, String> _tagNames = const <int, String>{};
  Object? _error;

  List<TransactionListItem> get items =>
      List<TransactionListItem>.unmodifiable(_items);

  TransactionFilter get filter => _filter;

  bool get isLoading => _loading;

  bool get isLoadingMore => _loadingMore;

  bool get hasMore => _hasMore;

  bool get hasAccounts => _hasAccounts;

  bool get isInitialLoad => _loading && !_initialized && _items.isEmpty;

  Object? get error => _error;

  bool get filterActive => _filter.hasConditions;

  String get filterSummary {
    final parts = <String>[];
    final start = _filter.startLocalDate;
    final end = _filter.endLocalDate;
    if (start != null || end != null) {
      parts.add('日期 ${start ?? '最早'} ~ ${end ?? '最新'}');
    }
    if (_filter.kinds.isNotEmpty) {
      parts.add('类型 ${_filter.kinds.map((kind) => kind.label).join('、')}');
    }
    final accountSelection =
        _filter.accountIds.length + _filter.accountGroupIds.length;
    if (accountSelection > 0) {
      parts.add('账户 $accountSelection 项');
    }
    final categorySelection =
        _filter.categoryIds.length + _filter.categoryRootIds.length;
    if (categorySelection > 0) {
      parts.add('分类 $categorySelection 项');
    }
    if (_filter.tagIds.isNotEmpty) {
      final names = <String>[
        for (final id in _filter.tagIds) _tagNames[id] ?? '已删除标签',
      ];
      parts.add('标签 ${names.join('、')}（${_filter.tagMatchMode.label}）');
    }
    final note = _filter.noteKeyword.trim();
    if (note.isNotEmpty) {
      parts.add('备注包含「$note」');
    }
    return parts.join(' · ');
  }

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await refresh();
  }

  Future<void> refresh() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final accounts = await store.accounts.loadAccounts();
      _hasAccounts = accounts.isNotEmpty;
      final tags = await store.tags.loadTags();
      _tagNames = <int, String>{for (final tag in tags) tag.id: tag.name};
      final page = await store.transactions.loadPage(
        filter: _filter,
        limit: pageSize,
      );
      _items
        ..clear()
        ..addAll(page.items);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
    } on Object catch (error) {
      _error = error;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> loadMore() async {
    final cursor = _cursor;
    if (_loadingMore || !_hasMore || cursor == null) {
      return;
    }
    _loadingMore = true;
    notifyListeners();
    try {
      final page = await store.transactions.loadPage(
        filter: _filter,
        cursor: cursor,
        limit: pageSize,
      );
      _items.addAll(page.items);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
    } on Object catch (error) {
      _error = error;
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  Future<void> applyFilter(TransactionFilter filter) async {
    _filter = filter;
    await refresh();
  }

  Future<void> clearFilter() async {
    _filter = TransactionFilter.empty;
    await refresh();
  }

  /// Reloads after a write and reports why a refresh failed.
  Future<String?> refreshAfterWrite() async {
    await refresh();
    final currentError = _error;
    if (currentError is LedgerFailure) {
      return currentError.message;
    }
    if (currentError != null) {
      return '流水已保存，但列表刷新失败';
    }
    return null;
  }
}
