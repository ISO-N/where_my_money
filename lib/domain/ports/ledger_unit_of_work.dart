import '../entities/account.dart';
import '../entities/exchange_rate.dart';
import '../entities/app_setting.dart';
import '../entities/category.dart';
import '../entities/balance_audit.dart';
import '../entities/logical_transaction.dart';
import '../value_objects/reference_report.dart';
import '../value_objects/revision.dart';

abstract interface class LedgerUnitOfWork {
  Future<T> run<T>(Future<T> Function(LedgerTx tx) body);
}

/// Only valid during run(). Contains typed operations, never SQL or a database.
abstract interface class LedgerTx {
  Future<ExchangeRate?> exchangeRate(String id);
  Future<void> insertExchangeRate(ExchangeRate value, MutationStamp stamp);
  Future<void> updateExchangeRate(
    ExchangeRate value,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteExchangeRate(
    ExchangeRate value,
    Revision expected,
    MutationStamp stamp,
  );
  MutationStamp prepareMutation(Iterable<RowMetadata> existing);
  Future<bool> isEmpty();
  Future<LogicalTransaction?> transaction(String id);
  Future<LedgerSnapshot> auditSnapshot();
  Future<void> replaceProjections(
    Map<String, int> balances,
    MutationStamp stamp,
  );
  Future<void> insertTransaction(LogicalTransaction value, MutationStamp stamp);
  Future<void> updateTransaction(
    LogicalTransaction old,
    TransactionDetails details,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteTransaction(
    LogicalTransaction old,
    Revision expected,
    MutationStamp stamp,
  );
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
