import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/currency_review.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/transaction_draft.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_template.dart';
import '../../domain/repositories/transaction_template_repository.dart';
import '../../domain/services/template_rules.dart';
import '../../domain/services/transaction_field_rules.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'tag_selection_validator.dart';
import 'template_view_reader.dart';
import 'transaction_write_store.dart';

/// Validated references of one template save.
typedef _ValidatedTemplate = ({
  Set<int> tagIds,
  Account source,
  Account? destination,
  Category? category,
});

/// SQLite backed ordinary transaction templates.
///
/// Maintenance calls take one write queue slot and one write transaction: the
/// fields, the final tag set and (for reorder) the whole order commit or roll
/// back together. Saving a template never calls the transaction write effects,
/// so it cannot bump an account revision, change a balance or touch a
/// reconciliation marker.
///
/// Templates owned by a scheduled plan live in the same table so they reuse the
/// currency lock, dependency checks and tag relations, but they are not ordinary
/// templates: the list, reorder, hide and delete operations here refuse them and
/// only ever see the rows no plan owns.
///
/// The application side is read only and returns copies; deleting or editing the
/// template afterwards cannot change an already prepared form.
class DriftTransactionTemplateRepository
    implements TransactionTemplateRepository, TemplateApplicationRepository {
  DriftTransactionTemplateRepository({
    required this.database,
    required this.writeQueue,
    required this.currencies,
  }) : _writeStore = TransactionWriteStore(
         database: database,
         currencies: currencies,
       ),
       _tagValidator = TagSelectionValidator(database),
       _reader = TemplateViewReader(database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final CurrencyLookup currencies;
  final TransactionWriteStore _writeStore;
  final TagSelectionValidator _tagValidator;
  final TemplateViewReader _reader;

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  @override
  Future<List<TransactionTemplateView>> loadTemplates({
    bool includeHidden = true,
    bool includePlanOwned = false,
  }) {
    return database.transaction(() async {
      final query = database.select(database.transactionTemplates)
        ..orderBy(<OrderClauseGenerator<$TransactionTemplatesTable>>[
          (table) => OrderingTerm(expression: table.sortOrder),
          (table) => OrderingTerm(expression: table.id),
        ]);
      if (!includeHidden) {
        query.where((table) => table.hidden.equals(false));
      }
      final rows = await query.get();
      final ownership = await templatePlanIds();
      final selected = <TransactionTemplateRow>[
        for (final row in rows)
          if (includePlanOwned || !ownership.containsKey(row.id)) row,
      ];
      return _reader.viewsOf(selected, planIdsByTemplate: ownership);
    });
  }

  @override
  Future<TransactionTemplateView?> findTemplate(int id) {
    return database.transaction(() async {
      final row = await _templateRow(id);
      if (row == null) {
        return null;
      }
      final ownership = await templatePlanIds();
      final views = await _reader.viewsOf(
        <TransactionTemplateRow>[row],
        planIdsByTemplate: ownership,
      );
      return views.single;
    });
  }

  /// Template id to owning plan id for every plan owned template.
  Future<Map<int, int>> templatePlanIds() async {
    final rows = await database.select(database.scheduledPlans).get();
    return <int, int>{
      for (final row in rows)
        if (row.templateId != null) row.templateId!: row.id,
    };
  }

  // ---------------------------------------------------------------------------
  // Maintenance
  // ---------------------------------------------------------------------------

  @override
  Future<int> createTemplate(TransactionTemplateDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final validated = await _validate(
          draft,
          saved: ReferenceRetention.none,
          savedTagIds: const <int>{},
        );
        final sortOrder = await _nextOrdinarySortOrder();
        final id = await database
            .into(database.transactionTemplates)
            .insert(
              _companionFor(
                draft,
                validated: validated,
                sortOrder: sortOrder,
                hidden: false,
              ),
            );
        await _replaceTagLinks(id, validated.tagIds);
        return id;
      });
    });
  }

  @override
  Future<void> updateTemplate(int id, TransactionTemplateDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final existing = await _ordinaryTemplateRow(id);
        final savedTagIds = await _savedTagIds(id);
        final validated = await _validate(
          draft,
          saved: ReferenceRetention(
            sourceAccountId: existing.sourceAccountId,
            destinationAccountId: existing.destinationAccountId,
            categoryId: existing.categoryId,
            tagIds: savedTagIds,
          ),
          savedTagIds: savedTagIds,
        );
        await (database.update(
          database.transactionTemplates,
        )..where((table) => table.id.equals(id))).write(
          _companionFor(
            draft,
            validated: validated,
            sortOrder: existing.sortOrder,
            hidden: existing.hidden,
          ),
        );
        await _replaceTagLinks(id, validated.tagIds);
      });
    });
  }

  @override
  Future<void> deleteTemplate(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        await _ordinaryTemplateRow(id);
        final affected = await (database.delete(
          database.transactionTemplates,
        )..where((table) => table.id.equals(id))).go();
        if (affected == 0) {
          throw LedgerFailure.notFound('模板不存在');
        }
      });
    });
  }

  @override
  Future<void> reorderTemplates(List<int> orderedIds) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final rows = await database.select(database.transactionTemplates).get();
        final ownership = await templatePlanIds();
        final ordinary = <int>{
          for (final row in rows)
            if (!ownership.containsKey(row.id)) row.id,
        };
        if (ordinary.length != orderedIds.length ||
            !ordinary.containsAll(orderedIds)) {
          throw LedgerFailure.validation('模板顺序数据不完整');
        }
        for (var index = 0; index < orderedIds.length; index++) {
          await (database.update(database.transactionTemplates)
                ..where((table) => table.id.equals(orderedIds[index])))
              .write(
                TransactionTemplatesCompanion(sortOrder: Value<int>(index)),
              );
        }
      });
    });
  }

  @override
  Future<void> setTemplateHidden(int id, bool hidden) {
    return writeQueue.run(() {
      return database.transaction(() async {
        await _ordinaryTemplateRow(id);
        final affected =
            await (database.update(database.transactionTemplates)
                  ..where((table) => table.id.equals(id)))
                .write(
                  TransactionTemplatesCompanion(hidden: Value<bool>(hidden)),
                );
        if (affected == 0) {
          throw LedgerFailure.notFound('模板不存在');
        }
      });
    });
  }

  // ---------------------------------------------------------------------------
  // Application preparation
  // ---------------------------------------------------------------------------

  @override
  Future<TemplateApplicationSeed> prepareApplication(int templateId) {
    return database.transaction(() => _seedOf(templateId));
  }

  @override
  Future<TemplateApplicationSeed> discardDraftAndPrepare({
    required int templateId,
    required DraftSlot slot,
    required int expectedDraftId,
    required int expectedUpdatedAtMs,
  }) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final draft = await (database.select(
          database.transactionDrafts,
        )..where((table) => table.slotKey.equals(slot.key))).getSingleOrNull();
        // The user must confirm exactly the version they saw. A changed or
        // already deleted draft is never discarded by this call.
        if (draft == null ||
            draft.id != expectedDraftId ||
            draft.updatedAtMs != expectedUpdatedAtMs) {
          throw draftChangedFailure();
        }
        final seed = await _seedOf(templateId);
        await (database.delete(
          database.transactionDrafts,
        )..where((table) => table.slotKey.equals(slot.key))).go();
        return seed;
      });
    });
  }

  /// Builds the copy of one visible template; callers own the transaction.
  Future<TemplateApplicationSeed> _seedOf(int templateId) async {
    final row = await _templateRow(templateId);
    if (row == null) {
      throw LedgerFailure.notFound('模板不存在');
    }
    if (row.hidden) {
      throw LedgerFailure.validation('该模板已隐藏，不能用于记账');
    }
    final references = await _writeStore.loadReferences(
      sourceAccountId: row.sourceAccountId,
      destinationAccountId: row.destinationAccountId,
      categoryId: row.categoryId,
    );
    final issues = <TemplateReferenceIssue>[
      if (references.source.effectivelyHidden)
        TemplateReferenceIssue(
          role: TemplateReferenceRole.sourceAccount,
          id: references.source.id,
          name: references.source.name,
          message: '来源账户已隐藏，请重新选择',
        ),
      if (references.destination != null &&
          references.destination!.effectivelyHidden)
        TemplateReferenceIssue(
          role: TemplateReferenceRole.destinationAccount,
          id: references.destination!.id,
          name: references.destination!.name,
          message: '转入账户已隐藏，请重新选择',
        ),
      if (references.category != null &&
          references.category!.effectivelyHidden)
        TemplateReferenceIssue(
          role: TemplateReferenceRole.category,
          id: references.category!.id,
          name: references.category!.name,
          message: '分类已隐藏，请重新选择',
        ),
    ];
    final tags = (await _reader.tagsByTemplate(
          <int>[templateId],
        ))[templateId] ??
        const <TemplateTag>[];
    for (final tag in tags) {
      if (tag.hidden) {
        issues.add(
          TemplateReferenceIssue(
            role: TemplateReferenceRole.tag,
            id: tag.id,
            name: tag.name,
            message: '标签已隐藏，保存前需移除',
          ),
        );
      }
    }
    return TemplateApplicationSeed(
      templateId: row.id,
      templateName: row.name,
      kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
      sourceAccountId: row.sourceAccountId,
      sourceCurrency: CurrencyReview.of(references.source.currency),
      amountMinor: row.amountMinor,
      destinationAccountId: row.destinationAccountId,
      destinationCurrency: references.destination == null
          ? null
          : CurrencyReview.of(references.destination!.currency),
      destinationAmountMinor: row.destinationAmountMinor,
      categoryId: row.categoryId,
      tagIds: <int>{for (final tag in tags) tag.id},
      note: row.note,
      issues: issues,
    );
  }

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  /// Validates one save; the caller already owns the transaction.
  Future<_ValidatedTemplate> _validate(
    TransactionTemplateDraft draft, {
    required ReferenceRetention saved,
    required Set<int> savedTagIds,
  }) async {
    final kind = draft.kind;
    if (kind == TransactionKind.adjustment) {
      throw LedgerFailure.validation(
        '模板仅支持收入、支出或转账',
        fieldErrors: <String, String>{'kind': '模板仅支持收入、支出或转账'},
      );
    }
    // A non transfer template has no destination side; clearing it is the
    // form's job, so an explicit value is reported instead of being dropped.
    if (kind != TransactionKind.transfer &&
        (draft.destinationAccountId != null ||
            draft.destinationAmountMinor != null)) {
      throw LedgerFailure.validation(
        '只有转账模板可以选择转入账户',
        fieldErrors: <String, String>{'destinationAccountId': '只有转账需要转入账户'},
      );
    }
    final references = await _writeStore.loadReferences(
      sourceAccountId: draft.sourceAccountId,
      destinationAccountId: draft.destinationAccountId,
      categoryId: draft.categoryId,
    );
    final errors = TemplateRules.validate(
      name: draft.name,
      kind: kind,
      amountMinor: draft.amountMinor,
      destinationAmountMinor: draft.destinationAmountMinor,
      requestedDestinationAccountId: draft.destinationAccountId,
      source: references.source,
      destination: references.destination,
      category: references.category,
      categoryParent: references.categoryParent,
      saved: saved,
    );
    final sourceReview = TemplateRules.currencyReviewError(
      reviewed: draft.sourceCurrency,
      current: references.source.currency,
    );
    if (sourceReview != null) {
      errors['amount'] = sourceReview;
    }
    if (references.destination != null && draft.destinationCurrency != null) {
      final destinationReview = TemplateRules.currencyReviewError(
        reviewed: draft.destinationCurrency,
        current: references.destination!.currency,
        field: 'destinationAmount',
      );
      if (destinationReview != null) {
        errors['destinationAmount'] = destinationReview;
      }
    }
    if (errors.isNotEmpty) {
      throw LedgerFailure.validation('请检查模板', fieldErrors: errors);
    }
    await _tagValidator.validateSelection(
      tagIds: draft.tagIds,
      savedTagIds: savedTagIds,
    );
    return (
      tagIds: draft.tagIds,
      source: references.source,
      destination: references.destination,
      category: references.category,
    );
  }

  TransactionTemplatesCompanion _companionFor(
    TransactionTemplateDraft draft, {
    required _ValidatedTemplate validated,
    required int sortOrder,
    required bool hidden,
  }) {
    final isTransfer = draft.kind == TransactionKind.transfer;
    return TransactionTemplatesCompanion.insert(
      name: draft.name.trim(),
      kind: draft.kind.code,
      sourceAccountId: validated.source.id,
      amountMinor: draft.amountMinor,
      destinationAccountId: Value<int?>(
        isTransfer ? draft.destinationAccountId : null,
      ),
      destinationAmountMinor: Value<int?>(
        isTransfer ? draft.destinationAmountMinor : null,
      ),
      categoryId: draft.categoryId!,
      note: Value<String>(draft.note),
      hidden: Value<bool>(hidden),
      sortOrder: sortOrder,
    );
  }

  Future<void> _replaceTagLinks(int templateId, Set<int> tagIds) async {
    await (database.delete(
      database.templateTags,
    )..where((table) => table.templateId.equals(templateId))).go();
    for (final tagId in tagIds) {
      await database
          .into(database.templateTags)
          .insert(
            TemplateTagsCompanion.insert(templateId: templateId, tagId: tagId),
          );
    }
  }

  // ---------------------------------------------------------------------------
  // Row mapping and metadata reads
  // ---------------------------------------------------------------------------

  Future<TransactionTemplateRow?> _templateRow(int id) {
    return (database.select(
      database.transactionTemplates,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  /// Loads a template the ordinary maintenance path may edit.
  ///
  /// A plan owned template is reported instead of being changed: its fields,
  /// visibility and deletion belong to the owning plan.
  Future<TransactionTemplateRow> _ordinaryTemplateRow(int id) async {
    final row = await _templateRow(id);
    if (row == null) {
      throw LedgerFailure.notFound('模板不存在');
    }
    final ownership = await templatePlanIds();
    if (ownership.containsKey(id)) {
      throw LedgerFailure.validation('该模板属于周期计划，请在所属计划中维护');
    }
    return row;
  }

  Future<Set<int>> _savedTagIds(int templateId) async {
    final rows = await database
        .customSelect(
          'SELECT tag_id FROM template_tags WHERE template_id = ?',
          variables: <Variable<int>>[Variable<int>(templateId)],
        )
        .get();
    return <int>{for (final row in rows) row.read<int>('tag_id')};
  }

  /// Next order value among ordinary templates only.
  ///
  /// Plan owned templates never take part in the ordinary order, so hiding or
  /// deleting a plan cannot renumber the ordinary list.
  Future<int> _nextOrdinarySortOrder() async {
    final ownership = await templatePlanIds();
    final rows = await database.select(database.transactionTemplates).get();
    var maxOrder = -1;
    for (final row in rows) {
      if (!ownership.containsKey(row.id) && row.sortOrder > maxOrder) {
        maxOrder = row.sortOrder;
      }
    }
    return maxOrder + 1;
  }
}
