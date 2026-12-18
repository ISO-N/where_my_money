import 'package:drift/drift.dart' show Variable;

import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/entities/account.dart';
import '../../domain/entities/logical_transaction.dart';
import '../../domain/entities/reconciliation.dart';
import '../../domain/repositories/account_reconciliation_repository.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../local/app_database.dart' show AppDatabase;
import '../local/dao/ledger_dao.dart';

final class DriftAccountReconciliationRepository
    implements AccountReconciliationRepository {
  DriftAccountReconciliationRepository(this.database);

  final AppDatabase database;

  @override
  Future<AccountStatement> statement(AccountStatementQuery query) =>
      database.transaction(() => _loadStatement(query));

  @override
  Stream<AccountStatement> watchStatement(AccountStatementQuery query) =>
      database
          .customSelect(
            'SELECT 1',
            readsFrom: {
              database.transactions,
              database.accounts,
              database.appSettings,
            },
          )
          .watch()
          .asyncMap((_) => statement(query));

  @override
  Future<int> unreconciledCount(String accountId) =>
      database.transaction(() => _loadUnreconciledCount(accountId));

  @override
  Stream<int> watchUnreconciledCount(String accountId) => database
      .customSelect(
        'SELECT 1',
        readsFrom: {database.transactions, database.accounts},
      )
      .watch()
      .asyncMap((_) => unreconciledCount(accountId));

  Future<AccountStatement> _loadStatement(AccountStatementQuery query) async {
    final dao = LedgerDao(database);
    final account = await _liveLeaf(dao, query.accountId);
    final timezone = await _timezone(dao, query.timezone);
    final calendar = LedgerCalendar(timezone);
    final startInclusive = query.startDate == null
        ? null
        : calendar.startOfDate(query.startDate!);
    final endExclusive = query.endDateExclusive == null
        ? null
        : calendar.startOfDate(query.endDateExclusive!);
    final rows = await database
        .customSelect(
          'SELECT t.*, p.currency_code AS posting_currency, '
          'p.delta_minor AS posting_delta, p.leg AS posting_leg '
          'FROM account_postings p JOIN transactions t ON t.id = p.transaction_id '
          'WHERE p.account_id = ? '
          '${endExclusive == null ? '' : 'AND p.occurred_at < ? '}'
          'ORDER BY t.occurred_at ASC, t.id ASC',
          variables: [
            Variable<String>(query.accountId),
            if (endExclusive != null) Variable<int>(endExclusive),
          ],
        )
        .get();
    final postings = rows.map((row) {
      final transaction = readTransaction(row);
      return AccountPosting(
        transaction: transaction,
        accountId: query.accountId,
        currencyCode: row.read<String>('posting_currency'),
        deltaMinor: row.read<int>('posting_delta'),
        direction: _direction(transaction, row.read<String>('posting_leg')),
      );
    }).toList();
    final unreconciled = await _countUnreconciled(account);
    return computeAccountStatement(
      account: account,
      postings: postings,
      startInclusive: startInclusive,
      endExclusive: endExclusive,
      unreconciledCount: unreconciled,
    );
  }

  Future<int> _loadUnreconciledCount(String accountId) async {
    final dao = LedgerDao(database);
    final account = await _liveLeaf(dao, accountId);
    return _countUnreconciled(account);
  }

  Future<Account> _liveLeaf(LedgerDao dao, String accountId) async {
    final account = await dao.account(accountId);
    if (account == null) {
      throw const ReferenceNotFound('Account not found.', field: 'account');
    }
    if (account.metadata.isDeleted) {
      throw const ReferenceDeleted('Account is deleted.', field: 'account');
    }
    if (account.kind != 'leaf') {
      throw const ValidationFailure(
        'Statements are only supported for leaf accounts.',
        field: 'account',
      );
    }
    return account;
  }

  Future<String> _timezone(LedgerDao dao, String? requested) async {
    if (requested != null) return requested;
    final setting = await dao.setting('ledger.timezone');
    if (setting == null || setting.value is! String) {
      throw const IntegrityFailure(
        'Ledger timezone is required for statement date ranges.',
      );
    }
    return setting.value as String;
  }

  Future<int> _countUnreconciled(Account account) async {
    final watermark = account.reconciledUntilAt;
    final rows = await database
        .customSelect(
          'SELECT COUNT(*) AS n FROM transactions t '
          'WHERE t.deleted_at IS NULL '
          "AND (t.account_id = ? OR (t.kind = 'transfer' AND t.counter_account_id = ?)) "
          '${watermark == null ? '' : 'AND t.occurred_at > ?'}',
          variables: [
            Variable<String>(account.id),
            Variable<String>(account.id),
            if (watermark != null) Variable<int>(watermark),
          ],
        )
        .getSingle();
    return rows.read<int>('n');
  }
}

PostingDirection _direction(LogicalTransaction transaction, String leg) =>
    switch (transaction.details.kind) {
      TransactionKind.opening => PostingDirection.opening,
      TransactionKind.income => PostingDirection.income,
      TransactionKind.expense => PostingDirection.expense,
      TransactionKind.transfer =>
        leg == 'counter'
            ? PostingDirection.transferIn
            : PostingDirection.transferOut,
    };
