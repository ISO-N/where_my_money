import 'dart:convert';

import 'package:drift/drift.dart' show QueryRow, Variable;

import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/entities/account.dart';
import '../../domain/entities/logical_transaction.dart';
import '../../domain/entities/reconciliation.dart';
import '../../domain/repositories/account_reconciliation_repository.dart';
import '../../domain/value_objects/revision.dart';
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
            'SELECT a.*, '
            's.value_json AS timezone_json, '
            '(SELECT COUNT(*) FROM transactions ut '
            'WHERE ut.deleted_at IS NULL '
            "AND (ut.account_id = a.id OR (ut.kind = 'transfer' AND ut.counter_account_id = a.id)) "
            'AND (a.reconciled_until_at IS NULL OR ut.occurred_at > a.reconciled_until_at)) '
            'AS unreconciled_count, '
            'tr.id AS tx_id, '
            'tr.creation_hash AS tx_creation_hash, '
            'tr.kind AS tx_kind, '
            'tr.account_id AS tx_account_id, '
            'tr.currency_code AS tx_currency_code, '
            'tr.amount_minor AS tx_amount_minor, '
            'tr.counter_account_id AS tx_counter_account_id, '
            'tr.counter_currency_code AS tx_counter_currency_code, '
            'tr.counter_amount_minor AS tx_counter_amount_minor, '
            'tr.category_id AS tx_category_id, '
            'tr.occurred_at AS tx_occurred_at, '
            'tr.utc_offset_minutes AS tx_utc_offset_minutes, '
            'tr.note AS tx_note, '
            'tr.hide_amount AS tx_hide_amount, '
            'tr.scheduled_occurrence_id AS tx_scheduled_occurrence_id, '
            'tr.created_at AS tx_created_at, '
            'tr.updated_at AS tx_updated_at, '
            'tr.deleted_at AS tx_deleted_at, '
            'tr.revision AS tx_revision, '
            'p.currency_code AS posting_currency, '
            'p.delta_minor AS posting_delta, '
            'p.leg AS posting_leg '
            'FROM accounts a '
            'LEFT JOIN app_settings s '
            "ON s.setting_key = 'ledger.timezone' AND s.deleted_at IS NULL "
            'LEFT JOIN account_postings p ON p.account_id = a.id '
            'LEFT JOIN transactions tr ON tr.id = p.transaction_id '
            'WHERE a.id = ? '
            'ORDER BY tr.occurred_at ASC, tr.id ASC',
            variables: [Variable<String>(query.accountId)],
            readsFrom: {
              database.accounts,
              database.transactions,
              database.appSettings,
            },
          )
          .watch()
          .map(_statementFromRows(query));

  @override
  Future<int> unreconciledCount(String accountId) =>
      database.transaction(() => _loadUnreconciledCount(accountId));

  @override
  Stream<int> watchUnreconciledCount(String accountId) => database
      .customSelect(
        'SELECT a.deleted_at, a.kind, '
        '(SELECT COUNT(*) FROM transactions t '
        'WHERE t.deleted_at IS NULL '
        "AND (t.account_id = a.id OR (t.kind = 'transfer' AND t.counter_account_id = a.id)) "
        'AND (a.reconciled_until_at IS NULL OR t.occurred_at > a.reconciled_until_at)) '
        'AS unreconciled_count '
        'FROM accounts a WHERE a.id = ?',
        variables: [Variable<String>(accountId)],
        readsFrom: {database.transactions, database.accounts},
      )
      .watch()
      .map((rows) {
        if (rows.isEmpty) {
          throw const ReferenceNotFound('Account not found.', field: 'account');
        }
        final row = rows.single;
        if (row.readNullable<int>('deleted_at') != null) {
          throw const ReferenceDeleted('Account is deleted.', field: 'account');
        }
        if (row.read<String>('kind') != 'leaf') {
          throw const ValidationFailure(
            'Reconciliation is only supported for leaf accounts.',
            field: 'account',
          );
        }
        return row.read<int>('unreconciled_count');
      });

  AccountStatement Function(List<QueryRow>) _statementFromRows(
    AccountStatementQuery query,
  ) => (rows) {
    if (rows.isEmpty) {
      throw const ReferenceNotFound('Account not found.', field: 'account');
    }
    final account = readAccount(rows.first);
    if (account.metadata.isDeleted) {
      throw const ReferenceDeleted('Account is deleted.', field: 'account');
    }
    if (account.kind != 'leaf') {
      throw const ValidationFailure(
        'Statements are only supported for leaf accounts.',
        field: 'account',
      );
    }
    final timezoneName = query.timezone ?? _statementTimezone(rows.first);
    final calendar = LedgerCalendar(timezoneName);
    final startInclusive = query.startDate == null
        ? null
        : calendar.startOfDate(query.startDate!);
    final endExclusive = query.endDateExclusive == null
        ? null
        : calendar.startOfDate(query.endDateExclusive!);
    final postings = <AccountPosting>[];
    for (final row in rows) {
      if (row.readNullable<String>('tx_id') == null) continue;
      final transaction = _readStatementTransaction(row);
      final currencyCode = row.readNullable<String>('posting_currency');
      final deltaMinor = row.readNullable<int>('posting_delta');
      final leg = row.readNullable<String>('posting_leg');
      if (currencyCode == null || deltaMinor == null || leg == null) {
        throw const IntegrityFailure(
          'Statement posting is missing its projection fields.',
        );
      }
      postings.add(
        AccountPosting(
          transaction: transaction,
          accountId: query.accountId,
          currencyCode: currencyCode,
          deltaMinor: deltaMinor,
          direction: _direction(transaction, leg),
        ),
      );
    }
    return computeAccountStatement(
      account: account,
      postings: postings,
      startInclusive: startInclusive,
      endExclusive: endExclusive,
      unreconciledCount: rows.first.read<int>('unreconciled_count'),
    );
  };

  String _statementTimezone(QueryRow row) {
    final encoded = row.readNullable<String>('timezone_json');
    if (encoded == null) {
      throw const IntegrityFailure(
        'Ledger timezone is required for statement date ranges.',
      );
    }
    try {
      final value = jsonDecode(encoded);
      if (value is String) return value;
    } on FormatException {
      // Reported as an integrity failure below.
    }
    throw const IntegrityFailure(
      'Ledger timezone is required for statement date ranges.',
    );
  }

  LogicalTransaction _readStatementTransaction(QueryRow row) =>
      LogicalTransaction(
        metadata: RowMetadata(
          id: row.read<String>('tx_id'),
          createdAt: row.read<int>('tx_created_at'),
          updatedAt: row.read<int>('tx_updated_at'),
          revision: row.read<int>('tx_revision'),
          deletedAt: row.readNullable<int>('tx_deleted_at'),
        ),
        creationHash: row.read<String>('tx_creation_hash'),
        details: TransactionDetails(
          kind: TransactionKind.values.byName(row.read<String>('tx_kind')),
          accountId: row.read<String>('tx_account_id'),
          currencyCode: row.read<String>('tx_currency_code'),
          amountMinor: row.read<int>('tx_amount_minor'),
          counterAccountId: row.readNullable<String>('tx_counter_account_id'),
          counterCurrencyCode: row.readNullable<String>(
            'tx_counter_currency_code',
          ),
          counterAmountMinor: row.readNullable<int>('tx_counter_amount_minor'),
          categoryId: row.readNullable<String>('tx_category_id'),
          occurredAt: row.read<int>('tx_occurred_at'),
          utcOffsetMinutes: row.read<int>('tx_utc_offset_minutes'),
          note: row.read<String>('tx_note'),
          hideAmount: row.read<int>('tx_hide_amount') == 1,
          scheduledOccurrenceId: row.readNullable<String>(
            'tx_scheduled_occurrence_id',
          ),
        ),
      );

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
