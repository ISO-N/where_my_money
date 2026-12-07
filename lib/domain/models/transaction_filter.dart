import 'transaction_kind.dart';

/// How the selected tags must match one transaction.
enum TagMatchMode {
  /// The transaction has every selected tag.
  all('包含全部'),

  /// The transaction has at least one selected tag.
  any('包含任一'),

  /// The transaction has none of the selected tags.
  none('均不包含');

  const TagMatchMode(this.label);

  final String label;
}

/// Combined transaction query conditions.
///
/// Account groups and root categories are kept as their own selections so the
/// data layer can expand them with SQL. Date bounds are inclusive local dates
/// in the saved transaction time zone.
class TransactionFilter {
  const TransactionFilter({
    this.startLocalDate,
    this.endLocalDate,
    this.kinds = const <TransactionKind>{},
    this.accountIds = const <int>{},
    this.accountGroupIds = const <int>{},
    this.categoryIds = const <int>{},
    this.categoryRootIds = const <int>{},
    this.tagIds = const <int>{},
    this.tagMatchMode = TagMatchMode.all,
    this.noteKeyword = '',
    this.currencyCodes = const <String>{},
  });

  final String? startLocalDate;
  final String? endLocalDate;
  final Set<TransactionKind> kinds;
  final Set<int> accountIds;
  final Set<int> accountGroupIds;
  final Set<int> categoryIds;
  final Set<int> categoryRootIds;
  final Set<int> tagIds;
  final TagMatchMode tagMatchMode;
  final String noteKeyword;

  /// Currency codes a transaction must use on at least one side.
  ///
  /// A cross currency transfer matches when either its source or its
  /// destination currency is selected, and is still returned and counted once.
  final Set<String> currencyCodes;

  static const TransactionFilter empty = TransactionFilter();

  bool get hasConditions =>
      startLocalDate != null ||
      endLocalDate != null ||
      kinds.isNotEmpty ||
      accountIds.isNotEmpty ||
      accountGroupIds.isNotEmpty ||
      categoryIds.isNotEmpty ||
      categoryRootIds.isNotEmpty ||
      tagIds.isNotEmpty ||
      noteKeyword.trim().isNotEmpty ||
      currencyCodes.isNotEmpty;

  TransactionFilter copyWith({
    String? startLocalDate,
    String? endLocalDate,
    Set<TransactionKind>? kinds,
    Set<int>? accountIds,
    Set<int>? accountGroupIds,
    Set<int>? categoryIds,
    Set<int>? categoryRootIds,
    Set<int>? tagIds,
    TagMatchMode? tagMatchMode,
    String? noteKeyword,
    Set<String>? currencyCodes,
    bool clearStartDate = false,
    bool clearEndDate = false,
    bool clearTags = false,
  }) {
    return TransactionFilter(
      startLocalDate: clearStartDate
          ? null
          : (startLocalDate ?? this.startLocalDate),
      endLocalDate: clearEndDate ? null : (endLocalDate ?? this.endLocalDate),
      kinds: kinds ?? this.kinds,
      accountIds: accountIds ?? this.accountIds,
      accountGroupIds: accountGroupIds ?? this.accountGroupIds,
      categoryIds: categoryIds ?? this.categoryIds,
      categoryRootIds: categoryRootIds ?? this.categoryRootIds,
      tagIds: clearTags ? const <int>{} : (tagIds ?? this.tagIds),
      tagMatchMode: tagMatchMode ?? this.tagMatchMode,
      noteKeyword: noteKeyword ?? this.noteKeyword,
      currencyCodes: currencyCodes ?? this.currencyCodes,
    );
  }
}
