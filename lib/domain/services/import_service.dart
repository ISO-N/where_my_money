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
      final createdIds = [
        for (final link in links)
          if (link.createdTransaction) link.transactionId,
      ];
      final createdIdSet = createdIds.toSet();
      final linkedIds = <String>[];
      final seenLinkedIds = <String>{};
      for (final link in links) {
        if (!link.createdTransaction &&
            !createdIdSet.contains(link.transactionId) &&
            seenLinkedIds.add(link.transactionId)) {
          linkedIds.add(link.transactionId);
        }
      }
      return ImportCommitResult(
        batch: existing,
        createdTransactionIds: createdIds,
        linkedTransactionIds: linkedIds,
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
    final readyCreateEffects = <_ImportEffectWork>[
      for (final row in report.rows)
        if (row.action == ImportRowAction.readyCreate)
          for (final effect in row.effectiveEffects)
            if (effect.action == ImportRowAction.readyCreate)
              _ImportEffectWork(row: row, effect: effect),
    ];
    final readyLinkEffects = <_ImportEffectWork>[
      for (final row in report.rows)
        if (row.action == ImportRowAction.readyLink ||
            row.action == ImportRowAction.readyCreate)
          for (final effect in row.effectiveEffects)
            if (effect.action == ImportRowAction.readyLink)
              _ImportEffectWork(row: row, effect: effect),
    ];
    final createdGroups = <String>{};
    for (final work in readyCreateEffects) {
      if (!work.effect.primaryInGroup) continue;
      createdGroups.add(_effectGroupKey(work));
    }
    final createdTransactions = createdGroups.length;
    final linkedTransactions = {
      for (final work in readyLinkEffects) work.effect.linkTransactionId!,
    }.length;
    final skipped = report.summary.definiteDuplicates;
    final excluded = report.summary.excluded;
    final accountedRows = report.rows
        .where(
          (row) =>
              row.action == ImportRowAction.readyCreate ||
              row.action == ImportRowAction.readyLink ||
              row.action == ImportRowAction.definiteDuplicate ||
              row.action == ImportRowAction.excluded,
        )
        .length;
    if (accountedRows != document.rows.length) {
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
      readyCreateEffects,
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
      readyCreateEffects,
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
    final usedTagKeys = _usedNewTagKeys(
      readyCreateEffects,
      drafts,
      command.mapping,
    );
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
    final seenLinkedIds = <String>{};
    final delta = <String, BigInt>{};
    final policy = await loadTransactionEditScopePolicy(tx);
    final linkedTargetIds = {
      for (final work in readyLinkEffects) work.effect.linkTransactionId!,
    };
    final linkedTargets = {
      for (final target in await tx.transactionsByIds(linkedTargetIds))
        target.id: target,
    };
    final knownAccounts = {
      for (final account in await tx.accounts(includeDeleted: true))
        account.id: account,
    };
    final knownCategories = {
      for (final category in await tx.categories(includeDeleted: true))
        category.id: category,
    };
    final knownTags = {
      for (final tag in await tx.tags(includeDeleted: true)) tag.id: tag,
    };
    final involvedAccountIds = <String>{};
    involvedAccountIds.addAll(createdAccountIds.values);
    for (final work in readyCreateEffects) {
      if (work.effect.accountId != null) {
        involvedAccountIds.add(work.effect.accountId!);
      }
      if (work.effect.counterAccountId != null) {
        involvedAccountIds.add(work.effect.counterAccountId!);
      }
    }
    for (final target in linkedTargets.values) {
      involvedAccountIds.add(target.details.accountId);
      if (target.details.counterAccountId != null) {
        involvedAccountIds.add(target.details.counterAccountId!);
      }
    }
    final knownOpenings = <String, LogicalTransaction>{};
    for (final accountId in involvedAccountIds) {
      final opening = await tx.opening(accountId);
      if (opening != null) {
        knownOpenings[accountId] = openingAsTransaction(opening);
      }
    }

    final transactionRows = <LogicalTransaction>[];
    final tagRows = <TransactionTagInsert>[];
    final linkRows = <TransactionImportLink>[];
    final groups = <String, List<_ImportEffectWork>>{};
    for (final work in readyCreateEffects) {
      groups.putIfAbsent(_effectGroupKey(work), () => []).add(work);
    }
    for (final entry in groups.entries) {
      final works = entry.value;
      final primaryWork = works.firstWhere(
        (work) => work.effect.primaryInGroup,
        orElse: () => works.first,
      );
      final effect = primaryWork.effect;
      final draft = drafts[primaryWork.row.rowKey]!;
      final accountKey = effect.accountScenarioKey;
      final accountId =
          effect.accountId ??
          (accountKey == null ? null : createdAccountIds[accountKey]);
      if (accountId == null) {
        throw const IntegrityFailure('导入交易缺少已解析账户。');
      }
      String? counterAccountId;
      if (effect.kind == ImportRowKind.transfer) {
        final counterKey = effect.counterAccountScenarioKey;
        counterAccountId =
            effect.counterAccountId ??
            (counterKey == null ? null : createdAccountIds[counterKey]);
        if (counterAccountId == null) {
          throw const IntegrityFailure('导入转账缺少已解析对方账户。');
        }
      }
      final categoryKey = effect.categoryScenarioKey;
      final categoryId =
          effect.categoryId ??
          (categoryKey == null ? null : createdCategoryIds[categoryKey]);
      if (categoryId == null) {
        throw const IntegrityFailure('导入交易缺少已解析分类。');
      }
      final tagIds = <String>{};
      for (final work in works) {
        final workDraft = drafts[work.row.rowKey]!;
        for (final tagName in workDraft.tagNames) {
          final key = ImportScenarioKey.tag(tagName);
          final tagId = work.effect.tagIdsByName[key] ?? createdTagIds[key];
          if (tagId == null) {
            throw const IntegrityFailure('导入交易缺少已解析标签。');
          }
          tagIds.add(tagId);
        }
      }
      final details = TransactionDetails(
        kind: _transactionKind(effect.kind),
        accountId: accountId,
        currencyCode: effect.currencyCode!,
        amountMinor: effect.amountMinor!,
        counterAccountId: counterAccountId,
        counterCurrencyCode: effect.kind == ImportRowKind.transfer
            ? effect.counterCurrencyCode
            : null,
        counterAmountMinor: effect.kind == ImportRowKind.transfer
            ? effect.counterAmountMinor
            : null,
        categoryId: categoryId,
        occurredAt: effect.occurredAt!,
        utcOffsetMinutes: effect.utcOffsetMinutes!,
        note: effect.note ?? draft.note,
      );
      await validateTransactionInTransaction(
        tx,
        details,
        knownAccounts: knownAccounts,
        knownCategories: knownCategories,
        knownOpenings: knownOpenings,
      );
      if (tagIds.isNotEmpty) {
        await validateTagSelection(tx, tagIds, knownTags: knownTags);
      }
      await requireTransactionEditable(
        tx,
        policy,
        details,
        knownAccounts: knownAccounts,
      );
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
      transactionRows.add(next);
      for (final tagId in tagIds.toList()..sort()) {
        tagRows.add((
          id: ids.generate().value,
          transactionId: transactionId,
          tagId: tagId,
        ));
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
      for (var index = 0; index < works.length; index++) {
        final work = works[index];
        linkRows.add(
          TransactionImportLink(
            metadata: RowMetadata(
              id: ids.generate().value,
              createdAt: stamp.timeMs,
              updatedAt: stamp.timeMs,
              revision: 1,
            ),
            batchId: batch.id,
            transactionId: transactionId,
            sourceIdentityHash: work.effect.sourceIdentityHash!,
            effectKey: work.effect.effectKey,
            contentFingerprintHash:
                work.effect.contentFingerprintHash ?? fingerprint,
            createdTransaction: index == 0,
          ),
        );
      }
      addContributionDelta(delta, null, next);
      createdIds.add(transactionId);
    }

    for (final work in readyLinkEffects) {
      final effect = work.effect;
      final target = linkedTargets[effect.linkTransactionId!];
      if (target == null || target.metadata.isDeleted) {
        throw const ImportPreviewStale('预检后相似交易已被删除，整批未写入，请重新预检。');
      }
      if (target.metadata.revision != effect.linkExpectedRevision) {
        throw const ImportPreviewStale('预检后相似交易 revision 已变化，整批未写入，请重新预检。');
      }
      await requireTransactionEditable(
        tx,
        policy,
        target.details,
        knownAccounts: knownAccounts,
      );
      linkRows.add(
        TransactionImportLink(
          metadata: RowMetadata(
            id: ids.generate().value,
            createdAt: stamp.timeMs,
            updatedAt: stamp.timeMs,
            revision: 1,
          ),
          batchId: batch.id,
          transactionId: target.id,
          sourceIdentityHash: effect.sourceIdentityHash!,
          effectKey: effect.effectKey,
          contentFingerprintHash: effect.contentFingerprintHash!,
          createdTransaction: false,
        ),
      );
      if (seenLinkedIds.add(target.id)) linkedIds.add(target.id);
    }

    await tx.insertTransactions(transactionRows, stamp);
    if (tagRows.isNotEmpty) {
      await tx.insertTransactionTags(tagRows, stamp);
    }
    if (linkRows.isNotEmpty) {
      await tx.insertImportLinks(linkRows, stamp);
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
      for (final effect in row.effectiveEffects) {
        if (effect.action != ImportRowAction.readyCreate &&
            effect.action != ImportRowAction.readyLink) {
          continue;
        }
        if (effect.accountId != null) accountIds.add(effect.accountId!);
        if (effect.counterAccountId != null) {
          accountIds.add(effect.counterAccountId!);
        }
        if (effect.categoryId != null) categoryIds.add(effect.categoryId!);
        tagIds.addAll(effect.tagIdsByName.values);
        if (effect.linkTransactionId != null) {
          final target = await tx.transaction(effect.linkTransactionId!);
          if (target != null) existing.add(target.metadata);
        }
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
    final createdByBatchIds = {
      for (final link in links)
        if (link.createdTransaction) link.transactionId,
    };
    final uniqueTransactionIds = {for (final link in links) link.transactionId};
    final transactionsById = {
      for (final transaction in await tx.transactionsByIds(
        uniqueTransactionIds,
      ))
        transaction.id: transaction,
    };
    final tagsById = {
      for (final tag in await tx.tags(includeDeleted: true)) tag.id: tag,
    };
    final tagsByTransaction = <String, List<String>>{};
    if (uniqueTransactionIds.isNotEmpty) {
      for (final relation in await tx.transactionTagLinksForTransactions(
        uniqueTransactionIds,
      )) {
        final tag = tagsById[relation.tagId];
        if (tag == null || tag.metadata.isDeleted) continue;
        (tagsByTransaction[relation.ownerId] ??= []).add(tag.details.name);
      }
    }
    final liveCreatedIds = [
      for (final id in uniqueTransactionIds)
        if (createdByBatchIds.contains(id) &&
            transactionsById[id] != null &&
            !transactionsById[id]!.metadata.isDeleted)
          id,
    ];
    final attachmentsByTransaction = <String, List<Attachment>>{};
    final linksByTransaction = <String, List<TransactionImportLink>>{};
    final accountsById = <String, Account>{};
    if (liveCreatedIds.isNotEmpty) {
      for (final attachment in await tx.attachmentsForTransactions(
        liveCreatedIds,
      )) {
        (attachmentsByTransaction[attachment.transactionId] ??= []).add(
          attachment,
        );
      }
      for (final link in await tx.importLinksForTransactions(liveCreatedIds)) {
        (linksByTransaction[link.transactionId] ??= []).add(link);
      }
      for (final account in await tx.accounts(includeDeleted: true)) {
        accountsById[account.id] = account;
      }
    }
    final blockers = <String>[];
    if (batch.status == ImportBatchStatus.reverted) {
      blockers.add('该批次已撤销，无需重复操作。');
    }
    final policy = await loadTransactionEditScopePolicy(tx);
    final items = <ImportBatchTransactionPreview>[];
    final checkedCreatedTransactions = <String>{};
    for (final link in links) {
      final createdByBatch = createdByBatchIds.contains(link.transactionId);
      final transaction = transactionsById[link.transactionId];
      final live = transaction != null && !transaction.metadata.isDeleted;
      final tags = live
          ? tagsByTransaction[transaction.id] ?? const <String>[]
          : const <String>[];
      final attachments = live && createdByBatch
          ? attachmentsByTransaction[transaction.id] ?? const <Attachment>[]
          : const <Attachment>[];
      final allLinks = live && createdByBatch
          ? linksByTransaction[transaction.id] ??
                const <TransactionImportLink>[]
          : const <TransactionImportLink>[];
      final otherLinks = allLinks
          .where((candidate) => candidate.batchId != batch.id)
          .length;
      final modified =
          createdByBatch && live && transaction.metadata.revision > 1;
      items.add(
        ImportBatchTransactionPreview(
          link: link,
          transaction: transaction,
          tags: tags,
          liveAttachmentCount: attachments.length,
          otherBatchLinkCount: otherLinks,
          manuallyModified: modified,
          createdByBatch: createdByBatch,
        ),
      );
      if (createdByBatch &&
          live &&
          batch.status == ImportBatchStatus.committed &&
          checkedCreatedTransactions.add(transaction.id)) {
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
          for (final id in accountIds) accountsById[id],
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
    final createdByBatchIds = {
      for (final link in links)
        if (link.createdTransaction) link.transactionId,
    };
    final transactionsById = {
      for (final transaction in await tx.transactionsByIds(createdByBatchIds))
        transaction.id: transaction,
    };
    final liveCreatedIds = [
      for (final id in createdByBatchIds)
        if (transactionsById[id] != null &&
            !transactionsById[id]!.metadata.isDeleted)
          id,
    ];
    final attachmentsByTransaction = <String, List<Attachment>>{};
    final linksByTransaction = <String, List<TransactionImportLink>>{};
    final tagLinksByTransaction = <String, List<TagRelation>>{};
    final accountsById = <String, Account>{};
    if (liveCreatedIds.isNotEmpty) {
      for (final attachment in await tx.attachmentsForTransactions(
        liveCreatedIds,
      )) {
        (attachmentsByTransaction[attachment.transactionId] ??= []).add(
          attachment,
        );
      }
      for (final link in await tx.importLinksForTransactions(liveCreatedIds)) {
        (linksByTransaction[link.transactionId] ??= []).add(link);
      }
      for (final relation in await tx.transactionTagLinksForTransactions(
        liveCreatedIds,
      )) {
        (tagLinksByTransaction[relation.ownerId] ??= []).add(relation);
      }
      for (final account in await tx.accounts(includeDeleted: true)) {
        accountsById[account.id] = account;
      }
    }
    final blockers = <String>[];
    String? scopeError;
    final policy = await loadTransactionEditScopePolicy(tx);
    final existingMetadata = <RowMetadata>[
      batch.metadata,
      ...links.map((link) => link.metadata),
    ];
    final delta = <String, BigInt>{};
    final toDelete = <(LogicalTransaction, List<TagRelation>)>[];
    final seenCreatedTransactions = <String>{};
    for (final link in links) {
      final target = transactionsById[link.transactionId];
      if (!createdByBatchIds.contains(link.transactionId)) continue;
      if (!seenCreatedTransactions.add(link.transactionId)) continue;
      if (target == null || target.metadata.isDeleted) continue;
      final attachments =
          attachmentsByTransaction[target.id] ?? const <Attachment>[];
      if (attachments.isNotEmpty) {
        blockers.add('交易 ${target.id} 仍有 ${attachments.length} 个存活附件，不能整批撤销。');
      }
      final others =
          (linksByTransaction[target.id] ?? const <TransactionImportLink>[])
              .where((candidate) => candidate.batchId != batch.id)
              .toList();
      if (others.isNotEmpty) {
        blockers.add('交易 ${target.id} 已被后续批次再次链接，不能整批撤销。');
      }
      if (!policy.allows(target.details, <Account?>[
        accountsById[target.details.accountId],
        if (target.details.counterAccountId != null)
          accountsById[target.details.counterAccountId!],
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
      final tags = tagLinksByTransaction[target.id] ?? const <TagRelation>[];
      existingMetadata
        ..add(target.metadata)
        ..addAll(tags.map((relation) => relation.metadata));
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
    await tx.deleteImportLinks(links, stamp);
    final deletedIds = <String>[];
    final tagRelations = <RowMetadata>[];
    for (final (target, tags) in toDelete) {
      tagRelations.addAll(tags.map((relation) => relation.metadata));
      deletedIds.add(target.id);
    }
    if (tagRelations.isNotEmpty) {
      await tx.deleteTransactionTags(tagRelations, stamp);
    }
    if (toDelete.isNotEmpty) {
      await tx.deleteTransactions(toDelete.map((entry) => entry.$1), stamp);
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

final class _ImportEffectWork {
  const _ImportEffectWork({required this.row, required this.effect});

  final ImportPreflightRow row;
  final ImportPreflightEffect effect;
}

String _effectGroupKey(_ImportEffectWork work) =>
    work.effect.transactionGroupKey ??
    'effect:${work.row.rowKey}:${work.effect.effectKey}';

List<String> _usedNewAccountKeys(
  List<_ImportEffectWork> works,
  ImportMapping mapping,
) {
  final keys = <String>{};
  for (final work in works) {
    final effect = work.effect;
    if (!effect.primaryInGroup) continue;
    if (effect.accountId == null && effect.accountScenarioKey != null) {
      final key = effect.accountScenarioKey!;
      if (mapping.newAccounts.containsKey(key)) keys.add(key);
    }
    if (effect.kind == ImportRowKind.transfer &&
        effect.counterAccountId == null &&
        effect.counterAccountScenarioKey != null) {
      final key = effect.counterAccountScenarioKey!;
      if (mapping.newAccounts.containsKey(key)) keys.add(key);
    }
  }
  return keys.toList()..sort();
}

Set<String> _usedNewCategoryKeys(
  List<_ImportEffectWork> works,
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

  for (final work in works) {
    final effect = work.effect;
    if (!effect.primaryInGroup ||
        effect.categoryId != null ||
        effect.categoryScenarioKey == null) {
      continue;
    }
    add(effect.categoryScenarioKey!);
  }
  return keys;
}

Set<String> _usedNewTagKeys(
  List<_ImportEffectWork> works,
  Map<String, ImportRowDraft> drafts,
  ImportMapping mapping,
) {
  final keys = <String>{};
  for (final work in works) {
    final draft = drafts[work.row.rowKey]!;
    for (final name in draft.tagNames) {
      final key = ImportScenarioKey.tag(name);
      if (mapping.newTags.containsKey(key) &&
          work.effect.tagIdsByName[key] == null) {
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
  'transferCounterAccountMappings': mapping.transferCounterAccountMappings,
  'transferPairDecisions': {
    for (final entry in mapping.transferPairDecisions.entries)
      entry.key: {
        'partner': entry.value.partnerRowKey,
        'side': entry.value.currentSide.name,
      },
  },
  'paymentSplitDecisions': {
    for (final entry in mapping.paymentSplitDecisions.entries)
      entry.key: [
        for (final component in entry.value.components)
          {
            'accountId': component.accountId,
            'amountMinor': component.amountMinor,
          },
      ],
  },
  'feeAmountDecisions': mapping.feeAmountDecisions,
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
