import 'dart:async';

import 'package:drift/drift.dart' show Variable;

import '../../core/errors/app_failure.dart';
import '../../core/text/name_normalizer.dart';
import '../../core/time/clock.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/entities/account.dart' as domain;
import '../../domain/entities/attachment.dart' as domain;
import '../../domain/entities/exchange_rate.dart' as domain;
import '../../domain/entities/import_models.dart' as import_models;
import '../../domain/entities/app_setting.dart' as domain;
import '../../domain/entities/category.dart' as domain;
import '../../domain/entities/logical_transaction.dart' as domain;
import '../../domain/entities/tag.dart' as domain;
import '../../domain/entities/template.dart' as domain;
import '../../domain/entities/balance_audit.dart';
import '../../domain/ports/ledger_audit_reader.dart';
import '../../domain/ports/ledger_unit_of_work.dart';
import '../../domain/value_objects/reference_report.dart';
import '../../domain/value_objects/revision.dart';
import '../local/app_database.dart';
import '../local/dao/attachment_dao.dart';
import '../local/dao/ledger_dao.dart';
import '../local/mutation_writer.dart';

final class _WriteQueue {
  Future<void> tail = Future.value();
  Future<T> run<T>(Future<T> Function() action) {
    final result = Completer<T>();
    tail = tail.then((_) async {
      try {
        result.complete(await action());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }
}

final class DriftLedgerUnitOfWork implements LedgerUnitOfWork {
  DriftLedgerUnitOfWork(this.database, {this.clock = const SystemClock()})
    : _queue = _queues[database] ??= _WriteQueue();
  static final _queues = Expando<_WriteQueue>('ledger write queue');
  static final Object _zoneKey = Object();
  final AppDatabase database;
  final Clock clock;
  final _WriteQueue _queue;

  @override
  Future<T> run<T>(Future<T> Function(LedgerTx tx) body) {
    if (identical(Zone.current[_zoneKey], _queue)) {
      throw StateError(
        'Nested UoW.run would deadlock; reuse the current LedgerTx.',
      );
    }
    return _queue.run(
      () => runZoned(() async {
        final afterCommit = <Future<void> Function()>[];
        final result = await database.transaction(() async {
          final tx = DriftLedgerTx(database, clock, afterCommit);
          try {
            return await body(tx);
          } finally {
            tx._active = false;
          }
        });
        for (final action in afterCommit) {
          await action();
        }
        return result;
      }, zoneValues: {_zoneKey: _queue}),
    );
  }

  /// Holds the shared maintenance queue and one SQLite read transaction for
  /// every read in [body]. No ledger mutation can enter while it is open.
  Future<T> runReadSnapshot<T>(Future<T> Function(AppDatabase db) body) {
    if (identical(Zone.current[_zoneKey], _queue)) {
      throw StateError('Nested maintenance operation would deadlock.');
    }
    return _queue.run(
      () => runZoned(
        () => database.transaction(() => body(database)),
        zoneValues: {_zoneKey: _queue},
      ),
    );
  }

  /// Holds the shared maintenance queue without opening a SQLite transaction.
  ///
  /// Callers that combine file installation and database writes can install
  /// immutable files first, then open one transaction for the database work.
  Future<T> runMaintenance<T>(Future<T> Function(AppDatabase db) body) {
    if (identical(Zone.current[_zoneKey], _queue)) {
      throw StateError('Nested maintenance operation would deadlock.');
    }
    return _queue.run(
      () => runZoned(() => body(database), zoneValues: {_zoneKey: _queue}),
    );
  }

  @override
  Future<T> runExclusive<T>(Future<T> Function() body) {
    if (identical(Zone.current[_zoneKey], _queue)) {
      throw StateError('Nested exclusive operation would deadlock.');
    }
    return _queue.run(() => runZoned(body, zoneValues: {_zoneKey: _queue}));
  }
}

/// Data adapter: its writer is available to infrastructure jobs inside this tx.
final class DriftLedgerTx implements LedgerTx {
  @override
  Future<domain.ExchangeRate?> exchangeRate(String id) async {
    _ensureActive();
    final rows = await _db
        .customSelect(
          'SELECT * FROM exchange_rates WHERE id = ?',
          variables: [Variable(id)],
        )
        .get();
    return rows.isEmpty ? null : readExchangeRate(rows.single);
  }

  Map<String, Object?> _rateFields(domain.ExchangeRate value) => {
    'base_currency': value.baseCurrency,
    'quote_currency': value.quoteCurrency,
    'numerator': value.ratio.numerator,
    'denominator': value.ratio.denominator,
    'quoted_at': value.quotedAt,
    'source': value.source,
    'source_ref': value.sourceRef,
    'note': value.note,
  };
  @override
  Future<void> insertExchangeRate(
    domain.ExchangeRate value,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.rates, value.id, _rateFields(value), stamp);
  @override
  Future<void> updateExchangeRate(
    domain.ExchangeRate value,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.rates,
    value.id,
    expected,
    _rateFields(value),
    stamp,
  );
  @override
  Future<void> deleteExchangeRate(
    domain.ExchangeRate value,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.rates,
    value.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  DriftLedgerTx(
    this._db,
    Clock clock,
    List<Future<void> Function()> afterCommit,
  ) : _afterCommit = afterCommit {
    dao = LedgerDao(_db, ensureActive: _ensureActive);
    attachmentDao = AttachmentDao(_db, ensureActive: _ensureActive);
    writer = MutationWriter(_db, clock, _ensureActive);
  }
  final AppDatabase _db;
  final List<Future<void> Function()> _afterCommit;
  bool _active = true;
  late final LedgerDao dao;
  late final AttachmentDao attachmentDao;
  late final MutationWriter writer;
  void _ensureActive() {
    if (!_active) {
      throw StateError('LedgerTx cannot be used after its transaction.');
    }
  }

  @override
  MutationStamp prepareMutation(Iterable<RowMetadata> existing) =>
      writer.prepare(existing);
  @override
  Future<bool> isEmpty() => dao.isEmpty();
  @override
  Future<domain.LogicalTransaction?> transaction(String id) =>
      dao.transaction(id);
  @override
  Future<List<domain.LogicalTransaction>> transactionsByIds(
    Iterable<String> ids,
  ) => dao.transactionsByIds(ids);
  @override
  Future<List<domain.LogicalTransaction>> findImportSimilarTransactions({
    required int startMs,
    required int endMs,
    required String kind,
    required String accountId,
    required String currencyCode,
    required int amountMinor,
  }) => dao.findImportSimilarTransactions(
    startMs: startMs,
    endMs: endMs,
    kind: kind,
    accountId: accountId,
    currencyCode: currencyCode,
    amountMinor: amountMinor,
  );
  @override
  Future<List<domain.LogicalTransaction>> findImportSimilarTransactionsInRange({
    required int startMs,
    required int endMs,
    required String accountId,
  }) => dao.findImportSimilarTransactionsInRange(
    startMs: startMs,
    endMs: endMs,
    accountId: accountId,
  );
  @override
  Future<List<domain.LogicalTransaction>> liveTransactionsTouchingAccount(
    String accountId,
  ) => dao.liveTransactionsTouchingAccount(accountId);
  @override
  Future<LedgerSnapshot> auditSnapshot() => dao.auditSnapshot();
  @override
  Future<LedgerAuditPage> auditPage(
    LedgerAuditCursor cursor, {
    required int limit,
  }) => dao.auditPage(cursor, limit: limit);
  @override
  Future<List<AuditIssue>> auditIntegrityIssues() => dao.auditIntegrityIssues();
  @override
  Future<void> replaceProjections(
    Map<String, int> balances,
    MutationStamp stamp,
  ) async {
    _ensureActive();
    await _db.customUpdate(
      'DELETE FROM account_balance_projections',
      updates: {_db.accountBalanceProjections},
    );
    for (final id in balances.keys.toList()..sort()) {
      await writeProjection(id, balances[id]!, stamp);
    }
  }

  Map<String, Object?> _transactionFields(domain.TransactionDetails d) => {
    'kind': d.kind.name,
    'account_id': d.accountId,
    'currency_code': d.currencyCode,
    'amount_minor': d.amountMinor,
    'counter_account_id': d.counterAccountId,
    'counter_currency_code': d.counterCurrencyCode,
    'counter_amount_minor': d.counterAmountMinor,
    'category_id': d.categoryId,
    'occurred_at': d.occurredAt,
    'utc_offset_minutes': d.utcOffsetMinutes,
    'note': d.note,
    'hide_amount': d.hideAmount ? 1 : 0,
    'scheduled_occurrence_id': d.scheduledOccurrenceId,
  };
  @override
  Future<void> insertTransaction(
    domain.LogicalTransaction value,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.transactions, value.id, {
    ..._transactionFields(value.details),
    'creation_hash': value.creationHash,
  }, stamp);
  @override
  Future<void> insertTransactions(
    Iterable<domain.LogicalTransaction> values,
    MutationStamp stamp,
  ) => writer.insertMany(BusinessTable.transactions, [
    for (final value in values)
      (
        id: value.id,
        fields: {
          ..._transactionFields(value.details),
          'creation_hash': value.creationHash,
        },
      ),
  ], stamp);
  @override
  Future<void> updateTransaction(
    domain.LogicalTransaction old,
    domain.TransactionDetails details,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactions,
    old.id,
    expected,
    _transactionFields(details),
    stamp,
  );
  @override
  Future<void> deleteTransaction(
    domain.LogicalTransaction old,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactions,
    old.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<void> deleteTransactions(
    Iterable<domain.LogicalTransaction> values,
    MutationStamp stamp,
  ) => writer.tombstoneMany(
    BusinessTable.transactions,
    values.map((value) => value.metadata),
    stamp,
  );
  @override
  Future<domain.Account?> account(String id) => dao.account(id);
  @override
  Future<List<domain.Account>> accounts({bool includeDeleted = false}) =>
      dao.accounts(includeDeleted: includeDeleted);
  @override
  Future<domain.Category?> category(String id) => dao.category(id);
  @override
  Future<List<domain.Category>> categories({bool includeDeleted = false}) =>
      dao.categories(includeDeleted: includeDeleted);
  @override
  Future<domain.AppSetting?> setting(String key) => dao.setting(key);
  @override
  Future<List<domain.AppSetting>> settings({bool includeDeleted = false}) =>
      dao.settings(includeDeleted: includeDeleted);
  @override
  Future<domain.OpeningTransaction?> opening(String id) => dao.opening(id);
  @override
  Future<domain.BalanceProjection?> projection(String id) => dao.projection(id);
  @override
  Future<List<RowMetadata>> transactionTagRelations(String transactionId) =>
      dao.transactionTagRelations(transactionId);
  @override
  Future<List<domain.TagRelation>> transactionTagLinksForTransactions(
    Iterable<String> transactionIds,
  ) => dao.transactionTagLinksForTransactions(transactionIds);
  @override
  Future<domain.LogicalTransaction?> transactionByOccurrence(
    String occurrenceId,
  ) => dao.transactionByOccurrence(occurrenceId);
  @override
  Future<void> insertTransactionTag(
    String id,
    String transactionId,
    String tagId,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.transactionTags, id, {
    'transaction_id': transactionId,
    'tag_id': tagId,
  }, stamp);
  @override
  Future<void> deleteTransactionTag(
    RowMetadata relation,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactionTags,
    relation.id,
    Revision(relation.revision),
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<void> deleteTransactionTags(
    Iterable<RowMetadata> relations,
    MutationStamp stamp,
  ) => writer.tombstoneMany(BusinessTable.transactionTags, relations, stamp);
  @override
  Future<void> insertTransactionTags(
    Iterable<TransactionTagInsert> values,
    MutationStamp stamp,
  ) => writer.insertMany(BusinessTable.transactionTags, [
    for (final value in values)
      (
        id: value.id,
        fields: {'transaction_id': value.transactionId, 'tag_id': value.tagId},
      ),
  ], stamp);
  @override
  Future<bool> accountCurrencyReferenced(String id) =>
      dao.accountCurrencyReferenced(id);
  @override
  Future<ReferenceReport> accountReferences(String id) =>
      dao.accountReferences(id);
  @override
  Future<ReferenceReport> categoryReferences(Set<String> ids) =>
      dao.categoryReferences(ids);
  @override
  Future<domain.Tag?> tag(String id) => dao.tag(id);
  @override
  Future<List<domain.Tag>> tags({bool includeDeleted = false}) =>
      dao.tags(includeDeleted: includeDeleted);
  @override
  Future<List<domain.TagRelation>> transactionTagLinks(String transactionId) =>
      dao.transactionTagLinks(transactionId);
  @override
  Future<List<String>> transactionTagIds(String transactionId) =>
      dao.transactionTagIds(transactionId);
  @override
  Future<List<domain.TagRelation>> templateTagLinks(String templateId) =>
      dao.templateTagLinks(templateId);
  @override
  Future<TagReferenceReport> tagReferences(String tagId) =>
      dao.tagReferences(tagId);

  Map<String, Object?> _tagFields(domain.TagDetails value) => {
    'name': validateName(value.name),
    'name_key': nameKey(value.name),
    'sort_order': value.sortOrder,
    'is_hidden': value.isHidden ? 1 : 0,
  };
  @override
  Future<void> insertTag(
    String id,
    domain.TagDetails details,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.tags, id, _tagFields(details), stamp);
  @override
  Future<void> updateTag(
    domain.Tag tag,
    domain.TagDetails details,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.tags,
    tag.id,
    expected,
    _tagFields(details),
    stamp,
  );
  @override
  Future<void> deleteTag(
    domain.Tag tag,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.tags,
    tag.id,
    expected,
    {},
    stamp,
    deleted: true,
  );

  Map<String, Object?> _accountFields(
    domain.AccountDetails value, {
    required String kind,
    required String? parentId,
  }) => {
    'name': validateName(value.name),
    'name_key': nameKey(value.name),
    'kind': kind,
    'parent_id': parentId,
    'currency_code': kind == 'group' ? null : value.currencyCode,
    'account_type': value.accountType == domain.AccountType.creditCard
        ? 'credit_card'
        : value.accountType.name,
    'nature': value.nature.name,
    'icon_key': value.iconKey,
    'color_argb': value.colorArgb,
    'sort_order': value.sortOrder,
    'is_hidden': value.isHidden ? 1 : 0,
    'include_in_statistics': value.includeInStatistics ? 1 : 0,
    'note': value.note,
    'statement_day': value.statementDay,
    'credit_limit_minor': value.creditLimitMinor,
  };
  Map<String, Object?> _categoryFields(domain.CategoryDetails value) => {
    'name': validateName(value.name),
    'name_key': nameKey(value.name),
    'kind': value.kind.name,
    'level': value.level,
    'parent_id': value.parentId,
    'icon_key': value.iconKey,
    'color_argb': value.colorArgb,
    'sort_order': value.sortOrder,
    'is_hidden': value.isHidden ? 1 : 0,
    'note': value.note,
  };

  @override
  Future<void> insertAccount(
    String id,
    domain.AccountDetails details,
    MutationStamp stamp, {
    String kind = 'leaf',
    String? parentId,
  }) => writer.insert(
    BusinessTable.accounts,
    id,
    _accountFields(details, kind: kind, parentId: parentId),
    stamp,
  );
  @override
  Future<void> updateAccount(
    domain.Account account,
    domain.AccountDetails details,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.accounts,
    account.id,
    expected,
    _accountFields(details, kind: account.kind, parentId: account.parentId),
    stamp,
  );
  @override
  Future<void> deleteAccount(
    domain.Account account,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.accounts,
    account.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<void> updateAccountReconciledUntil(
    domain.Account account,
    int reconciledUntilAt,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(BusinessTable.accounts, account.id, expected, {
    'reconciled_until_at': reconciledUntilAt,
  }, stamp);
  @override
  Future<void> insertOpening(
    domain.OpeningTransaction opening,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.transactions, opening.metadata.id, {
    'kind': 'opening',
    'account_id': opening.accountId,
    'currency_code': opening.currencyCode,
    'amount_minor': opening.amountMinor,
    'occurred_at': opening.occurredAt,
    'utc_offset_minutes': opening.utcOffsetMinutes,
    'creation_hash': opening.creationHash,
  }, stamp);
  @override
  Future<void> updateOpening(
    domain.OpeningTransaction opening,
    int amountMinor,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactions,
    opening.metadata.id,
    expected,
    {'amount_minor': amountMinor},
    stamp,
  );
  @override
  Future<void> deleteOpening(
    domain.OpeningTransaction opening,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactions,
    opening.metadata.id,
    Revision(opening.metadata.revision),
    {},
    stamp,
    deleted: true,
  );

  @override
  Future<void> writeProjection(
    String id,
    int balanceMinor,
    MutationStamp stamp, {
    int? expectedBalance,
  }) async {
    _ensureActive();
    if (expectedBalance == null) {
      await _db.customInsert(
        'INSERT INTO account_balance_projections (account_id, balance_minor, calculated_at) VALUES (?, ?, ?)',
        variables: [
          Variable(id),
          Variable(balanceMinor),
          Variable(stamp.timeMs),
        ],
        updates: {_db.accountBalanceProjections},
      );
    } else {
      final count = await _db.customUpdate(
        'UPDATE account_balance_projections SET balance_minor = ?, calculated_at = ? WHERE account_id = ? AND balance_minor = ?',
        variables: [
          Variable(balanceMinor),
          Variable(stamp.timeMs),
          Variable(id),
          Variable(expectedBalance),
        ],
        updates: {_db.accountBalanceProjections},
      );
      if (count != 1) {
        throw const IntegrityFailure('Projection changed or is missing.');
      }
    }
  }

  @override
  Future<void> insertCategory(
    String id,
    domain.CategoryDetails details,
    MutationStamp stamp,
  ) => writer.insert(
    BusinessTable.categories,
    id,
    _categoryFields(details),
    stamp,
  );
  @override
  Future<void> updateCategory(
    domain.Category category,
    domain.CategoryDetails details,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.categories,
    category.id,
    expected,
    _categoryFields(details),
    stamp,
  );
  @override
  Future<void> deleteCategory(
    domain.Category category,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.categories,
    category.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<void> insertSetting(
    String id,
    String key,
    String valueJson,
    int valueVersion,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.settings, id, {
    'setting_key': key,
    'value_json': valueJson,
    'value_version': valueVersion,
  }, stamp);
  @override
  Future<void> updateSetting(
    domain.AppSetting setting,
    String valueJson,
    int valueVersion,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(BusinessTable.settings, setting.metadata.id, expected, {
    'value_json': valueJson,
    'value_version': valueVersion,
  }, stamp);
  @override
  Future<void> deleteSetting(
    domain.AppSetting setting,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.settings,
    setting.metadata.id,
    expected,
    {},
    stamp,
    deleted: true,
  );

  Map<String, Object?> _templateFields(domain.TemplateDetails value) => {
    'name': validateName(value.name),
    'template_kind': value.templateKind.name,
    'transaction_kind': value.transactionKind.name,
    'account_id': value.accountId,
    'currency_code': value.currencyCode,
    'amount_minor': value.amountMinor,
    'counter_account_id': value.counterAccountId,
    'counter_currency_code': value.counterCurrencyCode,
    'counter_amount_minor': value.counterAmountMinor,
    'category_id': value.categoryId,
    'note': value.note,
    'sort_order': value.sortOrder,
    'is_hidden': value.isHidden ? 1 : 0,
    'schedule_enabled': value.scheduleEnabled ? 1 : 0,
    'schedule_rule_json': value.scheduleRule?.encode(),
    'schedule_timezone': value.scheduleTimezone,
    'starts_at': value.startsAt,
    'ends_at': value.endsAt,
    'rule_version': value.ruleVersion,
    'scanned_through_local_date': value.scannedThroughLocalDate?.toString(),
  };

  @override
  Future<domain.Template?> template(String id) => dao.template(id);
  @override
  Future<List<domain.Template>> templates({bool includeDeleted = false}) =>
      dao.templates(includeDeleted: includeDeleted);
  @override
  Future<void> insertTemplate(
    String id,
    domain.TemplateDetails details,
    MutationStamp stamp,
  ) => writer.insert(
    BusinessTable.templates,
    id,
    _templateFields(details),
    stamp,
  );
  @override
  Future<void> updateTemplate(
    domain.Template old,
    domain.TemplateDetails details,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.templates,
    old.id,
    expected,
    _templateFields(details),
    stamp,
  );
  @override
  Future<void> deleteTemplate(
    domain.Template old,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.templates,
    old.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<List<RowMetadata>> templateTagRelations(String templateId) =>
      dao.templateTagRelations(templateId);
  @override
  Future<List<String>> templateTagIds(String templateId) =>
      dao.templateTagIds(templateId);
  @override
  Future<void> insertTemplateTag(
    String id,
    String templateId,
    String tagId,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.templateTags, id, {
    'template_id': templateId,
    'tag_id': tagId,
  }, stamp);
  @override
  Future<void> deleteTemplateTag(RowMetadata relation, MutationStamp stamp) =>
      writer.update(
        BusinessTable.templateTags,
        relation.id,
        Revision(relation.revision),
        {},
        stamp,
        deleted: true,
      );

  Map<String, Object?> _occurrenceFields(domain.OccurrenceDetails value) => {
    'template_id': value.templateId,
    'scheduled_local_date': value.scheduledLocalDate.toString(),
    'slot_key': value.slotKey,
    'scheduled_at': value.scheduledAt,
    'timezone_name': value.timezoneName,
    'rule_version': value.ruleVersion,
    'status': value.status.name,
    'attempt_count': value.attemptCount,
    'last_error_code': value.lastErrorCode,
  };

  @override
  Future<domain.Occurrence?> occurrence(String id) => dao.occurrence(id);
  @override
  Future<domain.Occurrence?> occurrenceByKey(
    String templateId,
    LocalDate scheduledLocalDate,
    String slotKey,
  ) => dao.occurrenceByKey(templateId, scheduledLocalDate, slotKey);
  @override
  Future<List<domain.Occurrence>> occurrences({
    String? templateId,
    bool includeDeleted = false,
    Set<domain.OccurrenceStatus>? statuses,
  }) => dao.occurrences(
    templateId: templateId,
    includeDeleted: includeDeleted,
    statuses: statuses,
  );
  @override
  Future<List<domain.Occurrence>> dueOccurrences(int nowMs) =>
      dao.dueOccurrences(nowMs);
  @override
  Future<void> insertOccurrence(
    String id,
    domain.OccurrenceDetails details,
    MutationStamp stamp,
  ) => writer.insert(
    BusinessTable.occurrences,
    id,
    _occurrenceFields(details),
    stamp,
  );
  @override
  Future<void> updateOccurrenceStatus(
    domain.Occurrence occurrence,
    domain.OccurrenceStatus status, {
    int? attemptCount,
    String? lastErrorCode,
    Revision? expected,
    required MutationStamp stamp,
  }) => writer.update(
    BusinessTable.occurrences,
    occurrence.id,
    expected ?? Revision(occurrence.metadata.revision),
    {
      'status': status.name,
      'attempt_count': attemptCount ?? occurrence.details.attemptCount,
      'last_error_code': lastErrorCode,
    },
    stamp,
  );

  @override
  Future<domain.Attachment?> attachment(String id) => attachmentDao.byId(id);

  @override
  Future<List<domain.Attachment>> attachments({
    String? transactionId,
    bool includeDeleted = false,
  }) => attachmentDao.list(
    transactionId: transactionId,
    includeDeleted: includeDeleted,
  );

  @override
  Future<List<domain.Attachment>> attachmentsForTransactions(
    Iterable<String> transactionIds,
  ) => attachmentDao.listForTransactions(transactionIds);

  @override
  Future<List<domain.Attachment>> attachmentsBySha256(String sha256) =>
      attachmentDao.bySha256(sha256);

  Map<String, Object?> _attachmentFields(domain.Attachment value) => {
    'transaction_id': value.transactionId,
    'original_name': value.originalName,
    'media_type': value.mediaType,
    'byte_length': value.byteLength,
    'sha256': value.sha256,
    'width_px': value.widthPx,
    'height_px': value.heightPx,
    'sort_order': value.sortOrder,
  };

  @override
  Future<void> insertAttachment(
    domain.Attachment attachment,
    MutationStamp stamp,
  ) {
    if (attachment.purgedAt != null) {
      throw const ValidationFailure(
        'A newly inserted attachment cannot already be purged.',
        field: 'purged_at',
      );
    }
    return writer.insert(
      BusinessTable.transactionAttachments,
      attachment.id,
      _attachmentFields(attachment),
      stamp,
    );
  }

  @override
  Future<void> updateAttachmentSortOrder(
    domain.Attachment attachment,
    int sortOrder,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactionAttachments,
    attachment.id,
    expected,
    {'sort_order': sortOrder},
    stamp,
  );

  @override
  Future<void> deleteAttachment(
    domain.Attachment attachment,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactionAttachments,
    attachment.id,
    expected,
    {},
    stamp,
    deleted: true,
  );

  @override
  Future<void> markAttachmentPurged(
    domain.Attachment attachment,
    Revision expected,
    MutationStamp stamp,
  ) => writer.purgeAttachment(attachment.id, expected, stamp);

  Map<String, Object?> _presetFields({
    required String name,
    required String nameKey,
    required String sourceFormat,
    required int configVersion,
    required String configJson,
  }) => {
    'name': name,
    'name_key': nameKey,
    'source_format': sourceFormat,
    'config_version': configVersion,
    'config_json': configJson,
  };

  @override
  Future<import_models.ImportPreset?> importPreset(String id) =>
      dao.importPreset(id);
  @override
  Future<List<import_models.ImportPreset>> importPresets({
    bool includeDeleted = false,
  }) => dao.importPresets(includeDeleted: includeDeleted);
  @override
  Future<void> insertImportPreset(
    import_models.ImportPreset preset,
    MutationStamp stamp,
  ) => writer.insert(
    BusinessTable.importPresets,
    preset.id,
    _presetFields(
      name: preset.name,
      nameKey: preset.nameKey,
      sourceFormat: preset.sourceFormat,
      configVersion: preset.configVersion,
      configJson: preset.configJson,
    ),
    stamp,
  );
  @override
  Future<void> updateImportPreset(
    import_models.ImportPreset old,
    String name,
    String nameKey,
    String sourceFormat,
    int configVersion,
    String configJson,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.importPresets,
    old.id,
    expected,
    _presetFields(
      name: name,
      nameKey: nameKey,
      sourceFormat: sourceFormat,
      configVersion: configVersion,
      configJson: configJson,
    ),
    stamp,
  );
  @override
  Future<void> deleteImportPreset(
    import_models.ImportPreset preset,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.importPresets,
    preset.id,
    expected,
    {},
    stamp,
    deleted: true,
  );

  Map<String, Object?> _batchFields(import_models.ImportBatch batch) => {
    'source_format': batch.sourceFormat,
    'parser_version': batch.parserVersion,
    'normalization_version': batch.normalizationVersion,
    'source_file_sha256': batch.sourceFileSha256,
    'source_file_bytes': batch.sourceFileBytes,
    'source_file_name': batch.sourceFileName,
    'source_encoding': batch.sourceEncoding,
    'source_timezone': batch.sourceTimezone,
    'configuration_json': batch.configurationJson,
    'status': batch.status.wireName,
    'source_row_count': batch.sourceRowCount,
    'created_transaction_count': batch.createdTransactionCount,
    'linked_existing_transaction_count': batch.linkedExistingTransactionCount,
    'emitted_transaction_count': batch.emittedTransactionCount,
    'skipped_source_row_count': batch.skippedSourceRowCount,
    'excluded_source_row_count': batch.excludedSourceRowCount,
  };

  @override
  Future<import_models.ImportBatch?> importBatch(String id) =>
      dao.importBatch(id);
  @override
  Future<List<import_models.ImportBatch>> importBatches({
    bool includeDeleted = false,
  }) => dao.importBatches(includeDeleted: includeDeleted);
  @override
  Future<void> insertImportBatch(
    import_models.ImportBatch batch,
    MutationStamp stamp,
  ) => writer.insert(
    BusinessTable.importBatches,
    batch.id,
    _batchFields(batch),
    stamp,
  );
  @override
  Future<void> updateImportBatchStatus(
    import_models.ImportBatch old,
    import_models.ImportBatchStatus status,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(BusinessTable.importBatches, old.id, expected, {
    'status': status.wireName,
  }, stamp);

  @override
  Future<import_models.TransactionImportLink?> importLinkByIdentity(
    String sourceIdentityHash,
    String effectKey,
  ) => dao.importLinkByIdentity(sourceIdentityHash, effectKey);
  @override
  Future<List<import_models.TransactionImportLink>> importLinksByIdentities(
    Iterable<String> sourceIdentityHashes,
  ) => dao.importLinksByIdentities(sourceIdentityHashes);
  @override
  Future<List<import_models.TransactionImportLink>> importLinksForBatch(
    String batchId, {
    bool includeDeleted = false,
  }) => dao.importLinksForBatch(batchId, includeDeleted: includeDeleted);
  @override
  Future<List<import_models.TransactionImportLink>> importLinksForTransaction(
    String transactionId,
  ) => dao.importLinksForTransaction(transactionId);
  @override
  Future<List<import_models.TransactionImportLink>> importLinksForTransactions(
    Iterable<String> transactionIds,
  ) => dao.importLinksForTransactions(transactionIds);
  @override
  Future<void> insertImportLink(
    import_models.TransactionImportLink link,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.transactionImportLinks, link.id, {
    'batch_id': link.batchId,
    'transaction_id': link.transactionId,
    'source_identity_hash': link.sourceIdentityHash,
    'effect_key': link.effectKey,
    'content_fingerprint_hash': link.contentFingerprintHash,
    'created_transaction': link.createdTransaction ? 1 : 0,
  }, stamp);
  @override
  Future<void> insertImportLinks(
    Iterable<import_models.TransactionImportLink> links,
    MutationStamp stamp,
  ) => writer.insertMany(BusinessTable.transactionImportLinks, [
    for (final link in links)
      (
        id: link.id,
        fields: {
          'batch_id': link.batchId,
          'transaction_id': link.transactionId,
          'source_identity_hash': link.sourceIdentityHash,
          'effect_key': link.effectKey,
          'content_fingerprint_hash': link.contentFingerprintHash,
          'created_transaction': link.createdTransaction ? 1 : 0,
        },
      ),
  ], stamp);
  @override
  Future<void> deleteImportLink(
    import_models.TransactionImportLink link,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactionImportLinks,
    link.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<void> deleteImportLinks(
    Iterable<import_models.TransactionImportLink> links,
    MutationStamp stamp,
  ) => writer.tombstoneMany(
    BusinessTable.transactionImportLinks,
    links.map((link) => link.metadata),
    stamp,
  );

  @override
  void afterCommit(Future<void> Function() action) {
    _ensureActive();
    _afterCommit.add(action);
  }
}
