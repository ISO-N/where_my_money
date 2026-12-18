import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/logical_transaction.dart';
import '../entities/template.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import '../value_objects/schedule_rule.dart';
import '../value_objects/transaction_commands.dart';
import 'ledger_result.dart';
import 'transaction_service.dart';

final class ScheduleScanReport {
  const ScheduleScanReport({
    this.templatesScanned = 0,
    this.occurrencesCreated = 0,
    this.pendingCreated = 0,
    this.skippedCreated = 0,
    this.applied = 0,
    this.failed = 0,
    this.noOp = 0,
    this.hasMore = false,
    this.templateErrors = const {},
  });

  final int templatesScanned;
  final int occurrencesCreated;
  final int pendingCreated;
  final int skippedCreated;
  final int applied;
  final int failed;
  final int noOp;
  final bool hasMore;
  final Map<String, String> templateErrors;
}

final class OccurrenceActionResult {
  const OccurrenceActionResult({
    required this.occurrenceId,
    required this.status,
    required this.createdTransaction,
    this.transactionId,
  });

  final String occurrenceId;
  final OccurrenceStatus status;
  final bool createdTransaction;
  final String? transactionId;
}

final class _EnumerationResult {
  const _EnumerationResult({
    required this.nowMs,
    required this.templatesScanned,
    required this.created,
    required this.pending,
    required this.skipped,
    required this.hasMore,
    required this.templateErrors,
  });

  final int nowMs;
  final int templatesScanned;
  final int created;
  final int pending;
  final int skipped;
  final bool hasMore;
  final Map<String, String> templateErrors;
}

final class _PostingOutcome {
  const _PostingOutcome({
    required this.status,
    required this.createdTransaction,
    required this.countNoOp,
    this.transactionId,
  });

  final OccurrenceStatus status;
  final bool createdTransaction;
  final bool countNoOp;
  final String? transactionId;
}

final class ScheduleService {
  ScheduleService(this.unitOfWork, {required this.ids});

  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;
  Future<Result<ScheduleScanReport, LedgerFailure>>? _scanInFlight;

  static const int _maxEnumerationDaysPerScan = 10000;
  static const int _forecastHorizonDays = 366 * 20;

  /// Enumerates due local dates, commits pending occurrences, then posts each
  /// due occurrence in an independent transaction.
  Future<Result<ScheduleScanReport, LedgerFailure>> scanDue() {
    final active = _scanInFlight;
    if (active != null) return active;
    late final Future<Result<ScheduleScanReport, LedgerFailure>> tracked;
    tracked = ledgerResult(_performScan).whenComplete(() {
      if (identical(_scanInFlight, tracked)) _scanInFlight = null;
    });
    _scanInFlight = tracked;
    return tracked;
  }

  Future<ScheduleScanReport> _performScan() async {
    final enumerated = await unitOfWork.run(_enumerateDue);
    final due = await unitOfWork.run(
      (tx) => tx.dueOccurrences(enumerated.nowMs),
    );
    var applied = 0;
    var failed = 0;
    var noOp = 0;
    for (final occurrence in due) {
      final outcome = await _attemptOccurrence(occurrence.id, manual: false);
      if (outcome.createdTransaction) {
        applied++;
      } else if (outcome.status == OccurrenceStatus.failed) {
        failed++;
      } else if (outcome.countNoOp) {
        noOp++;
      }
    }
    return ScheduleScanReport(
      templatesScanned: enumerated.templatesScanned,
      occurrencesCreated: enumerated.created,
      pendingCreated: enumerated.pending,
      skippedCreated: enumerated.skipped,
      applied: applied,
      failed: failed,
      noOp: noOp,
      hasMore: enumerated.hasMore,
      templateErrors: enumerated.templateErrors,
    );
  }

  Future<_EnumerationResult> _enumerateDue(LedgerTx tx) async {
    final nowMs = tx.prepareMutation([]).timeMs;
    final templates = (await tx.templates())
        .where(
          (row) =>
              row.details.templateKind == TemplateKind.scheduled &&
              row.details.scheduleEnabled &&
              row.details.scheduleRule != null &&
              row.details.scheduleTimezone != null,
        )
        .toList();
    final plans = <_EnumerationPlan>[];
    final templateErrors = <String, String>{};
    var hasMore = false;
    for (final template in templates) {
      final rule = template.details.scheduleRule;
      final timezone = template.details.scheduleTimezone;
      if (rule == null || timezone == null) {
        templateErrors[template.id] = 'missing_schedule_rule';
        continue;
      }
      final calendar = LedgerCalendar(timezone);
      final target = calendar.localDateAt(nowMs);
      final scanned = template.details.scannedThroughLocalDate;
      if (scanned != null && scanned.compareTo(target) >= 0) continue;
      var first = scanned == null ? rule.startDate : scanned.next;
      if (first.compareTo(rule.startDate) < 0) first = rule.startDate;
      var last = target;
      if (rule.endDate != null && last.compareTo(rule.endDate!) > 0) {
        last = rule.endDate!;
      }
      var watermark = target;
      if (first.compareTo(last) <= 0) {
        final cappedLast = first.addDays(_maxEnumerationDaysPerScan - 1);
        if (last.compareTo(cappedLast) > 0) {
          last = cappedLast;
          watermark = last;
          hasMore = true;
        }
      }
      plans.add(
        _EnumerationPlan(
          template: template,
          rule: rule,
          timezone: timezone,
          first: first,
          last: last,
          watermark: watermark,
          previousScanned: scanned,
        ),
      );
    }

    final stamp = plans.isEmpty
        ? null
        : tx.prepareMutation(plans.map((plan) => plan.template.metadata));
    var created = 0;
    var pending = 0;
    var skipped = 0;
    for (final plan in plans) {
      if (plan.first.compareTo(plan.last) <= 0) {
        final dates = plan.rule.datesInRange(plan.first, plan.last);
        for (final date in dates) {
          final existing = await tx.occurrenceByKey(
            plan.template.id,
            date,
            'main',
          );
          if (existing != null) continue;
          final resolution = plan.rule.resolve(date, plan.timezone);
          final status = resolution.skipped
              ? OccurrenceStatus.skipped
              : OccurrenceStatus.pending;
          await tx.insertOccurrence(
            ids.generate().value,
            OccurrenceDetails(
              templateId: plan.template.id,
              scheduledLocalDate: date,
              scheduledAt: resolution.scheduledAtMs,
              timezoneName: plan.timezone,
              ruleVersion: plan.template.details.ruleVersion,
              status: status,
              lastErrorCode: resolution.reasonCode,
            ),
            stamp!,
          );
          created++;
          if (status == OccurrenceStatus.skipped) {
            skipped++;
          } else {
            pending++;
          }
        }
      }
      if (plan.previousScanned == null ||
          plan.watermark.compareTo(plan.previousScanned!) != 0) {
        await tx.updateTemplate(
          plan.template,
          plan.template.details.copyWith(
            scannedThroughLocalDate: plan.watermark,
          ),
          Revision(plan.template.metadata.revision),
          stamp!,
        );
      }
    }
    return _EnumerationResult(
      nowMs: nowMs,
      templatesScanned: templates.length,
      created: created,
      pending: pending,
      skipped: skipped,
      hasMore: hasMore,
      templateErrors: templateErrors,
    );
  }

  Future<Result<OccurrenceActionResult, LedgerFailure>> retryOccurrence(
    String occurrenceId,
  ) => ledgerResult(() async {
    final outcome = await _attemptOccurrence(occurrenceId, manual: true);
    return OccurrenceActionResult(
      occurrenceId: occurrenceId,
      status: outcome.status,
      createdTransaction: outcome.createdTransaction,
      transactionId: outcome.transactionId,
    );
  });

  Future<Result<void, LedgerFailure>> skipOccurrence(
    String occurrenceId,
    Revision expected,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      UuidV7.parse(occurrenceId);
      final occurrence = await tx.occurrence(occurrenceId);
      if (occurrence == null || occurrence.metadata.isDeleted) {
        throw const ReferenceNotFound(
          'Occurrence is missing.',
          field: 'occurrence',
        );
      }
      requireRevision(occurrence.metadata, expected);
      if (occurrence.details.status == OccurrenceStatus.applied ||
          occurrence.details.status == OccurrenceStatus.cancelled) {
        throw const ValidationFailure(
          'Applied or cancelled occurrences cannot be skipped.',
          field: 'occurrence',
        );
      }
      final transaction = await tx.transactionByOccurrence(occurrenceId);
      if (transaction != null && !transaction.metadata.isDeleted) {
        throw const ValidationFailure(
          'An occurrence with a live generated transaction cannot be skipped.',
          field: 'occurrence',
        );
      }
      final stamp = tx.prepareMutation([occurrence.metadata]);
      await tx.updateOccurrenceStatus(
        occurrence,
        OccurrenceStatus.skipped,
        attemptCount: occurrence.details.attemptCount,
        lastErrorCode: 'manual_skip',
        expected: expected,
        stamp: stamp,
      );
    }),
  );

  Future<List<ScheduledForecastEntry>> upcomingForecast({int limit = 60}) =>
      unitOfWork.run((tx) async {
        final nowMs = tx.prepareMutation([]).timeMs;
        final templates = (await tx.templates())
            .where(
              (row) =>
                  row.details.templateKind == TemplateKind.scheduled &&
                  row.details.scheduleEnabled &&
                  row.details.scheduleRule != null &&
                  row.details.scheduleTimezone != null,
            )
            .toList();
        final entries = <ScheduledForecastEntry>[];
        for (final template in templates) {
          final rule = template.details.scheduleRule!;
          final timezone = template.details.scheduleTimezone!;
          final calendar = LedgerCalendar(timezone);
          final today = calendar.localDateAt(nowMs);
          final horizon = today.addDays(_forecastHorizonDays);
          final end =
              rule.endDate != null && rule.endDate!.compareTo(horizon) < 0
              ? rule.endDate!
              : horizon;
          final dates = rule.datesInRange(today, end).take(limit);
          for (final date in dates) {
            final resolved = rule.resolve(date, timezone);
            entries.add(
              ScheduledForecastEntry(
                template: template,
                localDate: date,
                scheduledAt: resolved.scheduledAtMs,
                skipped: resolved.skipped,
                reasonCode: resolved.reasonCode,
              ),
            );
          }
        }
        entries.sort((left, right) {
          final time = left.scheduledAt.compareTo(right.scheduledAt);
          if (time != 0) return time;
          final template = left.template.id.compareTo(right.template.id);
          return template != 0
              ? template
              : left.localDate.compareTo(right.localDate);
        });
        return entries.take(limit).toList();
      });

  Future<_PostingOutcome> _attemptOccurrence(
    String occurrenceId, {
    required bool manual,
  }) async {
    try {
      return await unitOfWork.run(
        (tx) => _postInTransaction(tx, occurrenceId, manual: manual),
      );
    } on AppFailure catch (error) {
      await _markFailed(occurrenceId, error.code);
      if (manual) rethrow;
      return const _PostingOutcome(
        status: OccurrenceStatus.failed,
        createdTransaction: false,
        countNoOp: false,
      );
    } on Object catch (error) {
      const code = 'storage_failure';
      await _markFailed(occurrenceId, code);
      if (manual) {
        throw StorageFailure(
          'Scheduled occurrence posting failed.',
          cause: error,
        );
      }
      return const _PostingOutcome(
        status: OccurrenceStatus.failed,
        createdTransaction: false,
        countNoOp: false,
      );
    }
  }

  Future<_PostingOutcome> _postInTransaction(
    LedgerTx tx,
    String occurrenceId, {
    required bool manual,
  }) async {
    UuidV7.parse(occurrenceId);
    final occurrence = await tx.occurrence(occurrenceId);
    if (occurrence == null || occurrence.metadata.isDeleted) {
      throw const ReferenceNotFound(
        'Occurrence is missing.',
        field: 'occurrence',
      );
    }
    if (manual) {
      if (occurrence.details.status == OccurrenceStatus.applied) {
        return const _PostingOutcome(
          status: OccurrenceStatus.applied,
          createdTransaction: false,
          countNoOp: true,
        );
      }
      if (occurrence.details.status != OccurrenceStatus.failed) {
        throw const ValidationFailure(
          'Only failed occurrences can be retried.',
          field: 'occurrence',
        );
      }
    } else if (occurrence.details.status != OccurrenceStatus.pending) {
      return _PostingOutcome(
        status: occurrence.details.status,
        createdTransaction: false,
        countNoOp: true,
      );
    }

    final existing = await tx.transactionByOccurrence(occurrenceId);
    if (existing != null) {
      final stamp = tx.prepareMutation([occurrence.metadata]);
      if (existing.metadata.isDeleted) {
        await tx.updateOccurrenceStatus(
          occurrence,
          OccurrenceStatus.cancelled,
          attemptCount: occurrence.details.attemptCount,
          lastErrorCode: 'transaction_deleted',
          expected: Revision(occurrence.metadata.revision),
          stamp: stamp,
        );
        return const _PostingOutcome(
          status: OccurrenceStatus.cancelled,
          createdTransaction: false,
          countNoOp: true,
        );
      }
      await tx.updateOccurrenceStatus(
        occurrence,
        OccurrenceStatus.applied,
        attemptCount: occurrence.details.attemptCount,
        lastErrorCode: null,
        expected: Revision(occurrence.metadata.revision),
        stamp: stamp,
      );
      return _PostingOutcome(
        status: OccurrenceStatus.applied,
        createdTransaction: false,
        countNoOp: true,
        transactionId: existing.id,
      );
    }

    final template = await tx.template(occurrence.details.templateId);
    if (template == null ||
        template.metadata.isDeleted ||
        !template.details.scheduleEnabled) {
      throw const ReferenceDeleted(
        'Scheduled template is deleted or disabled.',
        field: 'template',
      );
    }
    final timezone = LedgerCalendar(occurrence.details.timezoneName);
    final transactionId = ids.generate().value;
    final transaction = CreateTransaction(
      id: transactionId,
      details: TransactionDetails(
        kind: template.details.transactionKind,
        accountId: template.details.accountId,
        currencyCode: template.details.currencyCode,
        amountMinor: template.details.amountMinor,
        counterAccountId: template.details.counterAccountId,
        counterCurrencyCode: template.details.counterCurrencyCode,
        counterAmountMinor: template.details.counterAmountMinor,
        categoryId: template.details.categoryId,
        occurredAt: occurrence.details.scheduledAt,
        utcOffsetMinutes: timezone.offsetMinutesAt(
          occurrence.details.scheduledAt,
        ),
        note: template.details.note,
        hideAmount: false,
        scheduledOccurrenceId: occurrence.id,
      ),
    );
    final stamp = tx.prepareMutation([occurrence.metadata]);
    await TransactionService(
      unitOfWork,
      ids: ids,
    ).createOccurrenceInTransaction(tx, transaction, stamp);
    for (final tagId in await tx.templateTagIds(template.id)) {
      await tx.insertTransactionTag(
        ids.generate().value,
        transactionId,
        tagId,
        stamp,
      );
    }
    await tx.updateOccurrenceStatus(
      occurrence,
      OccurrenceStatus.applied,
      attemptCount: occurrence.details.attemptCount,
      lastErrorCode: null,
      expected: Revision(occurrence.metadata.revision),
      stamp: stamp,
    );
    return _PostingOutcome(
      status: OccurrenceStatus.applied,
      createdTransaction: true,
      countNoOp: false,
      transactionId: transactionId,
    );
  }

  Future<void> _markFailed(String occurrenceId, String errorCode) async {
    await unitOfWork.run((tx) async {
      UuidV7.parse(occurrenceId);
      final occurrence = await tx.occurrence(occurrenceId);
      if (occurrence == null || occurrence.metadata.isDeleted) return;
      if (occurrence.details.status != OccurrenceStatus.pending &&
          occurrence.details.status != OccurrenceStatus.failed) {
        return;
      }
      final stamp = tx.prepareMutation([occurrence.metadata]);
      await tx.updateOccurrenceStatus(
        occurrence,
        OccurrenceStatus.failed,
        attemptCount: occurrence.details.attemptCount == maxInt64
            ? maxInt64
            : occurrence.details.attemptCount + 1,
        lastErrorCode: errorCode,
        expected: Revision(occurrence.metadata.revision),
        stamp: stamp,
      );
    });
  }
}

final class _EnumerationPlan {
  const _EnumerationPlan({
    required this.template,
    required this.rule,
    required this.timezone,
    required this.first,
    required this.last,
    required this.watermark,
    required this.previousScanned,
  });

  final Template template;
  final ScheduleRule rule;
  final String timezone;
  final LocalDate first;
  final LocalDate last;
  final LocalDate watermark;
  final LocalDate? previousScanned;
}
