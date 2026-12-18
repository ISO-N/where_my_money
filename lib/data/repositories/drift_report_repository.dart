import '../../domain/entities/account.dart';
import '../../domain/entities/tag.dart';
import '../../domain/repositories/report_repository.dart';
import '../local/app_database.dart' show AppDatabase;
import '../local/dao/ledger_dao.dart';

final class DriftReportRepository implements ReportRepository {
  const DriftReportRepository(this.database);
  final AppDatabase database;
  @override
  Future<ReportDataSnapshot> loadSnapshot() =>
      database.transaction(readInCurrentTransaction);

  /// For callers that already own the consistent SQLite read transaction.
  Future<ReportDataSnapshot> readInCurrentTransaction() async {
    final accounts =
        (await database.customSelect('SELECT * FROM accounts').get())
            .map(readAccount)
            .toList();
    final categories =
        (await database
                .customSelect('SELECT * FROM transaction_categories')
                .get())
            .map(readCategory)
            .toList();
    final settings =
        (await database
                .customSelect(
                  'SELECT * FROM app_settings WHERE deleted_at IS NULL',
                )
                .get())
            .map(readSetting)
            .toList();
    final rates =
        (await database
                .customSelect(
                  'SELECT * FROM exchange_rates WHERE deleted_at IS NULL',
                )
                .get())
            .map(readExchangeRate)
            .toList();
    final tags =
        (await database
                .customSelect('SELECT * FROM tags WHERE deleted_at IS NULL')
                .get())
            .map(readTag)
            .toList();
    final transactionTags =
        (await database
                .customSelect(
                  'SELECT r.* FROM transaction_tags r JOIN tags g ON g.id = r.tag_id '
                  'WHERE r.deleted_at IS NULL AND g.deleted_at IS NULL',
                )
                .get())
            .map(
              (row) => TagRelation(
                ownerId: row.read<String>('transaction_id'),
                tagId: row.read<String>('tag_id'),
                metadata: readMetadata(row),
              ),
            )
            .toList();
    final transactions =
        (await database
                .customSelect(
                  'SELECT * FROM transactions WHERE deleted_at IS NULL',
                )
                .get())
            .map(readTransaction)
            .toList();
    final projections =
        (await database
                .customSelect('SELECT * FROM account_balance_projections')
                .get())
            .map(
              (r) => BalanceProjection(
                r.read<String>('account_id'),
                r.read<int>('balance_minor'),
                r.read<int>('calculated_at'),
              ),
            )
            .toList();
    return ReportDataSnapshot(
      accounts: accounts,
      categories: categories,
      transactions: transactions,
      projections: projections,
      settings: settings,
      rates: rates,
      tags: tags,
      transactionTags: transactionTags,
    );
  }

  @override
  Stream<void> watchChanges() => database
      .customSelect(
        'SELECT 1',
        readsFrom: {
          database.accounts,
          database.transactionCategories,
          database.transactions,
          database.accountBalanceProjections,
          database.appSettings,
          database.exchangeRates,
          database.tags,
          database.transactionTags,
        },
      )
      .watch()
      .map((_) {});
}
