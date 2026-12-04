import 'transaction_kind.dart';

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
    this.noteKeyword = '',
  });

  final String? startLocalDate;
  final String? endLocalDate;
  final Set<TransactionKind> kinds;
  final Set<int> accountIds;
  final Set<int> accountGroupIds;
  final Set<int> categoryIds;
  final Set<int> categoryRootIds;
  final String noteKeyword;

  static const TransactionFilter empty = TransactionFilter();

  bool get hasConditions =>
      startLocalDate != null ||
      endLocalDate != null ||
      kinds.isNotEmpty ||
      accountIds.isNotEmpty ||
      accountGroupIds.isNotEmpty ||
      categoryIds.isNotEmpty ||
      categoryRootIds.isNotEmpty ||
      noteKeyword.trim().isNotEmpty;

  TransactionFilter copyWith({
    String? startLocalDate,
    String? endLocalDate,
    Set<TransactionKind>? kinds,
    Set<int>? accountIds,
    Set<int>? accountGroupIds,
    Set<int>? categoryIds,
    Set<int>? categoryRootIds,
    String? noteKeyword,
    bool clearStartDate = false,
    bool clearEndDate = false,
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
      noteKeyword: noteKeyword ?? this.noteKeyword,
    );
  }
}
