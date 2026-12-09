import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/batch_item_issue.dart';
import '../../domain/models/batch_transaction.dart';
import '../../domain/models/category.dart';
import '../../domain/models/currency_review.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/tag.dart';
import '../../domain/models/transaction_attachment.dart';
import '../../domain/models/transaction_change.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_record.dart';
import '../../domain/services/batch_balance_planner.dart';
import '../../domain/services/transaction_field_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import 'transaction_attachment_store.dart';
import 'transaction_write_store.dart';

/// One pending item that passed the preflight.
class _PreparedItem {
  const _PreparedItem({
    required this.item,
    required this.input,
    required this.source,
    required this.destination,
  });

  final BatchPendingItem item;
  final TransactionInput input;
  final Account source;
  final Account? destination;

  Set<int> get accountIds => <int>{
    source.id,
    if (destination != null) destination!.id,
  };
}

/// Everything the batch preflight determined for one input snapshot.
class _InsertPreflight {
  _InsertPreflight({
    required this.issues,
    required this.preparations,
    required this.attachments,
    required this.adjustments,
    required this.insertOrder,
    required this.inputVersion,
  });

  final List<BatchItemIssue> issues;

  /// Ready to insert writes keyed by stable item key.
  final Map<String, TransactionWritePreparation> preparations;

  /// Final image set of every prepared item, keyed by stable item key.
  final Map<String, List<AttachmentSelection>> attachments;

  final List<BatchAdjustmentPlan> adjustments;

  /// Item keys in the exact order rows must be inserted.
  final List<String> insertOrder;

  bool get canCommit => issues.isEmpty && insertOrder.isNotEmpty;

  Set<int> get affectedAccountIds => <int>{
    for (final preparation in preparations.values)
      ...preparation.affectedAccountIds,
  };

  BatchInsertPreview get preview => BatchInsertPreview(
    inputVersion: inputVersion,
    adjustments: adjustments,
    issues: issues,
  );

  final int inputVersion;
}

/// Batch insert and history action implementation.
///
/// The writer never enters the write queue or opens a transaction itself: the
/// repository hands it an already open transaction that also owns the queue
/// slot. That is what makes "one queue entry, one transaction, all or nothing"
/// true for the whole batch.
class BatchTransactionWriter {
  BatchTransactionWriter({
    required this.database,
    required this.writeStore,
    required this.attachments,
    required this.timeSource,
  });

  final AppDatabase database;
  final TransactionWriteStore writeStore;
  final TransactionAttachmentStore attachments;
  final TimeSource timeSource;

  // ---------------------------------------------------------------------------
  // Batch insert
  // ---------------------------------------------------------------------------

  Future<BatchInsertPreview> previewInsert(BatchInsertRequest request) async {
    final preflight = await _preflightInsert(
      request,
      now: timeSource.nowUtc().millisecondsSinceEpoch,
    );
    return preflight.preview;
  }

  Future<BatchInsertResult> commitInsert(
    BatchInsertRequest request, {
    BatchInsertConfirmation? confirmation,
  }) async {
    final preflight = await _preflightInsert(
      request,
      now: timeSource.nowUtc().millisecondsSinceEpoch,
    );
    final preview = preflight.preview;
    if (!preflight.canCommit) {
      return BatchInsertResult(committed: false, preview: preview);
    }
    if (preview.hasAdjustments &&
        !_confirmationMatches(confirmation, request.inputVersion, preview)) {
      // Nothing is written in this branch; it only returns the fresh preview.
      return BatchInsertResult(committed: false, preview: preview);
    }

    final idsByKey = <String, int>{};
    final tagIdsByKey = <String, Set<int>>{};
    final now = timeSource.nowUtc().millisecondsSinceEpoch;
    for (final key in preflight.insertOrder) {
      final preparation = preflight.preparations[key]!;
      final id = await writeStore.insertPrepared(preparation);
      await writeStore.replaceLinks(id, preparation.tagIds);
      // Images are registered and linked per item inside the same transaction,
      // so a failure on one item leaves no partial batch behind.
      await attachments.replace(
        id,
        preflight.attachments[key] ?? const <AttachmentSelection>[],
        now: now,
      );
      idsByKey[key] = id;
      tagIdsByKey[key] = preparation.tagIds;
    }
    // The whole batch reaches the shared effect helper once: every actually
    // affected account is bumped exactly once and the reconciliation review
    // markers are derived from the same inserted rows in the same transaction.
    final records = await writeStore.recordsByIds(idsByKey.values);
    await writeStore.applyWriteEffects(
      changes: <TransactionWriteChange>[
        for (final entry in idsByKey.entries)
          TransactionWriteChange(
            before: null,
            after: records[entry.value],
            tagIdsBefore: const <int>{},
            tagIdsAfter: tagIdsByKey[entry.key] ?? const <int>{},
          ),
      ],
      revisionAccountIds: preflight.affectedAccountIds,
    );
    return BatchInsertResult(
      committed: true,
      preview: preview,
      transactionIdsByItemKey: idsByKey,
    );
  }

  bool _confirmationMatches(
    BatchInsertConfirmation? confirmation,
    int inputVersion,
    BatchInsertPreview preview,
  ) {
    if (confirmation == null) {
      return false;
    }
    if (confirmation.inputVersion != inputVersion) {
      return false;
    }
    return sameIntSet(confirmation.signatures, preview.signatures);
  }

  Future<_InsertPreflight> _preflightInsert(
    BatchInsertRequest request, {
    required int now,
  }) async {
    final issues = <BatchItemIssue>[];
    final prepared = <String, _PreparedItem>{};
    final blockedKeys = <String>{};

    final accounts = await writeStore.accountsByIds(request.accountIds);
    final categories = await writeStore.categoriesByIds(request.categoryIds);
    final parentIds = <int>{
      for (final category in categories.values)
        if (category.parentId != null) category.parentId!,
    };
    final parents = parentIds.isEmpty
        ? const <int, Category>{}
        : await writeStore.categoriesByIds(parentIds);

    for (final item in request.items) {
      final itemIssues = <BatchItemIssue>[];
      // Shape rules run before any reference read, so a later rule is still
      // reported beside a missing reference instead of being skipped with the
      // validator that needs the rows.
      final shapeErrors = TransactionFieldRules.validateShape(
        kind: item.kind,
        amountMinor: item.isAdjustment ? 0 : item.amountMinor,
        destinationAmountMinor: item.isTransfer
            ? item.destinationAmountMinor
            : null,
        requestedSourceAccountId: item.sourceAccountId,
        requestedDestinationAccountId: item.destinationAccountId,
        isOpeningBalance: false,
        requestedCategoryId: item.categoryId,
      );
      shapeErrors.addAll(
        TransactionFieldRules.validateStorageBounds(
          amountMinor: item.amountMinor,
          destinationAmountMinor: item.isTransfer
              ? item.destinationAmountMinor
              : null,
        ),
      );
      if (shapeErrors.isNotEmpty) {
        itemIssues.add(
          BatchItemIssue.validation(
            message: '请检查该笔流水',
            itemKey: item.itemKey,
            fieldErrors: shapeErrors,
          ),
        );
      }
      final source = accounts[item.sourceAccountId];
      if (source == null) {
        itemIssues.add(
          BatchItemIssue.notFound(
            message: '所选账户已不存在',
            itemKey: item.itemKey,
            fieldErrors: const <String, String>{'sourceAccountId': '所选账户已不存在'},
          ),
        );
      }

      Account? destination;
      if (item.isTransfer) {
        if (item.destinationAccountId == null) {
          itemIssues.add(
            BatchItemIssue.validation(
              message: '请选择转入账户',
              itemKey: item.itemKey,
              fieldErrors: const <String, String>{
                'destinationAccountId': '请选择转入账户',
              },
            ),
          );
        } else {
          destination = accounts[item.destinationAccountId!];
          if (destination == null) {
            itemIssues.add(
              BatchItemIssue.notFound(
                message: '所选转入账户已不存在',
                itemKey: item.itemKey,
                fieldErrors: const <String, String>{
                  'destinationAccountId': '所选转入账户已不存在',
                },
              ),
            );
          }
        }
      }

      Category? category;
      if (item.kind.requiresCategory) {
        if (item.categoryId == null) {
          itemIssues.add(
            BatchItemIssue.validation(
              message: '请选择分类',
              itemKey: item.itemKey,
              fieldErrors: const <String, String>{'categoryId': '请选择分类'},
            ),
          );
        } else {
          category = categories[item.categoryId!];
          if (category == null) {
            itemIssues.add(
              BatchItemIssue.notFound(
                message: '所选分类已不存在',
                itemKey: item.itemKey,
                fieldErrors: const <String, String>{'categoryId': '所选分类已不存在'},
              ),
            );
          }
        }
      }

      final categoryParent = category == null || category.parentId == null
          ? null
          : parents[category.parentId!];
      final input = TransactionInput(
        kind: item.kind,
        sourceAccountId: item.sourceAccountId,
        destinationAccountId: item.destinationAccountId,
        // An adjustment amount only exists after planning the batch; the
        // planner derives it from the target balance.
        amountMinor: item.kind == TransactionKind.adjustment
            ? 0
            : item.amountMinor,
        destinationAmountMinor: item.isTransfer
            ? item.destinationAmountMinor
            : null,
        categoryId: item.categoryId,
        occurredAt: item.occurredAt,
        note: item.note,
        isOpeningBalance: false,
        tagIds: item.tagIds,
        sourceCurrencyReview: CurrencyReview(
          code: item.sourceCurrencyCode,
          minorDigits: item.sourceCurrencyMinorDigits,
        ),
        destinationCurrencyReview: item.destinationCurrencyCode == null
            ? null
            : CurrencyReview(
                code: item.destinationCurrencyCode!,
                minorDigits: item.destinationCurrencyMinorDigits ?? -1,
              ),
      );

      if (source != null) {
        final mismatches = writeStore.currencyReviewMismatches(
          input: input,
          source: source,
          destination: destination,
        );
        if (mismatches.source) {
          final message = '账户币种已变为 ${source.currency.code}，请重新核对金额';
          itemIssues.add(
            BatchItemIssue.validation(
              message: message,
              itemKey: item.itemKey,
              fieldErrors: <String, String>{'sourceAccountId': message},
            ),
          );
        }
        if (mismatches.destination && destination != null) {
          final message = '转入账户币种已变为 ${destination.currency.code}，请重新核对金额';
          itemIssues.add(
            BatchItemIssue.validation(
              message: message,
              itemKey: item.itemKey,
              fieldErrors: <String, String>{'destinationAccountId': message},
            ),
          );
        }
      }

      if (itemIssues.isEmpty) {
        final fieldErrors = writeStore.validate(
          input: input,
          source: source!,
          destination: destination,
          category: category,
          categoryParent: categoryParent,
          existing: null,
        );
        if (fieldErrors.isNotEmpty) {
          itemIssues.add(
            BatchItemIssue.validation(
              message: '请检查该笔流水',
              itemKey: item.itemKey,
              fieldErrors: fieldErrors,
            ),
          );
        }
      }

      if (itemIssues.isEmpty) {
        final tagError = await writeStore.tagSelectionError(
          tagIds: item.tagIds,
          savedTagIds: const <int>{},
        );
        if (tagError != null) {
          itemIssues.add(
            BatchItemIssue.validation(
              message: tagError,
              itemKey: item.itemKey,
              fieldErrors: <String, String>{'tagIds': tagError},
            ),
          );
        }
      }

      if (item.attachments.length > kMaxTransactionAttachments) {
        itemIssues.add(
          BatchItemIssue.validation(
            message: '每笔流水最多 $kMaxTransactionAttachments 张图片',
            itemKey: item.itemKey,
            fieldErrors: const <String, String>{
              'attachments': '最多 $kMaxTransactionAttachments 张图片',
            },
          ),
        );
      }

      if (itemIssues.isNotEmpty) {
        issues.addAll(itemIssues);
        blockedKeys.add(item.itemKey);
        continue;
      }

      prepared[item.itemKey] = _PreparedItem(
        item: item,
        input: input,
        source: source!,
        destination: destination,
      );
    }

    final rows = await writeStore.rowsForAccounts(request.accountIds);
    final plan = BatchBalancePlanner.plan(
      existing: <BatchPlannerTransaction>[
        for (final row in rows)
          BatchPlannerTransaction(
            id: row.id,
            kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
            sourceAccountId: row.sourceAccountId,
            destinationAccountId: row.destinationAccountId,
            amountMinor: row.amountMinor,
            destinationAmountMinor: row.destinationAmountMinor,
            occurredAtMs: row.occurredAtMs,
          ),
      ],
      items: <BatchPlannerItem>[
        for (final item in request.items)
          BatchPlannerItem(
            itemKey: item.itemKey,
            joinSequence: item.joinSequence,
            kind: item.kind,
            sourceAccountId: item.sourceAccountId,
            destinationAccountId: item.destinationAccountId,
            amountMinor: item.amountMinor,
            destinationAmountMinor: item.destinationAmountMinor,
            targetBalance: item.targetBalance,
            occurredAtMs: item.occurredAt.occurredAtMs,
            isBlocked: blockedKeys.contains(item.itemKey),
          ),
      ],
    );
    issues.addAll(plan.issues);

    final adjustments = <BatchAdjustmentPlan>[];
    for (final adjustment in plan.adjustments) {
      final item = prepared[adjustment.itemKey]?.item;
      if (item == null) {
        continue;
      }
      final source = accounts[item.sourceAccountId];
      if (source == null) {
        continue;
      }
      adjustments.add(
        BatchAdjustmentPlan(
          itemKey: item.itemKey,
          accountId: adjustment.accountId,
          currencyCode: source.currency.code,
          currencyMinorDigits: source.currency.minorDigits,
          occurredAt: item.occurredAt,
          balanceBefore: adjustment.balanceBefore,
          targetBalance: adjustment.targetBalance,
        ),
      );
    }

    // Insert order follows the merge order, and an adjustment stores the
    // planned difference so the saved order reproduces the preview exactly.
    final preparations = <String, TransactionWritePreparation>{};
    for (final key in plan.insertOrder) {
      final item = prepared[key];
      if (item == null) {
        continue;
      }
      final planned = plan.adjustmentFor(key);
      final amountMinor = item.item.kind == TransactionKind.adjustment
          ? (planned?.storableDifference ?? 0)
          : item.input.amountMinor;
      final input = item.input.copyWith(amountMinor: amountMinor);
      final normalized = writeStore.normalizeForTransfer(
        input,
        source: item.source,
        destination: item.destination,
      );
      preparations[key] = TransactionWritePreparation(
        input: normalized,
        companion: writeStore.companionFor(
          normalized,
          source: item.source,
          destination: item.destination,
          now: now,
          createdAt: now,
        ),
        existing: null,
        tagIds: item.item.tagIds,
        tagIdsBefore: const <int>{},
        affectedAccountIds: item.accountIds,
      );
    }

    return _InsertPreflight(
      issues: issues,
      preparations: preparations,
      attachments: <String, List<AttachmentSelection>>{
        for (final entry in prepared.entries)
          entry.key: entry.value.item.attachments,
      },
      adjustments: adjustments,
      insertOrder: <String>[
        for (final key in plan.insertOrder)
          if (preparations.containsKey(key)) key,
      ],
      inputVersion: request.inputVersion,
    );
  }

  // ---------------------------------------------------------------------------
  // History batch actions
  // ---------------------------------------------------------------------------

  Future<BatchHistoryResult> applyHistory(BatchHistoryRequest request) async {
    final ids = request.orderedIds;
    final issues = <BatchItemIssue>[];
    final records = await writeStore.recordsByIds(ids);
    final savedTags = await writeStore.savedTagIdsByTransaction(ids);

    Account? targetAccount;
    Category? targetCategory;
    var targetTags = const <int, TagIdentity>{};

    switch (request.action) {
      case BatchChangeCategory(:final categoryId):
        targetCategory = await writeStore.findCategory(categoryId);
        if (targetCategory == null) {
          issues.add(
            BatchItemIssue.notFound(
              message: '目标分类已不存在',
              fieldErrors: const <String, String>{'categoryId': '目标分类已不存在'},
            ),
          );
        } else if (targetCategory.effectivelyHidden) {
          issues.add(
            BatchItemIssue.validation(
              message: '目标分类或其父级已隐藏，不能用于批量修改',
              fieldErrors: const <String, String>{
                'categoryId': '目标分类或其父级已隐藏，不能用于批量修改',
              },
            ),
          );
        }
      case BatchChangeSourceAccount(:final accountId):
        targetAccount = await writeStore.findAccount(accountId);
        if (targetAccount == null) {
          issues.add(
            BatchItemIssue.notFound(
              message: '目标账户已不存在',
              fieldErrors: const <String, String>{'accountId': '目标账户已不存在'},
            ),
          );
        } else if (targetAccount.effectivelyHidden) {
          issues.add(
            BatchItemIssue.validation(
              message: '目标账户已隐藏，不能用于批量修改',
              fieldErrors: const <String, String>{
                'accountId': '目标账户已隐藏，不能用于批量修改',
              },
            ),
          );
        }
      case BatchChangeTags(:final mode, :final tagIds):
        if (mode != BatchTagSelectionMode.clear && tagIds.isNotEmpty) {
          targetTags = await _loadTagIdentities(tagIds);
          final missing = tagIds.where((id) => !targetTags.containsKey(id));
          if (missing.isNotEmpty) {
            issues.add(
              BatchItemIssue.notFound(
                message: '所选标签已不存在，请重新选择',
                fieldErrors: const <String, String>{'tagIds': '所选标签已不存在，请重新选择'},
              ),
            );
          }
        }
      case BatchDeleteTransactions():
        break;
    }

    final changes = <TransactionWriteChange>[];
    if (issues.isEmpty) {
      for (final id in ids) {
        final record = records[id];
        if (record == null) {
          issues.add(
            BatchItemIssue.notFound(message: '流水已不存在', transactionId: id),
          );
          continue;
        }
        final tagsBefore = savedTags[id] ?? <int>{};
        final issue = _applyAction(
          record: record,
          tagsBefore: tagsBefore,
          action: request.action,
          targetAccount: targetAccount,
          targetCategory: targetCategory,
          targetTags: targetTags,
          changes: changes,
        );
        if (issue != null) {
          issues.add(issue);
        }
      }
    }

    if (issues.isNotEmpty) {
      return BatchHistoryResult(
        committed: false,
        processedCount: ids.length,
        changedCount: 0,
        issues: issues,
      );
    }

    final now = timeSource.nowUtc().millisecondsSinceEpoch;
    final affectedAccounts = <int>{};
    final changed = <TransactionWriteChange>[];
    var changedCount = 0;
    for (final change in changes) {
      if (!change.changesStoredRow) {
        // A no-op item succeeds without touching the row or its revision.
        continue;
      }
      changedCount++;
      affectedAccounts.addAll(change.affectedAccountIds);
      changed.add(change);
      final after = change.after;
      if (after == null) {
        await writeStore.deleteRow(change.before!.id);
        continue;
      }
      await (database.update(
        database.transactions,
      )..where((table) => table.id.equals(change.before!.id))).write(
        TransactionsCompanion(
          sourceAccountId: Value<int>(after.sourceAccountId),
          categoryId: Value<int?>(after.categoryId),
          updatedAtMs: Value<int>(now),
        ),
      );
      if (!sameIntSet(change.tagIdsBefore, change.tagIdsAfter)) {
        await writeStore.replaceLinks(change.before!.id, change.tagIdsAfter);
      }
    }
    // Effects must see the row the database stored, not the prediction the
    // action validator built while enumerating its columns.
    final stored = await writeStore.recordsByIds(<int>[
      for (final change in changed)
        if (change.after != null) change.after!.id,
    ]);
    final actualChanges = <TransactionWriteChange>[
      for (final change in changed)
        TransactionWriteChange(
          before: change.before,
          after: change.after == null
              ? null
              : stored[change.after!.id] ??
                    (throw LedgerFailure.notFound('流水不存在')),
          tagIdsBefore: change.tagIdsBefore,
          tagIdsAfter: change.tagIdsAfter,
        ),
    ];
    await writeStore.applyWriteEffects(
      changes: actualChanges,
      revisionAccountIds: affectedAccounts,
    );
    return BatchHistoryResult(
      committed: true,
      processedCount: ids.length,
      changedCount: changedCount,
      issues: const <BatchItemIssue>[],
      affectedAccountIds: affectedAccounts,
    );
  }

  /// Validates one row for the action and, when valid, records the change.
  BatchItemIssue? _applyAction({
    required TransactionRecord record,
    required Set<int> tagsBefore,
    required BatchHistoryAction action,
    required Account? targetAccount,
    required Category? targetCategory,
    required Map<int, TagIdentity> targetTags,
    required List<TransactionWriteChange> changes,
  }) {
    switch (action) {
      case BatchChangeCategory(:final categoryId):
        final category = targetCategory!;
        if (record.kind == TransactionKind.adjustment) {
          return BatchItemIssue(
            kind: BatchIssueKind.unsupportedKind,
            message: '余额调整没有分类',
            transactionId: record.id,
            fieldErrors: const <String, String>{'categoryId': '余额调整没有分类'},
          );
        }
        if (record.kind != category.kind) {
          return BatchItemIssue(
            kind: BatchIssueKind.unsupportedKind,
            message: '该流水的类型与目标分类不一致',
            transactionId: record.id,
            fieldErrors: const <String, String>{'categoryId': '该流水的类型与目标分类不一致'},
          );
        }
        changes.add(
          TransactionWriteChange(
            before: record,
            after: record.copyWith(categoryId: categoryId),
            tagIdsBefore: tagsBefore,
            tagIdsAfter: tagsBefore,
          ),
        );
        return null;
      case BatchChangeSourceAccount(:final accountId):
        final account = targetAccount!;
        if (record.currencyCode != account.currency.code) {
          return BatchItemIssue(
            kind: BatchIssueKind.currencyMismatch,
            message:
                '目标账户币种为 ${account.currency.code}，与流水来源币种'
                ' ${record.currencyCode} 不一致',
            transactionId: record.id,
            fieldErrors: const <String, String>{
              'accountId': '目标账户币种与该流水来源币种不一致',
            },
          );
        }
        if (record.destinationAccountId == accountId) {
          return BatchItemIssue.validation(
            message: '转账转入账户不能与新的转出账户相同',
            transactionId: record.id,
            fieldErrors: const <String, String>{
              'accountId': '转账转入账户不能与新的转出账户相同',
            },
          );
        }
        changes.add(
          TransactionWriteChange(
            before: record,
            after: record.copyWith(sourceAccountId: accountId),
            tagIdsBefore: tagsBefore,
            tagIdsAfter: tagsBefore,
          ),
        );
        return null;
      case BatchChangeTags(:final mode, :final tagIds):
        final nextTags = switch (mode) {
          BatchTagSelectionMode.add => <int>{...tagsBefore, ...tagIds},
          BatchTagSelectionMode.remove => <int>{
            ...tagsBefore,
          }..removeAll(tagIds),
          BatchTagSelectionMode.clear => <int>{},
        };
        if (nextTags.length > kMaxTransactionTags) {
          return BatchItemIssue.validation(
            message:
                '该流水最终会有 ${nextTags.length} 个标签，超过'
                ' $kMaxTransactionTags 个上限',
            transactionId: record.id,
            fieldErrors: const <String, String>{'tagIds': '最终标签数量超过上限'},
          );
        }
        if (mode == BatchTagSelectionMode.add) {
          final hidden = <String>[
            for (final tagId in tagIds.difference(tagsBefore))
              if (targetTags[tagId]?.hidden ?? false) targetTags[tagId]!.name,
          ];
          if (hidden.isNotEmpty) {
            final message = '标签已隐藏，不能新增：${hidden.join('、')}';
            return BatchItemIssue(
              kind: BatchIssueKind.unavailableReference,
              message: message,
              transactionId: record.id,
              fieldErrors: <String, String>{'tagIds': message},
            );
          }
        }
        changes.add(
          TransactionWriteChange(
            before: record,
            after: record,
            tagIdsBefore: tagsBefore,
            tagIdsAfter: nextTags,
          ),
        );
        return null;
      case BatchDeleteTransactions():
        changes.add(
          TransactionWriteChange(
            before: record,
            after: null,
            tagIdsBefore: tagsBefore,
            tagIdsAfter: const <int>{},
          ),
        );
        return null;
    }
  }

  Future<Map<int, TagIdentity>> _loadTagIdentities(Set<int> tagIds) async {
    final result = <int, TagIdentity>{};
    for (final chunk in chunkedTransactionIds(
      tagIds.toList(),
      size: writeStore.queryChunkSize,
    )) {
      final rows = await database
          .customSelect(
            'SELECT id, name, hidden FROM tags WHERE id IN '
            '(${_placeholders(chunk.length)})',
            variables: <Variable<Object>>[
              for (final id in chunk) Variable<int>(id),
            ],
          )
          .get();
      for (final row in rows) {
        result[row.read<int>('id')] = (
          name: row.read<String>('name'),
          hidden: row.read<int>('hidden') == 1,
        );
      }
    }
    return result;
  }

  static String _placeholders(int count) =>
      List<String>.filled(count, '?').join(', ');
}

/// Minimal tag identity needed while applying a history action.
typedef TagIdentity = ({String name, bool hidden});
