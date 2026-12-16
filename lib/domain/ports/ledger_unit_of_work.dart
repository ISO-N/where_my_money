import '../entities/account.dart';
import '../entities/app_setting.dart';
import '../entities/category.dart';
import '../value_objects/reference_report.dart';
import '../value_objects/revision.dart';

abstract interface class LedgerUnitOfWork {
  Future<T> run<T>(Future<T> Function(LedgerTx tx) body);
}

/// Only valid during run(). Contains typed operations, never SQL or a database.
abstract interface class LedgerTx {
  MutationStamp prepareMutation(Iterable<RowMetadata> existing);
  Future<bool> isEmpty();
  Future<Account?> account(AccountId id);
  Future<List<Account>> accounts({bool includeDeleted = false});
  Future<Category?> category(CategoryId id);
  Future<List<Category>> categories({bool includeDeleted = false});
  Future<AppSetting?> setting(String key);
  Future<List<AppSetting>> settings({bool includeDeleted = false});
  Future<OpeningTransaction?> opening(AccountId id);
  Future<BalanceProjection?> projection(AccountId id);
  Future<List<RowMetadata>> transactionTagRelations(String transactionId);
  Future<void> deleteTransactionTag(RowMetadata relation, MutationStamp stamp);
  Future<bool> accountCurrencyReferenced(AccountId id);
  Future<ReferenceReport> accountReferences(AccountId id);
  Future<ReferenceReport> categoryReferences(Set<CategoryId> ids);
  Future<void> insertAccount(
    AccountId id,
    AccountDetails details,
    MutationStamp stamp,
  );
  Future<void> updateAccount(
    Account account,
    AccountDetails details,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteAccount(
    Account account,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> insertOpening(OpeningTransaction opening, MutationStamp stamp);
  Future<void> updateOpening(
    OpeningTransaction opening,
    int amountMinor,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteOpening(OpeningTransaction opening, MutationStamp stamp);
  Future<void> writeProjection(
    AccountId id,
    int balanceMinor,
    MutationStamp stamp, {
    int? expectedBalance,
  });
  Future<void> insertCategory(
    CategoryId id,
    CategoryDetails details,
    MutationStamp stamp,
  );
  Future<void> updateCategory(
    Category category,
    CategoryDetails details,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteCategory(
    Category category,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> insertSetting(
    String id,
    String key,
    String valueJson,
    int valueVersion,
    MutationStamp stamp,
  );
  Future<void> updateSetting(
    AppSetting setting,
    String valueJson,
    int valueVersion,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteSetting(
    AppSetting setting,
    Revision expected,
    MutationStamp stamp,
  );
}
