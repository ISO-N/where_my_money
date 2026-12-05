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
import 'transaction_write_store.dart';

/// Validated references of one template save.
typedef _ValidatedTemplate = ({
  Set<int> tagIds,
  Account source,
  Account? destination,
  Category? category,
});

/// Display metadata of one referenced account, resolved in one query.
typedef _AccountLabel = ({String name, bool hidden});

/// Display metadata of one referenced category, resolved in one query.
typedef _CategoryLabel = ({
  String name,
  int colorRgb,
  String? iconKey,
  bool hidden,
});

/// SQLite backed ordinary transaction templates.
///
/// Maintenance calls take one write queue slot and one write transaction: the
/// fields, the final tag set and (for reorder) the whole order commit or roll
/// back together. Saving a template never calls the transaction write effects,
/// so it cannot bump an account revision, change a balance or touch a
/// reconciliation marker.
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
       _tagValidator = TagSelectionValidator(database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final CurrencyLookup currencies;
  final TransactionWriteStore _writeStore;
  final TagSelectionValidator _tagValidator;

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  @override
  Future<List<TransactionTemplateView>> loadTemplates({
    bool includeHidden = true,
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
      return _viewsOf(rows);
    });
  }

  @override
  Future<TransactionTemplateView?> findTemplate(int id) {
    return database.transaction(() async {
      final row = await _templateRow(id);
      if (row == null) {
        return null;
      }
      final views = await _viewsOf(<TransactionTemplateRow>[row]);
      return views.single;
    });
  }

  /// Assembles the display metadata of [rows] on one read snapshot.
  Future<List<TransactionTemplateView>> _viewsOf(
    List<TransactionTemplateRow> rows,
  ) async {
    if (rows.isEmpty) {
      return const <TransactionTemplateView>[];
    }
    final templateIds = <int>[for (final row in rows) row.id];
    final accountIds = <int>{
      for (final row in rows) row.sourceAccountId,
      for (final row in rows)
        if (row.destinationAccountId != null) row.destinationAccountId!,
    };
    final categoryIds = <int>{
      for (final row in rows) row.categoryId,
    };
    final accounts = await _accountLabels(accountIds.toList());
    final categories = await _categoryLabels(categoryIds.toList());
    final tags = await _tagsByTemplate(templateIds);
    return <TransactionTemplateView>[
      for (final row in rows)
        _viewOf(
          row,
          accounts: accounts,
          categories: categories,
          tags: tags[row.id] ?? const <TemplateTag>[],
        ),
    ];
  }

  TransactionTemplateView _viewOf(
    TransactionTemplateRow row, {
    required Map<int, _AccountLabel> accounts,
    required Map<int, _CategoryLabel> categories,
    required List<TemplateTag> tags,
  }) {
    final source = accounts[row.sourceAccountId];
    final destination = row.destinationAccountId == null
        ? null
        : accounts[row.destinationAccountId!];
    final category = categories[row.categoryId];
    return TransactionTemplateView(
      template: _templateFromRow(row),
      sourceAccountName: source?.name ?? '已失效账户',
      sourceAccountHidden: source?.hidden ?? true,
      destinationAccountName: row.destinationAccountId == null
          ? null
          : (destination?.name ?? '已失效账户'),
      destinationAccountHidden: row.destinationAccountId != null &&
          (destination?.hidden ?? true),
      categoryName: category?.name ?? '已失效分类',
      categoryColorRgb: category?.colorRgb,
      categoryIconKey: category?.iconKey,
      categoryHidden: category?.hidden ?? true,
      tags: tags,
    );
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
        final sortOrder = await _nextSortOrder();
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
        final existing = await _templateRow(id);
        if (existing == null) {
          throw LedgerFailure.notFound('模板不存在');
        }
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
        final existing = <int>{for (final row in rows) row.id};
        if (existing.length != orderedIds.length ||
            !existing.containsAll(orderedIds)) {
          throw LedgerFailure.validation('模板顺序数据不完整');
        }
        for (var index = 0; index < orderedIds.length; index++) {
          await (database.update(database.transactionTemplates)
                ..where((table) => table.id.equals(orderedIds[index])))
              .write(
                TransactionTemplatesCompanion(
                  sortOrder: Value<int>(index),
                ),
              );
        }
      });
    });
  }

  @override
  Future<void> setTemplateHidden(int id, bool hidden) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(database.transactionTemplates)
                  ..where((table) => table.id.equals(id)))
                .write(TransactionTemplatesCompanion(hidden: Value<bool>(hidden)));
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
    final tags = (await _tagsByTemplate(<int>[templateId]))[templateId] ??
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

  TransactionTemplate _templateFromRow(TransactionTemplateRow row) {
    return TransactionTemplate(
      id: row.id,
      name: row.name,
      kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
      sourceAccountId: row.sourceAccountId,
      amountMinor: row.amountMinor,
      destinationAccountId: row.destinationAccountId,
      destinationAmountMinor: row.destinationAmountMinor,
      categoryId: row.categoryId,
      note: row.note,
      hidden: row.hidden,
      sortOrder: row.sortOrder,
    );
  }

  Future<TransactionTemplateRow?> _templateRow(int id) {
    return (database.select(
      database.transactionTemplates,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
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

  Future<int> _nextSortOrder() async {
    final row = await database
        .customSelect(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next '
          'FROM transaction_templates',
        )
        .getSingle();
    return row.read<int>('next');
  }

  Future<Map<int, _AccountLabel>> _accountLabels(List<int> ids) async {
    if (ids.isEmpty) {
      return const <int, _AccountLabel>{};
    }
    final rows = await database
        .customSelect(
          'SELECT a.id, a.name, (a.hidden = 1 OR COALESCE(g.hidden, 0) = 1) '
          'AS unavailable FROM accounts a '
          'LEFT JOIN account_groups g ON g.id = a.group_id '
          'WHERE a.id IN (${_placeholders(ids.length)})',
          variables: <Variable<Object>>[
            for (final id in ids) Variable<int>(id),
          ],
        )
        .get();
    return <int, _AccountLabel>{
      for (final row in rows)
        row.read<int>('id'): (
          name: row.read<String>('name'),
          hidden: row.read<int>('unavailable') == 1,
        ),
    };
  }

  Future<Map<int, _CategoryLabel>> _categoryLabels(List<int> ids) async {
    if (ids.isEmpty) {
      return const <int, _CategoryLabel>{};
    }
    final rows = await database
        .customSelect(
          'SELECT c.id, c.name, c.color_rgb, c.builtin_icon_key, '
          '(c.hidden = 1 OR COALESCE(p.hidden, 0) = 1) AS unavailable '
          'FROM categories c '
          'LEFT JOIN categories p ON p.id = c.parent_id '
          'WHERE c.id IN (${_placeholders(ids.length)})',
          variables: <Variable<Object>>[
            for (final id in ids) Variable<int>(id),
          ],
        )
        .get();
    return <int, _CategoryLabel>{
      for (final row in rows)
        row.read<int>('id'): (
          name: row.read<String>('name'),
          colorRgb: row.read<int>('color_rgb'),
          iconKey: row.readNullable<String>('builtin_icon_key'),
          hidden: row.read<int>('unavailable') == 1,
        ),
    };
  }

  /// Tags of [templateIds] in management order, hidden ones included.
  Future<Map<int, List<TemplateTag>>> _tagsByTemplate(
    List<int> templateIds,
  ) async {
    if (templateIds.isEmpty) {
      return const <int, List<TemplateTag>>{};
    }
    final rows = await database
        .customSelect(
          'SELECT tt.template_id, t.id, t.group_id, g.name AS group_name, '
          't.name, t.sort_order, t.hidden FROM template_tags tt '
          'JOIN tags t ON t.id = tt.tag_id '
          'JOIN tag_groups g ON g.id = t.group_id '
          'WHERE tt.template_id IN (${_placeholders(templateIds.length)}) '
          'ORDER BY g.sort_order, g.id, t.sort_order, t.id',
          variables: <Variable<Object>>[
            for (final id in templateIds) Variable<int>(id),
          ],
        )
        .get();
    final result = <int, List<TemplateTag>>{};
    for (final row in rows) {
      result
          .putIfAbsent(row.read<int>('template_id'), () => <TemplateTag>[])
          .add(
            TemplateTag(
              id: row.read<int>('id'),
              groupId: row.read<int>('group_id'),
              groupName: row.read<String>('group_name'),
              name: row.read<String>('name'),
              sortOrder: row.read<int>('sort_order'),
              hidden: row.read<int>('hidden') == 1,
            ),
          );
    }
    return result;
  }

  static String _placeholders(int count) =>
      List<String>.filled(count, '?').join(', ');
}
