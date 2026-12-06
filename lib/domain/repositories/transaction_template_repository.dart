import '../models/ledger_failure.dart';
import '../models/transaction_draft.dart';
import '../models/transaction_template.dart';

/// Read and maintenance operations of ordinary transaction templates.
///
/// Saving a template never writes a transaction, changes a balance, bumps an
/// account revision or touches reconciliation state. Every maintenance call is
/// one write queue slot and one write transaction, so fields and the final tag
/// set commit or roll back together.
abstract interface class TransactionTemplateRepository {
  /// Ordinary templates in stable `(sort_order, id)` order.
  ///
  /// [includeHidden] false returns the visible subset used by the daily list and
  /// the application picker; the management page asks for all of them.
  /// Templates owned by a scheduled plan are not ordinary templates and are
  /// excluded unless [includePlanOwned] is set; they are maintained through
  /// their plan.
  Future<List<TransactionTemplateView>> loadTemplates({
    bool includeHidden = true,
    bool includePlanOwned = false,
  });

  /// One template with the current metadata of its references, or null.
  Future<TransactionTemplateView?> findTemplate(int id);

  Future<int> createTemplate(TransactionTemplateDraft draft);

  /// Saves [draft] over the existing template [id].
  ///
  /// References saved by this template may stay hidden; anything newly chosen
  /// must be available. A missing template is a not found error, never a create.
  Future<void> updateTemplate(int id, TransactionTemplateDraft draft);

  /// Deletes one template and its tag links only.
  Future<void> deleteTemplate(int id);

  /// Persists the complete order, including hidden templates.
  Future<void> reorderTemplates(List<int> orderedIds);

  Future<void> setTemplateHidden(int id, bool hidden);
}

/// Read only preparation of a new transaction from a template.
///
/// The seed is a copy: it keeps no template reference, so editing or deleting
/// the template afterwards cannot change the form. Preparation never writes
/// ledger data and never schedules a draft by itself.
abstract interface class TemplateApplicationRepository {
  /// Copies the visible template [templateId] into a seed.
  ///
  /// Throws when the template no longer exists or is hidden. References that
  /// became unusable are reported in [TemplateApplicationSeed.issues] and kept
  /// in the seed instead of being dropped.
  Future<TemplateApplicationSeed> prepareApplication(int templateId);

  /// Discards the confirmed new entry draft and prepares the seed in one write
  /// transaction.
  ///
  /// [expectedDraftId] and [expectedUpdatedAtMs] must still describe the stored
  /// slot; a changed draft is a conflict error and is never deleted. A missing,
  /// hidden or unreadable template keeps the draft and fails the call.
  Future<TemplateApplicationSeed> discardDraftAndPrepare({
    required int templateId,
    required DraftSlot slot,
    required int expectedDraftId,
    required int expectedUpdatedAtMs,
  });
}

/// Failure raised when a draft changed between the user's choice and the write.
LedgerFailure draftChangedFailure() =>
    LedgerFailure.validation('草稿已变化，请重新选择');
