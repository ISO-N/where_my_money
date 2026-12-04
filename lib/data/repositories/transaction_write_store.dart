import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/ledger_time.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_record.dart';
import '../../domain/money/money.dart';
import '../../domain/services/adjustment_rules.dart';
import '../../domain/services/transaction_rules.dart';
import '../database/app_database.dart';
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
    required this.affectedAccountIds,
  });

  final TransactionInput input;
  final TransactionsCompanion companion;

  /// The saved row being edited, null when creating.
  final TransactionRecord? existing;

  final Set<int> tagIds;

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
/// Integration points for the later changes:
/// - reconciliation (change 4) extends [TransactionWriteChange] handling in the
///   same write helper and the same transaction, writing its review markers
///   from the explicit old/new row pair; no reconciliation table is written
///   here yet;
/// - attachments and persisted drafts (change 5) extend the same write helper
///   for transaction link rows and draft cleanup instead of deleting files from
///   a page.
///
/// Neither is allowed to bypass this boundary: a page level loop over the single
/// transaction methods would commit one item at a time.
class TransactionWriteStore {
  TransactionWriteStore({
    required this.database,
    required this.currencies,
    this.queryChunkSize = kTransactionQueryChunkSize,
  }) : tagStore = TransactionTagStore(database);

  final AppDatabase database;
  final CurrencyLookup currencies;
  final TransactionTagStore tagStore;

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
      for (final row in accountRows) {
        result[row.id] = await _accountFromRow(row);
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
          parentHidden: hiddenParents.contains(row.readNullable<int>('parent_id')),
        );
      }
    }
    return result;
  }

  Future<TransactionRow?> findRow(int id) => _transactionRow(id);

  Future<TransactionRecord?> findRecord(int id) async {
    final row = await _transactionRow(id);
    return row == null ? null : _recordFromRow(row);
  }

  /// Saved rows by id, read in chunks. Missing ids simply do not appear.
  Future<Map<int, TransactionRecord>> recordsByIds(Iterable<int> ids) async {
    final unique = <int>{...ids}.toList();
    final result = <int, TransactionRecord>{};
    for (final chunk in _chunks(unique)) {
      final rows = await (database.select(database.transactions)
            ..where((table) => table.id.isIn(chunk)))
          .get();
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
    final result = <int, Set<int>>{
      for (final id in unique) id: <int>{},
    };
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
  Future<List<TransactionRow>> rowsForAccounts(
    Iterable<int> accountIds,
  ) async {
    final unique = <int>{...accountIds.where((id) => id > 0)}.toList();
    final result = <TransactionRow>[];
    for (final chunk in _chunks(unique)) {
      final rows = await (database.select(database.transactions)..where(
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
    return TransactionRules.validate(
      TransactionValidationContext(
        input: input,
        source: source,
        destination: destination,
        category: category,
        categoryParent: categoryParent,
        existing: existing,
      ),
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
    return tagStore.validateSelection(
      tagIds: tagIds,
      savedTagIds: savedTagIds,
    );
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

  TransactionsCompanion companionFor(
    TransactionInput input, {
    required Account source,
    required Account? destination,
    required int now,
    required int createdAt,
  }) {
    final isTransfer = input.kind == TransactionKind.transfer;
    final destinationAccountId = isTransfer ? destination?.id : null;
    final destinationAmount = isTransfer ? input.destinationAmountMinor : null;
    final categoryId = input.kind == TransactionKind.adjustment
        ? null
        : input.categoryId;
    return TransactionsCompanion.insert(
      kind: input.kind.code,
      sourceAccountId: source.id,
      currencyCode: source.currency.code,
      amountMinor: input.amountMinor,
      destinationAccountId: Value<int?>(destinationAccountId),
      destinationCurrencyCode: Value<String?>(
        destinationAccountId == null ? null : destination?.currency.code,
      ),
      destinationAmountMinor: Value<int?>(destinationAmount),
      categoryId: Value<int?>(categoryId),
      occurredAtMs: input.occurredAt.occurredAtMs,
      localDate: input.occurredAt.localDate,
      timezoneId: input.occurredAt.timezoneId,
      utcOffsetMinutes: input.occurredAt.utcOffsetMinutes,
      note: Value<String>(input.note),
      isOpeningBalance: Value<bool>(input.isOpeningBalance),
      createdAtMs: createdAt,
      updatedAtMs: now,
    );
  }

  // ---------------------------------------------------------------------------
  // Preparation of one write
  // ---------------------------------------------------------------------------

  /// Validates and normalises a brand new transaction.
  Future<TransactionWritePreparation> prepareCreate(
    TransactionInput input, {
    required int now,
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
      ),
      existing: null,
      tagIds: input.tagIds,
      affectedAccountIds: <int>{
        references.source.id,
        if (references.destination != null) references.destination!.id,
      },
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
    await validateTags(
      tagIds: input.tagIds,
      savedTagIds: await savedTagIds(id),
    );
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
      ),
      existing: existing,
      tagIds: input.tagIds,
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
    var total = BigInt.zero;
    for (final row in rows) {
      final id = row.read<int>('id');
      if (id == editingTransactionId) {
        continue;
      }
      final before = AdjustmentRules.occursBefore(
        occurredAtMs: row.read<int>('occurred_at_ms'),
        id: id,
        candidateOccurredAtMs: occurredAt.occurredAtMs,
        candidateId: editingTransactionId,
        excludedId: editingTransactionId,
      );
      if (!before) {
        continue;
      }
      total += transactionDeltaForRow(row, accountId);
    }
    return total;
  }

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  Future<int> insertPrepared(TransactionWritePreparation preparation) {
    return database
        .into(database.transactions)
        .insert(preparation.companion);
  }

  Future<void> writePrepared(
    int id,
    TransactionWritePreparation preparation,
  ) {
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
  Future<void> bumpRevisions(Iterable<int> accountIds) async {
    final unique = <int>{...accountIds.where((id) => id > 0)}.toList();
    if (unique.isEmpty) {
      return;
    }
    await database.customStatement(
      'UPDATE accounts SET ledger_revision = ledger_revision + 1 '
      'WHERE id IN (${_placeholders(unique.length)})',
      <Object?>[for (final id in unique) id],
    );
  }

  // ---------------------------------------------------------------------------
  // Row mapping
  // ---------------------------------------------------------------------------

  TransactionRecord recordFromRow(TransactionRow row) => _recordFromRow(row);

  static BigInt transactionDeltaForRow(QueryRow row, int accountId) {
    var delta = BigInt.zero;
    final kind = TransactionKind.fromCode(row.read<String>('kind'));
    final sourceId = row.read<int>('source_account_id');
    final amount = row.read<int>('amount_minor');
    if (kind != null && sourceId == accountId) {
      delta += switch (kind) {
        TransactionKind.income ||
        TransactionKind.adjustment => BigInt.from(amount),
        TransactionKind.expense || TransactionKind.transfer =>
          -BigInt.from(amount),
      };
    }
    if (row.readNullable<int>('destination_account_id') == accountId) {
      delta += BigInt.from(row.read<int>('destination_amount_minor'));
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
  Future<BigInt> accountBalance(int accountId) async {
    final rows = await database
        .customSelect(
          'SELECT t.id, t.kind, t.source_account_id, t.amount_minor, '
          't.destination_account_id, t.destination_amount_minor, '
          't.occurred_at_ms FROM transactions t '
          'WHERE t.source_account_id = ? OR t.destination_account_id = ?',
          variables: <Variable<Object>>[
            Variable<int>(accountId),
            Variable<int>(accountId),
          ],
        )
        .get();
    var total = BigInt.zero;
    for (final row in rows) {
      total += transactionDeltaForRow(row, accountId);
    }
    return total;
  }

  int? storedDifferenceOf(TransactionRecord record) =>
      record.kind == TransactionKind.adjustment ? record.amountMinor : null;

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
    );
  }
}

/// Rows touched by one batch write, expressed as before/after state.
///
/// The batch writer uses it to collect every affected account once and to hand
/// the reconciliation work of the next change an explicit old/new pair without
/// adding any table now. Reconciliation reads [before] and [after] to derive the
/// earliest affected instant per account, and attachment handling reuses the
/// same [before] identity to find the file rows of the replaced transaction.
class TransactionWriteChange {
  const TransactionWriteChange({
    required this.before,
    required this.after,
    required this.tagIdsBefore,
    required this.tagIdsAfter,
  });

  /// The saved row before this write, null when creating.
  final TransactionRecord? before;

  /// The row as it will be stored, null when deleting.
  final TransactionRecord? after;

  final Set<int> tagIdsBefore;
  final Set<int> tagIdsAfter;

  bool get createsRow => before == null && after != null;

  bool get deletesRow => before != null && after == null;

  bool get replacesRow => before != null && after != null;

  /// Accounts whose balance and revision are affected by this change.
  Set<int> get affectedAccountIds => <int>{
    if (before != null) before!.sourceAccountId,
    if (before?.destinationAccountId != null) before!.destinationAccountId!,
    if (after != null) after!.sourceAccountId,
    if (after?.destinationAccountId != null) after!.destinationAccountId!,
  };

  /// Whether a stored field or a tag link actually changes.
  bool get changesStoredRow {
    if (before == null || after == null) {
      return true;
    }
    final old = before!;
    final updated = after!;
    return old.kind != updated.kind ||
        old.sourceAccountId != updated.sourceAccountId ||
        old.currencyCode != updated.currencyCode ||
        old.amountMinor != updated.amountMinor ||
        old.destinationAccountId != updated.destinationAccountId ||
        old.destinationCurrencyCode != updated.destinationCurrencyCode ||
        old.destinationAmountMinor != updated.destinationAmountMinor ||
        old.categoryId != updated.categoryId ||
        old.occurredAt.occurredAtMs != updated.occurredAt.occurredAtMs ||
        old.occurredAt.timezoneId != updated.occurredAt.timezoneId ||
        old.occurredAt.utcOffsetMinutes !=
            updated.occurredAt.utcOffsetMinutes ||
        old.note != updated.note ||
        old.isOpeningBalance != updated.isOpeningBalance ||
        !_sameTags(tagIdsBefore, tagIdsAfter);
  }

  static bool _sameTags(Set<int> a, Set<int> b) {
    if (a.length != b.length) {
      return false;
    }
    for (final id in a) {
      if (!b.contains(id)) {
        return false;
      }
    }
    return true;
  }
}

/// Absolute amount limit guard shared by the batch writer.
bool isStorableDifference(BigInt difference) =>
    difference.abs() <= BigInt.from(kMaxMinorAmount);
