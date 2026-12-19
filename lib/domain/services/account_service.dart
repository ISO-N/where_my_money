import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/account.dart';
import '../entities/account_operations.dart';
import '../entities/attachment.dart';
import '../entities/category.dart';
import '../entities/logical_transaction.dart';
import '../entities/tag.dart';
import '../entities/template.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/account_operation_commands.dart';
import '../value_objects/ledger_commands.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/opening_creation_hash.dart';
import '../value_objects/reference_report.dart';
import '../value_objects/revision.dart';
import '../value_objects/transaction_validation.dart';
import 'balance_projection_service.dart';
import 'ledger_result.dart';
import 'tag_references.dart';
import 'transaction_mutation_support.dart';
import 'transaction_references.dart';

final class AccountService {
  AccountService(this.unitOfWork, {required this.ids});
  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;

  Future<Result<AccountId, LedgerFailure>> create(
    CreateAccountWithOpening command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) => createAccountInTransaction(tx, ids, command)),
  );

  Future<Result<void, LedgerFailure>> update(UpdateAccount command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          final old = await _account(tx, command.id);
          requireRevision(old.metadata, command.expectedRevision);
          validateAccountDetails(command.details);
          await _uniqueName(tx, command.details.name, except: old.id);
          if (old.details.currencyCode != command.details.currencyCode &&
              await tx.accountCurrencyReferenced(old.id)) {
            throw const CurrencyMismatch(
              'Currency is locked by a transaction or template, including tombstones.',
            );
          }
          await tx.updateAccount(
            old,
            command.details,
            command.expectedRevision,
            tx.prepareMutation([old.metadata]),
          );
        }),
      );

  Future<Result<void, LedgerFailure>> reorder(ReorderAccounts command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          if (command.ordered.length < 2) return;
          final loaded = <Account>[];
          final orderedIds = <String>{};
          for (final requested in command.ordered) {
            if (!orderedIds.add(requested.id)) {
              throw const ValidationFailure(
                'Account reorder contains a duplicate ID.',
                field: 'account',
              );
            }
            final current = await _account(tx, requested.id);
            requireRevision(
              current.metadata,
              Revision(requested.metadata.revision),
            );
            loaded.add(current);
          }
          final siblings = (await tx.accounts())
              .where((row) => row.kind == 'leaf' && row.parentId == null)
              .map((row) => row.id)
              .toSet();
          if (siblings.length != orderedIds.length ||
              !siblings.containsAll(orderedIds)) {
            throw const ValidationFailure(
              'Account reorder must include every live root account.',
              field: 'account',
            );
          }
          final stamp = tx.prepareMutation(
            loaded.map((account) => account.metadata),
          );
          for (var index = 0; index < loaded.length; index++) {
            final current = loaded[index];
            if (current.details.sortOrder == index) continue;
            final details = current.details;
            await tx.updateAccount(
              current,
              AccountDetails(
                name: details.name,
                currencyCode: details.currencyCode,
                accountType: details.accountType,
                nature: details.nature,
                iconKey: details.iconKey,
                colorArgb: details.colorArgb,
                sortOrder: index,
                isHidden: details.isHidden,
                includeInStatistics: details.includeInStatistics,
                note: details.note,
              ),
              Revision(current.metadata.revision),
              stamp,
            );
          }
        }),
      );

  Future<ReferenceReport> inspectDelete(AccountId id) =>
      unitOfWork.run((tx) async {
        await _account(tx, id);
        return tx.accountReferences(id);
      });

  Future<Result<void, LedgerFailure>> delete(
    AccountId id,
    Revision expected,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _account(tx, id);
      requireRevision(old.metadata, expected);
      final references = await tx.accountReferences(id);
      if (!references.canDelete || references.openings > 1) {
        throw ReferenceInUse(
          'Account has live references: ${references.transactions} transactions, ${references.templates} templates, ${references.pendingOccurrences} pending occurrences.',
          field: 'account',
        );
      }
      final opening = await tx.opening(id);
      final projection = await tx.projection(id);
      if (opening == null || projection == null) {
        throw const IntegrityFailure(
          'Account must retain an opening identity and projection.',
        );
      }
      final expectedBalance = opening.metadata.isDeleted
          ? 0
          : opening.amountMinor;
      if (projection.balanceMinor != expectedBalance) {
        throw const IntegrityFailure(
          'Projection does not match the remaining opening contribution.',
        );
      }
      final relations = await tx.transactionTagRelations(opening.metadata.id);
      final importLinks = await tx.importLinksForTransaction(
        opening.metadata.id,
      );
      final openingAttachments = await tx.attachments(
        transactionId: opening.metadata.id,
      );
      final stamp = tx.prepareMutation([
        old.metadata,
        if (!opening.metadata.isDeleted) opening.metadata,
        ...relations,
        ...importLinks.map((link) => link.metadata),
        ...openingAttachments.map((attachment) => attachment.metadata),
      ]);
      for (final relation in relations) {
        await tx.deleteTransactionTag(relation, stamp);
      }
      for (final link in importLinks) {
        await tx.deleteImportLink(
          link,
          Revision(link.metadata.revision),
          stamp,
        );
      }
      await deleteTransactionAttachments(tx, openingAttachments, stamp);
      if (!opening.metadata.isDeleted) {
        await tx.deleteOpening(opening, stamp);
      }
      await tx.deleteAccount(old, expected, stamp);
      await tx.writeProjection(
        id,
        0,
        stamp,
        expectedBalance: projection.balanceMinor,
      );
    }),
  );

  Future<Result<void, LedgerFailure>> updateOpening(UpdateOpening command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          await _account(tx, command.accountId);
          final opening = await tx.opening(command.accountId);
          final projection = await tx.projection(command.accountId);
          if (opening == null || projection == null) {
            throw const IntegrityFailure('Opening or projection is missing.');
          }
          if (opening.metadata.isDeleted) {
            throw const ReferenceDeleted('Opening is deleted.');
          }
          requireRevision(opening.metadata, command.expectedRevision);
          final editPolicy = await loadTransactionEditScopePolicy(tx);
          await requireTransactionEditable(
            tx,
            editPolicy,
            openingAsTransaction(opening).details,
            transactionId: opening.metadata.id,
          );
          validateAmount(command.amountMinor);
          final currentLinks = command.tagIds == null
              ? const <TagRelation>[]
              : await tx.transactionTagLinks(opening.metadata.id);
          if (command.tagIds != null) {
            await validateTagSelection(
              tx,
              command.tagIds!,
              previous: {for (final link in currentLinks) link.tagId},
            );
          }
          final balance = checkedBalance(
            BigInt.from(projection.balanceMinor) +
                BigInt.from(command.amountMinor) -
                BigInt.from(opening.amountMinor),
          );
          final stamp = tx.prepareMutation([
            opening.metadata,
            ...relationMetadata(currentLinks),
          ]);
          await tx.updateOpening(
            opening,
            command.amountMinor,
            command.expectedRevision,
            stamp,
          );
          if (command.tagIds != null) {
            await replaceTransactionTags(
              tx: tx,
              ids: ids,
              transactionId: opening.metadata.id,
              current: currentLinks,
              next: command.tagIds!,
              stamp: stamp,
            );
          }
          if (balance != projection.balanceMinor) {
            await tx.writeProjection(
              command.accountId,
              balance,
              stamp,
              expectedBalance: projection.balanceMinor,
            );
          }
        }),
      );

  Future<AccountMigrationPreview> inspectMigration(
    String sourceAccountId,
    String targetAccountId,
  ) =>
      _AccountTransactionOperations(this)
          .inspectMigration(sourceAccountId, targetAccountId);

  Future<Result<AccountMigrationResult, LedgerFailure>> migrateTransactions(
    MigrateAccountTransactions command,
  ) => _AccountTransactionOperations(this).migrateTransactions(command);

  Future<AccountClearPreview> inspectClear(String accountId) =>
      _AccountTransactionOperations(this).inspectClear(accountId);

  Future<Result<AccountClearResult, LedgerFailure>> clearTransactions(
    ClearAccountTransactions command,
  ) => _AccountTransactionOperations(this).clearTransactions(command);

  Future<Account> _account(LedgerTx tx, String id) async {
    UuidV7.parse(id);
    final value = await tx.account(id);
    if (value == null) {
      throw const ReferenceNotFound('Account not found.', field: 'account');
    }
    if (value.metadata.isDeleted) {
      throw const ReferenceDeleted('Account is deleted.', field: 'account');
    }
    if (value.kind != 'leaf' || value.parentId != null) {
      throw const ValidationFailure(
        'P0 only supports independent leaf accounts.',
      );
    }
    return value;
  }
}

Future<void> _uniqueName(LedgerTx tx, String name, {String? except}) async {
  final key = nameKey(name);
  if ((await tx.accounts()).any(
    (account) =>
        account.id != except &&
        account.parentId == null &&
        account.nameKey == key,
  )) {
    throw const ValidationFailure(
      'An account with this name already exists.',
      field: 'name',
    );
  }
}

/// Shared with bootstrap; it reuses the caller's transaction and common stamp.
Future<AccountId> createAccountInTransaction(
  LedgerTx tx,
  IdGenerator ids,
  CreateAccountWithOpening command, {
  MutationStamp? stamp,
}) async {
  validateAccountDetails(command.details);
  validateAmount(command.openingAmountMinor);
  if (command.occurredAt < 0 ||
      command.utcOffsetMinutes < -840 ||
      command.utcOffsetMinutes > 840) {
    throw const ValidationFailure(
      'Invalid opening occurrence time or UTC offset.',
      field: 'occurredAt',
    );
  }
  await _uniqueName(tx, command.details.name);
  final accountId = ids.generate().value;
  final openingId = ids.generate().value;
  final time = stamp ?? tx.prepareMutation([]);
  final opening = OpeningTransaction(
    metadata: RowMetadata(
      id: openingId,
      createdAt: time.timeMs,
      updatedAt: time.timeMs,
      revision: 1,
    ),
    accountId: accountId,
    currencyCode: command.details.currencyCode,
    amountMinor: command.openingAmountMinor,
    occurredAt: command.occurredAt,
    utcOffsetMinutes: command.utcOffsetMinutes,
    creationHash: openingCreationHash(
      id: openingId,
      accountId: accountId,
      currency: command.details.currencyCode,
      amountMinor: command.openingAmountMinor,
      occurredAt: command.occurredAt,
      utcOffsetMinutes: command.utcOffsetMinutes,
    ),
  );
  await tx.insertAccount(accountId, command.details, time);
  await tx.insertOpening(opening, time);
  await tx.writeProjection(accountId, command.openingAmountMinor, time);
  return accountId;
}

extension _AccountTransactionOperations on AccountService {
  Future<AccountMigrationPreview> inspectMigration(
    String sourceAccountId,
    String targetAccountId,
  ) => unitOfWork.run(
    (tx) async => (await _planMigration(
      tx,
      sourceAccountId,
      targetAccountId,
      enforceEditScope: false,
    )).preview,
  );

  Future<Result<AccountMigrationResult, LedgerFailure>> migrateTransactions(
    MigrateAccountTransactions command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final source = await _account(tx, command.sourceAccountId);
      final target = await _account(tx, command.targetAccountId);
      requireRevision(source.metadata, command.expectedSourceRevision);
      requireRevision(target.metadata, command.expectedTargetRevision);
      final plan = await _planMigration(
        tx,
        command.sourceAccountId,
        command.targetAccountId,
        enforceEditScope: true,
      );
      _ensureRevisionPlanMatches(
        'Migration',
        command.expectedTransactionRevisions,
        plan.preview.expectedTransactionRevisions,
      );

      final delta = <String, BigInt>{};
      final targetOpening = plan.preview.targetOpening;
      final sourceOpening = plan.preview.sourceOpening;
      if (sourceOpening != null) {
        addContributionDelta(delta, openingAsTransaction(sourceOpening), null);
        addContributionDelta(
          delta,
          openingAsTransaction(targetOpening),
          openingAsTransaction(
            _mergedOpeningTransaction(
              targetOpening,
              plan.preview.mergedOpeningAmountMinor!,
            ),
          ),
        );
      }
      for (final moved in plan.moved) {
        addContributionDelta(delta, moved.transaction, moved.next);
      }
      for (final internal in plan.internalTransfers) {
        addContributionDelta(delta, internal, null);
      }
      final beforeBalances = await computeFinalBalances(tx, delta);

      final internalLinks = <TagRelation>[];
      final internalImportLinks = <String, List<RowMetadata>>{};
      final internalAttachments = <String, List<Attachment>>{};
      final attachments = <Attachment>[];
      final occurrences = <String, Occurrence>{};
      for (final internal in plan.internalTransfers) {
        internalLinks.addAll(await tx.transactionTagLinks(internal.id));
        internalImportLinks[internal.id] =
            await importLinkMetadataForTransaction(tx, internal.id);
        final transactionAttachments = await tx.attachments(
          transactionId: internal.id,
        );
        internalAttachments[internal.id] = transactionAttachments;
        attachments.addAll(transactionAttachments);
        final occurrence = await liveOccurrenceForTransaction(tx, internal);
        if (occurrence != null) occurrences[occurrence.id] = occurrence;
      }
      final sourceOpeningLinks = sourceOpening == null
          ? const <TagRelation>[]
          : await tx.transactionTagLinks(sourceOpening.metadata.id);
      final sourceOpeningImportLinks = sourceOpening == null
          ? const <RowMetadata>[]
          : await importLinkMetadataForTransaction(
              tx,
              sourceOpening.metadata.id,
            );
      final sourceOpeningAttachments = sourceOpening == null
          ? const <Attachment>[]
          : await tx.attachments(transactionId: sourceOpening.metadata.id);
      attachments.addAll(sourceOpeningAttachments);
      final targetOpeningTagIds = sourceOpening == null
          ? const <String>{}
          : (await tx.transactionTagIds(targetOpening.metadata.id)).toSet();
      final toCancel = [
        for (final occurrence in occurrences.values)
          if (occurrence.details.status != OccurrenceStatus.cancelled)
            occurrence,
      ];

      final stamp = tx.prepareMutation([
        ...plan.moved.map((item) => item.transaction.metadata),
        ...plan.internalTransfers.map((item) => item.metadata),
        if (sourceOpening != null) sourceOpening.metadata,
        if (sourceOpening != null) targetOpening.metadata,
        ...relationMetadata(internalLinks),
        ...relationMetadata(sourceOpeningLinks),
        for (final links in internalImportLinks.values) ...links,
        ...sourceOpeningImportLinks,
        ...attachments.map((attachment) => attachment.metadata),
        ...toCancel.map((occurrence) => occurrence.metadata),
      ]);

      for (final moved in plan.moved) {
        await tx.updateTransaction(
          moved.transaction,
          moved.next.details,
          Revision(moved.transaction.metadata.revision),
          stamp,
        );
      }
      for (final internal in plan.internalTransfers) {
        await tx.deleteTransaction(
          internal,
          Revision(internal.metadata.revision),
          stamp,
        );
        await deleteImportLinksForTransaction(tx, internal.id, stamp);
        await deleteTransactionAttachments(
          tx,
          internalAttachments[internal.id]!,
          stamp,
        );
      }
      for (final relation in internalLinks) {
        await tx.deleteTransactionTag(relation.metadata, stamp);
      }
      for (final occurrence in occurrences.values) {
        await cancelOccurrenceIfNeeded(tx, occurrence, stamp);
      }
      if (sourceOpening != null) {
        for (final relation in sourceOpeningLinks) {
          if (!targetOpeningTagIds.add(relation.tagId)) {
            await tx.deleteTransactionTag(relation.metadata, stamp);
            continue;
          }
          await tx.insertTransactionTag(
            ids.generate().value,
            targetOpening.metadata.id,
            relation.tagId,
            stamp,
          );
          await tx.deleteTransactionTag(relation.metadata, stamp);
        }
        await tx.updateOpening(
          targetOpening,
          plan.preview.mergedOpeningAmountMinor!,
          Revision(targetOpening.metadata.revision),
          stamp,
        );
        await deleteTransactionAttachments(tx, sourceOpeningAttachments, stamp);
        await deleteImportLinksForTransaction(
          tx,
          sourceOpening.metadata.id,
          stamp,
        );
        await tx.deleteOpening(sourceOpening, stamp);
      }
      await writeFinalBalances(tx, beforeBalances, stamp);
      await ensureAuditClean(tx, 'Account transaction migration');
      return AccountMigrationResult(
        migratedTransactions: plan.moved.length,
        deletedInternalTransfers: plan.internalTransfers.length,
        cancelledOccurrences: toCancel.length,
        sourceBalanceAfterMinor: _finalBalance(
          command.sourceAccountId,
          beforeBalances,
          plan.preview.sourceBalanceMinor,
        ),
        targetBalanceAfterMinor: _finalBalance(
          command.targetAccountId,
          beforeBalances,
          plan.preview.targetBalanceMinor,
        ),
        mergedOpeningAmountMinor: plan.preview.mergedOpeningAmountMinor,
      );
    }),
  );

  Future<AccountClearPreview> inspectClear(String accountId) =>
      unitOfWork.run((tx) => _planClear(tx, accountId));

  Future<Result<AccountClearResult, LedgerFailure>> clearTransactions(
    ClearAccountTransactions command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final account = await _account(tx, command.accountId);
      requireRevision(account.metadata, command.expectedAccountRevision);
      final preview = await _planClear(tx, command.accountId);
      _ensureRevisionPlanMatches(
        'Account cleanup',
        command.expectedTransactionRevisions,
        preview.expectedTransactionRevisions,
      );
      final editPolicy = await loadTransactionEditScopePolicy(tx);
      for (final transaction in preview.transactions) {
        await requireTransactionEditable(
          tx,
          editPolicy,
          transaction.details,
          transactionId: transaction.id,
        );
      }

      final delta = <String, BigInt>{};
      final relations = <TagRelation>[];
      final importLinksByTransaction = <String, List<RowMetadata>>{};
      final attachmentsByTransaction = <String, List<Attachment>>{};
      final attachments = <Attachment>[];
      final occurrences = <String, Occurrence>{};
      for (final transaction in preview.transactions) {
        for (final entry in contributionDelta(transaction, null).entries) {
          delta[entry.key] = (delta[entry.key] ?? BigInt.zero) + entry.value;
        }
        relations.addAll(await tx.transactionTagLinks(transaction.id));
        importLinksByTransaction[transaction.id] =
            await importLinkMetadataForTransaction(tx, transaction.id);
        final transactionAttachments = await tx.attachments(
          transactionId: transaction.id,
        );
        attachmentsByTransaction[transaction.id] = transactionAttachments;
        attachments.addAll(transactionAttachments);
        final occurrence = await liveOccurrenceForTransaction(tx, transaction);
        if (occurrence != null) occurrences[occurrence.id] = occurrence;
      }
      final beforeBalances = await computeFinalBalances(tx, delta);
      final toCancel = [
        for (final occurrence in occurrences.values)
          if (occurrence.details.status != OccurrenceStatus.cancelled)
            occurrence,
      ];
      final stamp = tx.prepareMutation([
        ...preview.transactions.map((transaction) => transaction.metadata),
        ...relationMetadata(relations),
        for (final links in importLinksByTransaction.values) ...links,
        ...attachments.map((attachment) => attachment.metadata),
        ...toCancel.map((occurrence) => occurrence.metadata),
      ]);
      final linksByTransaction = <String, List<TagRelation>>{};
      for (final transaction in preview.transactions) {
        linksByTransaction[transaction.id] = await tx.transactionTagLinks(
          transaction.id,
        );
      }
      for (final transaction in preview.transactions) {
        await tx.deleteTransaction(
          transaction,
          Revision(transaction.metadata.revision),
          stamp,
        );
        await deleteImportLinksForTransaction(tx, transaction.id, stamp);
        await deleteTransactionAttachments(
          tx,
          attachmentsByTransaction[transaction.id]!,
          stamp,
        );
        for (final relation in linksByTransaction[transaction.id]!) {
          await tx.deleteTransactionTag(relation.metadata, stamp);
        }
        final occurrence =
            occurrences[transaction.details.scheduledOccurrenceId];
        if (occurrence != null) {
          await cancelOccurrenceIfNeeded(tx, occurrence, stamp);
        }
      }
      await writeFinalBalances(tx, beforeBalances, stamp);
      await ensureAuditClean(tx, 'Account transaction cleanup');
      return AccountClearResult(
        deletedTransactions: preview.transactions.length,
        crossAccountTransfers: preview.crossAccountTransferCount,
        changedCounterAccounts: preview.counterAccountIds.length,
        cleanedTagRelations: relations.length,
        cancelledOccurrences: toCancel.length,
        retainedOpeningId: preview.opening.metadata.id,
        balanceAfterMinor: _finalBalance(
          command.accountId,
          beforeBalances,
          preview.balanceMinor,
        ),
      );
    }),
  );

  Future<_MigrationPlan> _planMigration(
    LedgerTx tx,
    String sourceAccountId,
    String targetAccountId, {
    required bool enforceEditScope,
  }) async {
    final source = await _account(tx, sourceAccountId);
    final target = await _account(tx, targetAccountId);
    if (source.id == target.id) {
      throw const ValidationFailure(
        'Source and target accounts must differ.',
        field: 'account',
      );
    }
    if (target.details.isHidden) {
      throw const ValidationFailure(
        'Target account is hidden and cannot receive migrated transactions.',
        field: 'account',
      );
    }
    if (source.details.currencyCode != target.details.currencyCode) {
      throw const CurrencyMismatch(
        'Source and target accounts must have the same currency.',
      );
    }
    final targetOpening = await tx.opening(target.id);
    if (targetOpening == null) {
      throw const IntegrityFailure('Target account has no lifetime opening.');
    }
    final sourceOpeningRecord = await tx.opening(source.id);
    if (sourceOpeningRecord == null) {
      throw const IntegrityFailure('Source account has no lifetime opening.');
    }
    final sourceOpening = sourceOpeningRecord.metadata.isDeleted
        ? null
        : sourceOpeningRecord;
    if (sourceOpening != null && targetOpening.metadata.isDeleted) {
      throw const ReferenceDeleted(
        'Target opening is deleted and cannot accept the merged source opening.',
        field: 'opening',
      );
    }
    final touching = await tx.liveTransactionsTouchingAccount(source.id);
    final ordinary = [
      for (final transaction in touching)
        if (transaction.details.kind != TransactionKind.opening) transaction,
    ];
    if (ordinary.isEmpty) {
      throw const ValidationFailure(
        'Source account has no live ordinary transactions to migrate.',
        field: 'account',
      );
    }

    final internalTransfers = <LogicalTransaction>[];
    final moved = <_MigratedTransaction>[];
    for (final transaction in ordinary) {
      final details = transaction.details;
      final isInternal =
          details.kind == TransactionKind.transfer &&
          ((details.accountId == source.id &&
                  details.counterAccountId == target.id) ||
              (details.accountId == target.id &&
                  details.counterAccountId == source.id));
      if (isInternal) {
        internalTransfers.add(transaction);
        continue;
      }
      final TransactionDetails nextDetails;
      if (details.kind == TransactionKind.transfer) {
        if (details.accountId == source.id) {
          nextDetails = details.copyWith(
            accountId: target.id,
            currencyCode: target.details.currencyCode,
          );
        } else if (details.counterAccountId == source.id) {
          nextDetails = details.copyWith(
            counterAccountId: target.id,
            counterCurrencyCode: target.details.currencyCode,
          );
        } else {
          throw const IntegrityFailure(
            'Transfer does not reference the source account.',
          );
        }
      } else {
        nextDetails = details.copyWith(
          accountId: target.id,
          currencyCode: target.details.currencyCode,
        );
      }
      if (nextDetails.occurredAt <= targetOpening.occurredAt) {
        throw InvalidOpeningBoundary(
          'Transaction ${transaction.id} must occur strictly after the target '
          'account opening time ${targetOpening.occurredAt}.',
        );
      }
      await _validateMigratedTransaction(tx, nextDetails);
      moved.add(
        _MigratedTransaction(
          transaction: transaction,
          next: LogicalTransaction(
            metadata: transaction.metadata,
            details: nextDetails,
            creationHash: transaction.creationHash,
          ),
        ),
      );
    }

    final mergedAmount = sourceOpening == null
        ? null
        : checkedOpeningMergeAmount(
            BigInt.from(targetOpening.amountMinor) +
                BigInt.from(sourceOpening.amountMinor),
          );

    var tagRelationsToClean = 0;
    final occurrences = <String, Occurrence>{};
    for (final internal in internalTransfers) {
      tagRelationsToClean += (await tx.transactionTagLinks(internal.id)).length;
      final occurrence = await liveOccurrenceForTransaction(tx, internal);
      if (occurrence != null) occurrences[occurrence.id] = occurrence;
    }
    final sourceOpeningLinks = sourceOpening == null
        ? const <TagRelation>[]
        : await tx.transactionTagLinks(sourceOpening.metadata.id);
    final targetOpeningTagIds = sourceOpening == null
        ? const <String>{}
        : (await tx.transactionTagIds(targetOpening.metadata.id)).toSet();

    final expectedRevisions = <String, Revision>{
      for (final transaction in ordinary)
        transaction.id: Revision(transaction.metadata.revision),
      if (sourceOpeningRecord.metadata.isDeleted == false)
        sourceOpeningRecord.metadata.id: Revision(
          sourceOpeningRecord.metadata.revision,
        ),
      if (!targetOpening.metadata.isDeleted)
        targetOpening.metadata.id: Revision(targetOpening.metadata.revision),
    };

    if (enforceEditScope) {
      final editPolicy = await loadTransactionEditScopePolicy(tx);
      if (sourceOpening != null) {
        await requireTransactionEditable(
          tx,
          editPolicy,
          openingAsTransaction(sourceOpening).details,
          transactionId: sourceOpening.metadata.id,
        );
        await requireTransactionEditable(
          tx,
          editPolicy,
          openingAsTransaction(targetOpening).details,
          transactionId: targetOpening.metadata.id,
        );
      }
      for (final transaction in ordinary) {
        await requireTransactionEditable(
          tx,
          editPolicy,
          transaction.details,
          transactionId: transaction.id,
        );
      }
      for (final item in moved) {
        await requireTransactionEditable(
          tx,
          editPolicy,
          item.next.details,
          transactionId: item.transaction.id,
        );
      }
    }

    final sourceProjection = await tx.projection(source.id);
    final targetProjection = await tx.projection(target.id);
    if (sourceProjection == null || targetProjection == null) {
      throw const IntegrityFailure('Affected account projection is missing.');
    }
    final counterAccountIds = <String>{};
    for (final transaction in ordinary) {
      if (transaction.details.kind != TransactionKind.transfer) continue;
      final other = transaction.details.accountId == source.id
          ? transaction.details.counterAccountId
          : transaction.details.accountId;
      if (other != null && other != target.id) counterAccountIds.add(other);
    }
    return _MigrationPlan(
      preview: AccountMigrationPreview(
        source: source,
        target: target,
        sourceOpening: sourceOpening,
        targetOpening: targetOpening,
        ordinaryTransactions: ordinary,
        internalTransfers: internalTransfers,
        movedTransactions: [for (final item in moved) item.transaction],
        tagRelationsToClean: tagRelationsToClean,
        sourceOpeningTagRelations: sourceOpeningLinks.length,
        targetOpeningTagIds: targetOpeningTagIds,
        occurrencesToCancel: [
          for (final occurrence in occurrences.values)
            if (occurrence.details.status != OccurrenceStatus.cancelled) 1,
        ].length,
        counterAccountIds: counterAccountIds,
        expectedTransactionRevisions: Map.unmodifiable(expectedRevisions),
        mergeOpenings: sourceOpening != null,
        mergedOpeningAmountMinor: mergedAmount,
        sourceBalanceMinor: sourceProjection.balanceMinor,
        targetBalanceMinor: targetProjection.balanceMinor,
      ),
      moved: moved,
      internalTransfers: internalTransfers,
    );
  }

  Future<AccountClearPreview> _planClear(LedgerTx tx, String accountId) async {
    final account = await _account(tx, accountId);
    final opening = await tx.opening(account.id);
    if (opening == null) {
      throw const IntegrityFailure('Account has no lifetime opening identity.');
    }
    final projection = await tx.projection(account.id);
    if (projection == null) {
      throw const IntegrityFailure('Account projection is missing.');
    }
    final touching = await tx.liveTransactionsTouchingAccount(account.id);
    final transactions = [
      for (final transaction in touching)
        if (transaction.details.kind != TransactionKind.opening) transaction,
    ];
    final counterAccountIds = <String>{};
    var crossAccountTransfers = 0;
    var tagRelationCount = 0;
    final occurrences = <String, Occurrence>{};
    for (final transaction in transactions) {
      if (transaction.details.kind == TransactionKind.transfer) {
        crossAccountTransfers++;
        final counter = transaction.details.accountId == account.id
            ? transaction.details.counterAccountId
            : transaction.details.accountId;
        if (counter != null) counterAccountIds.add(counter);
      }
      tagRelationCount += (await tx.transactionTagLinks(transaction.id)).length;
      final occurrence = await liveOccurrenceForTransaction(tx, transaction);
      if (occurrence != null) occurrences[occurrence.id] = occurrence;
    }
    return AccountClearPreview(
      account: account,
      opening: opening,
      transactions: transactions,
      crossAccountTransferCount: crossAccountTransfers,
      counterAccountIds: counterAccountIds,
      tagRelationCount: tagRelationCount,
      occurrencesToCancel: [
        for (final occurrence in occurrences.values)
          if (occurrence.details.status != OccurrenceStatus.cancelled) 1,
      ].length,
      expectedTransactionRevisions: Map.unmodifiable({
        for (final transaction in transactions)
          transaction.id: Revision(transaction.metadata.revision),
      }),
      balanceMinor: projection.balanceMinor,
    );
  }

  Future<void> _validateMigratedTransaction(
    LedgerTx tx,
    TransactionDetails details,
  ) async {
    validateTransactionDetails(details);
    final accounts = <String, Account>{};
    final openings = <String, LogicalTransaction>{};
    for (final id in details.accountIds) {
      final account = await tx.account(id);
      if (account != null) accounts[id] = account;
      final opening = await tx.opening(id);
      if (opening != null) {
        openings[id] = openingAsTransaction(opening);
      }
    }
    final categories = <String, Category>{};
    if (details.categoryId != null) {
      final category = await tx.category(details.categoryId!);
      if (category != null) {
        categories[category.id] = category;
        if (category.details.parentId != null) {
          final parent = await tx.category(category.details.parentId!);
          if (parent != null) categories[parent.id] = parent;
        }
      }
    }
    validateTransactionReferences(
      details,
      accounts,
      categories,
      openings,
      previousAccounts: details.accountIds,
      previousCategory: details.categoryId,
      checkVisibility: false,
    );
  }

  OpeningTransaction _mergedOpeningTransaction(
    OpeningTransaction opening,
    int amountMinor,
  ) => OpeningTransaction(
    metadata: opening.metadata,
    accountId: opening.accountId,
    currencyCode: opening.currencyCode,
    amountMinor: amountMinor,
    occurredAt: opening.occurredAt,
    utcOffsetMinutes: opening.utcOffsetMinutes,
    creationHash: opening.creationHash,
  );

  void _ensureRevisionPlanMatches(
    String operation,
    Map<String, Revision> expected,
    Map<String, Revision> current,
  ) {
    if (expected.length != current.length) {
      throw RevisionConflict(
        '$operation aborted: affected transaction set is stale. Refresh and retry.',
      );
    }
    for (final entry in current.entries) {
      final wanted = expected[entry.key];
      if (wanted == null || wanted.value != entry.value.value) {
        throw RevisionConflict(
          '$operation aborted: transaction ${entry.key} is stale. Refresh and retry.',
        );
      }
    }
  }

  int _finalBalance(
    String accountId,
    Map<String, (int, int)> balances,
    int before,
  ) => balances[accountId]?.$2 ?? before;
}

final class _MigratedTransaction {
  const _MigratedTransaction({required this.transaction, required this.next});

  final LogicalTransaction transaction;
  final LogicalTransaction next;
}

final class _MigrationPlan {
  const _MigrationPlan({
    required this.preview,
    required this.moved,
    required this.internalTransfers,
  });

  final AccountMigrationPreview preview;
  final List<_MigratedTransaction> moved;
  final List<LogicalTransaction> internalTransfers;
}
