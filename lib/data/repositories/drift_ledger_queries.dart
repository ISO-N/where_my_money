import 'package:drift/drift.dart' show Variable;

import '../../core/ids/uuid_v7_generator.dart';
import '../../domain/entities/account_snapshot.dart';
import '../../domain/entities/logical_transaction.dart';
import '../../domain/repositories/ledger_queries.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../local/app_database.dart' show AppDatabase;
import '../local/dao/ledger_dao.dart';
import 'drift_ledger_repositories.dart';
import 'drift_transaction_filter.dart';

final class DriftLedgerQueries implements LedgerQueries {
  const DriftLedgerQueries(this.database);
  final AppDatabase database;

  Stream<void> _changes() => database
      .customSelect(
        'SELECT 1',
        readsFrom: {
          database.transactions,
          database.transactionCategories,
          database.appSettings,
          database.transactionTags,
          database.tags,
        },
      )
      .watch()
      .map((_) {});

  @override
  Stream<Page<LogicalTransaction>> watchTransactions(TransactionQuery query) =>
      _changes().asyncMap((_) => transactions(query));
  @override
  Future<Page<LogicalTransaction>> transactions(
    TransactionQuery query,
  ) => database.transaction(() async {
    final filter = await buildTransactionFilterSql(database, query);
    final rows = await database
        .customSelect(
          'SELECT t.* FROM transactions t WHERE ${filter.where} ORDER BY t.occurred_at DESC, t.id DESC LIMIT ?',
          variables: [...filter.variables, Variable(query.limit + 1)],
        )
        .get();
    return _page(rows.map(readTransaction).toList(), query.limit, (t) => t);
  });

  @override
  Stream<LogicalTransaction?> watchTransaction(String id) {
    UuidV7.parse(id);
    return database
        .customSelect(
          'SELECT * FROM transactions WHERE id = ?',
          variables: [Variable(id)],
          readsFrom: {database.transactions},
        )
        .watch()
        .map((rows) => rows.isEmpty ? null : readTransaction(rows.single));
  }

  @override
  Stream<List<AccountWithBalance>> watchAccounts(AccountQuery query) =>
      DriftAccountRepository(database).watchWithBalances().map(
        (rows) => rows
            .where(
              (row) =>
                  (query.includeHidden || !row.account.details.isHidden) &&
                  (query.ids.isEmpty || query.ids.contains(row.account.id)),
            )
            .toList(),
      );

  @override
  Stream<Page<AccountPosting>> watchAccountPostings(
    String accountId,
    TransactionQuery query,
  ) => _changes().asyncMap((_) => accountPostings(accountId, query));
  @override
  Future<Page<AccountPosting>> accountPostings(
    String accountId,
    TransactionQuery query,
  ) => database.transaction(() async {
    UuidV7.parse(accountId);
    final filter = await buildTransactionFilterSql(database, query);
    final rows = await database
        .customSelect(
          'SELECT t.*, p.currency_code AS posting_currency, p.delta_minor, p.leg FROM account_postings p JOIN transactions t ON t.id = p.transaction_id WHERE p.account_id = ? AND ${filter.where} ORDER BY t.occurred_at DESC, t.id DESC LIMIT ?',
          variables: [
            Variable(accountId),
            ...filter.variables,
            Variable(query.limit + 1),
          ],
        )
        .get();
    final items = rows.map((row) {
      final t = readTransaction(row);
      return AccountPosting(
        transaction: t,
        accountId: accountId,
        currencyCode: row.read<String>('posting_currency'),
        deltaMinor: row.read<int>('delta_minor'),
        direction: switch (t.details.kind) {
          TransactionKind.opening => PostingDirection.opening,
          TransactionKind.income => PostingDirection.income,
          TransactionKind.expense => PostingDirection.expense,
          TransactionKind.transfer =>
            row.read<String>('leg') == 'counter'
                ? PostingDirection.transferIn
                : PostingDirection.transferOut,
        },
      );
    }).toList();
    return _page(items, query.limit, (p) => p.transaction);
  });

  Page<T> _page<T>(
    List<T> rows,
    int limit,
    LogicalTransaction Function(T) transaction,
  ) {
    final more = rows.length > limit;
    final items = rows.take(limit).toList();
    final last = items.isEmpty ? null : transaction(items.last);
    return Page(
      items,
      more && last != null
          ? TransactionCursor(last.details.occurredAt, last.id)
          : null,
    );
  }
}
