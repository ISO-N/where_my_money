import '../entities/account_snapshot.dart';
import '../entities/logical_transaction.dart';
import '../value_objects/gallery_query.dart';
import '../value_objects/transaction_query.dart';

abstract interface class LedgerQueries {
  Stream<Page<LogicalTransaction>> watchTransactions(TransactionQuery query);
  Future<Page<LogicalTransaction>> transactions(TransactionQuery query);

  /// Includes tombstones so details can explain an already-deleted transaction.
  Stream<LogicalTransaction?> watchTransaction(String id);
  Stream<List<AccountWithBalance>> watchAccounts(AccountQuery query);
  Stream<Page<AccountPosting>> watchAccountPostings(
    String accountId,
    TransactionQuery query,
  );
  Future<Page<AccountPosting>> accountPostings(
    String accountId,
    TransactionQuery query,
  );
  Stream<GalleryPage> watchGallery(GalleryQuery query);
  Future<GalleryPage> gallery(GalleryQuery query);
}
