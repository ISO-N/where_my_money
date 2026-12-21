import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/money/money_parser.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/tag.dart';
import '../entities/template.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import '../value_objects/schedule_rule.dart';
import '../value_objects/settings_policy.dart';
import '../value_objects/template_commands.dart';
import '../value_objects/template_validation.dart';
import 'ledger_result.dart';
import 'tag_references.dart';
import 'template_references.dart';

final class TemplateService {
  TemplateService(this.unitOfWork, {required this.ids});

  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;

  Future<Result<TemplateId, LedgerFailure>> create(CreateTemplate command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          validateTemplateDetails(command.details);
          await _validateReferences(tx, command.details);
          if (command.tagIds.isNotEmpty) {
            await validateTagSelection(tx, command.tagIds);
          }
          final stamp = tx.prepareMutation([]);
          final normalized = _normalizedForCreate(
            command.details,
            stamp.timeMs,
          );
          final id = ids.generate().value;
          await tx.insertTemplate(id, normalized, stamp);
          for (final tagId in command.tagIds.toList()..sort()) {
            await tx.insertTemplateTag(ids.generate().value, id, tagId, stamp);
          }
          return id;
        }),
      );

  Future<Result<void, LedgerFailure>> update(
    UpdateTemplate command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _template(tx, command.id);
      requireRevision(old.metadata, command.expectedRevision);
      validateTemplateDetails(command.details);
      if (old.details.templateKind != command.details.templateKind) {
        throw const ValidationFailure(
          'A template cannot switch between normal and scheduled kinds.',
          field: 'templateKind',
        );
      }
      await _validateReferences(tx, command.details, previous: old);
      final currentLinks = command.tagIds == null
          ? const <TagRelation>[]
          : await tx.templateTagLinks(old.id);
      if (command.tagIds != null) {
        await validateTagSelection(
          tx,
          command.tagIds!,
          previous: {for (final link in currentLinks) link.tagId},
        );
      }

      final normalized = _normalizedForUpdate(old, command.details);
      final scheduleChanged = _scheduleChanged(old.details, normalized);
      final occurrencesToSkip =
          scheduleChanged &&
              command.pendingOccurrenceAction == PendingOccurrenceAction.skip
          ? await tx.occurrences(
              templateId: old.id,
              statuses: {OccurrenceStatus.pending, OccurrenceStatus.failed},
            )
          : const <Occurrence>[];
      final stamp = tx.prepareMutation([
        old.metadata,
        ...occurrencesToSkip.map((row) => row.metadata),
        ...relationMetadata(currentLinks),
      ]);
      await tx.updateTemplate(old, normalized, command.expectedRevision, stamp);
      if (command.tagIds != null) {
        await replaceTemplateTags(
          tx: tx,
          ids: ids,
          templateId: old.id,
          current: currentLinks,
          next: command.tagIds!,
          stamp: stamp,
        );
      }
      for (final occurrence in occurrencesToSkip) {
        await tx.updateOccurrenceStatus(
          occurrence,
          OccurrenceStatus.skipped,
          attemptCount: occurrence.details.attemptCount,
          lastErrorCode: 'rule_changed',
          expected: Revision(occurrence.metadata.revision),
          stamp: stamp,
        );
      }
    }),
  );

  Future<Result<void, LedgerFailure>> setHidden(SetTemplateHidden command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          final old = await _template(tx, command.id);
          requireRevision(old.metadata, command.expectedRevision);
          final stamp = tx.prepareMutation([old.metadata]);
          await tx.updateTemplate(
            old,
            old.details.copyWith(isHidden: command.hidden),
            command.expectedRevision,
            stamp,
          );
        }),
      );

  Future<Result<void, LedgerFailure>> reorder(ReorderTemplates command) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          if (command.ordered.length < 2) return;
          final loaded = <Template>[];
          final orderedIds = <String>{};
          TemplateKind? kind;
          for (final requested in command.ordered) {
            if (!orderedIds.add(requested.id)) {
              throw const ValidationFailure(
                'Template reorder contains a duplicate ID.',
                field: 'template',
              );
            }
            final current = await _template(tx, requested.id);
            requireRevision(
              current.metadata,
              Revision(requested.metadata.revision),
            );
            kind ??= current.details.templateKind;
            if (current.details.templateKind != kind) {
              throw const ValidationFailure(
                'Template reorder must stay within one kind.',
                field: 'template',
              );
            }
            loaded.add(current);
          }
          final siblings = (await tx.templates())
              .where((row) => row.details.templateKind == kind)
              .map((row) => row.id)
              .toSet();
          if (siblings.length != orderedIds.length ||
              !siblings.containsAll(orderedIds)) {
            throw const ValidationFailure(
              'Template reorder must include every live sibling of this kind.',
              field: 'template',
            );
          }
          final stamp = tx.prepareMutation(
            loaded.map((template) => template.metadata),
          );
          for (var index = 0; index < loaded.length; index++) {
            final current = loaded[index];
            if (current.details.sortOrder == index) continue;
            await tx.updateTemplate(
              current,
              current.details.copyWith(sortOrder: index),
              Revision(current.metadata.revision),
              stamp,
            );
          }
        }),
      );

  Future<Result<void, LedgerFailure>> delete(
    TemplateId id,
    Revision expected,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final old = await _template(tx, id);
      requireRevision(old.metadata, expected);
      final relations = await tx.templateTagRelations(id);
      final occurrences = await tx.occurrences(
        templateId: id,
        statuses: {OccurrenceStatus.pending, OccurrenceStatus.failed},
      );
      final stamp = tx.prepareMutation([
        old.metadata,
        ...relations,
        ...occurrences.map((row) => row.metadata),
      ]);
      for (final occurrence in occurrences) {
        await tx.updateOccurrenceStatus(
          occurrence,
          OccurrenceStatus.cancelled,
          attemptCount: occurrence.details.attemptCount,
          lastErrorCode: 'template_deleted',
          expected: Revision(occurrence.metadata.revision),
          stamp: stamp,
        );
      }
      for (final relation in relations) {
        await tx.deleteTemplateTag(relation, stamp);
      }
      await tx.deleteTemplate(old, expected, stamp);
    }),
  );

  Future<Result<String, LedgerFailure>> loadNormalTemplateAsDraft(
    TemplateId id,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      final template = await _template(tx, id);
      if (template.details.templateKind != TemplateKind.normal) {
        throw const ValidationFailure(
          'Only normal templates can be loaded as a transaction draft.',
          field: 'templateKind',
        );
      }
      final timezoneSetting = await tx.setting('ledger.timezone');
      final timezone = timezoneSetting?.value is String
          ? timezoneSetting!.value as String
          : 'Etc/UTC';
      final calendar = LedgerCalendar(timezone);
      final stamp = tx.prepareMutation([]);
      final draftId = ids.generate().value;
      final parser = const MoneyParser();
      final value = <String, Object?>{
        'kind': template.details.transactionKind.name,
        'accountId': template.details.accountId,
        'counterAccountId': template.details.counterAccountId,
        'categoryId': template.details.categoryId,
        'currencyCode': template.details.currencyCode,
        'counterCurrencyCode': template.details.counterCurrencyCode,
        'amount': parser.format(template.details.amountMinor),
        'counterAmount': template.details.counterAmountMinor == null
            ? null
            : parser.format(template.details.counterAmountMinor!),
        'occurredAt': stamp.timeMs,
        'utcOffsetMinutes': calendar.offsetMinutesAt(stamp.timeMs),
        'note': template.details.note,
        'hideAmount': false,
        'templateId': template.id,
        'tagIds': await tx.templateTagIds(template.id),
      }..removeWhere((_, entry) => entry == null);
      final encoded = const SettingsPolicy().encode(
        'draft.transaction.$draftId',
        value,
      );
      await tx.insertSetting(
        ids.generate().value,
        'draft.transaction.$draftId',
        encoded,
        1,
        stamp,
      );
      return draftId;
    }),
  );

  Future<Template> _template(LedgerTx tx, String id) async {
    UuidV7.parse(id);
    final value = await tx.template(id);
    if (value == null) {
      throw const ReferenceNotFound('Template not found.', field: 'template');
    }
    if (value.metadata.isDeleted) {
      throw const ReferenceDeleted('Template is deleted.', field: 'template');
    }
    return value;
  }

  Future<void> _validateReferences(
    LedgerTx tx,
    TemplateDetails details, {
    Template? previous,
  }) async {
    final accounts = <String, Account>{};
    for (final id in details.accountIds) {
      final account = await tx.account(id);
      if (account != null) accounts[id] = account;
    }
    for (final account in accounts.values.toList()) {
      final parentId = account.parentId;
      if (parentId == null || accounts.containsKey(parentId)) continue;
      final parent = await tx.account(parentId);
      if (parent != null) accounts[parent.id] = parent;
    }
    final categories = <String, Category>{};
    final category = await tx.category(details.categoryId);
    if (category != null) {
      categories[category.id] = category;
      if (category.details.parentId != null) {
        final root = await tx.category(category.details.parentId!);
        if (root != null) categories[root.id] = root;
      }
    }
    validateTemplateReferences(
      details,
      accounts,
      categories,
      previousAccounts: previous?.details.accountIds ?? const {},
      previousCategory: previous?.details.categoryId,
    );
  }

  TemplateDetails _normalizedForCreate(TemplateDetails details, int nowMs) {
    if (details.templateKind == TemplateKind.normal) {
      return details.copyWith(
        scheduleEnabled: false,
        ruleVersion: 1,
        clearScannedThroughLocalDate: true,
      );
    }
    final rule = details.scheduleRule!;
    final calendar = LedgerCalendar(details.scheduleTimezone!);
    LocalDate? scanned = details.scannedThroughLocalDate;
    if (scanned == null &&
        rule.backfillPolicy == ScheduleBackfillPolicy.fromCreation) {
      scanned = calendar.localDateAt(nowMs).previous;
    }
    return _scheduledDetails(
      details,
      ruleVersion: details.ruleVersion,
      scanned: scanned,
    );
  }

  TemplateDetails _normalizedForUpdate(Template old, TemplateDetails next) {
    if (next.templateKind == TemplateKind.normal) {
      return next.copyWith(
        scheduleEnabled: false,
        ruleVersion: 1,
        clearScannedThroughLocalDate: true,
      );
    }
    final normalizedSchedule = _scheduledDetails(
      next,
      ruleVersion: old.details.ruleVersion,
      scanned: old.details.scannedThroughLocalDate,
    );
    final changed = _scheduleChanged(old.details, normalizedSchedule);
    return normalizedSchedule.copyWith(
      ruleVersion: changed
          ? old.details.ruleVersion + 1
          : old.details.ruleVersion,
    );
  }

  TemplateDetails _scheduledDetails(
    TemplateDetails details, {
    required int ruleVersion,
    required LocalDate? scanned,
  }) {
    final rule = details.scheduleRule!;
    final calendar = LedgerCalendar(details.scheduleTimezone!);
    return details.copyWith(
      scheduleEnabled: true,
      ruleVersion: ruleVersion,
      scannedThroughLocalDate: scanned,
      clearScannedThroughLocalDate: scanned == null,
      startsAt: calendar.startOfDate(rule.startDate),
      endsAt: rule.endDate == null
          ? null
          : calendar.startOfDate(rule.endDate!.next) - 1,
      clearEndsAt: rule.endDate == null,
    );
  }

  bool _scheduleChanged(TemplateDetails old, TemplateDetails next) {
    if (old.scheduleTimezone != next.scheduleTimezone) return true;
    if (old.scheduleRule?.encode() != next.scheduleRule?.encode()) return true;
    return old.startsAt != next.startsAt || old.endsAt != next.endsAt;
  }
}
