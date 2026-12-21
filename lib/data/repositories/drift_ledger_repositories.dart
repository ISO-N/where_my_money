import 'package:drift/drift.dart' show QueryRow;

import '../../core/errors/app_failure.dart';
import '../../domain/entities/account.dart' as domain;
import '../../domain/entities/account_snapshot.dart';
import '../../domain/entities/category.dart' as domain;
import '../../domain/repositories/account_repository.dart';
import '../../domain/repositories/category_repository.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';

final class DriftAccountRepository implements AccountRepository {
  DriftAccountRepository(this.database) : _dao = LedgerDao(database);
  final AppDatabase database;
  final LedgerDao _dao;
  @override
  Future<domain.Account?> get(String id) async {
    final account = await _dao.account(id);
    return account?.metadata.isDeleted == false ? account : null;
  }

  @override
  Future<List<domain.Account>> list() => _dao.accounts();
  @override
  Stream<List<domain.Account>> watch() => database
      .customSelect(
        'SELECT * FROM accounts WHERE deleted_at IS NULL ORDER BY sort_order, id',
        readsFrom: {database.accounts},
      )
      .watch()
      .map((rows) => rows.map(readAccount).toList());

  @override
  Stream<List<AccountWithBalance>> watchWithBalances() => database
      .customSelect(
        'SELECT a.*, p.balance_minor, p.calculated_at FROM accounts a '
        'LEFT JOIN account_balance_projections p ON p.account_id = a.id '
        "WHERE a.deleted_at IS NULL AND a.kind = 'leaf' "
        'ORDER BY a.sort_order, a.id',
        readsFrom: {database.accounts, database.accountBalanceProjections},
      )
      .watch()
      .map(
        (rows) => rows.map((row) {
          final account = readAccount(row);
          final balance = row.readNullable<int>('balance_minor');
          final calculatedAt = row.readNullable<int>('calculated_at');
          if (balance == null || calculatedAt == null) {
            throw const IntegrityFailure(
              'Leaf account is missing its balance projection.',
            );
          }
          return AccountWithBalance(
            account,
            domain.BalanceProjection(account.id, balance, calculatedAt),
          );
        }).toList(),
      );

  @override
  Future<AccountHierarchy> loadHierarchy() async {
    final rows = await database
        .customSelect(
          'SELECT a.*, p.balance_minor, p.calculated_at FROM accounts a '
          'LEFT JOIN account_balance_projections p ON p.account_id = a.id '
          'WHERE a.deleted_at IS NULL '
          'ORDER BY a.sort_order, a.id',
          readsFrom: {database.accounts, database.accountBalanceProjections},
        )
        .get();
    return _readHierarchy(rows);
  }

  @override
  Stream<AccountHierarchy> watchHierarchy() => database
      .customSelect(
        'SELECT a.*, p.balance_minor, p.calculated_at FROM accounts a '
        'LEFT JOIN account_balance_projections p ON p.account_id = a.id '
        'WHERE a.deleted_at IS NULL '
        'ORDER BY a.sort_order, a.id',
        readsFrom: {database.accounts, database.accountBalanceProjections},
      )
      .watch()
      .map(_readHierarchy);

  AccountHierarchy _readHierarchy(List<QueryRow> rows) {
    final accounts = <domain.Account>[];
    final projections = <domain.BalanceProjection>[];
    for (final row in rows) {
      final account = readAccount(row);
      accounts.add(account);
      final balance = row.readNullable<int>('balance_minor');
      final calculatedAt = row.readNullable<int>('calculated_at');
      if (account.kind == 'group') {
        if (balance != null || calculatedAt != null) {
          throw const IntegrityFailure(
            'Group account must not have an independent balance projection.',
          );
        }
        continue;
      }
      if (balance == null || calculatedAt == null) {
        throw const IntegrityFailure(
          'Leaf account is missing its balance projection.',
        );
      }
      projections.add(
        domain.BalanceProjection(account.id, balance, calculatedAt),
      );
    }
    return AccountHierarchy(accounts: accounts, projections: projections);
  }

  @override
  Future<AccountEditorSnapshot?> loadEditor(String id) =>
      database.transaction(() async {
        final account = await _dao.account(id);
        if (account == null) return null;
        return AccountEditorSnapshot(account, await _dao.opening(id));
      });
}

final class DriftCategoryRepository implements CategoryRepository {
  DriftCategoryRepository(this.database) : _dao = LedgerDao(database);
  final AppDatabase database;
  final LedgerDao _dao;
  @override
  Future<domain.Category?> get(String id) async {
    final category = await _dao.category(id);
    return category?.metadata.isDeleted == false ? category : null;
  }

  @override
  Future<List<domain.Category>> list() => _dao.categories();
  @override
  Stream<List<domain.Category>> watch() => database
      .customSelect(
        'SELECT * FROM transaction_categories WHERE deleted_at IS NULL ORDER BY kind, sort_order, id',
        readsFrom: {database.transactionCategories},
      )
      .watch()
      .map((rows) => rows.map(readCategory).toList());
}
