import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../../domain/repositories/transaction_repository.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_filter.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../core/async_part.dart';

/// State for the ledger list.
class LedgerViewModel extends ChangeNotifier {
  LedgerViewModel({
    required this.accounts,
    required this.tags,
    required this.transactions,
    TransactionFilter initialFilter = TransactionFilter.empty,
  }) : _filter = initialFilter;

  static const int pageSize = 30;

  final AccountRepository accounts;
  final TagRepository tags;
  final TransactionRepository transactions;

  AsyncPart<List<TransactionListItem>> _part =
      const AsyncPart<List<TransactionListItem>>.idle();
  TransactionFilter _filter;
  TransactionCursor? _cursor;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _initialized = false;
  bool _hasAccounts = false;
  Map<int, String> _tagNames = const <int, String>{};
  bool _selectionMode = false;
  final Set<int> _selectedIds = <int>{};
  Map<int, TransactionListItem> _selectedItems =
      const <int, TransactionListItem>{};
  int _generation = 0;

  List<TransactionListItem> get items => List<TransactionListItem>.unmodifiable(
    _part.value ?? const <TransactionListItem>[],
  );

  /// Loading, failure and last page of the list.
  AsyncPart<List<TransactionListItem>> get part => _part;

  TransactionFilter get filter => _filter;

  bool get isLoading => _part.isLoading;

  bool get isLoadingMore => _loadingMore;

  bool get hasMore => _hasMore;

  bool get hasAccounts => _hasAccounts;

  bool get isInitialLoad => _part.isInitialLoad;

  Object? get error => _part.error;

  bool get filterActive => _filter.hasConditions;

  /// Whether the list is in history multi-select mode.
  bool get isSelectionMode => _selectionMode;

  /// Deduplicated identity of the selected transactions, including rows that
  /// are no longer loaded after a refresh.
  Set<int> get selectedIds => Set<int>.unmodifiable(_selectedIds);

  int get selectedCount => _selectedIds.length;

  bool get hasSelection => _selectedIds.isNotEmpty;

  bool isSelected(int transactionId) => _selectedIds.contains(transactionId);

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
    if (_filter.currencyCodes.isNotEmpty) {
      final codes = _filter.currencyCodes.toList()..sort();
      parts.add('币种 ${codes.join('、')}');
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
    final generation = ++_generation;
    _part = _part.withLoading();
    notifyListeners();
    try {
      // The empty state only needs existence. Reading every balance here would
      // cost one row per transaction on every refresh, including the refresh
      // after each write.
      final hasAccounts = await accounts.hasAccounts();
      final allTags = await tags.loadTags();
      final page = await transactions.loadPage(
        filter: _filter,
        limit: pageSize,
      );
      if (generation != _generation) {
        // A newer request already replaced this one; never let a stale page
        // repopulate the list.
        return;
      }
      _hasAccounts = hasAccounts;
      _tagNames = <int, String>{for (final tag in allTags) tag.id: tag.name};
      _part = AsyncPart<List<TransactionListItem>>.ready(page.items);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
      _rememberSelected(page.items);
    } on Object catch (error) {
      if (generation == _generation) {
        _part = _part.withFailure(error);
      }
    } finally {
      if (generation == _generation) {
        notifyListeners();
      }
    }
  }

  Future<void> loadMore() async {
    final cursor = _cursor;
    if (_loadingMore || !_hasMore || cursor == null) {
      return;
    }
    final generation = _generation;
    _loadingMore = true;
    notifyListeners();
    try {
      final page = await transactions.loadPage(
        filter: _filter,
        cursor: cursor,
        limit: pageSize,
      );
      if (generation != _generation) {
        // The filter or a write already reloaded the first page.
        return;
      }
      final items = <TransactionListItem>[
        ..._part.value ?? const <TransactionListItem>[],
      ];
      final known = <int>{for (final item in items) item.record.id};
      for (final item in page.items) {
        if (known.add(item.record.id)) {
          items.add(item);
        }
      }
      _part = AsyncPart<List<TransactionListItem>>.ready(items);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
      _rememberSelected(page.items);
    } on Object catch (error) {
      if (generation == _generation) {
        _part = _part.withFailure(error);
      }
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<void> applyFilter(TransactionFilter filter) async {
    _filter = filter;
    // Applying a new filter drops the old selection; only cancelling the filter
    // page keeps it.
    clearSelection();
    await refresh();
  }

  Future<void> clearFilter() async {
    _filter = TransactionFilter.empty;
    clearSelection();
    await refresh();
  }

  void setSelectionMode(bool enabled) {
    if (_selectionMode == enabled) {
      return;
    }
    _selectionMode = enabled;
    if (!enabled) {
      _selectedIds.clear();
      _selectedItems = const <int, TransactionListItem>{};
    }
    notifyListeners();
  }

  /// Enters selection mode with an empty selection.
  void beginSelection() => setSelectionMode(true);

  /// Leaves selection mode and clears the selection.
  void endSelection() => setSelectionMode(false);

  void clearSelection() {
    if (_selectedIds.isEmpty && _selectedItems.isEmpty) {
      if (_selectionMode) {
        _selectedIds.clear();
      }
      return;
    }
    _selectedIds.clear();
    _selectedItems = const <int, TransactionListItem>{};
    notifyListeners();
  }

  /// Toggles one transaction identity, keeping the minimum display information
  /// so a row that disappears from the current page can still be reported.
  void toggleSelection(TransactionListItem item) {
    final id = item.record.id;
    if (!_selectedIds.remove(id)) {
      _selectedIds.add(id);
      _selectedItems = <int, TransactionListItem>{..._selectedItems, id: item};
    }
    notifyListeners();
  }

  /// Drops one identity from the selection, e.g. after it was reported missing.
  void deselect(int transactionId) {
    if (!_selectedIds.remove(transactionId)) {
      return;
    }
    _selectedItems = <int, TransactionListItem>{
      for (final entry in _selectedItems.entries)
        if (entry.key != transactionId) entry.key: entry.value,
    };
    notifyListeners();
  }

  void _rememberSelected(List<TransactionListItem> items) {
    if (_selectedIds.isEmpty) {
      return;
    }
    var changed = false;
    final next = <int, TransactionListItem>{..._selectedItems};
    for (final item in items) {
      if (_selectedIds.contains(item.record.id) &&
          next[item.record.id] != item) {
        next[item.record.id] = item;
        changed = true;
      }
    }
    if (changed) {
      _selectedItems = next;
    }
  }

  /// Tags present on any selected transaction, including hidden ones.
  ///
  /// Used as the candidate range of the batch "remove tags" picker, which must
  /// offer exactly what the selection already references.
  Future<List<TransactionTag>> selectedTagUnion() async {
    final byId = <int, TransactionTag>{};
    for (final id in _selectedIds) {
      final cached = _selectedItems[id];
      final tags =
          cached?.tags ??
          (await transactions.findTransaction(id))?.tags ??
          const <TransactionTag>[];
      for (final tag in tags) {
        byId[tag.id] = tag;
      }
    }
    final result = byId.values.toList()
      ..sort((a, b) {
        final byGroup = a.groupId.compareTo(b.groupId);
        if (byGroup != 0) {
          return byGroup;
        }
        return a.sortOrder.compareTo(b.sortOrder);
      });
    return result;
  }

  /// Reloads after a write and reports why a refresh failed.
  Future<String?> refreshAfterWrite() async {
    await refresh();
    final currentError = _part.error;
    if (currentError is LedgerFailure) {
      return currentError.message;
    }
    if (currentError != null) {
      return '流水已保存，但列表刷新失败';
    }
    return null;
  }
}
