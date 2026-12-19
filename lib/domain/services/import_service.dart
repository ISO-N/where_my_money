import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/account.dart';
import '../entities/attachment.dart';
import '../entities/category.dart';
import '../entities/import_config.dart';
import '../entities/import_models.dart';
import '../entities/logical_transaction.dart';
import '../entities/tag.dart';
import '../ports/id_generator.dart';
import '../ports/import_text_decoder.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_commands.dart';
import '../value_objects/revision.dart';
import '../value_objects/transaction_commands.dart';
import 'account_service.dart';
import 'category_service.dart';
import 'import_evaluator.dart';
import 'import_format_parser.dart';
import 'import_normalizer.dart';
import 'ledger_result.dart';
import 'tag_service.dart';
import 'tag_references.dart';
import 'transaction_mutation_support.dart';

final class ImportService {
  ImportService(
    this.unitOfWork, {
    required this.ids,
    required this.sourceReader,
    this.parser = const ImportFormatParser(),
  });

  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;
  final ImportSourceReader sourceReader;
  final ImportFormatParser parser;

  Future<Result<ImportDecodedSource, LedgerFailure>> decodeFile({
    required String privateFilePath,
    required String displayName,
    ImportTextEncoding? encoding,
  }) => ledgerResult(
    () => sourceReader.read(
      privateFilePath: privateFilePath,
      displayName: displayName,
      selectedEncoding: encoding,
    ),
  );

  ImportSourceFormat? detectFormat(
    ImportDecodedSource source, {
    ImportCustomCsvConfig? customConfig,
  }) {
    if (customConfig != null) return ImportSourceFormat.customCsv;
    return detectBuiltinImportFormat(source.text);
  }

  Future<Result<ImportParsedDocument, LedgerFailure>> parseDecoded({
    required ImportDecodedSource source,
    ImportSourceFormat? format,
    ImportCustomCsvConfig? customConfig,
  }) => ledgerResult(() async {
    final selected =
        format ??
        (customConfig != null
            ? ImportSourceFormat.customCsv
            : detectBuiltinImportFormat(source.text));
    if (selected == null) {
      throw const ImportFormatFailure(
        '无法根据表头识别内置格式；请选择 ezBookkeeping/WMM 格式，或配置通用自定义 CSV。',
        field: 'format',
      );
    }
    final timezone = await unitOfWork.run((tx) async {
      final setting = await tx.setting('ledger.timezone');
      if (setting == null) return 'Etc/UTC';
      final value = setting.value;
      return value is String ? value : 'Etc/UTC';
    });
    return parser.parse(
      source: source,
      format: selected,
      customConfig: customConfig,
      ledgerTimezone: timezone,
    );
  });

  Future<Result<ImportParsedDocument, LedgerFailure>> parseFile({
    required String privateFilePath,
    required String displayName,
    ImportTextEncoding? encoding,
    ImportSourceFormat? format,
    ImportCustomCsvConfig? customConfig,
  }) => ledgerResult(() async {
    final source = await sourceReader.read(
      privateFilePath: privateFilePath,
      displayName: displayName,
      selectedEncoding: encoding,
    );
    final selected =
        format ??
        (customConfig != null
            ? ImportSourceFormat.customCsv
            : detectBuiltinImportFormat(source.text));
    if (selected == null) {
      throw const ImportFormatFailure(
        '无法根据表头识别内置格式；请选择 ezBookkeeping/WMM 格式，或配置通用自定义 CSV。',
        field: 'format',
      );
    }
    final timezone = await unitOfWork.run((tx) async {
      final setting = await tx.setting('ledger.timezone');
      if (setting == null) return 'Etc/UTC';
      final value = setting.value;
      return value is String ? value : 'Etc/UTC';
    });
    return parser.parse(
      source: source,
      format: selected,
      customConfig: customConfig,
      ledgerTimezone: timezone,
    );
  });

  Future<Result<ImportMappingSuggestion, LedgerFailure>> suggestMapping(
    ImportParsedDocument document, {
    ImportMapping? baseMapping,
  }) => ledgerResult(
    () => unitOfWork.run(
      (tx) => suggestImportMappingInTransaction(
        tx,
        document,
        baseMapping: baseMapping ?? ImportMapping(),
      ),
    ),
  );

  Future<Result<ImportPreflightReport, LedgerFailure>> preflight(
    ImportParsedDocument document,
    ImportMapping mapping,
  ) => ledgerResult(
    () => unitOfWork.run(
      (tx) => evaluateImportInTransaction(tx, document, mapping),
    ),
  );

  Future<Result<ImportCommitResult, LedgerFailure>> commit(
    ImportCommitCommand command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) => _commitInTransaction(tx, command)),
  );

  Future<Result<List<ImportBatch>, LedgerFailure>> listBatches() =>
      ledgerResult(() => unitOfWork.run((tx) => tx.importBatches()));

  Future<Result<ImportBatch?, LedgerFailure>> getBatch(String batchId) =>
      ledgerResult(() => unitOfWork.run((tx) => tx.importBatch(batchId)));

  Future<Result<ImportBatchRevertPreview, LedgerFailure>> previewRevert(
    String batchId,
  ) => ledgerResult(
    () => unitOfWork.run((tx) => _previewRevertInTransaction(tx, batchId)),
  );

  Future<Result<ImportRevertResult, LedgerFailure>> revert(
    ImportRevertCommand command,
  ) => ledgerResult(
    () => unitOfWork.run((tx) => _revertInTransaction(tx, command)),
  );

  Future<ImportCommitResult> _commitInTransaction(
    LedgerTx tx,
    ImportCommitCommand command,
  ) async {
    UuidV7.parse(command.batchId);
    final document = command.document;
    final format = document.format;
    if (format == null) {
      throw const ImportFormatFailure('尚未选择或识别导入格式。', field: 'format');
    }
    final existing = await tx.importBatch(command.batchId);
    if (existing != null) {
      if (existing.status != ImportBatchStatus.committed) {
        throw const IdempotencyConflict('该批次 UUID 已用于已撤销批次，不能复用为新的导入提交。');
      }
      Map<String, Object?> stored;
      try {
        final decoded = jsonDecode(existing.configurationJson);
        if (decoded is! Map) {
          throw const FormatException('导入批次配置不是 JSON 对象。');
        }
        stored = Map<String, Object?>.from(decoded);
      } on FormatException catch (error) {
        throw IntegrityFailure('已存导入批次配置已损坏或格式无效。', cause: error);
      }
      if (existing.sourceFileSha256 != document.sha256 ||
          existing.sourceFormat != format.wireName ||
          existing.sourceEncoding != document.encoding.wireName ||
          stored['preflightToken'] != command.expectedPlanToken) {
        throw const IdempotencyConflict('同一批次 UUID 已用于另一份文件或另一组导入配置。');
      }
      final links = await tx.importLinksForBatch(
        command.batchId,
        includeDeleted: true,
      );
      return ImportCommitResult(
        batch: existing,
        createdTransactionIds: [
          for (final link in links)
            if (link.createdTransaction) link.transactionId,
        ],
        linkedTransactionIds: [
          for (final link in links)
            if (!link.createdTransaction) link.transactionId,
        ],
        skippedSourceRows: existing.skippedSourceRowCount,
        excludedSourceRows: existing.excludedSourceRowCount,
        alreadyCommitted: true,
      );
    }

    final report = await evaluateImportInTransaction(
      tx,
      document,
      command.mapping,
    );
    if (report.planToken != command.expectedPlanToken) {
      throw const ImportPreviewStale(
        '预检后账户、规则、来源链接或相关 revision 已发生变化；整批未写入，请重新预检后再提交。',
      );
    }
    if (!report.canCommit) {
      throw const ValidationFailure(
        '预检仍存在阻断项或待裁决的相似交易，整批未写入；请先处理并重新预检。',
        field: 'preflight',
      );
    }
    final drafts = {for (final draft in document.rows) draft.rowKey: draft};
    final readyCreate = report.rows
        .where((row) => row.action == ImportRowAction.readyCreate)
        .toList();
    final readyLink = report.rows
        .where((row) => row.action == ImportRowAction.readyLink)
        .toList();
    final createdTransactions = readyCreate.length;
    final linkedTransactions = readyLink.length;
    final skipped = report.summary.definiteDuplicates;
    final excluded = report.summary.excluded;
    if (createdTransactions + linkedTransactions + skipped + excluded !=
        document.rows.length) {
      throw const IntegrityFailure('导入预检动作计数与来源行数不一致。');
    }
    final normalizedDisplayName = document.displayName
        .replaceAll('\\', '/')
        .trim();
    final separator = normalizedDisplayName.lastIndexOf('/');
    final fileName =
        (separator < 0
                ? normalizedDisplayName
                : normalizedDisplayName.substring(separator + 1))
            .trim();
    if (fileName.isEmpty ||
        fileName.runes.length > 255 ||
        fileName.contains(String.fromCharCode(0))) {
      throw const ValidationFailure(
        '来源文件显示名必须为 1～255 个字符且不能包含空字符。',
        field: 'fileName',
      );
    }
    final batchTimezone = resolveImportBatchTimezone(document, command.mapping);
    final configurationJson = jsonEncode({
      'schemaVersion': 1,
      'sourceFormat': format.wireName,
      'encoding': document.encoding.wireName,
      'timezone': batchTimezone,
      'formatConfigurationSha256': _sha256Json(document.configuration),
      'mappingSha256': _sha256Json(_commitMappingPayload(command.mapping)),
      'preflightToken': report.planToken,
      'summary': {
        'created': createdTransactions,
        'linked': linkedTransactions,
        'skipped': skipped,
        'excluded': excluded,
      },
    });
    if (configurationJson.runes.length < 2 ||
        configurationJson.runes.length > 262144) {
      throw const ValidationFailure(
        '导入批次配置摘要超过 262144 个字符上限。',
        field: 'configuration',
      );
    }

    final stamp = await _prepareImportStamp(tx, report);
    final createdAccountIds = <String, String>{};
    for (final key in _usedNewAccountKeys(
      readyCreate,
      drafts,
      command.mapping,
    )) {
      final spec = command.mapping.newAccounts[key]!;
      createdAccountIds[key] = await createAccountInTransaction(
        tx,
        ids,
        CreateAccountWithOpening(
          details: AccountDetails(
            name: spec.name,
            currencyCode: spec.currencyCode,
            accountType: _accountType(spec.accountType),
            nature: _accountNature(spec.nature),
            iconKey: spec.iconKey,
            colorArgb: spec.colorArgb,
            includeInStatistics: spec.includeInStatistics,
            note: spec.note,
          ),
          occurredAt: spec.openingOccurredAt,
          openingAmountMinor: spec.openingAmountMinor,
          utcOffsetMinutes: spec.openingUtcOffsetMinutes,
        ),
        stamp: stamp,
      );
    }

    final createdCategoryIds = <String, String>{};
    final usedCategories = _usedNewCategoryKeys(
      readyCreate,
      drafts,
      command.mapping,
    );
    final parentFirst = [
      for (final key in usedCategories)
        if (command.mapping.newCategories[key]!.parentId == null &&
            command.mapping.newCategories[key]!.newParentKey == null)
          key,
      for (final key in usedCategories)
        if (command.mapping.newCategories[key]!.parentId != null ||
            command.mapping.newCategories[key]!.newParentKey != null)
          key,
    ];
    for (final key in parentFirst) {
      final spec = command.mapping.newCategories[key]!;
      final parentId =
          spec.parentId ??
          (spec.newParentKey == null
              ? null
              : createdCategoryIds[spec.newParentKey!]);
      if (spec.newParentKey != null && parentId == null) {
        throw const InvalidCategory('同时新建的一级父类尚未创建，无法创建二级分类。');
      }
      createdCategoryIds[key] = await createCategoryInTransaction(
        tx,
        ids,
        CategoryDetails(
          name: spec.name,
          kind: spec.kind,
          parentId: parentId,
          iconKey: spec.iconKey,
          colorArgb: spec.colorArgb,
          note: spec.note,
        ),
        stamp,
      );
    }

    final createdTagIds = <String, String>{};
    final usedTagKeys = _usedNewTagKeys(readyCreate, drafts, command.mapping);
    for (final key in usedTagKeys.toList()..sort()) {
      final name = command.mapping.newTags[key]!;
      createdTagIds[key] = await createTagInTransaction(
        tx,
        ids,
        TagDetails(name: name),
        stamp,
      );
    }

    final batch = ImportBatch(
      metadata: RowMetadata(
        id: command.batchId,
        createdAt: stamp.timeMs,
        updatedAt: stamp.timeMs,
        revision: 1,
      ),
      sourceFormat: format.wireName,
      parserVersion: importParserVersion,
      normalizationVersion: importNormalizationVersion,
      sourceFileSha256: document.sha256,
      sourceFileBytes: document.byteLength,
      sourceFileName: fileName,
      sourceEncoding: document.encoding.wireName,
      sourceTimezone: batchTimezone,
      configurationJson: configurationJson,
      status: ImportBatchStatus.committed,
      sourceRowCount: document.rows.length,
      createdTransactionCount: createdTransactions,
      linkedExistingTransactionCount: linkedTransactions,
      emittedTransactionCount: createdTransactions + linkedTransactions,
      skippedSourceRowCount: skipped,
      excludedSourceRowCount: excluded,
    );
    await tx.insertImportBatch(batch, stamp);

    final createdIds = <String>[];
    final linkedIds = <String>[];
    final delta = <String, BigInt>{};
    final policy = await loadTransactionEditScopePolicy(tx);
    for (final row in readyCreate) {
      final draft = drafts[row.rowKey]!;
      final accountKey = ImportScenarioKey.account(
        draft.accountName!,
        draft.currencyCode!,
      );
      final accountId = row.accountId ?? createdAccountIds[accountKey];
      if (accountId == null) {
        throw const IntegrityFailure('导入交易缺少已解析账户。');
      }
      String? counterAccountId;
      if (draft.kind == ImportRowKind.transfer) {
        final counterKey = ImportScenarioKey.account(
          draft.counterAccountName!,
          draft.counterCurrencyCode!,
        );
        counterAccountId =
            row.counterAccountId ?? createdAccountIds[counterKey];
        if (counterAccountId == null) {
          throw const IntegrityFailure('导入转账缺少已解析对方账户。');
        }
      }
      final categoryKey = ImportScenarioKey.category(
        draft.kind,
        draft.categoryParentName!,
        draft.categoryChildName!,
      );
      final categoryId = row.categoryId ?? createdCategoryIds[categoryKey];
      if (categoryId == null) {
        throw const IntegrityFailure('导入交易缺少已解析分类。');
      }
      final tagIds = <String>{};
      for (final tagName in draft.tagNames) {
        final key = ImportScenarioKey.tag(tagName);
        final tagId = row.tagIdsByName[key] ?? createdTagIds[key];
        if (tagId == null) {
          throw const IntegrityFailure('导入交易缺少已解析标签。');
        }
        tagIds.add(tagId);
      }
      final details = TransactionDetails(
        kind: _transactionKind(draft.kind),
        accountId: accountId,
        currencyCode: draft.currencyCode!,
        amountMinor: draft.amountMinor!,
        counterAccountId: counterAccountId,
        counterCurrencyCode: draft.kind == ImportRowKind.transfer
            ? draft.counterCurrencyCode
            : null,
        counterAmountMinor: draft.kind == ImportRowKind.transfer
            ? draft.counterAmountMinor
            : null,
        categoryId: categoryId,
        occurredAt: row.occurredAt!,
        utcOffsetMinutes: row.utcOffsetMinutes!,
        note: draft.note,
      );
      await validateTransactionInTransaction(tx, details);
      if (tagIds.isNotEmpty) {
        await validateTagSelection(tx, tagIds);
      }
      await requireTransactionEditable(tx, policy, details);
      final transactionId = ids.generate().value;
      final next = LogicalTransaction(
        metadata: RowMetadata(
          id: transactionId,
          createdAt: stamp.timeMs,
          updatedAt: stamp.timeMs,
          revision: 1,
        ),
        details: details,
        creationHash: transactionCreationHash(
          transactionId,
          details,
          tagIds: tagIds,
        ),
      );
      await tx.insertTransaction(next, stamp);
      for (final tagId in tagIds.toList()..sort()) {
        await tx.insertTransactionTag(
          ids.generate().value,
          transactionId,
          tagId,
          stamp,
        );
      }
      final fingerprint = importContentFingerprintHash(
        kind: details.kind.name,
        occurredAtMs: details.occurredAt,
        accountId: details.accountId,
        currencyCode: details.currencyCode,
        amountMinor: details.amountMinor,
        counterAccountId: details.counterAccountId,
        counterCurrencyCode: details.counterCurrencyCode,
        counterAmountMinor: details.counterAmountMinor,
      );
      await tx.insertImportLink(
        TransactionImportLink(
          metadata: RowMetadata(
            id: ids.generate().value,
            createdAt: stamp.timeMs,
            updatedAt: stamp.timeMs,
            revision: 1,
          ),
          batchId: batch.id,
          transactionId: transactionId,
          sourceIdentityHash: row.sourceIdentityHash!,
          effectKey: row.effectKey!,
          contentFingerprintHash: fingerprint,
          createdTransaction: true,
        ),
        stamp,
      );
      addContributionDelta(delta, null, next);
      createdIds.add(transactionId);
    }

    for (final row in readyLink) {
      final target = await tx.transaction(row.linkTransactionId!);
      if (target == null || target.metadata.isDeleted) {
        throw const ImportPreviewStale('预检后相似交易已被删除，整批未写入，请重新预检。');
      }
      if (target.metadata.revision != row.linkExpectedRevision) {
        throw const ImportPreviewStale('预检后相似交易 revision 已变化，整批未写入，请重新预检。');
      }
      await requireTransactionEditable(tx, policy, target.details);
      await tx.insertImportLink(
        TransactionImportLink(
          metadata: RowMetadata(
            id: ids.generate().value,
            createdAt: stamp.timeMs,
            updatedAt: stamp.timeMs,
            revision: 1,
          ),
          batchId: batch.id,
          transactionId: target.id,
          sourceIdentityHash: row.sourceIdentityHash!,
          effectKey: row.effectKey!,
          contentFingerprintHash: row.contentFingerprintHash!,
          createdTransaction: false,
        ),
        stamp,
      );
      linkedIds.add(target.id);
    }

    final balances = await computeFinalBalances(tx, delta);
    await writeFinalBalances(tx, balances, stamp);
    await ensureAuditClean(tx, 'Import commit');
    return ImportCommitResult(
      batch: batch,
      createdTransactionIds: createdIds,
      linkedTransactionIds: linkedIds,
      skippedSourceRows: skipped,
      excludedSourceRows: excluded,
      alreadyCommitted: false,
    );
  }

  Future<MutationStamp> _prepareImportStamp(
    LedgerTx tx,
    ImportPreflightReport report,
  ) async {
    final existing = <RowMetadata>[];
    final accountIds = <String>{};
    final categoryIds = <String>{};
    final tagIds = <String>{};
    for (final row in report.rows) {
      if (row.action != ImportRowAction.readyCreate &&
          row.action != ImportRowAction.readyLink) {
        continue;
      }
      if (row.accountId != null) accountIds.add(row.accountId!);
      if (row.counterAccountId != null) {
        accountIds.add(row.counterAccountId!);
      }
      if (row.categoryId != null) categoryIds.add(row.categoryId!);
      tagIds.addAll(row.tagIdsByName.values);
      if (row.linkTransactionId != null) {
        final target = await tx.transaction(row.linkTransactionId!);
        if (target != null) existing.add(target.metadata);
      }
    }
    for (final id in accountIds) {
      final account = await tx.account(id);
      if (account != null) existing.add(account.metadata);
      final opening = await tx.opening(id);
      if (opening != null) existing.add(opening.metadata);
    }
    for (final id in categoryIds) {
      final category = await tx.category(id);
      if (category != null) {
        existing.add(category.metadata);
        final parentId = category.details.parentId;
        if (parentId != null) {
          final parent = await tx.category(parentId);
          if (parent != null) existing.add(parent.metadata);
        }
      }
    }
    for (final id in tagIds) {
      final tag = await tx.tag(id);
      if (tag != null) existing.add(tag.metadata);
    }
    for (final key in const ['edit_scope', 'ledger.timezone']) {
      final setting = await tx.setting(key);
      if (setting != null) existing.add(setting.metadata);
    }
    return tx.prepareMutation(existing);
  }

  Future<ImportBatchRevertPreview> _previewRevertInTransaction(
    LedgerTx tx,
    String batchId,
  ) async {
    UuidV7.parse(batchId);
    final batch = await tx.importBatch(batchId);
    if (batch == null) {
      throw const ReferenceNotFound('导入批次不存在。', field: 'batch');
    }
    final links = await tx.importLinksForBatch(batchId, includeDeleted: true);
    final blockers = <String>[];
    if (batch.status == ImportBatchStatus.reverted) {
      blockers.add('该批次已撤销，无需重复操作。');
    }
    final policy = await loadTransactionEditScopePolicy(tx);
    final items = <ImportBatchTransactionPreview>[];
    for (final link in links) {
      final transaction = await tx.transaction(link.transactionId);
      final live = transaction != null && !transaction.metadata.isDeleted;
      final tags = <String>[];
      if (transaction != null && !transaction.metadata.isDeleted) {
        for (final tagId in await tx.transactionTagIds(transaction.id)) {
          tags.add((await tx.tag(tagId))?.details.name ?? tagId);
        }
      }
      final attachments =
          transaction != null &&
              !transaction.metadata.isDeleted &&
              link.createdTransaction
          ? await tx.attachments(transactionId: transaction.id)
          : const <Attachment>[];
      final allLinks =
          transaction != null &&
              !transaction.metadata.isDeleted &&
              link.createdTransaction
          ? await tx.importLinksForTransaction(transaction.id)
          : const <TransactionImportLink>[];
      final otherLinks = allLinks
          .where((candidate) => candidate.batchId != batch.id)
          .length;
      final modified =
          link.createdTransaction && live && transaction.metadata.revision > 1;
      items.add(
        ImportBatchTransactionPreview(
          link: link,
          transaction: transaction,
          tags: tags,
          liveAttachmentCount: attachments.length,
          otherBatchLinkCount: otherLinks,
          manuallyModified: modified,
        ),
      );
      if (link.createdTransaction &&
          live &&
          batch.status == ImportBatchStatus.committed) {
        if (attachments.isNotEmpty) {
          blockers.add(
            '交易 ${transaction.id} 仍有 ${attachments.length} 个存活附件，不能整批撤销。',
          );
        }
        if (otherLinks > 0) {
          blockers.add('交易 ${transaction.id} 已被后续批次再次链接，不能整批撤销。');
        }
        final accountIds = {
          transaction.details.accountId,
          if (transaction.details.counterAccountId != null)
            transaction.details.counterAccountId!,
        };
        final accounts = <Account?>[
          for (final id in accountIds) await tx.account(id),
        ];
        if (!policy.allows(transaction.details, accounts)) {
          blockers.add(
            '交易 ${transaction.id} 超出本地可编辑范围“${policy.scope.label}”，撤销会被阻止。',
          );
        }
      }
    }
    return ImportBatchRevertPreview(
      batch: batch,
      transactions: items,
      blockingReasons: blockers,
    );
  }

  Future<ImportRevertResult> _revertInTransaction(
    LedgerTx tx,
    ImportRevertCommand command,
  ) async {
    UuidV7.parse(command.batchId);
    final batch = await tx.importBatch(command.batchId);
    if (batch == null) {
      throw const ReferenceNotFound('导入批次不存在。', field: 'batch');
    }
    if (batch.status == ImportBatchStatus.reverted) {
      return ImportRevertResult(
        batch: batch,
        revertedTransactionIds: const [],
        removedLinkCount: 0,
        alreadyReverted: true,
      );
    }
    if (batch.metadata.revision != command.expectedBatchRevision) {
      throw const RevisionConflict('导入批次在预览后已变化，请重新预览撤销。');
    }
    final links = await tx.importLinksForBatch(command.batchId);
    final blockers = <String>[];
    String? scopeError;
    final policy = await loadTransactionEditScopePolicy(tx);
    final existingMetadata = <RowMetadata>[
      batch.metadata,
      ...links.map((link) => link.metadata),
    ];
    final delta = <String, BigInt>{};
    final toDelete = <(LogicalTransaction, List<RowMetadata>)>[];
    for (final link in links) {
      final target = await tx.transaction(link.transactionId);
      if (!link.createdTransaction) continue;
      if (target == null || target.metadata.isDeleted) continue;
      final attachments = await tx.attachments(transactionId: target.id);
      if (attachments.isNotEmpty) {
        blockers.add('交易 ${target.id} 仍有 ${attachments.length} 个存活附件，不能整批撤销。');
      }
      final others = (await tx.importLinksForTransaction(target.id))
          .where((candidate) => candidate.batchId != batch.id)
          .toList();
      if (others.isNotEmpty) {
        blockers.add('交易 ${target.id} 已被后续批次再次链接，不能整批撤销。');
      }
      if (!policy.allows(target.details, <Account?>[
        await tx.account(target.details.accountId),
        if (target.details.counterAccountId != null)
          await tx.account(target.details.counterAccountId!),
      ])) {
        scopeError ??=
            '交易 ${target.id} 超出本地可编辑范围“${policy.scope.label}”，整批撤销未执行。';
      }
      final expected = command.expectedTransactionRevisions[target.id];
      if (expected == null || expected != target.metadata.revision) {
        throw RevisionConflict(
          '交易 ${target.id} 的 revision 已变化（当前 ${target.metadata.revision}），请重新预览撤销。',
        );
      }
      final tags = await tx.transactionTagRelations(target.id);
      existingMetadata
        ..add(target.metadata)
        ..addAll(tags);
      addContributionDelta(delta, target, null);
      toDelete.add((target, tags));
    }
    if (scopeError != null) {
      throw TransactionEditScopeRestricted(scopeError);
    }
    if (blockers.isNotEmpty) {
      throw ImportRevertBlocked(blockers.join('；'));
    }
    final stamp = tx.prepareMutation(existingMetadata);
    for (final link in links) {
      await tx.deleteImportLink(link, Revision(link.metadata.revision), stamp);
    }
    final deletedIds = <String>[];
    for (final (target, tags) in toDelete) {
      await tx.deleteTransaction(
        target,
        Revision(target.metadata.revision),
        stamp,
      );
      for (final relation in tags) {
        await tx.deleteTransactionTag(relation, stamp);
      }
      deletedIds.add(target.id);
    }
    final balances = await computeFinalBalances(tx, delta);
    await writeFinalBalances(tx, balances, stamp);
    await tx.updateImportBatchStatus(
      batch,
      ImportBatchStatus.reverted,
      Revision(batch.metadata.revision),
      stamp,
    );
    await ensureAuditClean(tx, 'Import batch revert');
    final updated = (await tx.importBatch(batch.id))!;
    return ImportRevertResult(
      batch: updated,
      revertedTransactionIds: deletedIds,
      removedLinkCount: links.length,
      alreadyReverted: false,
    );
  }
}

List<String> _usedNewAccountKeys(
  List<ImportPreflightRow> rows,
  Map<String, ImportRowDraft> drafts,
  ImportMapping mapping,
) {
  final keys = <String>{};
  for (final row in rows) {
    final draft = drafts[row.rowKey]!;
    if (draft.accountName != null && draft.currencyCode != null) {
      final key = ImportScenarioKey.account(
        draft.accountName!,
        draft.currencyCode!,
      );
      if (mapping.newAccounts.containsKey(key)) keys.add(key);
    }
    if (draft.kind == ImportRowKind.transfer &&
        draft.counterAccountName != null &&
        draft.counterCurrencyCode != null) {
      final key = ImportScenarioKey.account(
        draft.counterAccountName!,
        draft.counterCurrencyCode!,
      );
      if (mapping.newAccounts.containsKey(key)) keys.add(key);
    }
  }
  return keys.toList()..sort();
}

Set<String> _usedNewCategoryKeys(
  List<ImportPreflightRow> rows,
  Map<String, ImportRowDraft> drafts,
  ImportMapping mapping,
) {
  final keys = <String>{};
  void add(String key) {
    if (!mapping.newCategories.containsKey(key) || !keys.add(key)) return;
    final spec = mapping.newCategories[key]!;
    if (spec.parentId != null) return;
    final parentKey = spec.newParentKey;
    if (parentKey != null) add(parentKey);
  }

  for (final row in rows) {
    final draft = drafts[row.rowKey]!;
    if (draft.categoryParentName == null || draft.categoryChildName == null) {
      continue;
    }
    add(
      ImportScenarioKey.category(
        draft.kind,
        draft.categoryParentName!,
        draft.categoryChildName!,
      ),
    );
  }
  return keys;
}

Set<String> _usedNewTagKeys(
  List<ImportPreflightRow> rows,
  Map<String, ImportRowDraft> drafts,
  ImportMapping mapping,
) {
  final keys = <String>{};
  for (final row in rows) {
    final draft = drafts[row.rowKey]!;
    for (final name in draft.tagNames) {
      final key = ImportScenarioKey.tag(name);
      if (mapping.newTags.containsKey(key) && row.tagIdsByName[key] == null) {
        keys.add(key);
      }
    }
  }
  return keys;
}

TransactionKind _transactionKind(ImportRowKind kind) => switch (kind) {
  ImportRowKind.income => TransactionKind.income,
  ImportRowKind.expense => TransactionKind.expense,
  ImportRowKind.transfer => TransactionKind.transfer,
  _ => TransactionKind.expense,
};

String _sha256Json(Object? value) =>
    sha256.convert(utf8.encode(canonicalizeImportJson(value))).toString();

Map<String, Object?> _commitMappingPayload(ImportMapping mapping) => {
  ...serializeImportMapping(mapping),
  'excludedRowKeys': mapping.excludedRowKeys.toList()..sort(),
  'duplicateDecisions': {
    for (final entry in mapping.duplicateDecisions.entries)
      entry.key: {
        'action': entry.value.action.name,
        'transaction': entry.value.existingTransactionId,
        'revision': entry.value.expectedRevision,
      },
  },
};

AccountType _accountType(ImportAccountType type) => switch (type) {
  ImportAccountType.cash => AccountType.cash,
  ImportAccountType.bank => AccountType.bank,
  ImportAccountType.creditCard => AccountType.creditCard,
  ImportAccountType.investment => AccountType.investment,
  ImportAccountType.receivable => AccountType.receivable,
  ImportAccountType.payable => AccountType.payable,
  ImportAccountType.other => AccountType.other,
};

AccountNature _accountNature(ImportAccountNature nature) => switch (nature) {
  ImportAccountNature.asset => AccountNature.asset,
  ImportAccountNature.liability => AccountNature.liability,
};
