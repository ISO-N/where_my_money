import '../entities/account.dart';
import '../entities/account_snapshot.dart';

abstract interface class AccountRepository {
  Future<Account?> get(AccountId id);
  Future<List<Account>> list();
  Stream<List<Account>> watch();
  Stream<List<AccountWithBalance>> watchWithBalances();

  /// Includes tombstones so an editor can distinguish deleted from missing.
  Future<AccountEditorSnapshot?> loadEditor(AccountId id);
}
