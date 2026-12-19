import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/account.dart';
import '../entities/app_setting.dart';
import '../entities/account_operations.dart';
import '../entities/attachment.dart';
import '../entities/category.dart';
import '../entities/logical_transaction.dart';
import '../entities/tag.dart';
import '../entities/template.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import '../value_objects/transaction_commands.dart';
import '../value_objects/transaction_batch_commands.dart';
import '../value_objects/transaction_validation.dart';
import 'balance_projection_service.dart';
import 'ledger_result.dart';
import 'tag_references.dart';
import 'transaction_mutation_support.dart';
import 'transaction_references.dart';

final class TransactionService {
  TransactionService(this.unitOfWork, {IdGenerator? ids})
    : ids = ids ?? UuidV7Generator();
  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;

  Future<Result<MutationReceipt, LedgerFailure>> create(
    CreateTransaction command,
  ) => ledgerResult(
    () => unitOfWork.run(
      (tx) => _create(tx, command, allowScheduled: false, consumeDraft: true),
    ),
  );

  /// Used by the schedule posting transaction with an already prepared stamp.
  Future<MutationReceipt> createOccurrenceInTransaction(
    LedgerTx tx,
    CreateTransaction command,
    MutationStamp stamp,
  ) => _create(
    tx,
    command,
    allowScheduled: true,
    existingStamp: stamp,
    consumeDraft: false,
  );

  Future<MutationReceipt> _create(
    LedgerTx tx,
    CreateTransaction command, {
    required bool allowScheduled,
    MutationStamp? existingStamp,
    required bool consumeDraft,
  }) async {
    UuidV7.parse(command.id);
    final old = await tx.transaction(command.id);
    if (old != null && old.creationHash != command.creationHash) {
      throw const IdempotencyConflict(
        'ID already belongs to a different creation command.',
      );
    }
    if (old != null) {
      return MutationReceipt(
        old.id,
        old.metadata.revision,
        MutationStatus.alreadyApplied,
        isDeleted: old.metadata.isDeleted,
      );
    }
    if (command.creationHash !=
        transactionCreationHash(
          command.id,
          command.details,
          draftId: command.draftId,
          tagIds: command.tagIds,
        )) {
      throw const ValidationFailure(
        'Creation hash does not match the canonical command.',
        field: 'creationHash',
      );
    }
    if (command.details.kind == TransactionKind.opening) {
      throw const ValidationFailure(
        'Opening is created only with its account.',
      );
    }
    if (allowScheduled) {
      if (command.details.scheduledOccurrenceId == null) {
        throw const ValidationFailure(
          'Scheduled posting requires an occurrence identity.',
        );
      }
    } else if (command.details.scheduledOccurrenceId != null) {
      throw const ValidationFailure(
        'Scheduled creation requires the occurrence workflow.',
      );
    }
    await _validate(tx, command.details, checkVisibility: !allowScheduled);
    final editPolicy = await loadTransactionEditScopePolicy(tx);
    await requireTransactionEditable(
      tx,
      editPolicy,
      command.details,
      transactionId: command.id,
    );
    if (command.tagIds.isNotEmpty) {
      await validateTagSelection(
        tx,
        command.tagIds,
        checkVisibility: !allowScheduled,
      );
    }
    AppSetting? draft;
    if (consumeDraft && command.draftId != null) {
      UuidV7.parse(command.draftId!);
      draft = await tx.setting('draft.transaction.${command.draftId!}');
    }
    final stamp =
        existingStamp ??
        tx.prepareMutation([if (draft != null) draft.metadata]);
    final next = LogicalTransaction(
      metadata: RowMetadata(
        id: command.id,
        createdAt: stamp.timeMs,
        updatedAt: stamp.timeMs,
        revision: 1,
      ),
      details: command.details,
      creationHash: command.creationHash,
    );
    final balances = await _balances(tx, contributionDelta(null, next));
    await tx.insertTransaction(next, stamp);
    for (final tagId in command.tagIds.toList()..sort()) {
      await tx.insertTransactionTag(
        ids.generate().value,
        command.id,
        tagId,
        stamp,
      );
    }
    await _writeBalances(tx, balances, stamp);
    if (draft != null) {
      await tx.deleteSetting(draft, Revision(draft.metadata.revision), stamp);
    }
    return MutationReceipt(command.id, 1, MutationStatus.created);
  }

  Future<Result<MutationReceipt, LedgerFailure>> update(
    String id,
    Revision expectedRevision,
    ReplaceTransaction command, {
    Set<String>? tagIds,
  }) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _existing(tx, id);
      if (old.metadata.isDeleted) {
        throw const ReferenceDeleted('Transaction is deleted.');
      }
      requireRevision(old.metadata, expectedRevision);
      final previous = old.details;
      if ((previous.kind == TransactionKind.opening) !=
          (command.kind == TransactionKind.opening)) {
        throw const ValidationFailure(
          'Opening cannot change to or from an ordinary kind.',
        );
      }
      if (previous.kind == TransactionKind.opening &&
          (previous.accountId != command.accountId ||
              previous.currencyCode != command.currencyCode ||
              previous.occurredAt != command.occurredAt ||
              previous.utcOffsetMinutes != command.utcOffsetMinutes)) {
        throw const InvalidOpeningBoundary(
          'Opening identity, account, currency and occurrence time are fixed.',
        );
      }
      if (command.scheduledOccurrenceId != previous.scheduledOccurrenceId) {
        throw const ValidationFailure(
          'A transaction cannot replace its occurrence identity.',
        );
      }
      await _validate(tx, command, previous: previous);
      final editPolicy = await loadTransactionEditScopePolicy(tx);
      await requireTransactionEditable(
        tx,
        editPolicy,
        previous,
        transactionId: id,
      );
      await requireTransactionEditable(
        tx,
        editPolicy,
        command,
        transactionId: id,
      );
      final currentLinks = tagIds == null
          ? const <TagRelation>[]
          : await tx.transactionTagLinks(id);
      if (tagIds != null) {
        await validateTagSelection(
          tx,
          tagIds,
          previous: {for (final link in currentLinks) link.tagId},
        );
      }
      final next = LogicalTransaction(
        metadata: old.metadata,
        details: command,
        creationHash: old.creationHash,
      );
      final balances = await _balances(tx, contributionDelta(old, next));
      final stamp = tx.prepareMutation([
        old.metadata,
        ...relationMetadata(currentLinks),
      ]);
      await tx.updateTransaction(old, command, expectedRevision, stamp);
      if (tagIds != null) {
        await replaceTransactionTags(
          tx: tx,
          ids: ids,
          transactionId: id,
          current: currentLinks,
          next: tagIds,
          stamp: stamp,
        );
      }
      await _writeBalances(tx, balances, stamp);
      return MutationReceipt(
        id,
        old.metadata.revision + 1,
        MutationStatus.updated,
      );
    }),
  );

  Future<Result<MutationReceipt, LedgerFailure>> delete(
    String id,
    Revision expectedRevision,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _existing(tx, id);
      if (old.metadata.isDeleted) {
        return MutationReceipt(
          id,
          old.metadata.revision,
          MutationStatus.alreadyDeleted,
          isDeleted: true,
        );
      }
      requireRevision(old.metadata, expectedRevision);
      final editPolicy = await loadTransactionEditScopePolicy(tx);
      await requireTransactionEditable(
        tx,
        editPolicy,
        old.details,
        transactionId: id,
      );
      final balances = await _balances(tx, contributionDelta(old, null));
      final relations = await tx.transactionTagRelations(id);
      final attachments = await tx.attachments(transactionId: id);
      Occurrence? occurrence;
      if (old.details.scheduledOccurrenceId != null) {
        occurrence = await tx.occurrence(old.details.scheduledOccurrenceId!);
        if (occurrence == null || occurrence.metadata.isDeleted) {
          throw const IntegrityFailure(
            'Generated transaction has no live occurrence identity.',
          );
        }
      }
      final stamp = tx.prepareMutation([
        old.metadata,
        ...relations,
        ...attachments.map((attachment) => attachment.metadata),
        if (occurrence != null &&
            occurrence.details.status != OccurrenceStatus.cancelled)
          occurrence.metadata,
      ]);
      await tx.deleteTransaction(old, expectedRevision, stamp);
      await deleteTransactionAttachments(tx, attachments, stamp);
      for (final relation in relations) {
        await tx.deleteTransactionTag(relation, stamp);
      }
      await _writeBalances(tx, balances, stamp);
      if (occurrence != null &&
          occurrence.details.status != OccurrenceStatus.cancelled) {
        await tx.updateOccurrenceStatus(
          occurrence,
          OccurrenceStatus.cancelled,
          lastErrorCode: 'transaction_deleted',
          stamp: stamp,
        );
      }
      return MutationReceipt(
        id,
        old.metadata.revision + 1,
        MutationStatus.deleted,
        isDeleted: true,
      );
    }),
  );

  Future<Result<TransactionBatchReport, LedgerFailure>> batchUpdateCategory(
    BatchUpdateTransactionsCategory command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final transactions = await _loadBatch(tx, command.expectedRevisions);
      UuidV7.parse(command.categoryId);
      final target = await tx.category(command.categoryId);
      final categories = <String, Category>{};
      if (target != null) {
        categories[target.id] = target;
        if (target.details.parentId != null) {
          final parent = await tx.category(target.details.parentId!);
          if (parent != null) categories[parent.id] = parent;
        }
      }
      for (final transaction in transactions) {
        validateTransactionCategoryReference(
          transaction.details.kind,
          categories,
          command.categoryId,
          previousCategory: transaction.details.categoryId,
        );
      }
      final changed = [
        for (final transaction in transactions)
          if (transaction.details.categoryId != command.categoryId) transaction,
      ];
      if (changed.isEmpty) {
        return TransactionBatchReport(
          selectedCount: transactions.length,
          changedTransactionCount: 0,
        );
      }
      final stamp = tx.prepareMutation(
        changed.map((transaction) => transaction.metadata),
      );
      for (final transaction in changed) {
        await tx.updateTransaction(
          transaction,
          transaction.details.copyWith(categoryId: command.categoryId),
          Revision(transaction.metadata.revision),
          stamp,
        );
      }
      return TransactionBatchReport(
        selectedCount: transactions.length,
        changedTransactionCount: changed.length,
      );
    }),
  );

  Future<Result<TransactionBatchReport, LedgerFailure>> batchAddTags(
    BatchAddTransactionsTags command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final transactions = await _loadBatch(tx, command.expectedRevisions);
      await validateTagSelection(tx, command.tagIds);
      final plan = <(LogicalTransaction, List<TagRelation>, Set<String>)>[];
      for (final transaction in transactions) {
        final links = await tx.transactionTagLinks(transaction.id);
        final existing = {for (final link in links) link.tagId};
        final missing = command.tagIds.difference(existing);
        if (missing.isNotEmpty) plan.add((transaction, links, missing));
      }
      if (plan.isEmpty) {
        return TransactionBatchReport(
          selectedCount: transactions.length,
          changedTransactionCount: 0,
        );
      }
      final stamp = tx.prepareMutation([
        for (final (transaction, links, _) in plan) ...[
          transaction.metadata,
          ...relationMetadata(links),
        ],
      ]);
      var relationCount = 0;
      for (final (transaction, _, missing) in plan) {
        await tx.updateTransaction(
          transaction,
          transaction.details,
          Revision(transaction.metadata.revision),
          stamp,
        );
        for (final tagId in missing.toList()..sort()) {
          await tx.insertTransactionTag(
            ids.generate().value,
            transaction.id,
            tagId,
            stamp,
          );
          relationCount++;
        }
      }
      return TransactionBatchReport(
        selectedCount: transactions.length,
        changedTransactionCount: plan.length,
        changedRelationCount: relationCount,
      );
    }),
  );

  Future<Result<TransactionBatchReport, LedgerFailure>> batchRemoveTags(
    BatchRemoveTransactionsTags command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final transactions = await _loadBatch(tx, command.expectedRevisions);
      for (final tagId in command.tagIds) {
        UuidV7.parse(tagId);
      }
      final plan =
          <(LogicalTransaction, List<TagRelation>, List<TagRelation>)>[];
      for (final transaction in transactions) {
        final links = await tx.transactionTagLinks(transaction.id);
        final removed = [
          for (final link in links)
            if (command.tagIds.contains(link.tagId)) link,
        ];
        if (removed.isNotEmpty) plan.add((transaction, links, removed));
      }
      if (plan.isEmpty) {
        return TransactionBatchReport(
          selectedCount: transactions.length,
          changedTransactionCount: 0,
        );
      }
      final stamp = tx.prepareMutation([
        for (final (transaction, links, _) in plan) ...[
          transaction.metadata,
          ...relationMetadata(links),
        ],
      ]);
      var relationCount = 0;
      for (final (transaction, _, removed) in plan) {
        await tx.updateTransaction(
          transaction,
          transaction.details,
          Revision(transaction.metadata.revision),
          stamp,
        );
        for (final relation in removed) {
          await tx.deleteTransactionTag(relation.metadata, stamp);
          relationCount++;
        }
      }
      return TransactionBatchReport(
        selectedCount: transactions.length,
        changedTransactionCount: plan.length,
        changedRelationCount: relationCount,
      );
    }),
  );

  Future<Result<TransactionBatchReport, LedgerFailure>> batchDelete(
    BatchDeleteTransactions command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final transactions = await _loadBatch(tx, command.expectedRevisions);
      final linksByTransaction = <String, List<RowMetadata>>{};
      final attachmentsByTransaction = <String, List<Attachment>>{};
      final relations = <TagRelation>[];
      final attachments = <Attachment>[];
      final occurrences = <String, Occurrence>{};
      final delta = <String, BigInt>{};
      for (final transaction in transactions) {
        final links = await tx.transactionTagLinks(transaction.id);
        linksByTransaction[transaction.id] = [
          for (final link in links) link.metadata,
        ];
        final transactionAttachments = await tx.attachments(
          transactionId: transaction.id,
        );
        attachmentsByTransaction[transaction.id] = transactionAttachments;
        attachments.addAll(transactionAttachments);
        relations.addAll(links);
        final occurrence = await liveOccurrenceForTransaction(tx, transaction);
        if (occurrence != null) occurrences[occurrence.id] = occurrence;
        for (final entry in contributionDelta(transaction, null).entries) {
          delta[entry.key] = (delta[entry.key] ?? BigInt.zero) + entry.value;
        }
      }
      final balances = await _balances(tx, delta);
      final toCancel = [
        for (final occurrence in occurrences.values)
          if (occurrence.details.status != OccurrenceStatus.cancelled)
            occurrence,
      ];
      final stamp = tx.prepareMutation([
        ...transactions.map((transaction) => transaction.metadata),
        ...relationMetadata(relations),
        ...attachments.map((attachment) => attachment.metadata),
        ...toCancel.map((occurrence) => occurrence.metadata),
      ]);
      for (final transaction in transactions) {
        await tx.deleteTransaction(
          transaction,
          Revision(transaction.metadata.revision),
          stamp,
        );
        await deleteTransactionAttachments(
          tx,
          attachmentsByTransaction[transaction.id]!,
          stamp,
        );
        for (final relation in linksByTransaction[transaction.id]!) {
          await tx.deleteTransactionTag(relation, stamp);
        }
        final occurrence =
            occurrences[transaction.details.scheduledOccurrenceId];
        if (occurrence != null) {
          await cancelOccurrenceIfNeeded(tx, occurrence, stamp);
        }
      }
      await _writeBalances(tx, balances, stamp);
      await ensureAuditClean(tx, 'Batch transaction deletion');
      return TransactionBatchReport(
        selectedCount: transactions.length,
        changedTransactionCount: transactions.length,
        changedRelationCount: relations.length,
        cancelledOccurrenceCount: toCancel.length,
      );
    }),
  );

  Future<List<LogicalTransaction>> _loadBatch(
    LedgerTx tx,
    Map<String, Revision> expectedRevisions,
  ) async {
    final editPolicy = await loadTransactionEditScopePolicy(tx);
    final loaded = <LogicalTransaction>[];
    for (final id in expectedRevisions.keys.toList()..sort()) {
      UuidV7.parse(id);
      final transaction = await tx.transaction(id);
      if (transaction == null) {
        throw ReferenceNotFound(
          'Transaction $id is missing.',
          field: 'transaction',
        );
      }
      if (transaction.metadata.isDeleted) {
        throw ReferenceDeleted(
          'Transaction $id is deleted.',
          field: 'transaction',
        );
      }
      if (transaction.details.kind == TransactionKind.opening) {
        throw ValidationFailure(
          'Opening transactions are excluded from batch operations ($id).',
          field: 'transaction',
        );
      }
      final expected = expectedRevisions[id]!;
      if (transaction.metadata.revision != expected.value) {
        throw RevisionConflict(
          'Batch aborted: transaction $id has revision '
          '${transaction.metadata.revision}, expected ${expected.value}.',
        );
      }
      await requireTransactionEditable(
        tx,
        editPolicy,
        transaction.details,
        transactionId: id,
      );
      loaded.add(transaction);
    }
    return loaded;
  }

  Future<LogicalTransaction> _existing(LedgerTx tx, String id) async {
    UuidV7.parse(id);
    final old = await tx.transaction(id);
    if (old == null) throw const ReferenceNotFound('Transaction is missing.');
    return old;
  }

  Future<void> _validate(
    LedgerTx tx,
    TransactionDetails d, {
    TransactionDetails? previous,
    bool checkVisibility = true,
  }) async {
    validateTransactionDetails(d);
    final accounts = <String, Account>{};
    final openings = <String, LogicalTransaction>{};
    for (final id in d.accountIds) {
      final a = await tx.account(id);
      if (a != null) accounts[id] = a;
      final o = await tx.opening(id);
      if (o != null) {
        final t = await tx.transaction(o.metadata.id);
        if (t != null) openings[id] = t;
      }
    }
    final categories = <String, Category>{};
    if (d.categoryId != null) {
      final c = await tx.category(d.categoryId!);
      if (c != null) {
        categories[c.id] = c;
        if (c.details.parentId != null) {
          final root = await tx.category(c.details.parentId!);
          if (root != null) categories[root.id] = root;
        }
      }
    }
    validateTransactionReferences(
      d,
      accounts,
      categories,
      openings,
      previousAccounts: previous?.accountIds ?? const {},
      previousCategory: previous?.categoryId,
      checkVisibility: checkVisibility,
    );
  }

  /// All final values are checked before the first transaction/projection write.
  Future<Map<String, (int, int)>> _balances(
    LedgerTx tx,
    Map<String, BigInt> delta,
  ) async {
    final result = <String, (int, int)>{};
    for (final id in delta.keys.toList()..sort()) {
      final a = await tx.account(id);
      if (a == null || a.kind != 'leaf' || a.metadata.isDeleted) {
        throw const IntegrityFailure('Affected account must be a live leaf.');
      }
      final p = await tx.projection(id);
      if (p == null) {
        throw const IntegrityFailure('Affected account projection is missing.');
      }
      result[id] = (
        p.balanceMinor,
        checkedBalance(BigInt.from(p.balanceMinor) + delta[id]!),
      );
    }
    return result;
  }

  Future<void> _writeBalances(
    LedgerTx tx,
    Map<String, (int, int)> balances,
    MutationStamp stamp,
  ) async {
    for (final entry in balances.entries) {
      final (before, after) = entry.value;
      if (before != after) {
        await tx.writeProjection(
          entry.key,
          after,
          stamp,
          expectedBalance: before,
        );
      }
    }
  }
}
