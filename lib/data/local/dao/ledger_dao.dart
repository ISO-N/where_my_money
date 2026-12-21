import 'package:drift/drift.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart' as domain;
import '../../../domain/entities/exchange_rate.dart' as domain;
import '../../../domain/entities/import_models.dart' as import_domain;
import '../../../domain/value_objects/positive_rational.dart';
import '../../../domain/entities/app_setting.dart' as domain;
import '../../../domain/entities/category.dart' as domain;
import '../../../domain/entities/logical_transaction.dart' as domain;
import '../../../domain/entities/tag.dart' as domain;
import '../../../domain/entities/template.dart' as domain;
import '../../../domain/entities/balance_audit.dart';
import '../../../domain/ports/ledger_audit_reader.dart';
import '../../../domain/value_objects/reference_report.dart';
import '../../../domain/value_objects/revision.dart';
import '../../../domain/value_objects/schedule_rule.dart';
import '../app_database.dart';

final class _AuditTablePage<T> {
  const _AuditTablePage({
    required this.items,
    required this.after,
    required this.done,
  });

  final List<T> items;
  final String? after;
  final bool done;
}

RowMetadata readMetadata(QueryRow row) => RowMetadata(
  id: row.read<String>('id'),
  createdAt: row.read<int>('created_at'),
  updatedAt: row.read<int>('updated_at'),
  revision: row.read<int>('revision'),
  deletedAt: row.readNullable<int>('deleted_at'),
);

domain.ExchangeRate readExchangeRate(QueryRow row) => domain.ExchangeRate(
  metadata: readMetadata(row),
  baseCurrency: row.read<String>('base_currency'),
  quoteCurrency: row.read<String>('quote_currency'),
  ratio: PositiveRational(
    BigInt.from(row.read<int>('numerator')),
    BigInt.from(row.read<int>('denominator')),
  ),
  quotedAt: row.read<int>('quoted_at'),
  source: row.read<String>('source'),
  sourceRef: row.readNullable<String>('source_ref'),
  note: row.read<String>('note'),
);

domain.Account readAccount(QueryRow row) => domain.Account(
  metadata: readMetadata(row),
  nameKey: row.read<String>('name_key'),
  kind: row.read<String>('kind'),
  parentId: row.readNullable<String>('parent_id'),
  reconciledUntilAt: row.readNullable<int>('reconciled_until_at'),
  details: domain.AccountDetails(
    name: row.read<String>('name'),
    currencyCode: row.readNullable<String>('currency_code') ?? '',
    accountType: row.read<String>('account_type') == 'credit_card'
        ? domain.AccountType.creditCard
        : domain.AccountType.values.byName(row.read<String>('account_type')),
    nature: domain.AccountNature.values.byName(row.read<String>('nature')),
    iconKey: row.read<String>('icon_key'),
    colorArgb: row.read<int>('color_argb'),
    sortOrder: row.read<int>('sort_order'),
    isHidden: row.read<int>('is_hidden') == 1,
    includeInStatistics: row.read<int>('include_in_statistics') == 1,
    note: row.read<String>('note'),
    statementDay: row.readNullable<int>('statement_day'),
    creditLimitMinor: row.readNullable<int>('credit_limit_minor'),
  ),
);

domain.Tag readTag(QueryRow row) => domain.Tag(
  metadata: readMetadata(row),
  nameKey: row.read<String>('name_key'),
  details: domain.TagDetails(
    name: row.read<String>('name'),
    sortOrder: row.read<int>('sort_order'),
    isHidden: row.read<int>('is_hidden') == 1,
  ),
);

domain.Category readCategory(QueryRow row) => domain.Category(
  metadata: readMetadata(row),
  nameKey: row.read<String>('name_key'),
  details: domain.CategoryDetails(
    name: row.read<String>('name'),
    kind: domain.CategoryKind.values.byName(row.read<String>('kind')),
    parentId: row.readNullable<String>('parent_id'),
    iconKey: row.read<String>('icon_key'),
    colorArgb: row.read<int>('color_argb'),
    sortOrder: row.read<int>('sort_order'),
    isHidden: row.read<int>('is_hidden') == 1,
    note: row.read<String>('note'),
  ),
);

domain.AppSetting readSetting(QueryRow row) => domain.AppSetting(
  metadata: readMetadata(row),
  key: row.read<String>('setting_key'),
  valueJson: row.read<String>('value_json'),
  valueVersion: row.read<int>('value_version'),
);

import_domain.ImportPreset readImportPreset(QueryRow row) =>
    import_domain.ImportPreset(
      metadata: readMetadata(row),
      name: row.read<String>('name'),
      nameKey: row.read<String>('name_key'),
      sourceFormat: row.read<String>('source_format'),
      configVersion: row.read<int>('config_version'),
      configJson: row.read<String>('config_json'),
    );

import_domain.ImportBatch readImportBatch(QueryRow row) =>
    import_domain.ImportBatch(
      metadata: readMetadata(row),
      sourceFormat: row.read<String>('source_format'),
      parserVersion: row.read<int>('parser_version'),
      normalizationVersion: row.read<int>('normalization_version'),
      sourceFileSha256: row.read<String>('source_file_sha256'),
      sourceFileBytes: row.read<int>('source_file_bytes'),
      sourceFileName: row.readNullable<String>('source_file_name'),
      sourceEncoding: row.read<String>('source_encoding'),
      sourceTimezone: row.read<String>('source_timezone'),
      configurationJson: row.read<String>('configuration_json'),
      status: import_domain.ImportBatchStatus.values.firstWhere(
        (status) => status.wireName == row.read<String>('status'),
      ),
      sourceRowCount: row.read<int>('source_row_count'),
      createdTransactionCount: row.read<int>('created_transaction_count'),
      linkedExistingTransactionCount: row.read<int>(
        'linked_existing_transaction_count',
      ),
      emittedTransactionCount: row.read<int>('emitted_transaction_count'),
      skippedSourceRowCount: row.read<int>('skipped_source_row_count'),
      excludedSourceRowCount: row.read<int>('excluded_source_row_count'),
    );

import_domain.TransactionImportLink readImportLink(QueryRow row) =>
    import_domain.TransactionImportLink(
      metadata: readMetadata(row),
      batchId: row.read<String>('batch_id'),
      transactionId: row.read<String>('transaction_id'),
      sourceIdentityHash: row.read<String>('source_identity_hash'),
      effectKey: row.read<String>('effect_key'),
      contentFingerprintHash: row.read<String>('content_fingerprint_hash'),
      createdTransaction: row.read<int>('created_transaction') == 1,
    );

domain.LogicalTransaction readTransaction(QueryRow row) =>
    domain.LogicalTransaction(
      metadata: readMetadata(row),
      creationHash: row.read<String>('creation_hash'),
      details: domain.TransactionDetails(
        kind: domain.TransactionKind.values.byName(row.read<String>('kind')),
        accountId: row.read<String>('account_id'),
        currencyCode: row.read<String>('currency_code'),
        amountMinor: row.read<int>('amount_minor'),
        counterAccountId: row.readNullable<String>('counter_account_id'),
        counterCurrencyCode: row.readNullable<String>('counter_currency_code'),
        counterAmountMinor: row.readNullable<int>('counter_amount_minor'),
        categoryId: row.readNullable<String>('category_id'),
        occurredAt: row.read<int>('occurred_at'),
        utcOffsetMinutes: row.read<int>('utc_offset_minutes'),
        note: row.read<String>('note'),
        hideAmount: row.read<int>('hide_amount') == 1,
        scheduledOccurrenceId: row.readNullable<String>(
          'scheduled_occurrence_id',
        ),
      ),
    );

domain.Template readTemplate(QueryRow row) {
  final templateKind = domain.TemplateKind.values.byName(
    row.read<String>('template_kind'),
  );
  final timezone = row.readNullable<String>('schedule_timezone');
  final startsAt = row.readNullable<int>('starts_at');
  final endsAt = row.readNullable<int>('ends_at');
  final ruleJson = row.readNullable<String>('schedule_rule_json');
  ScheduleRule? rule;
  if (ruleJson != null && timezone != null && startsAt != null) {
    rule = ScheduleRule.decode(
      ruleJson,
      timezone: timezone,
      startsAtMs: startsAt,
      endsAtMs: endsAt,
    );
  }
  return domain.Template(
    metadata: readMetadata(row),
    details: domain.TemplateDetails(
      name: row.read<String>('name'),
      templateKind: templateKind,
      transactionKind: domain.TransactionKind.values.byName(
        row.read<String>('transaction_kind'),
      ),
      accountId: row.read<String>('account_id'),
      currencyCode: row.read<String>('currency_code'),
      amountMinor: row.read<int>('amount_minor'),
      counterAccountId: row.readNullable<String>('counter_account_id'),
      counterCurrencyCode: row.readNullable<String>('counter_currency_code'),
      counterAmountMinor: row.readNullable<int>('counter_amount_minor'),
      categoryId: row.read<String>('category_id'),
      note: row.read<String>('note'),
      sortOrder: row.read<int>('sort_order'),
      isHidden: row.read<int>('is_hidden') == 1,
      scheduleEnabled: row.read<int>('schedule_enabled') == 1,
      scheduleRule: rule,
      scheduleTimezone: timezone,
      startsAt: startsAt,
      endsAt: endsAt,
      ruleVersion: row.read<int>('rule_version'),
      scannedThroughLocalDate: _readLocalDate(
        row.readNullable<String>('scanned_through_local_date'),
      ),
    ),
  );
}

domain.Occurrence readOccurrence(QueryRow row) => domain.Occurrence(
  metadata: readMetadata(row),
  details: domain.OccurrenceDetails(
    templateId: row.read<String>('template_id'),
    scheduledLocalDate: _readLocalDate(
      row.read<String>('scheduled_local_date'),
    )!,
    slotKey: row.read<String>('slot_key'),
    scheduledAt: row.read<int>('scheduled_at'),
    timezoneName: row.read<String>('timezone_name'),
    ruleVersion: row.read<int>('rule_version'),
    status: domain.OccurrenceStatus.values.byName(row.read<String>('status')),
    attemptCount: row.read<int>('attempt_count'),
    lastErrorCode: row.readNullable<String>('last_error_code'),
  ),
);

LocalDate? _readLocalDate(String? value) {
  if (value == null) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) {
    throw const IntegrityFailure('Stored local date is malformed.');
  }
  return LocalDate(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

/// Raw bound reads and row mapping. No business mutations are exposed here.
final class LedgerDao implements LedgerAuditPageReader {
  LedgerDao(this.db, {void Function()? ensureActive})
    : _ensureActive = ensureActive ?? _noop;
  final AppDatabase db;
  final void Function() _ensureActive;
  static void _noop() {}

  Future<domain.LogicalTransaction?> transaction(String id) async {
    final rows = await _rows('SELECT * FROM transactions WHERE id = ?', [id]);
    return rows.isEmpty ? null : readTransaction(rows.single);
  }

  Future<List<domain.LogicalTransaction>> transactionsByIds(
    Iterable<String> ids,
  ) async {
    final result = <domain.LogicalTransaction>[];
    for (final chunk in _chunkIds(ids)) {
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await _rows(
        'SELECT * FROM transactions WHERE id IN ($placeholders) ORDER BY id',
        chunk,
      );
      result.addAll(rows.map(readTransaction));
    }
    return result;
  }

  Future<import_domain.ImportPreset?> importPreset(String id) async {
    final rows = await _rows('SELECT * FROM import_presets WHERE id = ?', [id]);
    return rows.isEmpty ? null : readImportPreset(rows.single);
  }

  Future<List<import_domain.ImportPreset>> importPresets({
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM import_presets ${includeDeleted ? '' : 'WHERE deleted_at IS NULL '}ORDER BY name_key, id',
  )).map(readImportPreset).toList();

  Future<import_domain.ImportBatch?> importBatch(String id) async {
    final rows = await _rows('SELECT * FROM import_batches WHERE id = ?', [id]);
    return rows.isEmpty ? null : readImportBatch(rows.single);
  }

  Future<List<import_domain.ImportBatch>> importBatches({
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM import_batches ${includeDeleted ? '' : 'WHERE deleted_at IS NULL '}ORDER BY created_at DESC, id DESC',
  )).map(readImportBatch).toList();

  Future<import_domain.TransactionImportLink?> importLinkByIdentity(
    String sourceIdentityHash,
    String effectKey,
  ) async {
    final rows = await _rows(
      'SELECT * FROM transaction_import_links '
      'WHERE source_identity_hash = ? AND effect_key = ? AND deleted_at IS NULL',
      [sourceIdentityHash, effectKey],
    );
    return rows.isEmpty ? null : readImportLink(rows.single);
  }

  Future<List<import_domain.TransactionImportLink>> importLinksByIdentities(
    Iterable<String> sourceIdentityHashes,
  ) async {
    final result = <import_domain.TransactionImportLink>[];
    for (final chunk in _chunkIds(sourceIdentityHashes)) {
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await _rows(
        'SELECT * FROM transaction_import_links '
        'WHERE deleted_at IS NULL AND source_identity_hash IN ($placeholders) '
        'ORDER BY source_identity_hash, effect_key, id',
        chunk,
      );
      result.addAll(rows.map(readImportLink));
    }
    return result;
  }

  Future<List<import_domain.TransactionImportLink>> importLinksForBatch(
    String batchId, {
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM transaction_import_links WHERE batch_id = ? '
    '${includeDeleted ? '' : 'AND deleted_at IS NULL '}ORDER BY id',
    [batchId],
  )).map(readImportLink).toList();

  Future<List<import_domain.TransactionImportLink>> importLinksForTransaction(
    String transactionId,
  ) async => (await _rows(
    'SELECT * FROM transaction_import_links '
    'WHERE transaction_id = ? AND deleted_at IS NULL ORDER BY id',
    [transactionId],
  )).map(readImportLink).toList();

  Future<List<import_domain.TransactionImportLink>> importLinksForTransactions(
    Iterable<String> transactionIds,
  ) async {
    final result = <import_domain.TransactionImportLink>[];
    for (final chunk in _chunkIds(transactionIds)) {
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await _rows(
        'SELECT * FROM transaction_import_links '
        'WHERE deleted_at IS NULL AND transaction_id IN ($placeholders) '
        'ORDER BY transaction_id, id',
        chunk,
      );
      result.addAll(rows.map(readImportLink));
    }
    return result;
  }

  Future<List<domain.LogicalTransaction>> findImportSimilarTransactions({
    required int startMs,
    required int endMs,
    required String kind,
    required String accountId,
    required String currencyCode,
    required int amountMinor,
  }) async => (await _rows(
    'SELECT * FROM transactions '
    'WHERE deleted_at IS NULL AND kind <> \'opening\' '
    'AND occurred_at >= ? AND occurred_at < ? '
    'AND kind = ? AND account_id = ? AND currency_code = ? '
    'AND amount_minor = ? ORDER BY occurred_at, id',
    [startMs, endMs, kind, accountId, currencyCode, amountMinor],
  )).map(readTransaction).toList();

  Future<List<domain.LogicalTransaction>> findImportSimilarTransactionsInRange({
    required int startMs,
    required int endMs,
    required String accountId,
  }) async => (await _rows(
    'SELECT * FROM transactions '
    'WHERE deleted_at IS NULL AND kind <> \'opening\' '
    'AND occurred_at >= ? AND occurred_at < ? AND account_id = ? '
    'ORDER BY occurred_at, id',
    [startMs, endMs, accountId],
  )).map(readTransaction).toList();

  Future<domain.LogicalTransaction?> transactionByOccurrence(
    String occurrenceId,
  ) async {
    final rows = await _rows(
      'SELECT * FROM transactions WHERE scheduled_occurrence_id = ?',
      [occurrenceId],
    );
    return rows.isEmpty ? null : readTransaction(rows.single);
  }

  Future<List<domain.LogicalTransaction>> liveTransactionsTouchingAccount(
    String accountId,
  ) async => (await _rows(
    "SELECT * FROM transactions WHERE deleted_at IS NULL AND (account_id = ? OR (kind = 'transfer' AND counter_account_id = ?)) ORDER BY occurred_at ASC, id ASC",
    [accountId, accountId],
  )).map(readTransaction).toList();

  Future<domain.Template?> template(String id) async {
    final rows = await _rows('SELECT * FROM templates WHERE id = ?', [id]);
    return rows.isEmpty ? null : readTemplate(rows.single);
  }

  Future<List<domain.Template>> templates({
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM templates ${includeDeleted ? '' : 'WHERE deleted_at IS NULL '}ORDER BY template_kind, sort_order, id',
  )).map(readTemplate).toList();

  Future<domain.Occurrence?> occurrence(String id) async {
    final rows = await _rows(
      'SELECT * FROM scheduled_occurrences WHERE id = ?',
      [id],
    );
    return rows.isEmpty ? null : readOccurrence(rows.single);
  }

  Future<domain.Occurrence?> occurrenceByKey(
    String templateId,
    LocalDate scheduledLocalDate,
    String slotKey,
  ) async {
    final rows = await _rows(
      'SELECT * FROM scheduled_occurrences WHERE template_id = ? AND scheduled_local_date = ? AND slot_key = ?',
      [templateId, scheduledLocalDate.toString(), slotKey],
    );
    return rows.isEmpty ? null : readOccurrence(rows.single);
  }

  Future<List<domain.Occurrence>> occurrences({
    String? templateId,
    bool includeDeleted = false,
    Set<domain.OccurrenceStatus>? statuses,
  }) async {
    final where = <String>[];
    final variables = <String>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (templateId != null) {
      where.add('template_id = ?');
      variables.add(templateId);
    }
    if (statuses != null) {
      if (statuses.isEmpty) return const [];
      final placeholders = List.filled(statuses.length, '?').join(',');
      where.add('status IN ($placeholders)');
      variables.addAll(statuses.map((status) => status.name));
    }
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} ';
    return (await _rows(
      'SELECT * FROM scheduled_occurrences ${clause}ORDER BY scheduled_at DESC, id DESC',
      variables,
    )).map(readOccurrence).toList();
  }

  Future<List<domain.Occurrence>> dueOccurrences(int nowMs) async =>
      (await _rows(
        "SELECT * FROM scheduled_occurrences WHERE deleted_at IS NULL AND status = 'pending' AND scheduled_at <= ? ORDER BY scheduled_at, id",
        [nowMs],
      )).map(readOccurrence).toList();

  Future<List<RowMetadata>> templateTagRelations(String templateId) async =>
      (await _rows(
        'SELECT * FROM template_tags WHERE template_id = ? AND deleted_at IS NULL ORDER BY id',
        [templateId],
      )).map(readMetadata).toList();

  Future<List<String>> templateTagIds(String templateId) async => (await _rows(
    'SELECT r.tag_id FROM template_tags r JOIN tags g ON g.id = r.tag_id WHERE r.template_id = ? AND r.deleted_at IS NULL AND g.deleted_at IS NULL ORDER BY r.tag_id',
    [templateId],
  )).map((row) => row.read<String>('tag_id')).toList();

  Future<List<domain.TagRelation>> templateTagLinks(String templateId) async =>
      (await _rows(
            'SELECT * FROM template_tags WHERE template_id = ? AND deleted_at IS NULL ORDER BY tag_id, id',
            [templateId],
          ))
          .map(
            (row) => domain.TagRelation(
              ownerId: templateId,
              tagId: row.read<String>('tag_id'),
              metadata: readMetadata(row),
            ),
          )
          .toList();

  Future<List<domain.TagRelation>> transactionTagLinks(
    String transactionId,
  ) async =>
      (await _rows(
            'SELECT * FROM transaction_tags WHERE transaction_id = ? AND deleted_at IS NULL ORDER BY tag_id, id',
            [transactionId],
          ))
          .map(
            (row) => domain.TagRelation(
              ownerId: transactionId,
              tagId: row.read<String>('tag_id'),
              metadata: readMetadata(row),
            ),
          )
          .toList();

  Future<List<String>> transactionTagIds(String transactionId) async =>
      (await _rows(
        'SELECT r.tag_id FROM transaction_tags r JOIN tags g ON g.id = r.tag_id WHERE r.transaction_id = ? AND r.deleted_at IS NULL AND g.deleted_at IS NULL ORDER BY r.tag_id',
        [transactionId],
      )).map((row) => row.read<String>('tag_id')).toList();

  Future<List<domain.TagRelation>> transactionTagLinksForTransactions(
    Iterable<String> transactionIds,
  ) async {
    final result = <domain.TagRelation>[];
    for (final chunk in _chunkIds(transactionIds)) {
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await _rows(
        'SELECT * FROM transaction_tags '
        'WHERE deleted_at IS NULL AND transaction_id IN ($placeholders) '
        'ORDER BY transaction_id, tag_id, id',
        chunk,
      );
      result.addAll(
        rows.map(
          (row) => domain.TagRelation(
            ownerId: row.read<String>('transaction_id'),
            tagId: row.read<String>('tag_id'),
            metadata: readMetadata(row),
          ),
        ),
      );
    }
    return result;
  }

  Future<domain.Tag?> tag(String id) async {
    final rows = await _rows('SELECT * FROM tags WHERE id = ?', [id]);
    return rows.isEmpty ? null : readTag(rows.single);
  }

  Future<List<domain.Tag>> tags({
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM tags ${includeDeleted ? '' : 'WHERE deleted_at IS NULL '}ORDER BY sort_order, id',
  )).map(readTag).toList();

  @override
  Future<List<AuditIssue>> auditIntegrityIssues() async {
    _ensureActive();
    final issues = <AuditIssue>[];
    for (final row in await _rows('PRAGMA foreign_key_check')) {
      final table = row.read<String>('table');
      issues.add(
        AuditIssue(
          'foreign_key',
          'Foreign key violation in $table: ${row.data}',
          repairable: table == 'account_balance_projections',
        ),
      );
    }
    for (final row in await _rows('PRAGMA integrity_check')) {
      final message = row.data.values.single.toString();
      if (message != 'ok') {
        issues.add(
          AuditIssue(
            'sqlite_integrity',
            message,
            repairable: message.contains('account_balance_projections'),
          ),
        );
      }
    }
    for (final (table, ownerTable, ownerKey) in [
      ('transaction_tags', 'transactions', 'transaction_id'),
      ('template_tags', 'templates', 'template_id'),
    ]) {
      final broken = await _rows(
        'SELECT r.id FROM $table r LEFT JOIN $ownerTable o ON o.id = r.$ownerKey LEFT JOIN tags g ON g.id = r.tag_id WHERE r.deleted_at IS NULL AND (o.id IS NULL OR o.deleted_at IS NOT NULL OR g.id IS NULL OR g.deleted_at IS NOT NULL)',
      );
      for (final row in broken) {
        issues.add(
          AuditIssue(
            'orphan_relation',
            '$table live relation points to a missing/deleted object: ${row.read<String>('id')}',
          ),
        );
      }
    }
    // P1 rows may already exist in a restored ledger. Audit their references
    // conservatively without implementing template or scheduling workflows.
    final invalidTemplates = await _rows(
      "SELECT t.id FROM templates t LEFT JOIN accounts a ON a.id = t.account_id "
      'LEFT JOIN accounts b ON b.id = t.counter_account_id '
      'LEFT JOIN transaction_categories c ON c.id = t.category_id '
      'LEFT JOIN transaction_categories p ON p.id = c.parent_id '
      "WHERE t.deleted_at IS NULL AND (a.id IS NULL OR a.deleted_at IS NOT NULL OR a.kind <> 'leaf' "
      'OR a.currency_code <> t.currency_code OR c.id IS NULL OR c.deleted_at IS NOT NULL '
      'OR c.kind <> t.transaction_kind OR c.level <> 2 OR p.id IS NULL OR p.level <> 1 '
      'OR p.deleted_at IS NOT NULL OR p.kind <> c.kind '
      "OR (t.transaction_kind = 'transfer' AND (b.id IS NULL OR b.deleted_at IS NOT NULL "
      "OR b.kind <> 'leaf' OR b.currency_code <> t.counter_currency_code)))",
    );
    for (final row in invalidTemplates) {
      issues.add(
        AuditIssue(
          'template_reference',
          'Live template has invalid references: ${row.read<String>('id')}',
        ),
      );
    }
    final invalidOccurrences = await _rows(
      'SELECT o.id FROM scheduled_occurrences o LEFT JOIN templates t ON t.id = o.template_id '
      "WHERE o.deleted_at IS NULL AND o.status IN ('pending', 'failed') AND (t.id IS NULL OR t.deleted_at IS NOT NULL)",
    );
    for (final row in invalidOccurrences) {
      issues.add(
        AuditIssue(
          'occurrence_reference',
          'Pending occurrence has invalid template: ${row.read<String>('id')}',
        ),
      );
    }
    return issues;
  }

  @override
  Future<LedgerAuditPage> auditPage(
    LedgerAuditCursor cursor, {
    required int limit,
  }) async {
    _ensureActive();
    if (limit <= 0 || limit > 1024) {
      throw ArgumentError.value(limit, 'limit', '审计页大小必须在 1～1024 之间。');
    }
    final issues = <AuditIssue>[];

    Future<_AuditTablePage<T>> readPage<T>({
      required String table,
      required String keyColumn,
      required String? after,
      required bool done,
      required T Function(QueryRow) map,
      required bool projection,
    }) async {
      if (done) {
        return _AuditTablePage<T>(items: const [], after: after, done: true);
      }
      final rows = await _rows(
        'SELECT * FROM "$table" '
        '${after == null ? '' : 'WHERE "$keyColumn" > ? '}'
        'ORDER BY "$keyColumn" ASC LIMIT ?',
        [?after, limit + 1],
      );
      final hasMore = rows.length > limit;
      final selected = hasMore ? rows.sublist(0, limit) : rows;
      final items = <T>[];
      for (final row in selected) {
        try {
          items.add(map(row));
        } catch (error) {
          issues.add(
            AuditIssue(
              'unreadable_row',
              '$table: $error',
              transactionId: table == 'transactions'
                  ? row.data['id']?.toString()
                  : null,
              repairable: projection,
            ),
          );
        }
      }
      final lastKey = selected.isEmpty
          ? after
          : selected.last.data[keyColumn]?.toString();
      return _AuditTablePage<T>(items: items, after: lastKey, done: !hasMore);
    }

    final accounts = await readPage(
      table: 'accounts',
      keyColumn: 'id',
      after: cursor.accountAfterId,
      done: cursor.accountsDone,
      map: readAccount,
      projection: false,
    );
    final categories = await readPage(
      table: 'transaction_categories',
      keyColumn: 'id',
      after: cursor.categoryAfterId,
      done: cursor.categoriesDone,
      map: readCategory,
      projection: false,
    );
    final tags = await readPage(
      table: 'tags',
      keyColumn: 'id',
      after: cursor.tagAfterId,
      done: cursor.tagsDone,
      map: readTag,
      projection: false,
    );
    final transactions = await readPage(
      table: 'transactions',
      keyColumn: 'id',
      after: cursor.transactionAfterId,
      done: cursor.transactionsDone,
      map: readTransaction,
      projection: false,
    );
    final projections = await readPage(
      table: 'account_balance_projections',
      keyColumn: 'account_id',
      after: cursor.projectionAfterId,
      done: cursor.projectionsDone,
      map: (row) => domain.BalanceProjection(
        row.read<String>('account_id'),
        row.read<int>('balance_minor'),
        row.read<int>('calculated_at'),
      ),
      projection: true,
    );
    final next = LedgerAuditCursor(
      accountAfterId: accounts.done ? cursor.accountAfterId : accounts.after,
      categoryAfterId: categories.done
          ? cursor.categoryAfterId
          : categories.after,
      tagAfterId: tags.done ? cursor.tagAfterId : tags.after,
      transactionAfterId: transactions.done
          ? cursor.transactionAfterId
          : transactions.after,
      projectionAfterId: projections.done
          ? cursor.projectionAfterId
          : projections.after,
      accountsDone: accounts.done,
      categoriesDone: categories.done,
      tagsDone: tags.done,
      transactionsDone: transactions.done,
      projectionsDone: projections.done,
    );
    return LedgerAuditPage(
      accounts: accounts.items,
      categories: categories.items,
      tags: tags.items,
      transactions: transactions.items,
      projections: projections.items,
      issues: issues,
      next: next.isComplete ? null : next,
    );
  }

  Future<LedgerSnapshot> auditSnapshot() async {
    _ensureActive();
    final accounts = <domain.Account>[];
    final categories = <domain.Category>[];
    final tags = <domain.Tag>[];
    final transactions = <domain.LogicalTransaction>[];
    final projections = <domain.BalanceProjection>[];
    final issues = [...await auditIntegrityIssues()];
    var cursor = LedgerAuditCursor.start;
    while (true) {
      final page = await auditPage(cursor, limit: ledgerAuditPageSize);
      issues.addAll(page.issues);
      accounts.addAll(page.accounts);
      categories.addAll(page.categories);
      tags.addAll(page.tags);
      transactions.addAll(page.transactions);
      projections.addAll(page.projections);
      final next = page.next;
      if (next == null) break;
      cursor = next;
    }
    return LedgerSnapshot(
      accounts: accounts,
      categories: categories,
      transactions: transactions,
      projections: projections,
      tags: tags,
      issues: issues,
    );
  }

  Future<List<QueryRow>> _rows(String sql, [List<Object?> values = const []]) {
    _ensureActive();
    return db
        .customSelect(
          sql,
          variables: values.map((value) => Variable<Object>(value)).toList(),
        )
        .get();
  }

  static Iterable<List<String>> _chunkIds(
    Iterable<String> ids, {
    int size = 400,
  }) sync* {
    final unique = <String>[];
    final seen = <String>{};
    for (final id in ids) {
      if (seen.add(id)) unique.add(id);
    }
    for (var offset = 0; offset < unique.length; offset += size) {
      final end = offset + size < unique.length ? offset + size : unique.length;
      yield unique.sublist(offset, end);
    }
  }

  Future<domain.Account?> account(String id) async {
    final rows = await _rows('SELECT * FROM accounts WHERE id = ?', [id]);
    return rows.isEmpty ? null : readAccount(rows.single);
  }

  Future<List<domain.Account>> accounts({
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM accounts ${includeDeleted ? '' : 'WHERE deleted_at IS NULL '}ORDER BY sort_order, id',
  )).map(readAccount).toList();

  Future<domain.Category?> category(String id) async {
    final rows = await _rows(
      'SELECT * FROM transaction_categories WHERE id = ?',
      [id],
    );
    return rows.isEmpty ? null : readCategory(rows.single);
  }

  Future<List<domain.Category>> categories({
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM transaction_categories ${includeDeleted ? '' : 'WHERE deleted_at IS NULL '}ORDER BY kind, sort_order, id',
  )).map(readCategory).toList();

  Future<domain.AppSetting?> setting(String key) async {
    final rows = await _rows(
      'SELECT * FROM app_settings WHERE setting_key = ? AND deleted_at IS NULL',
      [key],
    );
    return rows.isEmpty ? null : readSetting(rows.single);
  }

  Future<List<domain.AppSetting>> settings({
    bool includeDeleted = false,
  }) async => (await _rows(
    'SELECT * FROM app_settings ${includeDeleted ? '' : 'WHERE deleted_at IS NULL '}ORDER BY setting_key, id',
  )).map(readSetting).toList();

  Future<domain.OpeningTransaction?> opening(String accountId) async {
    final rows = await _rows(
      "SELECT * FROM transactions WHERE account_id = ? AND kind = 'opening'",
      [accountId],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return domain.OpeningTransaction(
      metadata: readMetadata(row),
      accountId: accountId,
      currencyCode: row.read<String>('currency_code'),
      amountMinor: row.read<int>('amount_minor'),
      occurredAt: row.read<int>('occurred_at'),
      utcOffsetMinutes: row.read<int>('utc_offset_minutes'),
      creationHash: row.read<String>('creation_hash'),
    );
  }

  Future<domain.BalanceProjection?> projection(String accountId) async {
    final rows = await _rows(
      'SELECT * FROM account_balance_projections WHERE account_id = ?',
      [accountId],
    );
    return rows.isEmpty
        ? null
        : domain.BalanceProjection(
            accountId,
            rows.single.read<int>('balance_minor'),
            rows.single.read<int>('calculated_at'),
          );
  }

  Future<List<RowMetadata>> transactionTagRelations(
    String transactionId,
  ) async => (await _rows(
    'SELECT * FROM transaction_tags WHERE transaction_id = ? AND deleted_at IS NULL',
    [transactionId],
  )).map(readMetadata).toList();

  Future<bool> isEmpty() async {
    _ensureActive();
    // No deleted_at filter: tombstones and orphan projections make a ledger nonempty.
    for (final table in db.allTables) {
      if ((await _rows('SELECT 1 FROM "${table.actualTableName}" LIMIT 1'))
          .isNotEmpty) {
        return false;
      }
    }
    return true;
  }

  Future<int> _count(String sql, List<String> args) async =>
      (await _rows(sql, args)).single.read<int>('n');

  Future<bool> accountCurrencyReferenced(String id) async {
    final transactions = await _count(
      'SELECT COUNT(*) AS n FROM transactions WHERE account_id = ? OR counter_account_id = ?',
      [id, id],
    );
    final templates = await _count(
      'SELECT COUNT(*) AS n FROM templates WHERE account_id = ? OR counter_account_id = ?',
      [id, id],
    );
    return transactions + templates > 0;
  }

  Future<ReferenceReport> accountReferences(String id) async {
    final args = [id, id];
    final ordinary = await _count(
      "SELECT COUNT(*) AS n FROM transactions WHERE deleted_at IS NULL AND kind <> 'opening' AND (account_id = ? OR counter_account_id = ?)",
      args,
    );
    final openings = await _count(
      "SELECT COUNT(*) AS n FROM transactions WHERE deleted_at IS NULL AND kind = 'opening' AND account_id = ?",
      [id],
    );
    final templates = await _count(
      'SELECT COUNT(*) AS n FROM templates WHERE deleted_at IS NULL AND (account_id = ? OR counter_account_id = ?)',
      args,
    );
    final pending = await _count(
      "SELECT COUNT(*) AS n FROM scheduled_occurrences o JOIN templates t ON t.id = o.template_id WHERE o.deleted_at IS NULL AND o.status IN ('pending','failed') AND (t.account_id = ? OR t.counter_account_id = ?)",
      args,
    );
    final children = await _count(
      'SELECT COUNT(*) AS n FROM accounts WHERE deleted_at IS NULL AND parent_id = ?',
      [id],
    );
    return ReferenceReport(
      transactions: ordinary,
      templates: templates,
      pendingOccurrences: pending,
      openings: openings,
      childAccounts: children,
    );
  }

  Future<ReferenceReport> categoryReferences(Set<String> ids) async {
    if (ids.isEmpty) return const ReferenceReport();
    final placeholders = List.filled(ids.length, '?').join(',');
    final tx = await _count(
      'SELECT COUNT(*) AS n FROM transactions WHERE deleted_at IS NULL AND category_id IN ($placeholders)',
      ids.toList(),
    );
    final templates = await _count(
      'SELECT COUNT(*) AS n FROM templates WHERE deleted_at IS NULL AND category_id IN ($placeholders)',
      ids.toList(),
    );
    final pending = await _count(
      "SELECT COUNT(*) AS n FROM scheduled_occurrences o JOIN templates t ON t.id = o.template_id WHERE o.deleted_at IS NULL AND o.status IN ('pending','failed') AND t.category_id IN ($placeholders)",
      ids.toList(),
    );
    return ReferenceReport(
      transactions: tx,
      templates: templates,
      pendingOccurrences: pending,
    );
  }

  Future<TagReferenceReport> tagReferences(String id) async {
    final transactions = await _count(
      'SELECT COUNT(*) AS n FROM transaction_tags r JOIN transactions t ON t.id = r.transaction_id WHERE r.tag_id = ? AND r.deleted_at IS NULL AND t.deleted_at IS NULL',
      [id],
    );
    final templates = await _count(
      'SELECT COUNT(*) AS n FROM template_tags r JOIN templates t ON t.id = r.template_id WHERE r.tag_id = ? AND r.deleted_at IS NULL AND t.deleted_at IS NULL',
      [id],
    );
    final orphanTransactions = await _count(
      'SELECT COUNT(*) AS n FROM transaction_tags r LEFT JOIN transactions t ON t.id = r.transaction_id WHERE r.tag_id = ? AND r.deleted_at IS NULL AND (t.id IS NULL OR t.deleted_at IS NOT NULL)',
      [id],
    );
    final orphanTemplates = await _count(
      'SELECT COUNT(*) AS n FROM template_tags r LEFT JOIN templates t ON t.id = r.template_id WHERE r.tag_id = ? AND r.deleted_at IS NULL AND (t.id IS NULL OR t.deleted_at IS NOT NULL)',
      [id],
    );
    return TagReferenceReport(
      transactions: transactions,
      templates: templates,
      orphanTransactionRelations: orphanTransactions,
      orphanTemplateRelations: orphanTemplates,
    );
  }
}
