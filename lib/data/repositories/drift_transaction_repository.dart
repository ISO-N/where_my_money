import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/ledger_time.dart';
import '../../domain/models/transaction_filter.dart';
import '../../domain/models/tag.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_record.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/transaction_repository.dart';
import '../../domain/services/adjustment_rules.dart';
import '../../domain/services/balance_rules.dart';
import '../../domain/services/transaction_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'row_mappers.dart';
import 'transaction_tag_store.dart';

/// SQLite backed transaction repository.
class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
    required this.currencies,
  }) : _tagStore = TransactionTagStore(database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;
  final CurrencyLookup currencies;
  final TransactionTagStore _tagStore;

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
      final tagsByTransaction = await _tagStore.tagsByTransaction(<int>[
        for (final row in rows) row.read<int>('id'),
      ]);
      final items = <TransactionListItem>[
        for (final row in rows)
          _mapItem(
            row,
            tagsByTransaction[row.read<int>('id')] ?? const <TransactionTag>[],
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
      final tags = await _tagStore.tagsByTransaction(<int>[id]);
      return _mapItem(rows.single, tags[id] ?? const <TransactionTag>[]);
    });
  }

  @override
  Future<int> createTransaction(TransactionInput input) {
    return writeQueue.run(() {
      return database.transaction(() async {
        if (input.kind == TransactionKind.adjustment) {
          throw LedgerFailure.validation('余额调整请使用专门的调整入口');
        }
        final source = await _requireAccount(input.sourceAccountId);
        final destination = input.destinationAccountId == null
            ? null
            : await _requireAccount(input.destinationAccountId!);
        final category = input.categoryId == null
            ? null
            : await _requireCategory(input.categoryId!);
        final parent = category?.parentId == null
            ? null
            : await _categoryOrNull(category!.parentId!);
        final errors = TransactionRules.validate(
          TransactionValidationContext(
            input: input,
            source: source,
            destination: destination,
            category: category,
            categoryParent: parent,
            existing: null,
          ),
        );
        if (errors.isNotEmpty) {
          throw LedgerFailure.validation('请检查表单', fieldErrors: errors);
        }
        await _tagStore.validateSelection(
          tagIds: input.tagIds,
          savedTagIds: const <int>{},
        );
        final normalized = _normalizeForTransfer(
          input,
          source: source,
          destination: destination,
        );
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final id = await database
            .into(database.transactions)
            .insert(
              _companionFor(
                normalized,
                source: source,
                destination: destination,
                now: now,
                createdAt: now,
              ),
            );
        await _tagStore.replaceLinks(id, input.tagIds);
        await _bumpRevisions(<int>[
          source.id,
          if (destination != null) destination.id,
        ]);
        return id;
      });
    });
  }

  @override
  Future<void> updateTransaction(int id, TransactionInput input) {
    return writeQueue.run(() {
      return database.transaction(() async {
        if (input.kind == TransactionKind.adjustment) {
          throw LedgerFailure.validation('余额调整请使用专门的调整入口');
        }
        final existingRow = await _transactionRow(id);
        if (existingRow == null) {
          throw LedgerFailure.notFound('流水不存在');
        }
        final existing = _recordFromRow(existingRow);
        final source = await _requireAccount(input.sourceAccountId);
        final destination = input.destinationAccountId == null
            ? null
            : await _requireAccount(input.destinationAccountId!);
        final category = input.categoryId == null
            ? null
            : await _requireCategory(input.categoryId!);
        final parent = category?.parentId == null
            ? null
            : await _categoryOrNull(category!.parentId!);
        final errors = TransactionRules.validate(
          TransactionValidationContext(
            input: input,
            source: source,
            destination: destination,
            category: category,
            categoryParent: parent,
            existing: existing,
          ),
        );
        if (errors.isNotEmpty) {
          throw LedgerFailure.validation('请检查表单', fieldErrors: errors);
        }
        await _tagStore.validateSelection(
          tagIds: input.tagIds,
          savedTagIds: await _tagStore.savedTagIds(id),
        );
        final normalized = _normalizeForTransfer(
          input,
          source: source,
          destination: destination,
        );
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        await (database.update(
          database.transactions,
        )..where((table) => table.id.equals(id))).write(
          _companionFor(
            normalized,
            source: source,
            destination: destination,
            now: now,
            createdAt: existing.createdAtMs,
          ),
        );
        await _tagStore.replaceLinks(id, input.tagIds);
        await _bumpRevisions(
          <int>{
            existing.sourceAccountId,
            if (existing.destinationAccountId != null)
              existing.destinationAccountId!,
            source.id,
            if (destination != null) destination.id,
          }.toList(),
        );
      });
    });
  }

  @override
  Future<void> deleteTransaction(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final existingRow = await _transactionRow(id);
        if (existingRow == null) {
          throw LedgerFailure.notFound('流水不存在');
        }
        final existing = _recordFromRow(existingRow);
        await (database.delete(
          database.transactions,
        )..where((table) => table.id.equals(id))).go();
        await _bumpRevisions(
          <int>{
            existing.sourceAccountId,
            if (existing.destinationAccountId != null)
              existing.destinationAccountId!,
          }.toList(),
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
      await _requireAccount(accountId);
      final balanceBefore = await _balanceBefore(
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
  Future<AdjustmentSaveResult> saveAdjustment(AdjustmentDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final account = await _requireAccount(draft.accountId);
        final existingRow = draft.transactionId == null
            ? null
            : await _transactionRow(draft.transactionId!);
        if (draft.transactionId != null && existingRow == null) {
          throw LedgerFailure.notFound('流水不存在');
        }
        final existing = existingRow == null
            ? null
            : _recordFromRow(existingRow);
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

        await _tagStore.validateSelection(
          tagIds: draft.tagIds,
          savedTagIds: existing == null
              ? const <int>{}
              : await _tagStore.savedTagIds(existing.id),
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
          await _tagStore.replaceLinks(existing.id, draft.tagIds);
          await _bumpRevisions(<int>[account.id]);
          final balanceBefore = await _balanceBefore(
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
        final balanceBefore = await _balanceBefore(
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
        await _tagStore.replaceLinks(savedId, draft.tagIds);
        await _bumpRevisions(<int>[account.id]);
        return AdjustmentSaveResult(
          transactionId: savedId,
          preview: preview,
          needsConfirmation: false,
        );
      });
    });
  }

  @override
  Future<BigInt> accountBalance(int accountId) async {
    final rows = await _accountDeltaRows(accountId);
    var total = BigInt.zero;
    for (final row in rows) {
      total += _deltaFor(row, accountId);
    }
    return total;
  }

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

  static const String _selectColumns = '''
SELECT t.id, t.kind, t.source_account_id, t.currency_code, t.amount_minor,
       t.destination_account_id, t.destination_currency_code,
       t.destination_amount_minor, t.category_id, t.occurred_at_ms,
       t.local_date, t.timezone_id, t.utc_offset_minutes, t.note,
       t.is_opening_balance, t.created_at_ms, t.updated_at_ms,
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

  TransactionListItem _mapItem(QueryRow row, List<TransactionTag> tags) {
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
    );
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

  TransactionsCompanion _companionFor(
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

  TransactionInput _normalizeForTransfer(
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

  Future<Account> _requireAccount(int id) async {
    final row = await _accountRow(id);
    if (row == null) {
      throw LedgerFailure.notFound('账户不存在');
    }
    final group = row.groupId == null ? null : await _groupRow(row.groupId!);
    return accountFromRow(
      row: row,
      group: group,
      currency: _currency(row.currencyCode),
      balance: BigInt.zero,
    );
  }

  Future<Category> _requireCategory(int id) async {
    final category = await _categoryOrNull(id);
    if (category == null) {
      throw LedgerFailure.notFound('分类不存在');
    }
    return category;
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

  Currency _currency(String code) {
    final known = currencies.find(code);
    if (known != null) {
      return known;
    }
    return Currency(code: code, minorDigits: 2, name: code, symbol: '');
  }

  Future<BigInt> _balanceBefore({
    required int accountId,
    required LedgerTime occurredAt,
    required int? editingTransactionId,
  }) async {
    final rows = await _accountDeltaRows(
      accountId,
      requireAtOrBefore: occurredAt.occurredAtMs,
    );
    var total = BigInt.zero;
    for (final row in rows) {
      final occurredAtMs = row.read<int>('occurred_at_ms');
      final id = row.read<int>('id');
      if (id == editingTransactionId) {
        continue;
      }
      final before = AdjustmentRules.occursBefore(
        occurredAtMs: occurredAtMs,
        id: id,
        candidateOccurredAtMs: occurredAt.occurredAtMs,
        candidateId: editingTransactionId,
        excludedId: editingTransactionId,
      );
      if (!before) {
        continue;
      }
      total += _deltaFor(row, accountId);
    }
    return total;
  }

  Future<List<QueryRow>> _accountDeltaRows(
    int accountId, {
    int? requireAtOrBefore,
  }) {
    final clauses = <String>[
      '(t.source_account_id = ? OR t.destination_account_id = ?)',
    ];
    final variables = <Variable<Object>>[
      Variable<int>(accountId),
      Variable<int>(accountId),
    ];
    if (requireAtOrBefore != null) {
      clauses.add('t.occurred_at_ms <= ?');
      variables.add(Variable<int>(requireAtOrBefore));
    }
    return database
        .customSelect(
          'SELECT t.id, t.kind, t.source_account_id, t.amount_minor, '
          't.destination_account_id, t.destination_amount_minor, '
          't.occurred_at_ms FROM transactions t '
          'WHERE ${clauses.join(' AND ')}',
          variables: variables,
        )
        .get();
  }

  BigInt _deltaFor(QueryRow row, int accountId) {
    var delta = BigInt.zero;
    final kind = TransactionKind.fromCode(row.read<String>('kind'));
    final sourceId = row.read<int>('source_account_id');
    final amount = row.read<int>('amount_minor');
    if (kind != null && sourceId == accountId) {
      delta += BalanceRules.sourceDelta(kind, amount);
    }
    if (row.readNullable<int>('destination_account_id') == accountId) {
      delta += BalanceRules.destinationDelta(
        row.read<int>('destination_amount_minor'),
      );
    }
    return delta;
  }

  Future<void> _bumpRevisions(List<int> accountIds) async {
    final unique = accountIds.toSet().toList();
    if (unique.isEmpty) {
      return;
    }
    final placeholders = List<String>.filled(unique.length, '?').join(', ');
    await database.customStatement(
      'UPDATE accounts SET ledger_revision = ledger_revision + 1 '
      'WHERE id IN ($placeholders)',
      <Object?>[for (final id in unique) id],
    );
  }

  Future<TransactionRow?> _transactionRow(int id) async {
    return (database.select(
      database.transactions,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<AccountRow?> _accountRow(int id) async {
    return (database.select(
      database.accounts,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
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
}
