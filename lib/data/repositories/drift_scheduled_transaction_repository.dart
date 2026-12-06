import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/category.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/currency_review.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/ledger_time.dart';
import '../../domain/models/scheduled_transaction.dart';
import '../../domain/models/tag.dart';
import '../../domain/models/transaction_change.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/models/transaction_record.dart';
import '../../domain/models/transaction_template.dart';
import '../../domain/repositories/scheduled_transaction_repository.dart';
import '../../domain/services/scheduled_date_calculator.dart';
import '../../domain/services/scheduled_transaction_rules.dart';
import '../../domain/services/template_rules.dart';
import '../../domain/services/transaction_field_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'tag_selection_validator.dart';
import 'template_view_reader.dart';
import 'transaction_write_store.dart';

/// Validated plan definition of one save, ready to be stored.
typedef _ValidatedPlan = ({
  String timezoneId,
  DateTime startDate,
  DateTime? endDate,
  int minuteOfDay,
  ScheduledRule rule,
  Set<int> tagIds,
  Account source,
  Account? destination,
  Category? category,
});

/// One reason a posting attempt must stop and be recorded.
class _OccurrenceFailure implements Exception {
  const _OccurrenceFailure(this.code, this.message);

  final ScheduledPostingFailureCode code;
  final String message;
}

enum _TryPost { posted, deferred }

enum _PostOutcome { posted, failed, deferred, storageFailed }

/// SQLite backed recurring plans, due scanning, posting and the month calendar.
///
/// Plans, their templates, rule values and tags are maintained in one write
/// queue slot and one write transaction. Due occurrences and the scan cursor
/// commit together per bounded batch, and one occurrence is one posting
/// transaction, so an interrupted process always resumes from a complete state.
class DriftScheduledTransactionRepository
    implements
        ScheduledPlanRepository,
        ScheduledOccurrenceRepository,
        ScheduledCalendarRepository {
  DriftScheduledTransactionRepository({
    required this.database,
    required this.writeQueue,
    required this.currencies,
    required this.timeSource,
    required this.timeService,
  }) : _writeStore = TransactionWriteStore(
         database: database,
         currencies: currencies,
       ),
       _tagValidator = TagSelectionValidator(database),
       _reader = TemplateViewReader(database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final CurrencyLookup currencies;
  final TimeSource timeSource;
  final LedgerTimeService timeService;
  final TransactionWriteStore _writeStore;
  final TagSelectionValidator _tagValidator;
  final TemplateViewReader _reader;

  /// Longest wall clock range one scan batch covers.
  ///
  /// A long offline interval is advanced batch by batch; each batch commits its
  /// occurrences together with the cursor, so an interrupted scan resumes at the
  /// exact boundary instead of losing or repeating a range.
  static const int scanBatchDays = 31;

  static const int _dayMs = Duration.millisecondsPerDay;

  // ---------------------------------------------------------------------------
  // Plan reads
  // ---------------------------------------------------------------------------

  @override
  Future<List<ScheduledPlanView>> loadPlans() {
    return database.transaction(() async {
      final planRows = await (database.select(database.scheduledPlans)
            ..where(
              (table) =>
                  table.deletedAtMs.isNull() & table.templateId.isNotNull(),
            )
            ..orderBy(<OrderClauseGenerator<$ScheduledPlansTable>>[
              (table) => OrderingTerm(expression: table.startDate),
              (table) => OrderingTerm(expression: table.id),
            ]))
          .get();
      return _viewsOf(planRows);
    });
  }

  @override
  Future<ScheduledPlanView?> findPlan(int id) {
    return database.transaction(() async {
      final planRow = await _planRow(id);
      if (planRow == null || planRow.deletedAtMs != null) {
        return null;
      }
      final views = await _viewsOf(<ScheduledPlanRow>[planRow]);
      return views.isEmpty ? null : views.single;
    });
  }

  Future<List<ScheduledPlanView>> _viewsOf(
    List<ScheduledPlanRow> planRows,
  ) async {
    if (planRows.isEmpty) {
      return const <ScheduledPlanView>[];
    }
    final ruleValues = await _ruleValuesByPlan();
    final templateIds = <int>[
      for (final row in planRows)
        if (row.templateId != null) row.templateId!,
    ];
    final templateRows = templateIds.isEmpty
        ? const <TransactionTemplateRow>[]
        : await (database.select(database.transactionTemplates)
                ..where((table) => table.id.isIn(templateIds)))
              .get();
    final ownership = <int, int>{
      for (final row in planRows)
        if (row.templateId != null) row.templateId!: row.id,
    };
    final views = await _reader.viewsOf(
      templateRows,
      planIdsByTemplate: ownership,
    );
    final viewByTemplate = <int, TransactionTemplateView>{
      for (final view in views) view.template.id: view,
    };
    return <ScheduledPlanView>[
      for (final row in planRows)
        if (row.templateId != null && viewByTemplate[row.templateId!] != null)
          ScheduledPlanView(
            plan: _planFromRow(
              row,
              _ruleFor(row, ruleValues[row.id] ?? const <int>[]),
            ),
            template: viewByTemplate[row.templateId!]!,
          ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Plan maintenance
  // ---------------------------------------------------------------------------

  @override
  Future<int> createPlan(ScheduledPlanInput input) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final validated = await _validate(
          input,
          saved: ReferenceRetention.none,
          savedTagIds: const <int>{},
        );
        final templateId = await database
            .into(database.transactionTemplates)
            .insert(
              _templateCompanion(
                input,
                validated: validated,
                sortOrder: 0,
                hidden: false,
              ),
            );
        await _replaceTagLinks(templateId, validated.tagIds);
        final planId = await database
            .into(database.scheduledPlans)
            .insert(
              ScheduledPlansCompanion.insert(
                templateId: Value<int>(templateId),
                timezoneId: validated.timezoneId,
                startDate: formatLocalDate(validated.startDate),
                endDate: Value<String?>(
                  validated.endDate == null
                      ? null
                      : formatLocalDate(validated.endDate!),
                ),
                localMinuteOfDay: validated.minuteOfDay,
                frequency: validated.rule.frequency.code,
                intervalDays: Value<int?>(validated.rule.intervalDays),
                paused: Value<bool>(input.paused),
                // The first scan starts at the enable instant, inclusive.
                nextScanFromMs: now,
                createdAtMs: now,
                updatedAtMs: now,
              ),
            );
        await _replaceRuleValues(planId, validated.rule);
        return planId;
      });
    });
  }

  @override
  Future<void> updatePlan(int id, ScheduledPlanInput input) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final planRow = await _requireLivePlanRow(id);
        final templateId = planRow.templateId;
        if (templateId == null) {
          throw LedgerFailure.notFound('计划模板不存在');
        }
        final templateRow = await _templateRow(templateId);
        if (templateRow == null) {
          throw LedgerFailure.notFound('计划模板不存在');
        }
        final savedTagIds = await _savedTagIds(templateId);
        final validated = await _validate(
          input,
          saved: ReferenceRetention(
            sourceAccountId: templateRow.sourceAccountId,
            destinationAccountId: templateRow.destinationAccountId,
            categoryId: templateRow.categoryId,
            tagIds: savedTagIds,
          ),
          savedTagIds: savedTagIds,
        );
        // Anything due under the old rule before the switch instant is persisted
        // with the old snapshot first; the result right boundary is exclusive,
        // so a due moment exactly at the switch follows the new rule.
        await _scanPlanTo(
          planRow: planRow,
          rule: _ruleFor(
            planRow,
            await _storedValuesOf(planRow.id),
          ),
          pausedForScan: planRow.paused,
          globalEnabled: await _globalEnabled(),
          throughMs: now - 1,
        );
        await (database.update(database.transactionTemplates)
              ..where((table) => table.id.equals(templateId)))
            .write(
              _templateCompanion(
                input,
                validated: validated,
                sortOrder: templateRow.sortOrder,
                hidden: templateRow.hidden,
              ),
            );
        await _replaceTagLinks(templateId, validated.tagIds);
        await (database.update(database.scheduledPlans)
              ..where((table) => table.id.equals(id)))
            .write(
              ScheduledPlansCompanion(
                timezoneId: Value<String>(validated.timezoneId),
                startDate: Value<String>(formatLocalDate(validated.startDate)),
                endDate: Value<String?>(
                  validated.endDate == null
                      ? null
                      : formatLocalDate(validated.endDate!),
                ),
                localMinuteOfDay: Value<int>(validated.minuteOfDay),
                frequency: Value<String>(validated.rule.frequency.code),
                intervalDays: Value<int?>(validated.rule.intervalDays),
                nextScanFromMs: Value<int>(_scanCursorFor(planRow, now)),
                updatedAtMs: Value<int>(now),
              ),
            );
        await _replaceRuleValues(id, validated.rule);
      });
    });
  }

  @override
  Future<void> setPlanPaused(int id, bool paused) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final planRow = await _requireLivePlanRow(id);
        if (planRow.paused == paused) {
          return;
        }
        // Periods that were due under the old switch position commit first, so
        // nothing before this exact instant silently changes state.
        await _scanPlanTo(
          planRow: planRow,
          rule: _ruleFor(planRow, await _storedValuesOf(planRow.id)),
          pausedForScan: planRow.paused,
          globalEnabled: await _globalEnabled(),
          throughMs: now - 1,
        );
        await (database.update(database.scheduledPlans)
              ..where((table) => table.id.equals(id)))
            .write(
              ScheduledPlansCompanion(
                paused: Value<bool>(paused),
                nextScanFromMs: Value<int>(_scanCursorFor(planRow, now)),
                updatedAtMs: Value<int>(now),
              ),
            );
      });
    });
  }

  @override
  Future<void> setPlanTemplateHidden(int id, bool hidden) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final planRow = await _requireLivePlanRow(id);
        final templateId = planRow.templateId;
        if (templateId == null) {
          throw LedgerFailure.notFound('计划模板不存在');
        }
        final affected =
            await (database.update(database.transactionTemplates)
                  ..where((table) => table.id.equals(templateId)))
                .write(
                  TransactionTemplatesCompanion(hidden: Value<bool>(hidden)),
                );
        if (affected == 0) {
          throw LedgerFailure.notFound('计划模板不存在');
        }
      });
    });
  }

  @override
  Future<void> deletePlan(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final planRow = await _planRow(id);
        if (planRow == null) {
          throw LedgerFailure.notFound('计划不存在');
        }
        if (planRow.deletedAtMs != null) {
          return;
        }
        await _scanPlanTo(
          planRow: planRow,
          rule: _ruleFor(planRow, await _storedValuesOf(planRow.id)),
          pausedForScan: planRow.paused,
          globalEnabled: await _globalEnabled(),
          throughMs: now - 1,
        );
        // Pending occurrences are cancelled, posted and skipped history stays.
        await (database.update(database.scheduledOccurrences)
              ..where(
                (table) =>
                    table.planId.equals(id) &
                    table.status.equals(ScheduledOccurrenceStatus.pending.code),
              ))
            .write(
              ScheduledOccurrencesCompanion(
                status: Value<String>(
                  ScheduledOccurrenceStatus.cancelled.code,
                ),
                updatedAtMs: Value<int>(now),
              ),
            );
        final templateId = planRow.templateId;
        await (database.update(database.scheduledPlans)
              ..where((table) => table.id.equals(id)))
            .write(
              ScheduledPlansCompanion(
                templateId: const Value<int?>(null),
                deletedAtMs: Value<int>(now),
                updatedAtMs: Value<int>(now),
              ),
            );
        if (templateId != null) {
          await (database.delete(
            database.transactionTemplates,
          )..where((table) => table.id.equals(templateId))).go();
        }
      });
    });
  }

  // ---------------------------------------------------------------------------
  // Due scanning
  // ---------------------------------------------------------------------------

  @override
  Future<ScheduledScanResult> scan({required int nowMs}) {
    return writeQueue.run(() async {
      final globalEnabled = await _globalEnabled();
      final planRows = await (database.select(database.scheduledPlans)..where(
            (table) => table.deletedAtMs.isNull() & table.templateId.isNotNull(),
          ))
          .get();
      final ruleValues = await _ruleValuesByPlan();
      var created = 0;
      for (final planRow in planRows) {
        // A cursor ahead of the clock means the device clock moved backwards.
        // The cursor is monotonic: it is never rewound or skipped.
        if (planRow.nextScanFromMs > nowMs) {
          continue;
        }
        final rule = _ruleFor(planRow, ruleValues[planRow.id] ?? const <int>[]);
        if (rule == null) {
          continue;
        }
        created += await _scanPlanTo(
          planRow: planRow,
          rule: rule,
          pausedForScan: planRow.paused,
          globalEnabled: globalEnabled,
          throughMs: nowMs,
        );
      }
      return ScheduledScanResult(
        createdCount: created,
        scannedThroughMs: nowMs,
        pendingCount: await _pendingCount(),
      );
    });
  }

  /// Scans [planRow] batch by batch up to [throughMs], inclusive.
  ///
  /// Every batch commits its new occurrences together with the advanced cursor.
  /// The caller already owns the write queue slot; batches use nested
  /// transactions so a caller that owns an outer transaction still commits
  /// atomically, while a plain scan keeps resumable batch boundaries.
  Future<int> _scanPlanTo({
    required ScheduledPlanRow planRow,
    required ScheduledRule? rule,
    required bool pausedForScan,
    required bool globalEnabled,
    required int throughMs,
  }) async {
    final ruleValue = rule;
    if (ruleValue == null) {
      return 0;
    }
    final templateId = planRow.templateId;
    if (templateId == null) {
      return 0;
    }
    final templateRow = await _templateRow(templateId);
    if (templateRow == null) {
      return 0;
    }
    final tagIds = await _savedTagIds(templateId);
    final accounts = await _writeStore.accountsByIds(<int>[
      templateRow.sourceAccountId,
      if (templateRow.destinationAccountId != null)
        templateRow.destinationAccountId!,
    ]);
    final source = accounts[templateRow.sourceAccountId];
    if (source == null) {
      return 0;
    }
    final destination = templateRow.destinationAccountId == null
        ? null
        : accounts[templateRow.destinationAccountId!];
    if (templateRow.destinationAccountId != null && destination == null) {
      return 0;
    }
    final snapshot = ScheduledOccurrenceSnapshot(
      planName: templateRow.name,
      kind:
          TransactionKind.fromCode(templateRow.kind) ?? TransactionKind.expense,
      sourceAccountId: templateRow.sourceAccountId,
      amountMinor: templateRow.amountMinor,
      currencyCode: source.currency.code,
      destinationAccountId: templateRow.destinationAccountId,
      destinationAmountMinor: templateRow.destinationAmountMinor,
      destinationCurrencyCode: destination?.currency.code,
      categoryId: templateRow.categoryId,
      tagIds: tagIds,
      note: templateRow.note,
    );
    final definition = _definitionOf(planRow, ruleValue);
    var cursor = planRow.nextScanFromMs;
    var created = 0;
    final batchWindowMs = scanBatchDays * _dayMs;
    while (cursor <= throughMs) {
      final windowEnd = cursor + batchWindowMs - 1;
      final batchEnd = windowEnd > throughMs ? throughMs : windowEnd;
      created += await _scanBatch(
        planRow: planRow,
        definition: definition,
        pausedForScan: pausedForScan,
        globalEnabled: globalEnabled,
        snapshot: snapshot,
        fromMs: cursor,
        toMs: batchEnd,
      );
      cursor = batchEnd + 1;
    }
    return created;
  }

  /// Persists the occurrences of one bounded batch and advances the cursor.
  Future<int> _scanBatch({
    required ScheduledPlanRow planRow,
    required ScheduledPlanDefinition definition,
    required bool pausedForScan,
    required bool globalEnabled,
    required ScheduledOccurrenceSnapshot snapshot,
    required int fromMs,
    required int toMs,
  }) {
    return database.transaction(() async {
      final now = timeSource.nowUtc().millisecondsSinceEpoch;
      final due = _dueInRange(
        definition: definition,
        fromMs: fromMs,
        toMs: toMs,
      );
      final skipReason = pausedForScan
          ? ScheduledSkipReason.planPaused
          : (globalEnabled ? null : ScheduledSkipReason.autoPostDisabled);
      final status = skipReason == null
          ? ScheduledOccurrenceStatus.pending
          : ScheduledOccurrenceStatus.skipped;
      final existing = await _existingNominalDays(
        planRow.id,
        <String>[for (final entry in due) formatLocalDate(entry.$1)],
      );
      var created = 0;
      for (final entry in due) {
        final nominalDate = entry.$1;
        final moment = entry.$2;
        final key = formatLocalDate(nominalDate);
        if (existing.contains(key)) {
          // A persisted occurrence always keeps its own snapshot and instant.
          continue;
        }
        await database
            .into(database.scheduledOccurrences)
            .insert(
              ScheduledOccurrencesCompanion.insert(
                planId: planRow.id,
                scheduledLocalDate: key,
                timezoneId: moment.timezoneId,
                actualOccurredAtMs: moment.occurredAtMs,
                actualLocalDate: moment.actualLocalDate,
                utcOffsetMinutes: moment.utcOffsetMinutes,
                status: status.code,
                skipReason: Value<String?>(skipReason?.code),
                planName: snapshot.planName,
                kind: snapshot.kind.code,
                sourceAccountId: snapshot.sourceAccountId,
                amountMinor: snapshot.amountMinor,
                currencyCode: snapshot.currencyCode,
                destinationAccountId: Value<int?>(
                  snapshot.destinationAccountId,
                ),
                destinationAmountMinor: Value<int?>(
                  snapshot.destinationAmountMinor,
                ),
                destinationCurrencyCode: Value<String?>(
                  snapshot.destinationCurrencyCode,
                ),
                categoryId: Value<int?>(snapshot.categoryId),
                note: Value<String>(snapshot.note),
                tagIdsJson: Value<String>(
                  jsonEncode(snapshot.tagIds.toList()..sort()),
                ),
                createdAtMs: now,
                updatedAtMs: now,
              ),
            );
        created++;
      }
      await (database.update(database.scheduledPlans)
            ..where((table) => table.id.equals(planRow.id)))
          .write(
            ScheduledPlansCompanion(
              // The next scan starts at the first instant after this batch.
              nextScanFromMs: Value<int>(toMs + 1),
            ),
          );
      return created;
    });
  }

  /// Nominal dates whose resolved instant falls in `[fromMs, toMs]`.
  ///
  /// The date window is widened by two days on each side before resolving so a
  /// daylight saving shift or a skipped whole local date cannot move an
  /// occurrence outside the batch it belongs to.
  List<(DateTime, ScheduledMomentResolution)> _dueInRange({
    required ScheduledPlanDefinition definition,
    required int fromMs,
    required int toMs,
  }) {
    final fromDate = _localDateOfInstant(
      definition.timezoneId,
      fromMs - 2 * _dayMs,
    );
    final toDate = _localDateOfInstant(
      definition.timezoneId,
      toMs + 2 * _dayMs,
    );
    final dates = ScheduledDateCalculator.nominalDates(
      definition: definition,
      from: fromDate,
      to: toDate,
    );
    final result = <(DateTime, ScheduledMomentResolution)>[];
    for (final date in dates) {
      final moment = timeService.resolveScheduledMoment(
        nominalDate: date,
        minuteOfDay: definition.minuteOfDay,
        timezoneId: definition.timezoneId,
      );
      if (moment.occurredAtMs < fromMs || moment.occurredAtMs > toMs) {
        continue;
      }
      result.add((date, moment));
    }
    return result;
  }

  DateTime _localDateOfInstant(String timezoneId, int instantMs) {
    return parseLocalDate(
      timeService.wallClockAt(instantMs: instantMs, timezoneId: timezoneId)
          .localDate,
    );
  }

  Future<Set<String>> _existingNominalDays(
    int planId,
    List<String> keys,
  ) async {
    if (keys.isEmpty) {
      return const <String>{};
    }
    final placeholders = TemplateViewReader.placeholders(keys.length);
    final rows = await database
        .customSelect(
          'SELECT scheduled_local_date FROM scheduled_occurrences '
          'WHERE plan_id = ? AND scheduled_local_date IN ($placeholders)',
          variables: <Variable<Object>>[
            Variable<int>(planId),
            for (final key in keys) Variable<String>(key),
          ],
        )
        .get();
    return <String>{for (final row in rows) row.read<String>('scheduled_local_date')};
  }

  Future<int> _pendingCount() async {
    final row = await database
        .customSelect(
          'SELECT COUNT(*) AS c FROM scheduled_occurrences WHERE status = ?',
          variables: <Variable<Object>>[
            Variable<String>(ScheduledOccurrenceStatus.pending.code),
          ],
        )
        .getSingle();
    return row.read<int>('c');
  }

  // ---------------------------------------------------------------------------
  // Posting
  // ---------------------------------------------------------------------------

  @override
  Future<ScheduledPostingResult> postDue({required int nowMs}) async {
    final ids = await _duePendingIds(nowMs);
    var posted = 0;
    var failed = 0;
    for (final id in ids) {
      final outcome = await writeQueue.run(() => _postOccurrence(id, nowMs));
      switch (outcome) {
        case _PostOutcome.posted:
          posted++;
        case _PostOutcome.failed:
          failed++;
        case _PostOutcome.deferred:
        case _PostOutcome.storageFailed:
          break;
      }
    }
    return ScheduledPostingResult(postedCount: posted, failedCount: failed);
  }

  /// Pending occurrences that are due and may post right now.
  ///
  /// Both switches are applied in one read snapshot; a paused plan or a disabled
  /// global switch simply leaves the rows pending so they can still be posted
  /// after the switch is enabled again.
  Future<List<int>> _duePendingIds(int nowMs) {
    return database.transaction(() async {
      if (!await _globalEnabled()) {
        return const <int>[];
      }
      final rows = await database
          .customSelect(
            'SELECT o.id FROM scheduled_occurrences o '
            'JOIN scheduled_plans p ON p.id = o.plan_id '
            'WHERE o.status = ? AND o.actual_occurred_at_ms <= ? '
            'AND p.deleted_at_ms IS NULL AND p.paused = 0 '
            'AND p.template_id IS NOT NULL '
            'ORDER BY o.actual_occurred_at_ms, o.id',
            variables: <Variable<Object>>[
              Variable<String>(ScheduledOccurrenceStatus.pending.code),
              Variable<int>(nowMs),
            ],
          )
          .get();
      return <int>[for (final row in rows) row.read<int>('id')];
    });
  }

  @override
  Future<ScheduledRetryOutcome> retryOccurrence(
    int occurrenceId, {
    required int nowMs,
  }) async {
    final outcome = await writeQueue.run(
      () => _postOccurrence(occurrenceId, nowMs),
    );
    return switch (outcome) {
      _PostOutcome.posted => ScheduledRetryOutcome.posted,
      _PostOutcome.failed => ScheduledRetryOutcome.failed,
      _PostOutcome.deferred => ScheduledRetryOutcome.deferred,
      _PostOutcome.storageFailed => ScheduledRetryOutcome.storageFailed,
    };
  }

  /// Posts one occurrence, recording a reason when it cannot be posted.
  ///
  /// The posting attempt is its own transaction; a failure rolls it back and the
  /// reason is written by a second, independent transaction. If even that write
  /// fails the occurrence simply stays pending and the caller can report the
  /// storage problem and retry later.
  Future<_PostOutcome> _postOccurrence(int id, int nowMs) async {
    try {
      final result = await _tryPost(id, nowMs);
      if (result == _TryPost.posted) {
        return _PostOutcome.posted;
      }
      return _PostOutcome.deferred;
    } on _OccurrenceFailure catch (failure) {
      return _recordFailureAndReport(id, failure.code, failure.message, nowMs);
    } on LedgerFailure catch (failure) {
      return _recordFailureAndReport(
        id,
        ScheduledPostingFailureCode.snapshotInvalid,
        failure.message,
        nowMs,
      );
    } on Object catch (error) {
      return _recordFailureAndReport(
        id,
        ScheduledPostingFailureCode.storageUnavailable,
        '$error',
        nowMs,
      );
    }
  }

  Future<_PostOutcome> _recordFailureAndReport(
    int id,
    ScheduledPostingFailureCode code,
    String message,
    int nowMs,
  ) async {
    try {
      await database.transaction(
        () => _writeFailure(id, code, message, nowMs),
      );
      return _PostOutcome.failed;
    } on Object {
      // The ledger cannot even record the reason: the occurrence stays pending
      // and the caller reports a storage failure.
      return _PostOutcome.storageFailed;
    }
  }

  Future<_TryPost> _tryPost(int id, int nowMs) {
    return database.transaction(() async {
      final row = await _occurrenceRow(id);
      if (row == null || row.status != ScheduledOccurrenceStatus.pending.code) {
        return _TryPost.deferred;
      }
      final planRow = await _planRow(row.planId);
      if (planRow == null ||
          planRow.deletedAtMs != null ||
          planRow.templateId == null) {
        throw const _OccurrenceFailure(
          ScheduledPostingFailureCode.planDeleted,
          '计划已删除，期次不再入账',
        );
      }
      // A paused plan or a disabled global switch keeps the row pending instead
      // of failing it: enabling the switch later still posts it.
      if (planRow.paused || !await _globalEnabled()) {
        return _TryPost.deferred;
      }
      if (row.actualOccurredAtMs > nowMs) {
        return _TryPost.deferred;
      }
      final snapshot = _snapshotOfRow(row);
      await _requireUsableReferences(snapshot);
      final input = TransactionInput(
        kind: snapshot.kind,
        sourceAccountId: snapshot.sourceAccountId,
        destinationAccountId: snapshot.destinationAccountId,
        amountMinor: snapshot.amountMinor,
        destinationAmountMinor: snapshot.destinationAmountMinor,
        categoryId: snapshot.categoryId,
        occurredAt: _occurrenceTimeOfRow(row),
        note: snapshot.note,
        isOpeningBalance: false,
        tagIds: snapshot.tagIds,
        sourceCurrencyReview: CurrencyReview.of(
          _writeStore.currencyFor(snapshot.currencyCode),
        ),
        destinationCurrencyReview: snapshot.destinationCurrencyCode == null
            ? null
            : CurrencyReview.of(
                _writeStore.currencyFor(snapshot.destinationCurrencyCode!),
              ),
      );
      final preparation = await _writeStore.prepareCreate(input, now: nowMs);
      final transactionId = await _writeStore.insertPrepared(preparation);
      await _writeStore.replaceLinks(transactionId, preparation.tagIds);
      await (database.update(database.transactions)
            ..where((table) => table.id.equals(transactionId)))
          .write(
            TransactionsCompanion(
              scheduleOccurrenceId: Value<int>(id),
            ),
          );
      final after = await _writeStore.requireRecord(transactionId);
      await _writeStore.applyWriteEffects(
        changes: <TransactionWriteChange>[
          _writeStore.changeOf(preparation, after: after),
        ],
        revisionAccountIds: preparation.affectedAccountIds,
      );
      await (database.update(database.scheduledOccurrences)
            ..where((table) => table.id.equals(id)))
          .write(
            ScheduledOccurrencesCompanion(
              status: Value<String>(ScheduledOccurrenceStatus.posted.code),
              failureCode: const Value<String?>(null),
              failureField: const Value<String?>(null),
              failureMessage: const Value<String?>(null),
              updatedAtMs: Value<int>(nowMs),
            ),
          );
      return _TryPost.posted;
    });
  }

  /// Rechecks every snapshot reference against the current ledger.
  ///
  /// Amounts and their currencies stay as captured: an account that changed
  /// currency is a located failure, never a silent reinterpretation. The checks
  /// run inside the posting transaction so a reference removed concurrently
  /// cannot be used.
  Future<void> _requireUsableReferences(
    ScheduledOccurrenceSnapshot snapshot,
  ) async {
    final source = await _writeStore.findAccount(snapshot.sourceAccountId);
    if (source == null) {
      throw const _OccurrenceFailure(
        ScheduledPostingFailureCode.sourceAccountMissing,
        '来源账户已删除',
      );
    }
    if (source.effectivelyHidden) {
      throw const _OccurrenceFailure(
        ScheduledPostingFailureCode.sourceAccountHidden,
        '来源账户已隐藏',
      );
    }
    if (source.currency.code != snapshot.currencyCode) {
      throw const _OccurrenceFailure(
        ScheduledPostingFailureCode.sourceAccountCurrencyChanged,
        '来源账户币种已变化',
      );
    }
    if (snapshot.destinationAccountId != null) {
      final destination = await _writeStore.findAccount(
        snapshot.destinationAccountId!,
      );
      if (destination == null) {
        throw const _OccurrenceFailure(
          ScheduledPostingFailureCode.destinationAccountMissing,
          '转入账户已删除',
        );
      }
      if (destination.effectivelyHidden) {
        throw const _OccurrenceFailure(
          ScheduledPostingFailureCode.destinationAccountHidden,
          '转入账户已隐藏',
        );
      }
      if (destination.currency.code != snapshot.destinationCurrencyCode) {
        throw const _OccurrenceFailure(
          ScheduledPostingFailureCode.destinationAccountCurrencyChanged,
          '转入账户币种已变化',
        );
      }
    }
    if (snapshot.categoryId != null) {
      final category = await _writeStore.findCategory(snapshot.categoryId!);
      if (category == null) {
        throw const _OccurrenceFailure(
          ScheduledPostingFailureCode.categoryMissing,
          '分类已删除',
        );
      }
      if (category.effectivelyHidden) {
        throw const _OccurrenceFailure(
          ScheduledPostingFailureCode.categoryHidden,
          '分类已隐藏',
        );
      }
      if (category.kind != snapshot.kind) {
        throw const _OccurrenceFailure(
          ScheduledPostingFailureCode.categoryKindChanged,
          '分类类型与计划不一致',
        );
      }
    }
    if (snapshot.tagIds.length > kMaxTransactionTags) {
      throw const _OccurrenceFailure(
        ScheduledPostingFailureCode.tagCountExceeded,
        '标签数量超出上限',
      );
    }
    final tags = await _tagStates(snapshot.tagIds);
    if (tags.length != snapshot.tagIds.length) {
      throw const _OccurrenceFailure(
        ScheduledPostingFailureCode.tagMissing,
        '标签已删除',
      );
    }
    if (tags.values.any((hidden) => hidden)) {
      throw const _OccurrenceFailure(
        ScheduledPostingFailureCode.tagHidden,
        '标签已隐藏',
      );
    }
  }

  Future<Map<int, bool>> _tagStates(Set<int> tagIds) async {
    if (tagIds.isEmpty) {
      return const <int, bool>{};
    }
    final placeholders = TemplateViewReader.placeholders(tagIds.length);
    final rows = await database
        .customSelect(
          'SELECT id, hidden FROM tags WHERE id IN ($placeholders)',
          variables: <Variable<Object>>[
            for (final id in tagIds) Variable<int>(id),
          ],
        )
        .get();
    return <int, bool>{
      for (final row in rows)
        row.read<int>('id'): row.read<int>('hidden') == 1,
    };
  }

  Future<void> _writeFailure(
    int id,
    ScheduledPostingFailureCode code,
    String message,
    int nowMs,
  ) async {
    await (database.update(database.scheduledOccurrences)
          ..where((table) => table.id.equals(id)))
        .write(
          ScheduledOccurrencesCompanion(
            failureCode: Value<String>(code.code),
            failureField: Value<String>(code.field.code),
            failureMessage: Value<String>(message),
            updatedAtMs: Value<int>(nowMs),
          ),
        );
  }

  @override
  Future<List<ScheduledOccurrence>> loadPendingOccurrences({int? planId}) {
    return database.transaction(() async {
      final query = database.select(database.scheduledOccurrences)
        ..where(
          (table) =>
              table.status.equals(ScheduledOccurrenceStatus.pending.code),
        )
        ..orderBy(<OrderClauseGenerator<$ScheduledOccurrencesTable>>[
          (table) => OrderingTerm(expression: table.actualOccurredAtMs),
          (table) => OrderingTerm(expression: table.id),
        ]);
      if (planId != null) {
        query.where((table) => table.planId.equals(planId));
      }
      final rows = await query.get();
      if (rows.isEmpty) {
        return const <ScheduledOccurrence>[];
      }
      final transactions = await _transactionsForOccurrences(
        <int>[for (final row in rows) row.id],
      );
      return <ScheduledOccurrence>[
        for (final row in rows)
          _occurrenceFromRow(row, transactions[row.id]),
      ];
    });
  }

  @override
  Future<ScheduledTransactionSource?> loadTransactionSource(
    int transactionId,
  ) {
    return database.transaction(() async {
      final rows = await database
          .customSelect(
            'SELECT o.id, o.plan_id, o.plan_name, o.scheduled_local_date, o.status '
            'FROM transactions t '
            'JOIN scheduled_occurrences o ON o.id = t.schedule_occurrence_id '
            'WHERE t.id = ?',
            variables: <Variable<Object>>[Variable<int>(transactionId)],
          )
          .get();
      if (rows.isEmpty) {
        return null;
      }
      final row = rows.single;
      return ScheduledTransactionSource(
        occurrenceId: row.read<int>('id'),
        planId: row.read<int>('plan_id'),
        planName: row.read<String>('plan_name'),
        nominalDate: parseLocalDate(row.read<String>('scheduled_local_date')),
        status:
            ScheduledOccurrenceStatus.fromCode(row.read<String>('status')) ??
            ScheduledOccurrenceStatus.posted,
      );
    });
  }

  @override
  Future<int?> nextDueAtMs({required int afterMs}) {
    return database.transaction(() async {
      final planRows = await (database.select(database.scheduledPlans)..where(
            (table) =>
                table.deletedAtMs.isNull() & table.templateId.isNotNull(),
          ))
          .get();
      final ruleValues = await _ruleValuesByPlan();
      int? earliest;
      for (final row in planRows) {
        final rule = _ruleFor(row, ruleValues[row.id] ?? const <int>[]);
        if (rule == null) {
          continue;
        }
        final definition = _definitionOf(row, rule);
        var cursor = _localDateOfInstant(definition.timezoneId, afterMs);
        // A few attempts are enough to step over a date that is already due.
        for (var attempt = 0; attempt < 4; attempt++) {
          final date = ScheduledDateCalculator.nominalDateOnOrAfter(
            definition: definition,
            from: cursor,
          );
          if (date == null) {
            break;
          }
          final moment = timeService.resolveScheduledMoment(
            nominalDate: date,
            minuteOfDay: definition.minuteOfDay,
            timezoneId: definition.timezoneId,
          );
          if (moment.occurredAtMs > afterMs) {
            if (earliest == null || moment.occurredAtMs < earliest) {
              earliest = moment.occurredAtMs;
            }
            break;
          }
          cursor = DateTime.utc(date.year, date.month, date.day + 1);
        }
      }
      return earliest;
    });
  }

  @override
  Future<void> correctOccurrence(ScheduledOccurrenceCorrection correction) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final row = await _occurrenceRow(correction.occurrenceId);
        if (row == null) {
          throw LedgerFailure.notFound('期次不存在');
        }
        if (row.status != ScheduledOccurrenceStatus.pending.code) {
          throw LedgerFailure.validation(
            '该期次已处理，无法修正',
            fieldErrors: <String, String>{'occurrence': '期次状态已变化'},
          );
        }
        final snapshot = _snapshotOfRow(row);
        final errors = await _correctionErrors(
          snapshot: snapshot,
          correction: correction,
        );
        if (errors.isNotEmpty) {
          throw LedgerFailure.validation('请检查修正内容', fieldErrors: errors);
        }
        final isTransfer = snapshot.kind == TransactionKind.transfer;
        await (database.update(database.scheduledOccurrences)
              ..where((table) => table.id.equals(correction.occurrenceId)))
            .write(
              ScheduledOccurrencesCompanion(
                sourceAccountId: Value<int>(correction.sourceAccountId),
                destinationAccountId: Value<int?>(
                  isTransfer ? correction.destinationAccountId : null,
                ),
                categoryId: Value<int?>(correction.categoryId),
                tagIdsJson: Value<String>(
                  jsonEncode(correction.tagIds.toList()..sort()),
                ),
                failureCode: const Value<String?>(null),
                failureField: const Value<String?>(null),
                failureMessage: const Value<String?>(null),
                updatedAtMs: Value<int>(now),
              ),
            );
      });
    });
  }

  /// Field errors of one correction; amounts and currencies never change.
  Future<Map<String, String>> _correctionErrors({
    required ScheduledOccurrenceSnapshot snapshot,
    required ScheduledOccurrenceCorrection correction,
  }) async {
    final errors = <String, String>{};
    final source = await _writeStore.findAccount(correction.sourceAccountId);
    if (source == null) {
      errors['sourceAccountId'] = '来源账户不存在';
    } else {
      if (source.effectivelyHidden) {
        errors['sourceAccountId'] = '该账户已隐藏，不能用于新记账';
      }
      if (source.currency.code != snapshot.currencyCode) {
        errors['sourceAccountId'] = '需选择 ${snapshot.currencyCode} 账户，保持原金额币种';
      }
    }
    if (snapshot.kind == TransactionKind.transfer) {
      final destinationId = correction.destinationAccountId;
      final destination = destinationId == null
          ? null
          : await _writeStore.findAccount(destinationId);
      if (destinationId == null) {
        errors['destinationAccountId'] = '请选择转入账户';
      } else if (destination == null) {
        errors['destinationAccountId'] = '转入账户不存在';
      } else {
        if (destination.effectivelyHidden) {
          errors['destinationAccountId'] = '该账户已隐藏，不能用于新记账';
        }
        if (destination.id == correction.sourceAccountId) {
          errors['destinationAccountId'] = '转出与转入账户不能相同';
        }
        if (destination.currency.code != snapshot.destinationCurrencyCode) {
          errors['destinationAccountId'] = '需选择原转入币种账户，保持原金额币种';
        }
      }
    }
    final categoryId = correction.categoryId;
    if (categoryId == null) {
      errors['categoryId'] = '请选择分类';
    } else {
      final category = await _writeStore.findCategory(categoryId);
      if (category == null) {
        errors['categoryId'] = '分类不存在';
      } else {
        if (category.effectivelyHidden) {
          errors['categoryId'] = '该分类已隐藏，不能用于新记账';
        }
        if (category.kind != snapshot.kind) {
          errors['categoryId'] = '分类类型与计划不一致';
        }
      }
    }
    if (correction.tagIds.length > kMaxTransactionTags) {
      errors['tagIds'] = '最多选择 $kMaxTransactionTags 个标签';
    }
    final tags = await _tagStates(correction.tagIds);
    if (tags.length != correction.tagIds.length) {
      errors['tagIds'] = '所选标签已不存在，请重新选择';
    } else if (tags.values.any((hidden) => hidden)) {
      errors['tagIds'] = '所选标签已隐藏，请重新选择';
    }
    return errors;
  }

  // ---------------------------------------------------------------------------
  // Calendar
  // ---------------------------------------------------------------------------

  @override
  Future<ScheduledCalendarMonth> loadMonth({
    required DateTime month,
    required int nowMs,
    int? planId,
  }) {
    return database.transaction(() async {
      final firstDay = DateTime.utc(month.year, month.month, 1);
      final lastDay = DateTime.utc(month.year, month.month + 1, 0);
      final firstKey = formatLocalDate(firstDay);
      final lastKey = formatLocalDate(lastDay);

      // Persisted occurrences are read for every plan, including soft deleted
      // ones: posted, skipped and cancelled history stays visible while their
      // future rule dates stop being predicted.
      final occurrenceQuery = database.select(database.scheduledOccurrences)
        ..where(
          (table) =>
              table.scheduledLocalDate.isBiggerOrEqualValue(firstKey) &
              table.scheduledLocalDate.isSmallerOrEqualValue(lastKey),
        );
      if (planId != null) {
        occurrenceQuery.where((table) => table.planId.equals(planId));
      }
      final occurrenceRows = await occurrenceQuery.get();

      final planRows = await (database.select(database.scheduledPlans)..where(
            (table) {
              final live =
                  table.deletedAtMs.isNull() & table.templateId.isNotNull();
              return planId == null ? live : live & table.id.equals(planId);
            },
          ))
          .get();
      final views = await _viewsOf(planRows);

      final postedTransactionIds = await _transactionsForOccurrences(
        <int>[
          for (final row in occurrenceRows)
            if (row.status == ScheduledOccurrenceStatus.posted.code) row.id,
        ],
      );
      final entries = <int, List<ScheduledCalendarEntry>>{};
      void addEntry(DateTime nominalDate, ScheduledCalendarEntry entry) {
        entries
            .putIfAbsent(nominalDate.day, () => <ScheduledCalendarEntry>[])
            .add(entry);
      }

      final persistedKeys = <int, Set<String>>{};
      for (final row in occurrenceRows) {
        persistedKeys
            .putIfAbsent(row.planId, () => <String>{})
            .add(row.scheduledLocalDate);
        final moment = _occurrenceTimeOfRow(row);
        addEntry(
          parseLocalDate(row.scheduledLocalDate),
          ScheduledCalendarEntry(
            planId: row.planId,
            planName: row.planName,
            nominalDate: parseLocalDate(row.scheduledLocalDate),
            timezoneId: row.timezoneId,
            localTimeLabel: moment.localTimeLabel,
            occurredAtMs: row.actualOccurredAtMs,
            actualLocalDate: row.actualLocalDate,
            kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
            sourceAccountId: row.sourceAccountId,
            destinationAccountId: row.destinationAccountId,
            amountMinor: row.amountMinor,
            currencyCode: row.currencyCode,
            destinationAmountMinor: row.destinationAmountMinor,
            destinationCurrencyCode: row.destinationCurrencyCode,
            status:
                ScheduledOccurrenceStatus.fromCode(row.status) ??
                ScheduledOccurrenceStatus.pending,
            persistedOccurrenceId: row.id,
            transactionId: postedTransactionIds[row.id],
            failureCode: ScheduledPostingFailureCode.fromCode(row.failureCode),
          ),
        );
      }

      // Account currencies of the predicted plans, read once for display.
      final predictedAccountIds = <int>{
        for (final view in views) view.templateFields.sourceAccountId,
        for (final view in views)
          if (view.templateFields.destinationAccountId != null)
            view.templateFields.destinationAccountId!,
      };
      final predictedAccounts = await _writeStore.accountsByIds(
        predictedAccountIds,
      );
      // Future dates come from the same enumerator the scan uses; a persisted
      // occurrence always wins over its prediction, and only live plans predict.
      for (final view in views) {
        final definition = view.plan.definition;
        final ruleDates = ScheduledDateCalculator.nominalDates(
          definition: definition,
          from: firstDay,
          to: lastDay,
        );
        for (final date in ruleDates) {
          final key = formatLocalDate(date);
          if (persistedKeys[view.plan.id]?.contains(key) ?? false) {
            continue;
          }
          final moment = timeService.resolveScheduledMoment(
            nominalDate: date,
            minuteOfDay: definition.minuteOfDay,
            timezoneId: definition.timezoneId,
          );
          if (moment.occurredAtMs <= nowMs) {
            // A due date is persisted by the scan; it is never shown as a guess.
            continue;
          }
          addEntry(
            date,
            ScheduledCalendarEntry(
              planId: view.plan.id,
              planName: view.name,
              nominalDate: date,
              timezoneId: definition.timezoneId,
              localTimeLabel: ScheduledTransactionRules.timeLabel(
                definition.minuteOfDay,
              ),
              occurredAtMs: moment.occurredAtMs,
              actualLocalDate: moment.actualLocalDate,
              kind: view.templateFields.kind,
              sourceAccountId: view.templateFields.sourceAccountId,
              destinationAccountId: view.templateFields.destinationAccountId,
              amountMinor: view.templateFields.amountMinor,
              currencyCode: predictedAccounts[view.templateFields.sourceAccountId]
                      ?.currency.code ??
                  '',
              destinationAmountMinor:
                  view.templateFields.destinationAmountMinor,
              destinationCurrencyCode:
                  view.templateFields.destinationAccountId == null
                  ? null
                  : predictedAccounts[view
                            .templateFields
                            .destinationAccountId!]
                        ?.currency
                        .code,
              status: null,
              persistedOccurrenceId: null,
              transactionId: null,
              failureCode: null,
            ),
          );
        }
      }
      for (final list in entries.values) {
        list.sort((a, b) => a.occurredAtMs.compareTo(b.occurredAtMs));
      }
      return ScheduledCalendarMonth(month: firstDay, entriesByDay: entries);
    });
  }

  // ---------------------------------------------------------------------------
  // Validation of one plan save
  // ---------------------------------------------------------------------------

  Future<_ValidatedPlan> _validate(
    ScheduledPlanInput input, {
    required ReferenceRetention saved,
    required Set<int> savedTagIds,
  }) async {
    final kind = input.template.kind;
    if (kind == TransactionKind.adjustment) {
      throw LedgerFailure.validation(
        '计划仅支持收入、支出或转账',
        fieldErrors: <String, String>{'kind': '计划仅支持收入、支出或转账'},
      );
    }
    if (kind != TransactionKind.transfer &&
        (input.template.destinationAccountId != null ||
            input.template.destinationAmountMinor != null)) {
      throw LedgerFailure.validation(
        '只有转账计划可以选择转入账户',
        fieldErrors: <String, String>{'destinationAccountId': '只有转账需要转入账户'},
      );
    }
    final references = await _writeStore.loadReferences(
      sourceAccountId: input.template.sourceAccountId,
      destinationAccountId: input.template.destinationAccountId,
      categoryId: input.template.categoryId,
    );
    final errors = TemplateRules.validate(
      name: input.template.name,
      kind: kind,
      amountMinor: input.template.amountMinor,
      destinationAmountMinor: input.template.destinationAmountMinor,
      requestedDestinationAccountId: input.template.destinationAccountId,
      source: references.source,
      destination: references.destination,
      category: references.category,
      categoryParent: references.categoryParent,
      saved: saved,
    );
    final sourceReview = TemplateRules.currencyReviewError(
      reviewed: input.template.sourceCurrency,
      current: references.source.currency,
    );
    if (sourceReview != null) {
      errors['amount'] = sourceReview;
    }
    if (references.destination != null &&
        input.template.destinationCurrency != null) {
      final destinationReview = TemplateRules.currencyReviewError(
        reviewed: input.template.destinationCurrency,
        current: references.destination!.currency,
        field: 'destinationAmount',
      );
      if (destinationReview != null) {
        errors['destinationAmount'] = destinationReview;
      }
    }
    final normalizedZone = timeService.tryNormalizeZoneId(input.timezoneId);
    errors.addAll(
      ScheduledTransactionRules.validateDefinition(
        frequency: input.frequency,
        timezoneId: input.timezoneId,
        normalizedTimezoneId: normalizedZone,
        startDate: input.startDate,
        endDate: input.endDate,
        minuteOfDay: input.minuteOfDay,
        weekdays: input.weekdays,
        monthDays: input.monthDays,
        yearlyDate: input.yearlyDate,
        intervalDays: input.intervalDays,
      ),
    );
    if (errors.isNotEmpty) {
      throw LedgerFailure.validation('请检查计划', fieldErrors: errors);
    }
    await _tagValidator.validateSelection(
      tagIds: input.template.tagIds,
      savedTagIds: savedTagIds,
    );
    final frequency = input.frequency!;
    final rule = ScheduledTransactionRules.ruleFor(
      frequency: frequency,
      weekdays: input.weekdays,
      monthDays: input.monthDays,
      yearlyDate: input.yearlyDate,
      intervalDays: input.intervalDays,
    );
    final start = input.startDate!;
    final end = input.endDate;
    return (
      timezoneId: normalizedZone!,
      startDate: DateTime.utc(start.year, start.month, start.day),
      endDate: end == null ? null : DateTime.utc(end.year, end.month, end.day),
      minuteOfDay: input.minuteOfDay!,
      rule: rule,
      tagIds: input.template.tagIds,
      source: references.source,
      destination: references.destination,
      category: references.category,
    );
  }

  TransactionTemplatesCompanion _templateCompanion(
    ScheduledPlanInput input, {
    required _ValidatedPlan validated,
    required int sortOrder,
    required bool hidden,
  }) {
    final isTransfer = input.template.kind == TransactionKind.transfer;
    return TransactionTemplatesCompanion.insert(
      name: input.template.name.trim(),
      kind: input.template.kind.code,
      sourceAccountId: validated.source.id,
      amountMinor: input.template.amountMinor,
      destinationAccountId: Value<int?>(
        isTransfer ? input.template.destinationAccountId : null,
      ),
      destinationAmountMinor: Value<int?>(
        isTransfer ? input.template.destinationAmountMinor : null,
      ),
      categoryId: validated.category!.id,
      note: Value<String>(input.template.note),
      hidden: Value<bool>(hidden),
      sortOrder: sortOrder,
    );
  }

  // ---------------------------------------------------------------------------
  // Row mapping and small reads
  // ---------------------------------------------------------------------------

  ScheduledPlan _planFromRow(ScheduledPlanRow row, ScheduledRule? rule) {
    return ScheduledPlan(
      id: row.id,
      templateId: row.templateId,
      definition: ScheduledPlanDefinition(
        timezoneId: row.timezoneId,
        startDate: parseLocalDate(row.startDate),
        endDate: row.endDate == null ? null : parseLocalDate(row.endDate!),
        minuteOfDay: row.localMinuteOfDay,
        rule:
            rule ??
            const ScheduledRule(frequency: ScheduledFrequency.daily),
      ),
      paused: row.paused,
      nextScanFromMs: row.nextScanFromMs,
      deletedAtMs: row.deletedAtMs,
      createdAtMs: row.createdAtMs,
      updatedAtMs: row.updatedAtMs,
    );
  }

  ScheduledPlanDefinition _definitionOf(
    ScheduledPlanRow row,
    ScheduledRule rule,
  ) {
    return ScheduledPlanDefinition(
      timezoneId: row.timezoneId,
      startDate: parseLocalDate(row.startDate),
      endDate: row.endDate == null ? null : parseLocalDate(row.endDate!),
      minuteOfDay: row.localMinuteOfDay,
      rule: rule,
    );
  }

  ScheduledRule? _ruleFor(ScheduledPlanRow row, List<int> storedValues) {
    return ScheduledTransactionRules.ruleFromStoredValues(
      frequencyCode: row.frequency,
      storedValues: storedValues,
      intervalDays: row.intervalDays,
    );
  }

  ScheduledOccurrenceSnapshot _snapshotOfRow(ScheduledOccurrenceRow row) {
    return ScheduledOccurrenceSnapshot(
      planName: row.planName,
      kind: TransactionKind.fromCode(row.kind) ?? TransactionKind.expense,
      sourceAccountId: row.sourceAccountId,
      amountMinor: row.amountMinor,
      currencyCode: row.currencyCode,
      destinationAccountId: row.destinationAccountId,
      destinationAmountMinor: row.destinationAmountMinor,
      destinationCurrencyCode: row.destinationCurrencyCode,
      categoryId: row.categoryId,
      tagIds: _tagIdsOfRow(row),
      note: row.note,
    );
  }

  Set<int> _tagIdsOfRow(ScheduledOccurrenceRow row) {
    try {
      final decoded = jsonDecode(row.tagIdsJson);
      if (decoded is List) {
        return <int>{
          for (final value in decoded)
            if (value is int) value,
        };
      }
    } on FormatException {
      // A damaged payload never invents tags: posting then reports a failure on
      // the field instead of silently dropping or adding a reference.
    }
    return const <int>{};
  }

  LedgerTime _occurrenceTimeOfRow(ScheduledOccurrenceRow row) {
    return LedgerTime(
      occurredAtMs: row.actualOccurredAtMs,
      timezoneId: row.timezoneId,
      utcOffsetMinutes: row.utcOffsetMinutes,
      localWall: parseLocalDate(row.actualLocalDate),
    );
  }

  ScheduledOccurrence _occurrenceFromRow(
    ScheduledOccurrenceRow row,
    int? transactionId,
  ) {
    return ScheduledOccurrence(
      id: row.id,
      planId: row.planId,
      nominalDate: parseLocalDate(row.scheduledLocalDate),
      timezoneId: row.timezoneId,
      occurredAtMs: row.actualOccurredAtMs,
      actualLocalDate: row.actualLocalDate,
      utcOffsetMinutes: row.utcOffsetMinutes,
      status:
          ScheduledOccurrenceStatus.fromCode(row.status) ??
          ScheduledOccurrenceStatus.pending,
      skipReason: ScheduledSkipReason.fromCode(row.skipReason),
      transactionId: transactionId,
      snapshot: _snapshotOfRow(row),
      failureCode: ScheduledPostingFailureCode.fromCode(row.failureCode),
      failureField: ScheduledFailureField.fromCode(row.failureField),
      failureMessage: row.failureMessage,
      createdAtMs: row.createdAtMs,
      updatedAtMs: row.updatedAtMs,
    );
  }

  /// Still existing transaction id of each posted occurrence.
  Future<Map<int, int>> _transactionsForOccurrences(List<int> ids) async {
    if (ids.isEmpty) {
      return const <int, int>{};
    }
    final placeholders = TemplateViewReader.placeholders(ids.length);
    final rows = await database
        .customSelect(
          'SELECT id, schedule_occurrence_id FROM transactions '
          'WHERE schedule_occurrence_id IN ($placeholders)',
          variables: <Variable<Object>>[
            for (final id in ids) Variable<int>(id),
          ],
        )
        .get();
    return <int, int>{
      for (final row in rows)
        row.read<int>('schedule_occurrence_id'): row.read<int>('id'),
    };
  }

  int _scanCursorFor(ScheduledPlanRow planRow, int nowMs) {
    // The cursor only moves forward: a clock rollback keeps the saved position.
    return planRow.nextScanFromMs > nowMs ? planRow.nextScanFromMs : nowMs;
  }

  Future<bool> _globalEnabled() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    return row?.autoPostScheduledTransactions ?? true;
  }

  Future<ScheduledPlanRow?> _planRow(int id) {
    return (database.select(
      database.scheduledPlans,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<ScheduledPlanRow> _requireLivePlanRow(int id) async {
    final row = await _planRow(id);
    if (row == null || row.deletedAtMs != null) {
      throw LedgerFailure.notFound('计划不存在');
    }
    return row;
  }

  Future<ScheduledOccurrenceRow?> _occurrenceRow(int id) {
    return (database.select(
      database.scheduledOccurrences,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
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

  Future<void> _replaceRuleValues(int planId, ScheduledRule rule) async {
    await (database.delete(database.scheduledPlanRuleValues)
          ..where((table) => table.planId.equals(planId)))
        .go();
    final kind = _ruleValueKind(rule.frequency);
    if (kind == null) {
      return;
    }
    for (final value in rule.storedValues) {
      await database
          .into(database.scheduledPlanRuleValues)
          .insert(
            ScheduledPlanRuleValuesCompanion.insert(
              planId: planId,
              kind: kind,
              value: value,
            ),
          );
    }
  }

  /// Stored rule kind of one frequency, null when the rule keeps no values.
  static String? _ruleValueKind(ScheduledFrequency frequency) {
    return switch (frequency) {
      ScheduledFrequency.weekly => 'weekday',
      ScheduledFrequency.monthly => 'month_day',
      ScheduledFrequency.yearly => 'yearly_date',
      ScheduledFrequency.daily || ScheduledFrequency.everyNDays => null,
    };
  }

  Future<List<int>> _storedValuesOf(int planId) async {
    final rows = await database
        .customSelect(
          'SELECT value FROM scheduled_plan_rule_values WHERE plan_id = ?',
          variables: <Variable<int>>[Variable<int>(planId)],
        )
        .get();
    return <int>[for (final row in rows) row.read<int>('value')];
  }

  Future<Map<int, List<int>>> _ruleValuesByPlan() async {
    final rows = await database.select(database.scheduledPlanRuleValues).get();
    final result = <int, List<int>>{};
    for (final row in rows) {
      result.putIfAbsent(row.planId, () => <int>[]).add(row.value);
    }
    return result;
  }
}
