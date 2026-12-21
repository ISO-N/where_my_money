import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/account.dart';
import '../entities/attachment.dart';
import '../entities/category.dart';
import '../entities/logical_transaction.dart';
import '../entities/template.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import '../value_objects/transaction_edit_scope.dart';
import '../value_objects/transaction_validation.dart';
import 'balance_projection_service.dart';
import 'transaction_references.dart';

Future<TransactionEditScopePolicy> loadTransactionEditScopePolicy(
  LedgerTx tx,
) async {
  final scopeSetting = await tx.setting('edit_scope');
  TransactionEditScope scope = TransactionEditScope.all;
  if (scopeSetting != null) {
    try {
      scope = TransactionEditScope.decode(scopeSetting.value);
    } on AppFailure {
      rethrow;
    } on Object catch (error) {
      throw IntegrityFailure(
        'Stored transaction edit scope is malformed.',
        cause: error,
      );
    }
  }
  final timezoneSetting = await tx.setting('ledger.timezone');
  String timezone = 'Etc/UTC';
  if (timezoneSetting != null) {
    Object? value;
    try {
      value = timezoneSetting.value;
    } on Object catch (error) {
      throw IntegrityFailure(
        'Stored ledger timezone is malformed.',
        cause: error,
      );
    }
    if (value is! String) {
      throw const IntegrityFailure('Stored ledger timezone must be a string.');
    }
    timezone = value;
  }
  LedgerCalendar calendar;
  try {
    calendar = LedgerCalendar(timezone);
  } on AppFailure catch (error) {
    throw IntegrityFailure('Stored ledger timezone is invalid.', cause: error);
  }
  return TransactionEditScopePolicy(
    scope: scope,
    nowMs: tx.prepareMutation(const []).timeMs,
    calendar: calendar,
  );
}

/// Shared create/update reference validation used by the single-transaction
/// service, scheduled posting and batched import commit.
Future<void> validateTransactionInTransaction(
  LedgerTx tx,
  TransactionDetails details, {
  TransactionDetails? previous,
  bool checkVisibility = true,
  Map<String, Account>? knownAccounts,
  Map<String, Category>? knownCategories,
  Map<String, LogicalTransaction>? knownOpenings,
}) async {
  validateTransactionDetails(details);
  final accounts = <String, Account>{};
  final openings = <String, LogicalTransaction>{};
  for (final id in details.accountIds) {
    final account = knownAccounts == null
        ? await tx.account(id)
        : knownAccounts[id];
    if (account != null) accounts[id] = account;
    if (knownOpenings != null) {
      final opening = knownOpenings[id];
      if (opening != null) openings[id] = opening;
    } else {
      final opening = await tx.opening(id);
      if (opening != null) {
        final transaction = await tx.transaction(opening.metadata.id);
        if (transaction != null) openings[id] = transaction;
      }
    }
  }
  for (final account in accounts.values.toList()) {
    final parentId = account.parentId;
    if (parentId == null || accounts.containsKey(parentId)) continue;
    final parent = knownAccounts == null
        ? await tx.account(parentId)
        : knownAccounts[parentId] ?? await tx.account(parentId);
    if (parent != null) accounts[parent.id] = parent;
  }
  final categories = <String, Category>{};
  if (details.categoryId != null) {
    final category = knownCategories == null
        ? await tx.category(details.categoryId!)
        : knownCategories[details.categoryId!];
    if (category != null) {
      categories[category.id] = category;
      if (category.details.parentId != null) {
        final root = knownCategories == null
            ? await tx.category(category.details.parentId!)
            : knownCategories[category.details.parentId!];
        if (root != null) categories[root.id] = root;
      }
    }
  }
  validateTransactionReferences(
    details,
    accounts,
    categories,
    openings,
    previousAccounts: previous?.accountIds ?? const {},
    previousCategory: previous?.categoryId,
    checkVisibility: checkVisibility,
  );
}

Future<void> requireTransactionEditable(
  LedgerTx tx,
  TransactionEditScopePolicy policy,
  TransactionDetails details, {
  String? transactionId,
  Map<String, Account?>? knownAccounts,
}) async {
  final accounts = <Account?>[];
  for (final id in details.accountIds) {
    if (knownAccounts != null && knownAccounts.containsKey(id)) {
      accounts.add(knownAccounts[id]);
    } else {
      accounts.add(await tx.account(id));
    }
  }
  if (accounts.any(
    (account) =>
        account == null || account.metadata.isDeleted || account.kind != 'leaf',
  )) {
    throw const IntegrityFailure(
      'Transaction references a missing, deleted, or non-leaf account.',
    );
  }
  policy.requireEditable(
    details: details,
    accounts: accounts,
    transactionId: transactionId,
  );
}

Future<Map<String, (int, int)>> computeFinalBalances(
  LedgerTx tx,
  Map<String, BigInt> delta,
) async {
  final result = <String, (int, int)>{};
  for (final id in delta.keys.toList()..sort()) {
    final account = await tx.account(id);
    if (account == null ||
        account.kind != 'leaf' ||
        account.metadata.isDeleted) {
      throw const IntegrityFailure('Affected account must be a live leaf.');
    }
    final projection = await tx.projection(id);
    if (projection == null) {
      throw const IntegrityFailure('Affected account projection is missing.');
    }
    result[id] = (
      projection.balanceMinor,
      checkedBalance(BigInt.from(projection.balanceMinor) + delta[id]!),
    );
  }
  return result;
}

Future<void> writeFinalBalances(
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

Future<Occurrence?> liveOccurrenceForTransaction(
  LedgerTx tx,
  LogicalTransaction transaction,
) async {
  final occurrenceId = transaction.details.scheduledOccurrenceId;
  if (occurrenceId == null) return null;
  final occurrence = await tx.occurrence(occurrenceId);
  if (occurrence == null || occurrence.metadata.isDeleted) {
    throw const IntegrityFailure(
      'Generated transaction has no live occurrence identity.',
    );
  }
  return occurrence;
}

Future<void> cancelOccurrenceIfNeeded(
  LedgerTx tx,
  Occurrence occurrence,
  MutationStamp stamp,
) async {
  if (occurrence.details.status == OccurrenceStatus.cancelled) return;
  await tx.updateOccurrenceStatus(
    occurrence,
    OccurrenceStatus.cancelled,
    lastErrorCode: 'transaction_deleted',
    expected: Revision(occurrence.metadata.revision),
    stamp: stamp,
  );
}

Future<void> deleteTransactionAttachments(
  LedgerTx tx,
  Iterable<Attachment> attachments,
  MutationStamp stamp,
) async {
  for (final attachment in attachments) {
    await tx.deleteAttachment(
      attachment,
      Revision(attachment.metadata.revision),
      stamp,
    );
  }
}

Future<List<RowMetadata>> importLinkMetadataForTransaction(
  LedgerTx tx,
  String transactionId,
) async => [
  for (final link in await tx.importLinksForTransaction(transactionId))
    link.metadata,
];

Future<void> deleteImportLinksForTransaction(
  LedgerTx tx,
  String transactionId,
  MutationStamp stamp,
) async {
  for (final link in await tx.importLinksForTransaction(transactionId)) {
    await tx.deleteImportLink(link, Revision(link.metadata.revision), stamp);
  }
}

Future<void> ensureAuditClean(LedgerTx tx, String operation) async {
  final audit = await auditLedger(tx);
  if (audit.isClean) return;
  throw IntegrityFailure(
    '$operation failed full balance audit: '
    '${audit.issues.map((issue) => issue.message).join('; ')}',
  );
}

LogicalTransaction openingAsTransaction(OpeningTransaction opening) =>
    LogicalTransaction(
      metadata: opening.metadata,
      creationHash: opening.creationHash,
      details: TransactionDetails(
        kind: TransactionKind.opening,
        accountId: opening.accountId,
        currencyCode: opening.currencyCode,
        amountMinor: opening.amountMinor,
        occurredAt: opening.occurredAt,
        utcOffsetMinutes: opening.utcOffsetMinutes,
      ),
    );

int checkedOpeningMergeAmount(BigInt value) {
  if (value < BigInt.from(-maxInt64) - BigInt.one ||
      value > BigInt.from(maxInt64)) {
    throw const BalanceOverflow('Merged opening amount exceeds int64.');
  }
  final amount = value.toInt();
  validateAmount(amount);
  return amount;
}

void addContributionDelta(
  Map<String, BigInt> target,
  LogicalTransaction? old,
  LogicalTransaction? next,
) {
  for (final entry in contributionDelta(old, next).entries) {
    target[entry.key] = (target[entry.key] ?? BigInt.zero) + entry.value;
  }
}
