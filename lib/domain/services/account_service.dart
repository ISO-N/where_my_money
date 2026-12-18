import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/account.dart';
import '../entities/tag.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_commands.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/opening_creation_hash.dart';
import '../value_objects/reference_report.dart';
import '../value_objects/revision.dart';
import 'ledger_result.dart';
import 'tag_references.dart';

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
      final stamp = tx.prepareMutation([
        old.metadata,
        if (!opening.metadata.isDeleted) opening.metadata,
        ...relations,
      ]);
      for (final relation in relations) {
        await tx.deleteTransactionTag(relation, stamp);
      }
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
