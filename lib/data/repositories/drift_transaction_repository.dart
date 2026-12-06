import 'package:drift/drift.dart';

import '../../domain/models/batch_transaction.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/ledger_time.dart';
import '../../domain/models/transaction_filter.dart';
import '../../domain/models/tag.dart';
import '../../domain/models/transaction_attachment.dart';
import '../../domain/models/transaction_change.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_draft.dart';
import '../../domain/models/transaction_record.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/transaction_repository.dart';
import '../../domain/services/adjustment_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'batch_transaction_writer.dart';
import 'row_mappers.dart';
import 'transaction_attachment_store.dart';
import 'transaction_write_store.dart';

/// SQLite backed transaction repository.
///
/// Every public write method takes one slot in [LedgerWriteQueue] and opens one
/// transaction, then reuses [TransactionWriteStore] inside it. The batch entry
/// points do the same but let [BatchTransactionWriter] preflight and write the
/// complete batch in that single transaction.
class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
    required this.currencies,
  }) : _writeStore = TransactionWriteStore(
         database: database,
         currencies: currencies,
       ),
       _attachments = TransactionAttachmentStore(database: database) {
    _batchWriter = BatchTransactionWriter(
      database: database,
      writeStore: _writeStore,
      attachments: _attachments,
      timeSource: timeSource,
    );
  }

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;
  final CurrencyLookup currencies;
  final TransactionWriteStore _writeStore;
  final TransactionAttachmentStore _attachments;
  late final BatchTransactionWriter _batchWriter;

  /// Attachment reads and writes shared with the batch writer.
  TransactionAttachmentStore get attachmentStore => _attachments;

  @override
  Future<TransactionPage> loadPage({
    required TransactionFilter filter,
    TransactionCursor? cursor,
    int limit = 30,
    bool includeTotal = false,
  }) {
    // Expanding groups, reading the page, its tags and the optional total in
    // one read transaction keeps all parts of the page on one snapshot.
    return database.transaction(() async {
      final expanded = await _expandFilter(filter);
      if (expanded.accountSelectionActive && expanded.accountIds.isEmpty) {
        return const TransactionPage(
          items: <TransactionListItem>[],
          nextCursor: null,
          totalCount: 0,
        );
      }
      if (expanded.categorySelectionActive && expanded.categoryIds.isEmpty) {
        return const TransactionPage(
          items: <TransactionListItem>[],
          nextCursor: null,
          totalCount: 0,
        );
      }

      final where = _buildWhere(
        filter,
        accountIds: expanded.accountIds,
        categoryIds: expanded.categoryIds,
        accountSelectionActive: expanded.accountSelectionActive,
        categorySelectionActive: expanded.categorySelectionActive,
      );
      final pageWhere = <String>[...where.clauses];
      final pageVariables = <Variable<Object>>[...where.variables];
      if (cursor != null) {
        pageWhere.add(
          '(t.occurred_at_ms < ? OR (t.occurred_at_ms = ? AND t.id < ?))',
        );
        pageVariables
          ..add(Variable<int>(cursor.occurredAtMs))
          ..add(Variable<int>(cursor.occurredAtMs))
          ..add(Variable<int>(cursor.id));
      }
      pageVariables.add(Variable<int>(limit + 1));

      final sql =
          '''
$_selectColumns
FROM transactions t
JOIN accounts sa ON sa.id = t.source_account_id
LEFT JOIN accounts da ON da.id = t.destination_account_id
LEFT JOIN categories c ON c.id = t.category_id
${_whereClause(pageWhere)}
ORDER BY t.occurred_at_ms DESC, t.id DESC
LIMIT ?
''';
      final rows = await database
          .customSelect(sql, variables: pageVariables)
          .get();
      final ids = <int>[for (final row in rows) row.read<int>('id')];
      final tagsByTransaction = await _writeStore.tagStore.tagsByTransaction(
        ids,
      );
      final attachmentsByTransaction = await _attachments.byTransaction(ids);
      final items = <TransactionListItem>[
        for (final row in rows)
          _mapItem(
            row,
            tagsByTransaction[row.read<int>('id')] ?? const <TransactionTag>[],
            attachmentsByTransaction[row.read<int>('id')] ??
                const <TransactionAttachment>[],
          ),
      ];
      final hasMore = items.length > limit;
      final visible = hasMore ? items.sublist(0, limit) : items;

      int? totalCount;
      if (includeTotal) {
        final countRow = await database
            .customSelect(
              'SELECT COUNT(*) AS c FROM transactions t ${_whereClause(where.clauses)}',
              variables: where.variables,
            )
            .getSingle();
        totalCount = countRow.read<int>('c');
      }

      return TransactionPage(
        items: visible,
        nextCursor: hasMore
            ? TransactionCursor(
                occurredAtMs: visible.last.record.occurredAt.occurredAtMs,
                id: visible.last.record.id,
              )
            : null,
        totalCount: totalCount,
      );
    });
  }

  @override
  Future<TransactionListItem?> findTransaction(int id) {
    return database.transaction(() async {
      final rows = await database
          .customSelect(
            '''
$_selectColumns
FROM transactions t
JOIN accounts sa ON sa.id = t.source_account_id
LEFT JOIN accounts da ON da.id = t.destination_account_id
LEFT JOIN categories c ON c.id = t.category_id
WHERE t.id = ?
''',
            variables: <Variable<Object>>[Variable<int>(id)],
          )
          .get();
      if (rows.isEmpty) {
        return null;
      }
      final tags = await _writeStore.tagStore.tagsByTransaction(<int>[id]);
      final attachments = await _attachments.byTransaction(<int>[id]);
      return _mapItem(
        rows.single,
        tags[id] ?? const <TransactionTag>[],
        attachments[id] ?? const <TransactionAttachment>[],
      );
    });
  }

  @override
  Future<int> createTransaction(
    TransactionInput input, {
    DraftSlot? clearDraft,
  }) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final preparation = await _writeStore.prepareCreate(input, now: now);
        final id = await _writeStore.insertPrepared(preparation);
        await _writeStore.replaceLinks(id, preparation.tagIds);
        await _attachments.replace(id, input.attachments, now: now);
        final after = await _writeStore.requireRecord(id);
        await _writeStore.applyWriteEffects(
          changes: <TransactionWriteChange>[
            _writeStore.changeOf(preparation, after: after),
          ],
          revisionAccountIds: preparation.affectedAccountIds,
        );
        await _clearDraft(clearDraft);
        return id;
      });
    });
  }

  /// Deletes one draft slot inside the caller's transaction.
  Future<void> _clearDraft(DraftSlot? slot) async {
    if (slot == null) {
      return;
    }
    await (database.delete(
      database.transactionDrafts,
    )..where((table) => table.slotKey.equals(slot.key))).go();
  }

  @override
  Future<void> updateTransaction(
    int id,
    TransactionInput input, {
    DraftSlot? clearDraft,
  }) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final preparation = await _writeStore.prepareUpdate(
          id,
          input,
          now: now,
        );
        await _writeStore.writePrepared(id, preparation);
        await _writeStore.replaceLinks(id, preparation.tagIds);
        await _attachments.replace(id, input.attachments, now: now);
        final after = await _writeStore.requireRecord(id);
        await _writeStore.applyWriteEffects(
          changes: <TransactionWriteChange>[
            _writeStore.changeOf(preparation, after: after),
          ],
          revisionAccountIds: preparation.affectedAccountIds,
        );
        await _clearDraft(clearDraft);
      });
    });
  }

  @override
  Future<void> deleteTransaction(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final existing = await _writeStore.findRecord(id);
        if (existing == null) {
          throw LedgerFailure.notFound('流水不存在');
        }
        // The original tags and instant must be read before the row is gone.
        final tagIdsBefore = await _writeStore.savedTagIds(id);
        await _writeStore.deleteRow(id);
        await _writeStore.applyWriteEffects(
          changes: <TransactionWriteChange>[
            TransactionWriteChange(
              before: existing,
              after: null,
              tagIdsBefore: tagIdsBefore,
              tagIdsAfter: const <int>{},
            ),
          ],
          revisionAccountIds: <int>{
            existing.sourceAccountId,
            if (existing.destinationAccountId != null)
              existing.destinationAccountId!,
          },
        );
      });
    });
  }

  @override
  Future<AdjustmentPreview> previewAdjustment({
    required int accountId,
    required LedgerTime occurredAt,
    required BigInt targetBalance,
    int? editingTransactionId,
  }) {
    return database.transaction(() async {
      await _writeStore.requireAccount(accountId);
      final balanceBefore = await _writeStore.balanceBefore(
        accountId: accountId,
        occurredAt: occurredAt,
        editingTransactionId: editingTransactionId,
      );
      return AdjustmentRules.preview(
        balanceBefore: balanceBefore,
        targetBalance: targetBalance,
      );
    });
  }

  @override
  Future<AdjustmentSaveResult> saveAdjustment(
    AdjustmentDraft draft, {
    DraftSlot? clearDraft,
  }) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final account = await _writeStore.requireAccount(draft.accountId);
        final existing = draft.transactionId == null
            ? null
            : await _writeStore.findRecord(draft.transactionId!);
        if (draft.transactionId != null && existing == null) {
          throw LedgerFailure.notFound('流水不存在');
        }
        if (existing != null) {
          if (existing.kind != TransactionKind.adjustment) {
            throw LedgerFailure.validation('只有余额调整可以按差额保存');
          }
          if (existing.sourceAccountId != draft.accountId) {
            throw LedgerFailure.validation(
              '余额调整不能更换账户',
              fieldErrors: <String, String>{'account': '余额调整不能更换账户'},
            );
          }
        } else {
          if (account.effectivelyHidden) {
            throw LedgerFailure.validation(
              '该账户已隐藏，不能用于新记账',
              fieldErrors: <String, String>{'account': '该账户已隐藏'},
            );
          }
        }

        final tagIdsBefore = existing == null
            ? const <int>{}
            : await _writeStore.savedTagIds(existing.id);
        await _writeStore.validateTags(
          tagIds: draft.tagIds,
          savedTagIds: tagIdsBefore,
        );

        final now = timeSource.nowUtc().millisecondsSinceEpoch;

        // Editing other fields of a saved adjustment keeps the stored
        // difference (E10). Only an explicitly changed target recomputes.
        if (draft.fixedDifferenceMinor != null) {
          final difference = draft.fixedDifferenceMinor!;
          if (difference.abs() > kMaxMinorAmount) {
            throw LedgerFailure.validation(
              '差额超出可保存范围',
              fieldErrors: <String, String>{'amount': '差额超出可保存范围'},
            );
          }
          if (existing == null) {
            throw LedgerFailure.validation('余额调整尚未保存');
          }
          await (database.update(
            database.transactions,
          )..where((table) => table.id.equals(existing.id))).write(
            TransactionsCompanion(
              amountMinor: Value<int>(difference),
              occurredAtMs: Value<int>(draft.occurredAt.occurredAtMs),
              localDate: Value<String>(draft.occurredAt.localDate),
              timezoneId: Value<String>(draft.occurredAt.timezoneId),
              utcOffsetMinutes: Value<int>(draft.occurredAt.utcOffsetMinutes),
              note: Value<String>(draft.note),
              updatedAtMs: Value<int>(now),
            ),
          );
          await _writeStore.replaceLinks(existing.id, draft.tagIds);
          await _attachments.replace(
            existing.id,
            draft.attachments,
            now: now,
          );
          final after = await _writeStore.requireRecord(existing.id);
          await _writeStore.applyWriteEffects(
            changes: <TransactionWriteChange>[
              TransactionWriteChange(
                before: existing,
                after: after,
                tagIdsBefore: tagIdsBefore,
                tagIdsAfter: draft.tagIds,
              ),
            ],
            revisionAccountIds: <int>[account.id],
          );
          await _clearDraft(clearDraft);
          final balanceBefore = await _writeStore.balanceBefore(
            accountId: account.id,
            occurredAt: draft.occurredAt,
            editingTransactionId: existing.id,
          );
          return AdjustmentSaveResult(
            transactionId: existing.id,
            preview: AdjustmentRules.preview(
              balanceBefore: balanceBefore,
              targetBalance: balanceBefore + BigInt.from(difference),
            ),
            needsConfirmation: false,
          );
        }

        final targetBalance = draft.targetBalance;
        if (targetBalance == null) {
          throw LedgerFailure.validation(
            '请填写目标余额',
            fieldErrors: <String, String>{'targetBalance': '请填写目标余额'},
          );
        }
        final balanceBefore = await _writeStore.balanceBefore(
          accountId: account.id,
          occurredAt: draft.occurredAt,
          editingTransactionId: existing?.id,
        );
        final preview = AdjustmentRules.preview(
          balanceBefore: balanceBefore,
          targetBalance: targetBalance,
        );
        if (!preview.isStorable) {
          throw LedgerFailure.validation(
            '差额超出可保存范围',
            fieldErrors: <String, String>{'targetBalance': '差额超出可保存范围'},
          );
        }
        if (draft.confirmedDifferenceMinor != preview.storableDifference) {
          return AdjustmentSaveResult(
            transactionId: null,
            preview: preview,
            needsConfirmation: true,
          );
        }

        final int savedId;
        if (existing == null) {
          savedId = await database
              .into(database.transactions)
              .insert(
                TransactionsCompanion.insert(
                  kind: TransactionKind.adjustment.code,
                  sourceAccountId: account.id,
                  currencyCode: account.currency.code,
                  amountMinor: preview.storableDifference!,
                  occurredAtMs: draft.occurredAt.occurredAtMs,
                  localDate: draft.occurredAt.localDate,
                  timezoneId: draft.occurredAt.timezoneId,
                  utcOffsetMinutes: draft.occurredAt.utcOffsetMinutes,
                  note: Value<String>(draft.note),
                  createdAtMs: now,
                  updatedAtMs: now,
                ),
              );
        } else {
          savedId = existing.id;
          await (database.update(
            database.transactions,
          )..where((table) => table.id.equals(existing.id))).write(
            TransactionsCompanion(
              amountMinor: Value<int>(preview.storableDifference!),
              occurredAtMs: Value<int>(draft.occurredAt.occurredAtMs),
              localDate: Value<String>(draft.occurredAt.localDate),
              timezoneId: Value<String>(draft.occurredAt.timezoneId),
              utcOffsetMinutes: Value<int>(draft.occurredAt.utcOffsetMinutes),
              note: Value<String>(draft.note),
              updatedAtMs: Value<int>(now),
            ),
          );
        }
        await _writeStore.replaceLinks(savedId, draft.tagIds);
        await _attachments.replace(savedId, draft.attachments, now: now);
        final after = await _writeStore.requireRecord(savedId);
        await _writeStore.applyWriteEffects(
          changes: <TransactionWriteChange>[
            TransactionWriteChange(
              before: existing,
              after: after,
              tagIdsBefore: tagIdsBefore,
              tagIdsAfter: draft.tagIds,
            ),
          ],
          revisionAccountIds: <int>[account.id],
        );
        await _clearDraft(clearDraft);
        return AdjustmentSaveResult(
          transactionId: savedId,
          preview: preview,
          needsConfirmation: false,
        );
      });
    });
  }

  @override
  Future<BigInt> accountBalance(int accountId) =>
      _writeStore.accountBalance(accountId);

  @override
  Future<int> transactionUsageCount(int accountId) async {
    final row = await database
        .customSelect(
          'SELECT COUNT(*) AS c FROM transactions '
          'WHERE source_account_id = ? OR destination_account_id = ?',
          variables: <Variable<Object>>[
            Variable<int>(accountId),
            Variable<int>(accountId),
          ],
        )
        .getSingle();
    return row.read<int>('c');
  }

  @override
  Future<List<String>> accountReferences(
    int accountId, {
    int limit = 20,
  }) async {
    final rows = await database
        .customSelect(
          'SELECT t.id, t.kind, t.amount_minor, t.currency_code, '
          't.destination_account_id, t.destination_amount_minor, t.local_date '
          'FROM transactions t '
          'WHERE t.source_account_id = ? OR t.destination_account_id = ? '
          'ORDER BY t.occurred_at_ms DESC, t.id DESC LIMIT ?',
          variables: <Variable<Object>>[
            Variable<int>(accountId),
            Variable<int>(accountId),
            Variable<int>(limit),
          ],
        )
        .get();
    return rows.map((row) {
      final kind = TransactionKind.fromCode(row.read<String>('kind'));
      final currency = currencies.find(row.read<String>('currency_code'));
      final amount = row.read<int>('amount_minor');
      final amountText = currency == null
          ? '$amount'
          : Money.formatWithCode(BigInt.from(amount), currency);
      return '#${row.read<int>('id')} ${kind?.label ?? '流水'} $amountText '
          '${row.read<String>('local_date')}';
    }).toList();
  }

  @override
  Future<BatchInsertPreview> previewBatchInsert(BatchInsertRequest request) {
    return database.transaction(() => _batchWriter.previewInsert(request));
  }

  @override
  Future<BatchInsertResult> commitBatchInsert(
    BatchInsertRequest request, {
    BatchInsertConfirmation? confirmation,
    DraftSlot? clearDraft,
  }) {
    return writeQueue.run(
      () => database.transaction(() async {
        final result = await _batchWriter.commitInsert(
          request,
          confirmation: confirmation,
        );
        // Only a committed batch clears its draft; a rejected one must stay
        // resumable.
        if (result.committed) {
          await _clearDraft(clearDraft);
        }
        return result;
      }),
    );
  }

  @override
  Future<BatchHistoryResult> applyBatchHistory(BatchHistoryRequest request) {
    return writeQueue.run(
      () => database.transaction(() => _batchWriter.applyHistory(request)),
    );
  }

  static const String _selectColumns = '''
SELECT t.id, t.kind, t.source_account_id, t.currency_code, t.amount_minor,
       t.destination_account_id, t.destination_currency_code,
       t.destination_amount_minor, t.category_id, t.occurred_at_ms,
       t.local_date, t.timezone_id, t.utc_offset_minutes, t.note,
       t.is_opening_balance, t.created_at_ms, t.updated_at_ms,
       t.schedule_occurrence_id,
       sa.name AS source_name, sa.hidden AS source_hidden,
       da.name AS destination_name, da.hidden AS destination_hidden,
       c.name AS category_name, c.color_rgb AS category_color,
       c.builtin_icon_key AS category_icon, c.hidden AS category_hidden''';

  static String _whereClause(List<String> clauses) =>
      clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';

  Future<
    ({
      Set<int> accountIds,
      bool accountSelectionActive,
      Set<int> categoryIds,
      bool categorySelectionActive,
    })
  >
  _expandFilter(TransactionFilter filter) async {
    final accountIds = <int>{...filter.accountIds};
    final accountSelectionActive =
        filter.accountIds.isNotEmpty || filter.accountGroupIds.isNotEmpty;
    if (filter.accountGroupIds.isNotEmpty) {
      final placeholders = List<String>.filled(
        filter.accountGroupIds.length,
        '?',
      ).join(', ');
      final rows = await database
          .customSelect(
            'SELECT id FROM accounts WHERE group_id IN ($placeholders)',
            variables: <Variable<Object>>[
              for (final id in filter.accountGroupIds) Variable<int>(id),
            ],
          )
          .get();
      accountIds.addAll(rows.map((row) => row.read<int>('id')));
    }

    final categoryIds = <int>{...filter.categoryIds};
    final categorySelectionActive =
        filter.categoryIds.isNotEmpty || filter.categoryRootIds.isNotEmpty;
    if (filter.categoryRootIds.isNotEmpty) {
      final placeholders = List<String>.filled(
        filter.categoryRootIds.length,
        '?',
      ).join(', ');
      final rows = await database
          .customSelect(
            'SELECT id FROM categories WHERE id IN ($placeholders) '
            'OR parent_id IN ($placeholders)',
            variables: <Variable<Object>>[
              for (final id in filter.categoryRootIds) Variable<int>(id),
              for (final id in filter.categoryRootIds) Variable<int>(id),
            ],
          )
          .get();
      categoryIds.addAll(rows.map((row) => row.read<int>('id')));
    }

    return (
      accountIds: accountIds,
      accountSelectionActive: accountSelectionActive,
      categoryIds: categoryIds,
      categorySelectionActive: categorySelectionActive,
    );
  }

  ({List<String> clauses, List<Variable<Object>> variables}) _buildWhere(
    TransactionFilter filter, {
    required Set<int> accountIds,
    required Set<int> categoryIds,
    required bool accountSelectionActive,
    required bool categorySelectionActive,
  }) {
    final clauses = <String>[];
    final variables = <Variable<Object>>[];
    final start = filter.startLocalDate;
    if (start != null && start.isNotEmpty) {
      clauses.add('t.local_date >= ?');
      variables.add(Variable<String>(start));
    }
    final end = filter.endLocalDate;
    if (end != null && end.isNotEmpty) {
      clauses.add('t.local_date <= ?');
      variables.add(Variable<String>(end));
    }
    if (filter.kinds.isNotEmpty) {
      final placeholders = List<String>.filled(
        filter.kinds.length,
        '?',
      ).join(', ');
      clauses.add('t.kind IN ($placeholders)');
      for (final kind in filter.kinds) {
        variables.add(Variable<String>(kind.code));
      }
    }
    if (accountSelectionActive) {
      final placeholders = List<String>.filled(
        accountIds.length,
        '?',
      ).join(', ');
      clauses.add(
        '(t.source_account_id IN ($placeholders) OR '
        't.destination_account_id IN ($placeholders))',
      );
      for (final id in accountIds) {
        variables.add(Variable<int>(id));
      }
      for (final id in accountIds) {
        variables.add(Variable<int>(id));
      }
    }
    if (categorySelectionActive) {
      final placeholders = List<String>.filled(
        categoryIds.length,
        '?',
      ).join(', ');
      clauses.add('t.category_id IN ($placeholders)');
      for (final id in categoryIds) {
        variables.add(Variable<int>(id));
      }
    }
    if (filter.tagIds.isNotEmpty) {
      final tagIds = filter.tagIds.toList();
      final placeholders = List<String>.filled(tagIds.length, '?').join(', ');
      final subquery =
          'SELECT 1 FROM transaction_tags tt '
          'WHERE tt.transaction_id = t.id AND tt.tag_id IN ($placeholders)';
      switch (filter.tagMatchMode) {
        case TagMatchMode.all:
          clauses.add(
            '(SELECT COUNT(*) FROM transaction_tags tt '
            'WHERE tt.transaction_id = t.id AND tt.tag_id IN ($placeholders)) '
            '= ${tagIds.length}',
          );
        case TagMatchMode.any:
          clauses.add('EXISTS ($subquery)');
        case TagMatchMode.none:
          clauses.add('NOT EXISTS ($subquery)');
      }
      for (final id in tagIds) {
        variables.add(Variable<int>(id));
      }
    }
    final keyword = filter.noteKeyword.trim();
    if (keyword.isNotEmpty) {
      clauses.add('instr(t.note, ?) > 0');
      variables.add(Variable<String>(keyword));
    }
    return (clauses: clauses, variables: variables);
  }

  TransactionListItem _mapItem(
    QueryRow row,
    List<TransactionTag> tags,
    List<TransactionAttachment> attachments,
  ) {
    final kind = TransactionKind.fromCode(row.read<String>('kind'));
    final occurredAt = ledgerTimeFromValues(
      occurredAtMs: row.read<int>('occurred_at_ms'),
      timezoneId: row.read<String>('timezone_id'),
      utcOffsetMinutes: row.read<int>('utc_offset_minutes'),
    );
    final record = TransactionRecord(
      id: row.read<int>('id'),
      kind: kind ?? TransactionKind.expense,
      sourceAccountId: row.read<int>('source_account_id'),
      currencyCode: row.read<String>('currency_code'),
      amountMinor: row.read<int>('amount_minor'),
      destinationAccountId: row.readNullable<int>('destination_account_id'),
      destinationCurrencyCode: row.readNullable<String>(
        'destination_currency_code',
      ),
      destinationAmountMinor: row.readNullable<int>('destination_amount_minor'),
      categoryId: row.readNullable<int>('category_id'),
      occurredAt: occurredAt,
      note: row.read<String>('note'),
      isOpeningBalance: row.read<int>('is_opening_balance') == 1,
      createdAtMs: row.read<int>('created_at_ms'),
      updatedAtMs: row.read<int>('updated_at_ms'),
      scheduleOccurrenceId: row.readNullable<int>('schedule_occurrence_id'),
    );
    return TransactionListItem(
      record: record,
      sourceAccountName: row.read<String>('source_name'),
      destinationAccountName: row.readNullable<String>('destination_name'),
      sourceAccountHidden: row.read<int>('source_hidden') == 1,
      destinationAccountHidden:
          (row.readNullable<int>('destination_hidden') ?? 0) == 1,
      categoryName: row.readNullable<String>('category_name'),
      categoryColorRgb: row.readNullable<int>('category_color'),
      categoryIconKey: row.readNullable<String>('category_icon'),
      categoryHidden: (row.readNullable<int>('category_hidden') ?? 0) == 1,
      tags: tags,
      attachments: attachments,
    );
  }
}
