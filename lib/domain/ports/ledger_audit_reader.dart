import '../entities/account.dart';
import '../entities/balance_audit.dart';
import '../entities/category.dart';
import '../entities/logical_transaction.dart';
import '../entities/tag.dart';

/// Default page size for cursor-paginated full-ledger audits.
///
/// The audit fold keeps only per-account aggregates and the current opening
/// identity, so this bounds the number of fact rows held by the data adapter
/// and domain reader at any point.
const ledgerAuditPageSize = 256;

/// Stable keyset cursor for independent per-table audit streams.
///
/// Each table advances by its primary key; `done` prevents re-reading an
/// exhausted table on later pages. An initial cursor has every table active
/// and no `after` key.
final class LedgerAuditCursor {
  const LedgerAuditCursor({
    this.accountAfterId,
    this.categoryAfterId,
    this.tagAfterId,
    this.transactionAfterId,
    this.projectionAfterId,
    this.accountsDone = false,
    this.categoriesDone = false,
    this.tagsDone = false,
    this.transactionsDone = false,
    this.projectionsDone = false,
  });

  static const start = LedgerAuditCursor();

  final String? accountAfterId;
  final String? categoryAfterId;
  final String? tagAfterId;
  final String? transactionAfterId;
  final String? projectionAfterId;
  final bool accountsDone;
  final bool categoriesDone;
  final bool tagsDone;
  final bool transactionsDone;
  final bool projectionsDone;

  bool get isComplete =>
      accountsDone &&
      categoriesDone &&
      tagsDone &&
      transactionsDone &&
      projectionsDone;

  LedgerAuditCursor copyWith({
    String? accountAfterId,
    String? categoryAfterId,
    String? tagAfterId,
    String? transactionAfterId,
    String? projectionAfterId,
    bool? accountsDone,
    bool? categoriesDone,
    bool? tagsDone,
    bool? transactionsDone,
    bool? projectionsDone,
  }) => LedgerAuditCursor(
    accountAfterId: accountAfterId ?? this.accountAfterId,
    categoryAfterId: categoryAfterId ?? this.categoryAfterId,
    tagAfterId: tagAfterId ?? this.tagAfterId,
    transactionAfterId: transactionAfterId ?? this.transactionAfterId,
    projectionAfterId: projectionAfterId ?? this.projectionAfterId,
    accountsDone: accountsDone ?? this.accountsDone,
    categoriesDone: categoriesDone ?? this.categoriesDone,
    tagsDone: tagsDone ?? this.tagsDone,
    transactionsDone: transactionsDone ?? this.transactionsDone,
    projectionsDone: projectionsDone ?? this.projectionsDone,
  );
}

/// One bounded page from each active table in a [LedgerAuditCursor].
final class LedgerAuditPage {
  LedgerAuditPage({
    Iterable<Account> accounts = const [],
    Iterable<Category> categories = const [],
    Iterable<Tag> tags = const [],
    Iterable<LogicalTransaction> transactions = const [],
    Iterable<BalanceProjection> projections = const [],
    Iterable<AuditIssue> issues = const [],
    this.next,
  }) : accounts = List.unmodifiable(accounts),
       categories = List.unmodifiable(categories),
       tags = List.unmodifiable(tags),
       transactions = List.unmodifiable(transactions),
       projections = List.unmodifiable(projections),
       issues = List.unmodifiable(issues);

  final List<Account> accounts;
  final List<Category> categories;
  final List<Tag> tags;
  final List<LogicalTransaction> transactions;
  final List<BalanceProjection> projections;
  final List<AuditIssue> issues;
  final LedgerAuditCursor? next;
}

/// Read-only source of bounded audit pages plus non-row integrity diagnostics.
abstract interface class LedgerAuditPageReader {
  Future<LedgerAuditPage> auditPage(
    LedgerAuditCursor cursor, {
    required int limit,
  });

  /// Foreign-key, SQLite integrity, orphan relation and template/occurrence
  /// diagnostics that are not regular business fact rows.
  Future<List<AuditIssue>> auditIntegrityIssues();
}
