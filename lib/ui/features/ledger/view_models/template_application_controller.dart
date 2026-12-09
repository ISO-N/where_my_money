import '../../../../domain/repositories/transaction_draft_repository.dart';
import '../../../../domain/repositories/transaction_template_repository.dart';
import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/transaction_draft.dart';
import '../../../../domain/models/transaction_template.dart';

/// The three explicit answers to an already stored new entry draft.
///
/// Closing the dialog is [cancel]: it never means "discard".
enum TemplateDraftChoice { continueOldDraft, discardAndApply, cancel }

/// Read only state of one template action before it is applied.
class TemplateApplicationStart {
  const TemplateApplicationStart({
    required this.seed,
    required this.draft,
    required this.templates,
  });

  /// The copy prepared from the visible template.
  final TemplateApplicationSeed seed;

  /// The stored `new` slot the user must decide about, if any.
  final TransactionDraft? draft;

  /// Visible templates offered by the picker.
  final List<TransactionTemplateView> templates;

  bool get requiresDraftChoice => draft != null;
}

/// What now belongs in the form.
class TemplateApplicationResult {
  const TemplateApplicationResult._({
    this.seed,
    this.occurredAt,
    this.draft,
    this.error,
    this.cancelled = false,
  });

  factory TemplateApplicationResult.ready(
    TemplateApplicationSeed seed,
    LedgerTime occurredAt,
  ) => TemplateApplicationResult._(seed: seed, occurredAt: occurredAt);

  factory TemplateApplicationResult.resumeDraft(TransactionDraft draft) =>
      TemplateApplicationResult._(draft: draft);

  factory TemplateApplicationResult.cancelled() =>
      const TemplateApplicationResult._(cancelled: true);

  factory TemplateApplicationResult.failed(String message) =>
      TemplateApplicationResult._(error: message);

  final TemplateApplicationSeed? seed;
  final LedgerTime? occurredAt;
  final TransactionDraft? draft;
  final String? error;
  final bool cancelled;

  bool get isReady => seed != null && occurredAt != null;

  bool get isResumeDraft => draft != null;

  bool get isCancelled => cancelled;

  bool get isFailed => error != null;
}

/// Owns the order of a template application.
///
/// The template copy is read before any draft is touched, the stored `new` slot
/// always gets an explicit three way answer, and only "discard and apply" removes
/// that slot — in the same queued transaction that re-reads the template. No
/// step writes a transaction, a balance or a reconciliation marker.
class TemplateApplicationController {
  TemplateApplicationController({
    required this.templates,
    required this.templateApplication,
    required this.drafts,
    required this.timeService,
  });

  final TransactionTemplateRepository templates;
  final TemplateApplicationRepository templateApplication;
  final TransactionDraftRepository drafts;
  final LedgerTimeService timeService;

  /// Visible templates for the picker, in stable order.
  ///
  /// Visible plan templates are included so the new entry picker offers them
  /// exactly like ordinary ones; hidden ones stay reachable from their plan.
  Future<List<TransactionTemplateView>> loadTemplates() {
    return templates.loadTemplates(
      includeHidden: false,
      includePlanOwned: true,
    );
  }

  /// The instant applied to a new entry: the device current time and zone.
  LedgerTime now() => timeService.deviceNow();

  /// Reads the template copy and the stored `new` draft without writing.
  Future<TemplateApplicationStart> start(int templateId) async {
    final templates = await loadTemplates();
    final seed = await templateApplication.prepareApplication(templateId);
    final draft = await drafts.find(DraftSlot.newTransaction);
    return TemplateApplicationStart(
      seed: seed,
      draft: draft,
      templates: templates,
    );
  }

  /// Applies [choice] to a started application.
  ///
  /// Continue and cancel never change the ledger. "Discard and apply" verifies
  /// the confirmed draft version and deletes only that slot; a template that
  /// became unavailable or a draft that changed keeps the old slot and returns
  /// a failure instead of prefilling.
  Future<TemplateApplicationResult> choose(
    TemplateApplicationStart start,
    TemplateDraftChoice choice,
  ) async {
    switch (choice) {
      case TemplateDraftChoice.cancel:
        return TemplateApplicationResult.cancelled();
      case TemplateDraftChoice.continueOldDraft:
        final draft = start.draft;
        if (draft == null) {
          return TemplateApplicationResult.failed('没有可继续的草稿');
        }
        return TemplateApplicationResult.resumeDraft(draft);
      case TemplateDraftChoice.discardAndApply:
        final draft = start.draft;
        if (draft == null) {
          return TemplateApplicationResult.ready(start.seed, now());
        }
        try {
          final seed = await templateApplication.discardDraftAndPrepare(
            templateId: start.seed.templateId,
            slot: DraftSlot.newTransaction,
            expectedDraftId: draft.id,
            expectedUpdatedAtMs: draft.updatedAtMs,
          );
          return TemplateApplicationResult.ready(seed, now());
        } on LedgerFailure catch (failure) {
          return TemplateApplicationResult.failed(failure.message);
        } on Object {
          return TemplateApplicationResult.failed('套用模板失败，旧草稿已保留');
        }
    }
  }

  /// Applies a template when there is no stored draft to decide about.
  TemplateApplicationResult readyWithoutDraft(TemplateApplicationStart start) {
    return TemplateApplicationResult.ready(start.seed, now());
  }
}
