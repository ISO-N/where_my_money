import '../entities/account.dart';
import '../entities/attachment.dart';
import '../entities/exchange_rate.dart';
import '../entities/import_models.dart';
import '../entities/app_setting.dart';
import '../entities/category.dart';
import '../entities/balance_audit.dart';
import '../entities/logical_transaction.dart';
import '../entities/template.dart';
import '../entities/tag.dart';
import '../../core/time/ledger_calendar.dart';
import '../value_objects/reference_report.dart';
import '../value_objects/revision.dart';
import 'ledger_audit_reader.dart';

typedef TransactionTagInsert = ({
  String id,
  String transactionId,
  String tagId,
});

abstract interface class LedgerUnitOfWork {
  Future<T> run<T>(Future<T> Function(LedgerTx tx) body);
  Future<T> runExclusive<T>(Future<T> Function() body);
}

/// Only valid during run(). Contains typed operations, never SQL or a database.
abstract interface class LedgerTx implements LedgerAuditPageReader {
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
  Future<List<LogicalTransaction>> transactionsByIds(Iterable<String> ids);
  Future<List<LogicalTransaction>> findImportSimilarTransactions({
    required int startMs,
    required int endMs,
    required String kind,
    required String accountId,
    required String currencyCode,
    required int amountMinor,
  });
  Future<List<LogicalTransaction>> findImportSimilarTransactionsInRange({
    required int startMs,
    required int endMs,
    required String accountId,
  });
  Future<List<LogicalTransaction>> liveTransactionsTouchingAccount(
    AccountId accountId,
  );
  Future<LedgerSnapshot> auditSnapshot();
  Future<void> replaceProjections(
    Map<String, int> balances,
    MutationStamp stamp,
  );
  Future<void> insertTransaction(LogicalTransaction value, MutationStamp stamp);
  Future<void> insertTransactions(
    Iterable<LogicalTransaction> values,
    MutationStamp stamp,
  );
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
  Future<void> deleteTransactions(
    Iterable<LogicalTransaction> values,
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
  Future<List<TagRelation>> transactionTagLinksForTransactions(
    Iterable<String> transactionIds,
  );
  Future<void> deleteTransactionTag(RowMetadata relation, MutationStamp stamp);
  Future<void> deleteTransactionTags(
    Iterable<RowMetadata> relations,
    MutationStamp stamp,
  );
  Future<LogicalTransaction?> transactionByOccurrence(String occurrenceId);
  Future<void> insertTransactionTag(
    String id,
    String transactionId,
    String tagId,
    MutationStamp stamp,
  );
  Future<void> insertTransactionTags(
    Iterable<TransactionTagInsert> values,
    MutationStamp stamp,
  );
  Future<bool> accountCurrencyReferenced(AccountId id);
  Future<ReferenceReport> accountReferences(AccountId id);
  Future<ReferenceReport> categoryReferences(Set<CategoryId> ids);
  Future<Tag?> tag(String id);
  Future<List<Tag>> tags({bool includeDeleted = false});
  Future<void> insertTag(String id, TagDetails details, MutationStamp stamp);
  Future<void> updateTag(
    Tag tag,
    TagDetails details,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteTag(Tag tag, Revision expected, MutationStamp stamp);
  Future<List<TagRelation>> transactionTagLinks(String transactionId);
  Future<List<String>> transactionTagIds(String transactionId);
  Future<List<TagRelation>> templateTagLinks(String templateId);
  Future<void> insertTemplateTag(
    String id,
    String templateId,
    String tagId,
    MutationStamp stamp,
  );
  Future<TagReferenceReport> tagReferences(String tagId);
  Future<void> insertAccount(
    AccountId id,
    AccountDetails details,
    MutationStamp stamp, {
    String kind = 'leaf',
    String? parentId,
  });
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
  Future<void> updateAccountReconciledUntil(
    Account account,
    int reconciledUntilAt,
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
  Future<Template?> template(String id);
  Future<List<Template>> templates({bool includeDeleted = false});
  Future<void> insertTemplate(
    String id,
    TemplateDetails details,
    MutationStamp stamp,
  );
  Future<void> updateTemplate(
    Template old,
    TemplateDetails details,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteTemplate(
    Template old,
    Revision expected,
    MutationStamp stamp,
  );
  Future<List<RowMetadata>> templateTagRelations(String templateId);
  Future<List<String>> templateTagIds(String templateId);
  Future<void> deleteTemplateTag(RowMetadata relation, MutationStamp stamp);
  Future<Occurrence?> occurrence(String id);
  Future<Occurrence?> occurrenceByKey(
    String templateId,
    LocalDate scheduledLocalDate,
    String slotKey,
  );
  Future<List<Occurrence>> occurrences({
    String? templateId,
    bool includeDeleted = false,
    Set<OccurrenceStatus>? statuses,
  });
  Future<List<Occurrence>> dueOccurrences(int nowMs);
  Future<void> insertOccurrence(
    String id,
    OccurrenceDetails details,
    MutationStamp stamp,
  );
  Future<void> updateOccurrenceStatus(
    Occurrence occurrence,
    OccurrenceStatus status, {
    int? attemptCount,
    String? lastErrorCode,
    Revision? expected,
    required MutationStamp stamp,
  });
  Future<Attachment?> attachment(String id);
  Future<List<Attachment>> attachments({
    String? transactionId,
    bool includeDeleted = false,
  });
  Future<List<Attachment>> attachmentsForTransactions(
    Iterable<String> transactionIds,
  );
  Future<List<Attachment>> attachmentsBySha256(String sha256);
  Future<void> insertAttachment(Attachment attachment, MutationStamp stamp);
  Future<void> updateAttachmentSortOrder(
    Attachment attachment,
    int sortOrder,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteAttachment(
    Attachment attachment,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> markAttachmentPurged(
    Attachment attachment,
    Revision expected,
    MutationStamp stamp,
  );

  Future<ImportPreset?> importPreset(String id);
  Future<List<ImportPreset>> importPresets({bool includeDeleted = false});
  Future<void> insertImportPreset(ImportPreset preset, MutationStamp stamp);
  Future<void> updateImportPreset(
    ImportPreset old,
    String name,
    String nameKey,
    String sourceFormat,
    int configVersion,
    String configJson,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteImportPreset(
    ImportPreset preset,
    Revision expected,
    MutationStamp stamp,
  );
  Future<ImportBatch?> importBatch(String id);
  Future<List<ImportBatch>> importBatches({bool includeDeleted = false});
  Future<void> insertImportBatch(ImportBatch batch, MutationStamp stamp);
  Future<void> updateImportBatchStatus(
    ImportBatch old,
    ImportBatchStatus status,
    Revision expected,
    MutationStamp stamp,
  );
  Future<TransactionImportLink?> importLinkByIdentity(
    String sourceIdentityHash,
    String effectKey,
  );
  Future<List<TransactionImportLink>> importLinksByIdentities(
    Iterable<String> sourceIdentityHashes,
  );
  Future<List<TransactionImportLink>> importLinksForBatch(
    String batchId, {
    bool includeDeleted = false,
  });
  Future<List<TransactionImportLink>> importLinksForTransaction(
    String transactionId,
  );
  Future<List<TransactionImportLink>> importLinksForTransactions(
    Iterable<String> transactionIds,
  );
  Future<void> insertImportLink(
    TransactionImportLink link,
    MutationStamp stamp,
  );
  Future<void> insertImportLinks(
    Iterable<TransactionImportLink> links,
    MutationStamp stamp,
  );
  Future<void> deleteImportLink(
    TransactionImportLink link,
    Revision expected,
    MutationStamp stamp,
  );
  Future<void> deleteImportLinks(
    Iterable<TransactionImportLink> links,
    MutationStamp stamp,
  );

  /// Registers work that runs only after this transaction commits, while the
  /// shared write/maintenance queue is still held.
  void afterCommit(Future<void> Function() action);
}
