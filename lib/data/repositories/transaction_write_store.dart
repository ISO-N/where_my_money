import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/ledger_time.dart';
import '../../domain/models/transaction_change.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_record.dart';
import '../../domain/services/adjustment_rules.dart';
import '../../domain/services/balance_rules.dart';
import '../../domain/services/reconciliation_rules.dart';
import '../../domain/services/transaction_field_rules.dart';
import '../database/app_database.dart';
import 'account_reconciliation_store.dart';
import 'account_balance_reader.dart';
import 'row_mappers.dart';
import 'transaction_tag_store.dart';

/// Number of ids sent per `IN (...)` list.
///
/// Large batches are read in chunks to stay below the SQLite bound parameter
/// limit. Chunking only splits reads: the caller still owns one transaction and
/// one commit, so the snapshot and the atomicity never change.
const int kTransactionQueryChunkSize = 400;

/// Splits [values] into chunks of [size] for bound parameter lists.
Iterable<List<T>> chunkedTransactionIds<T>(List<T> values, {int? size}) sync* {
  final chunkSize = size ?? kTransactionQueryChunkSize;
  for (var start = 0; start < values.length; start += chunkSize) {
    final end = start + chunkSize;
    yield values.sublist(start, end > values.length ? values.length : end);
  }
}

/// One fully validated transaction write, ready to be stored.
///
/// The companion is built once and used for both insert and update, so every
/// caller writes exactly the same columns from the same normalised input.
class TransactionWritePreparation {
  const TransactionWritePreparation({
    required this.input,
    required this.companion,
    required this.existing,
    required this.tagIds,
    required this.tagIdsBefore,
    required this.affectedAccountIds,
  });

  final TransactionInput input;
  final TransactionsCompanion companion;

  /// The saved row being edited, null when creating.
  final TransactionRecord? existing;

  /// The complete final tag set of this write.
  final Set<int> tagIds;

  /// Saved tag set before this write, empty when creating.
  final Set<int> tagIdsBefore;

  /// Old and new accounts of this write, source and destination sides.
  final Set<int> affectedAccountIds;

  bool get isCreate => existing == null;
}

/// Balance before one adjustment, computed inside the caller's transaction.
class AdjustmentBalanceSnapshot {
  const AdjustmentBalanceSnapshot({
    required this.account,
    required this.balanceBefore,
  });

  final Account account;
  final BigInt balanceBefore;
}

/// Transaction helpers shared by the single and the batch write paths.
///
/// The helpers never enter `LedgerWriteQueue` and never open a transaction.
/// Callers that already own the outermost queue slot and transaction reuse them
/// so reference reads, validation, tag verification and revision bumps stay
/// identical for one transaction and for a whole batch.
///
/// [applyWriteEffects] is the one place that turns actual old/new rows into
/// account revisions and reconciliation review markers. Every existing write
/// path (single create/edit/delete, both adjustment branches, the opening
/// balance, batch inserts and the six history actions) and the later account
/// migration call it inside their own transaction, so the transaction rows, the
/// tag links, the account revisions and the reconciliation state always commit
/// or roll back together.
///
/// Integration points for the later changes:
/// - attachments and persisted drafts (change 5) extend the same write helper
///   for transaction link rows and draft cleanup instead of deleting files from
///   a page.
///
/// Nothing is allowed to bypass this boundary: a page level loop over the single
/// transaction methods would commit one item at a time.
class TransactionWriteStore {
  TransactionWriteStore({
    required this.database,
    required this.currencies,
    this.queryChunkSize = kTransactionQueryChunkSize,
  }) : balanceReader = AccountBalanceReader(database),
       tagStore = TransactionTagStore(database),
       reconciliationStore = AccountReconciliationStore(
         database: database,
         queryChunkSize: queryChunkSize,
       );

  final AppDatabase database;
  final CurrencyLookup currencies;
  final AccountBalanceReader balanceReader;
  final TransactionTagStore tagStore;
  final AccountReconciliationStore reconciliationStore;

  /// Maximum ids per `IN (...)` list; overridable so tests can exercise the
  /// chunking path with a small ledger.
  final int queryChunkSize;

  Iterable<List<T>> _chunks<T>(List<T> values) =>
      chunkedTransactionIds(values, size: queryChunkSize);

  // ---------------------------------------------------------------------------
  // Reference reads
  // ---------------------------------------------------------------------------

  Future<Account?> findAccount(int id) async {
    final row = await _accountRow(id);
    if (row == null) {
      return null;
    }
    return _accountFromRow(row);
  }

  Future<Account> requireAccount(int id) async {
    final account = await findAccount(id);
    if (account == null) {
      throw LedgerFailure.notFound('账户不存在');
    }
    return account;
  }

  /// Accounts by id, read in chunks, keyed by id.
  Future<Map<int, Account>> accountsByIds(Iterable<int> ids) async {
    final unique = <int>{...ids.where((id) => id > 0)}.toList();
    final result = <int, Account>{};
    for (final chunk in _chunks(unique)) {
      final accountRows = await _accountRows(chunk);
      final groups = await _groupRows(
        <int>{
          for (final row in accountRows)
            if (row.groupId != null) row.groupId!,
        }.toList(),
      );
      for (final row in accountRows) {
        result[row.id] = accountFromRow(
          row: row,
          group: row.groupId == null ? null : groups[row.groupId],
          currency: currencyFor(row.currencyCode),
          balance: BigInt.zero,
        );
      }
    }
    return result;
  }

  Future<Category?> findCategory(int id) async {
    final row = await _categoryRow(id);
    if (row == null) {
      return null;
    }
    var parentHidden = false;
    if (row.parentId != null) {
      final parent = await _categoryRow(row.parentId!);
      parentHidden = parent?.hidden ?? false;
    }
    return categoryFromRow(row, parentHidden: parentHidden);
  }

  Future<Category> requireCategory(int id) async {
    final category = await findCategory(id);
    if (category == null) {
      throw LedgerFailure.notFound('分类不存在');
    }
    return category;
  }

  /// Categories by id, including their parent hidden state.
  Future<Map<int, Category>> categoriesByIds(Iterable<int> ids) async {
    final unique = <int>{...ids.where((id) => id > 0)}.toList();
    final result = <int, Category>{};
    for (final chunk in _chunks(unique)) {
      final placeholders = _placeholders(chunk.length);
      final rows = await database
          .customSelect(
            'SELECT id, parent_id, kind, name, name_key, color_rgb, sort_order, '
            'hidden, builtin_icon_key FROM categories WHERE id IN '
            '($placeholders)',
            variables: <Variable<Object>>[
              for (final id in chunk) Variable<int>(id),
            ],
          )
          .get();
      final parentIds = <int>{
        for (final row in rows)
          if (row.readNullable<int>('parent_id') != null)
            row.readNullable<int>('parent_id')!,
      };
      final hiddenParents = <int>{};
      for (final parentChunk in _chunks(parentIds.toList())) {
        final parents = await database
            .customSelect(
              'SELECT id, hidden FROM categories WHERE id IN '
              '(${_placeholders(parentChunk.length)})',
              variables: <Variable<Object>>[
                for (final id in parentChunk) Variable<int>(id),
              ],
            )
            .get();
        for (final parent in parents) {
          if (parent.read<int>('hidden') == 1) {
            hiddenParents.add(parent.read<int>('id'));
          }
        }
      }
      for (final row in rows) {
        result[row.read<int>('id')] = Category(
          id: row.read<int>('id'),
          parentId: row.readNullable<int>('parent_id'),
          kind:
              TransactionKind.fromCode(row.read<String>('kind')) ??
              TransactionKind.expense,
          name: row.read<String>('name'),
          nameKey: row.read<String>('name_key'),
          colorRgb: row.read<int>('color_rgb'),
          sortOrder: row.read<int>('sort_order'),
          hidden: row.read<int>('hidden') == 1,
          builtinIconKey: row.readNullable<String>('builtin_icon_key'),
          parentHidden: hiddenParents.contains(
            row.readNullable<int>('parent_id'),
          ),
        );
      }
    }
    return result;
  }

  Future<TransactionRecord?> findRecord(int id) async {
    final row = await _transactionRow(id);
    return row == null ? null : _recordFromRow(row);
  }

  /// Saved rows by id, read in chunks. Missing ids simply do not appear.
  Future<Map<int, TransactionRecord>> recordsByIds(Iterable<int> ids) async {
    final unique = <int>{...ids}.toList();
    final result = <int, TransactionRecord>{};
    for (final chunk in _chunks(unique)) {
      final rows = await (database.select(
        database.transactions,
      )..where((table) => table.id.isIn(chunk))).get();
      for (final row in rows) {
        result[row.id] = _recordFromRow(row);
      }
    }
    return result;
  }

  Future<Set<int>> savedTagIds(int transactionId) =>
      tagStore.savedTagIds(transactionId);

  /// Saved tag ids of several transactions, read in chunks.
  Future<Map<int, Set<int>>> savedTagIdsByTransaction(
    Iterable<int> transactionIds,
  ) async {
    final unique = <int>{...transactionIds}.toList();
    final result = <int, Set<int>>{for (final id in unique) id: <int>{}};
    for (final chunk in _chunks(unique)) {
      final rows = await database
          .customSelect(
            'SELECT transaction_id, tag_id FROM transaction_tags '
            'WHERE transaction_id IN (${_placeholders(chunk.length)})',
            variables: <Variable<Object>>[
              for (final id in chunk) Variable<int>(id),
            ],
          )
          .get();
      for (final row in rows) {
        result[row.read<int>('transaction_id')]?.add(row.read<int>('tag_id'));
      }
    }
    return result;
  }

  /// Every committed row touching one of [accountIds], in chunks.
  ///
  /// Used by the batch balance planner: it needs the whole history of the
  /// accounts a batch touches, not just a page.
  Future<List<TransactionRow>> rowsForAccounts(Iterable<int> accountIds) async {
    final unique = <int>{...accountIds.where((id) => id > 0)}.toList();
    final result = <TransactionRow>[];
    for (final chunk in _chunks(unique)) {
      final rows =
          await (database.select(database.transactions)..where(
                (table) =>
                    table.sourceAccountId.isIn(chunk) |
                    table.destinationAccountId.isIn(chunk),
              ))
              .get();
      result.addAll(rows);
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Validation and normalisation
  // ---------------------------------------------------------------------------

  /// Rejects the request unless every referenced row is present and usable.
  ///
  /// Returns nothing: a missing reference is a hard failure and is located by
  /// the caller that knows which pending item or history id it belongs to.
  Future<
    ({
      Account source,
      Account? destination,
      Category? category,
      Category? categoryParent,
    })
  >
  loadReferences({
    required int sourceAccountId,
    int? destinationAccountId,
    int? categoryId,
  }) async {
    final source = await requireAccount(sourceAccountId);
    final destination = destinationAccountId == null
        ? null
        : await requireAccount(destinationAccountId);
    final category = categoryId == null
        ? null
        : await requireCategory(categoryId);
    final parent = category?.parentId == null
        ? null
        : await _categoryOrNull(category!.parentId!);
    return (
      source: source,
      destination: destination,
      category: category,
      categoryParent: parent,
    );
  }

  Map<String, String> validate({
    required TransactionInput input,
    required Account source,
    required Account? destination,
    required Category? category,
    required Category? categoryParent,
    required TransactionRecord? existing,
  }) {
    return TransactionFieldRules.validate(
      kind: input.kind,
      amountMinor: input.amountMinor,
      destinationAmountMinor: input.destinationAmountMinor,
      requestedDestinationAccountId: input.destinationAccountId,
      isOpeningBalance: input.isOpeningBalance,
      source: source,
      destination: destination,
      category: category,
      categoryParent: categoryParent,
      saved: ReferenceRetention.fromRecord(existing),
    );
  }

  /// Tag validation variant that returns a message instead of throwing.
  ///
  /// Batch preflight needs to collect several independent problems, so it uses
  /// this and turns the message into a located [BatchItemIssue].
  Future<String?> tagSelectionError({
    required Set<int> tagIds,
    required Set<int> savedTagIds,
    String? itemKey,
  }) async {
    try {
      await tagStore.validateSelection(
        tagIds: tagIds,
        savedTagIds: savedTagIds,
      );
      return null;
    } on LedgerFailure catch (failure) {
      return failure.message;
    }
  }

  Future<void> validateTags({
    required Set<int> tagIds,
    required Set<int> savedTagIds,
  }) {
    return tagStore.validateSelection(tagIds: tagIds, savedTagIds: savedTagIds);
  }

  /// Same currency transfers store both sides as the same amount.
  TransactionInput normalizeForTransfer(
    TransactionInput input, {
    required Account source,
    required Account? destination,
  }) {
    if (input.kind != TransactionKind.transfer || destination == null) {
      return input;
    }
    if (destination.currency.code == source.currency.code) {
      return input.copyWith(destinationAmountMinor: input.amountMinor);
    }
    return input;
  }

  /// Builds the stored row of one transaction from already validated values.
  ///
  /// Every writer — the single form, adjustments, the opening balance, batch
  /// inserts and scheduled posting — goes through this factory, so the column
  /// set, the embedded local date and the origin columns stay in one place.
  TransactionsCompanion rowCompanion({
    required TransactionKind kind,
    required int sourceAccountId,
    required Currency sourceCurrency,
    required int amountMinor,
    int? destinationAccountId,
    Currency? destinationCurrency,
    int? destinationAmountMinor,
    int? categoryId,
    required LedgerTime occurredAt,
    required String note,
    required bool isOpeningBalance,
    int? scheduleOccurrenceId,
    required int createdAt,
    required int now,
  }) {
    return TransactionsCompanion.insert(
      kind: kind.code,
      sourceAccountId: sourceAccountId,
      currencyCode: sourceCurrency.code,
      amountMinor: amountMinor,
      destinationAccountId: Value<int?>(destinationAccountId),
      destinationCurrencyCode: Value<String?>(
        destinationAccountId == null ? null : destinationCurrency?.code,
      ),
      destinationAmountMinor: Value<int?>(destinationAmountMinor),
      categoryId: Value<int?>(
        kind == TransactionKind.adjustment ? null : categoryId,
      ),
      occurredAtMs: occurredAt.occurredAtMs,
      localDate: occurredAt.localDate,
      timezoneId: occurredAt.timezoneId,
      utcOffsetMinutes: occurredAt.utcOffsetMinutes,
      note: Value<String>(note),
      isOpeningBalance: Value<bool>(isOpeningBalance),
      scheduleOccurrenceId: Value<int?>(scheduleOccurrenceId),
      createdAtMs: createdAt,
      updatedAtMs: now,
    );
  }

  TransactionsCompanion companionFor(
    TransactionInput input, {
    required Account source,
    required Account? destination,
    required int now,
    required int createdAt,
    int? scheduleOccurrenceId,
  }) {
    final isTransfer = input.kind == TransactionKind.transfer;
    return rowCompanion(
      kind: input.kind,
      sourceAccountId: source.id,
      sourceCurrency: source.currency,
      amountMinor: input.amountMinor,
      destinationAccountId: isTransfer ? destination?.id : null,
      destinationCurrency: isTransfer ? destination?.currency : null,
      destinationAmountMinor: isTransfer ? input.destinationAmountMinor : null,
      categoryId: input.categoryId,
      occurredAt: input.occurredAt,
      note: input.note,
      isOpeningBalance: input.isOpeningBalance,
      scheduleOccurrenceId: scheduleOccurrenceId,
      createdAt: createdAt,
      now: now,
    );
  }

  // ---------------------------------------------------------------------------
  // Preparation of one write
  // ---------------------------------------------------------------------------

  /// Validates and normalises a brand new transaction.
  Future<TransactionWritePreparation> prepareCreate(
    TransactionInput input, {
    required int now,
    int? scheduleOccurrenceId,
  }) async {
    if (input.kind == TransactionKind.adjustment) {
      throw LedgerFailure.validation('余额调整请使用专门的调整入口');
    }
    final references = await loadReferences(
      sourceAccountId: input.sourceAccountId,
      destinationAccountId: input.destinationAccountId,
      categoryId: input.categoryId,
    );
    final errors = validate(
      input: input,
      source: references.source,
      destination: references.destination,
      category: references.category,
      categoryParent: references.categoryParent,
      existing: null,
    );
    final currencyMismatches = currencyReviewMismatches(
      input: input,
      source: references.source,
      destination: references.destination,
    );
    if (currencyMismatches.source) {
      errors['amount'] = TransactionFieldRules.currencyReviewError(
        reviewed: input.sourceCurrencyReview,
        current: references.source.currency,
      )!;
    }
    if (currencyMismatches.destination) {
      errors['destinationAmount'] = TransactionFieldRules.currencyReviewError(
        reviewed: input.destinationCurrencyReview,
        current: references.destination!.currency,
        field: 'destinationAmount',
      )!;
    }
    if (errors.isNotEmpty) {
      throw LedgerFailure.validation('请检查表单', fieldErrors: errors);
    }
    await validateTags(tagIds: input.tagIds, savedTagIds: const <int>{});
    final normalized = normalizeForTransfer(
      input,
      source: references.source,
      destination: references.destination,
    );
    return TransactionWritePreparation(
      input: normalized,
      companion: companionFor(
        normalized,
        source: references.source,
        destination: references.destination,
        now: now,
        createdAt: now,
        scheduleOccurrenceId: scheduleOccurrenceId,
      ),
      existing: null,
      tagIds: input.tagIds,
      tagIdsBefore: const <int>{},
      affectedAccountIds: <int>{
        references.source.id,
        if (references.destination != null) references.destination!.id,
      },
    );
  }

  /// Whether the reviewed currency snapshots still match the accounts read now.
  ///
  /// A form prepared from a template or restored from a draft keeps the currency
  /// it reviewed; if the account gained or lost its lock since then, the stored
  /// minor amount must not be reinterpreted under the new currency. The single
  /// write and the batch preflight share this decision and only format it
  /// differently.
  ({bool source, bool destination}) currencyReviewMismatches({
    required TransactionInput input,
    required Account source,
    required Account? destination,
  }) {
    final sourceReview = input.sourceCurrencyReview;
    final destinationReview = input.destinationCurrencyReview;
    return (
      source: sourceReview != null && !sourceReview.matches(source.currency),
      destination:
          destination != null &&
          destinationReview != null &&
          !destinationReview.matches(destination.currency),
    );
  }

  /// Validates and normalises an edit of an existing transaction.
  Future<TransactionWritePreparation> prepareUpdate(
    int id,
    TransactionInput input, {
    required int now,
  }) async {
    if (input.kind == TransactionKind.adjustment) {
      throw LedgerFailure.validation('余额调整请使用专门的调整入口');
    }
    final existing = await _requireRecord(id);
    final references = await loadReferences(
      sourceAccountId: input.sourceAccountId,
      destinationAccountId: input.destinationAccountId,
      categoryId: input.categoryId,
    );
    final errors = validate(
      input: input,
      source: references.source,
      destination: references.destination,
      category: references.category,
      categoryParent: references.categoryParent,
      existing: existing,
    );
    if (errors.isNotEmpty) {
      throw LedgerFailure.validation('请检查表单', fieldErrors: errors);
    }
    final savedTagIds = await this.savedTagIds(id);
    await validateTags(tagIds: input.tagIds, savedTagIds: savedTagIds);
    final normalized = normalizeForTransfer(
      input,
      source: references.source,
      destination: references.destination,
    );
    return TransactionWritePreparation(
      input: normalized,
      companion: companionFor(
        normalized,
        source: references.source,
        destination: references.destination,
        now: now,
        createdAt: existing.createdAtMs,
        // Editing a transaction never detaches it from the plan occurrence
        // that posted it; only that occurrence may change the link.
        scheduleOccurrenceId: existing.scheduleOccurrenceId,
      ),
      existing: existing,
      tagIds: input.tagIds,
      tagIdsBefore: savedTagIds,
      affectedAccountIds: <int>{
        existing.sourceAccountId,
        if (existing.destinationAccountId != null)
          existing.destinationAccountId!,
        references.source.id,
        if (references.destination != null) references.destination!.id,
      },
    );
  }

  /// Balance of [accountId] from rows sorting before [occurredAt].
  Future<BigInt> balanceBefore({
    required int accountId,
    required LedgerTime occurredAt,
    required int? editingTransactionId,
  }) async {
    final rows = await database
        .customSelect(
          'SELECT t.id, t.kind, t.source_account_id, t.amount_minor, '
          't.destination_account_id, t.destination_amount_minor, '
          't.occurred_at_ms FROM transactions t '
          'WHERE (t.source_account_id = ? OR t.destination_account_id = ?) '
          'AND t.occurred_at_ms <= ?',
          variables: <Variable<Object>>[
            Variable<int>(accountId),
            Variable<int>(accountId),
            Variable<int>(occurredAt.occurredAtMs),
          ],
        )
        .get();
    // The ordering decision lives in AdjustmentRules; this read only supplies
    // the rows and their signed deltas.
    return AdjustmentRules.balanceBefore(
      rows: <AdjustmentOrderedRow>[
        for (final row in rows)
          AdjustmentOrderedRow(
            id: row.read<int>('id'),
            occurredAtMs: row.read<int>('occurred_at_ms'),
            delta: transactionDeltaForRow(row, accountId),
          ),
      ],
      candidateOccurredAtMs: occurredAt.occurredAtMs,
      candidateId: editingTransactionId,
      excludedId: editingTransactionId,
    );
  }

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  Future<int> insertPrepared(TransactionWritePreparation preparation) {
    return database.into(database.transactions).insert(preparation.companion);
  }

  Future<void> writePrepared(int id, TransactionWritePreparation preparation) {
    return (database.update(
      database.transactions,
    )..where((table) => table.id.equals(id))).write(preparation.companion);
  }

  Future<void> replaceLinks(int transactionId, Set<int> tagIds) =>
      tagStore.replaceLinks(transactionId, tagIds);

  Future<void> deleteRow(int id) async {
    await (database.delete(
      database.transactions,
    )..where((table) => table.id.equals(id))).go();
  }

  /// Bumps every actually affected account exactly once per commit.
  ///
  /// Ids are chunked by [queryChunkSize] so a batch touching more accounts than
  /// the bound parameter limit still commits as one transaction.
  Future<void> bumpRevisions(Iterable<int> accountIds) async {
    final unique = <int>{...accountIds.where((id) => id > 0)}.toList();
    if (unique.isEmpty) {
      return;
    }
    for (final chunk in _chunks(unique)) {
      await database.customStatement(
        'UPDATE accounts SET ledger_revision = ledger_revision + 1 '
        'WHERE id IN (${_placeholders(chunk.length)})',
        <Object?>[for (final id in chunk) id],
      );
    }
  }

  /// Applies the actual old/new rows of one commit to account revisions and
  /// reconciliation review markers.
  ///
  /// The caller already owns the queue slot and the transaction: this helper
  /// never queues, never opens a transaction and never commits. Only actually
  /// changed rows create review markers, so a no-op batch item changes neither
  /// its revision nor the reconciliation state. Revision ids stay explicit
  /// because a single edit keeps the conservative "save always bumps" rule.
  Future<void> applyWriteEffects({
    required Iterable<TransactionWriteChange> changes,
    required Iterable<int> revisionAccountIds,
  }) async {
    final changeList = changes.toList();
    final revisionIds = <int>{...revisionAccountIds.where((id) => id > 0)};
    final actualChanges = <TransactionWriteChange>[
      for (final change in changeList)
        if (change.changesStoredRow) change,
    ];
    if (actualChanges.isNotEmpty) {
      final states = await reconciliationStore.statesByIds(revisionIds);
      final starts = ReconciliationRules.reviewStarts(
        changes: actualChanges,
        states: states,
      );
      if (starts.isNotEmpty) {
        await reconciliationStore.applyReviewStarts(starts);
      }
    }
    await bumpRevisions(revisionIds);
  }

  /// Builds the shared change model of one prepared write.
  TransactionWriteChange changeOf(
    TransactionWritePreparation preparation, {
    required TransactionRecord? after,
  }) {
    return TransactionWriteChange(
      before: preparation.existing,
      after: after,
      tagIdsBefore: preparation.tagIdsBefore,
      tagIdsAfter: preparation.tagIds,
    );
  }

  /// Reads one committed row or throws when it disappeared.
  Future<TransactionRecord> requireRecord(int id) async => _requireRecord(id);

  // ---------------------------------------------------------------------------
  // Row mapping
  // ---------------------------------------------------------------------------

  static BigInt transactionDeltaForRow(QueryRow row, int accountId) {
    var delta = BigInt.zero;
    final kind = TransactionKind.fromCode(row.read<String>('kind'));
    final sourceId = row.read<int>('source_account_id');
    if (kind != null && sourceId == accountId) {
      delta += BalanceRules.sourceDelta(kind, row.read<int>('amount_minor'));
    }
    if (row.readNullable<int>('destination_account_id') == accountId) {
      delta += BalanceRules.destinationDelta(
        row.readNullable<int>('destination_amount_minor') ?? 0,
      );
    }
    return delta;
  }

  Currency currencyFor(String code) {
    final known = currencies.find(code);
    if (known != null) {
      return known;
    }
    return Currency(code: code, minorDigits: 2, name: code, symbol: '');
  }

  /// Signed balance of one account computed from committed transactions.
  Future<BigInt> accountBalance(int accountId) =>
      balanceReader.balanceOf(accountId);

  static String _placeholders(int count) =>
      List<String>.filled(count, '?').join(', ');

  Future<TransactionRecord> _requireRecord(int id) async {
    final record = await findRecord(id);
    if (record == null) {
      throw LedgerFailure.notFound('流水不存在');
    }
    return record;
  }

  Future<Account> _accountFromRow(AccountRow row) async {
    final group = row.groupId == null ? null : await _groupRow(row.groupId!);
    return accountFromRow(
      row: row,
      group: group,
      currency: currencyFor(row.currencyCode),
      balance: BigInt.zero,
    );
  }

  Future<AccountRow?> _accountRow(int id) async {
    return (database.select(
      database.accounts,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<List<AccountRow>> _accountRows(List<int> ids) {
    return (database.select(
      database.accounts,
    )..where((table) => table.id.isIn(ids))).get();
  }

  /// Account groups by id, read in chunks so one account list costs one
  /// query per group chunk instead of one query per account.
  Future<Map<int, AccountGroupRow>> _groupRows(List<int> ids) async {
    final result = <int, AccountGroupRow>{};
    for (final chunk in _chunks(ids)) {
      final rows = await (database.select(
        database.accountGroups,
      )..where((table) => table.id.isIn(chunk))).get();
      for (final row in rows) {
        result[row.id] = row;
      }
    }
    return result;
  }

  Future<AccountGroupRow?> _groupRow(int id) async {
    return (database.select(
      database.accountGroups,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<CategoryRow?> _categoryRow(int id) async {
    return (database.select(
      database.categories,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<Category?> _categoryOrNull(int id) async {
    final row = await _categoryRow(id);
    if (row == null) {
      return null;
    }
    var parentHidden = false;
    if (row.parentId != null) {
      final parent = await _categoryRow(row.parentId!);
      parentHidden = parent?.hidden ?? false;
    }
    return categoryFromRow(row, parentHidden: parentHidden);
  }

  Future<TransactionRow?> _transactionRow(int id) async {
    return (database.select(
      database.transactions,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  TransactionRecord _recordFromRow(TransactionRow row) {
    return TransactionRecord(
      id: row.id,
      kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
      sourceAccountId: row.sourceAccountId,
      currencyCode: row.currencyCode,
      amountMinor: row.amountMinor,
      destinationAccountId: row.destinationAccountId,
      destinationCurrencyCode: row.destinationCurrencyCode,
      destinationAmountMinor: row.destinationAmountMinor,
      categoryId: row.categoryId,
      occurredAt: ledgerTimeFromValues(
        occurredAtMs: row.occurredAtMs,
        timezoneId: row.timezoneId,
        utcOffsetMinutes: row.utcOffsetMinutes,
      ),
      note: row.note,
      isOpeningBalance: row.isOpeningBalance,
      createdAtMs: row.createdAtMs,
      updatedAtMs: row.updatedAtMs,
      scheduleOccurrenceId: row.scheduleOccurrenceId,
    );
  }
}
