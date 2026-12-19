import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/errors/app_failure.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/import_models.dart';
import '../entities/logical_transaction.dart';
import '../entities/tag.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/currency.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/tag_validation.dart';
import '../value_objects/transaction_edit_scope.dart';
import 'import_normalizer.dart';
import 'transaction_mutation_support.dart';

Future<ImportPreflightReport> evaluateImportInTransaction(
  LedgerTx tx,
  ImportParsedDocument document,
  ImportMapping mapping,
) async {
  if (document.format == null) {
    throw const ImportFormatFailure('尚未选择或识别导入格式。', field: 'format');
  }
  final policy = await loadTransactionEditScopePolicy(tx);
  final state = await _LiveImportState.load(tx);
  final evidence = <String>[];
  for (final key in const ['edit_scope', 'ledger.timezone']) {
    final setting = await tx.setting(key);
    if (setting != null) {
      evidence.add(
        'setting:$key:${setting.metadata.revision}:${setting.valueJson}',
      );
    }
  }

  final contexts = <_RowContext>[];
  final sameContentCounts = <String, int>{};
  for (final draft in document.rows) {
    final ordinal = (sameContentCounts[draft.rawContent] ?? 0) + 1;
    sameContentCounts[draft.rawContent] = ordinal;
    final identityHash = importSourceIdentityHash(
      fileSha256: document.sha256,
      recordIndex: draft.recordIndex,
      rawContent: draft.rawContent,
      sameContentOrdinal: ordinal,
      strongNamespace: draft.strongSourceNamespace,
      strongSourceId: draft.strongSourceId,
    );
    contexts.add(
      _RowContext(draft: draft, identityHash: identityHash, effectKey: 'main'),
    );
  }

  final activeIdentityCounts = <String, int>{};
  for (final context in contexts) {
    final draft = context.draft;
    if (draft.automaticallyExcluded ||
        mapping.excludedRowKeys.contains(draft.rowKey) ||
        !_isLogicalKind(draft.kind)) {
      continue;
    }
    final key = '${context.identityHash}|${context.effectKey}';
    activeIdentityCounts[key] = (activeIdentityCounts[key] ?? 0) + 1;
  }
  final mappingChecks = _buildImportMappingChecks(
    document: document,
    mapping: mapping,
    state: state,
  );

  final rows = <ImportPreflightRow>[];
  for (final context in contexts) {
    rows.add(
      await _evaluateRow(
        tx: tx,
        document: document,
        mapping: mapping,
        policy: policy,
        state: state,
        context: context,
        activeIdentityCounts: activeIdentityCounts,
        mappingChecks: mappingChecks,
        evidence: evidence,
      ),
    );
  }

  final globalIssues = <ImportRowIssue>[];
  await _validateAggregateBalances(
    document: document,
    mapping: mapping,
    state: state,
    rows: rows,
    issues: globalIssues,
    evidence: evidence,
  );

  final summary = ImportPreflightSummary(
    sourceRows: rows.length,
    readyCreate: rows
        .where((row) => row.action == ImportRowAction.readyCreate)
        .length,
    readyLink: rows
        .where((row) => row.action == ImportRowAction.readyLink)
        .length,
    definiteDuplicates: rows
        .where((row) => row.action == ImportRowAction.definiteDuplicate)
        .length,
    needsDecision: rows
        .where((row) => row.action == ImportRowAction.needsDecision)
        .length,
    blocked: rows.where((row) => row.action == ImportRowAction.blocked).length,
    excluded: rows
        .where((row) => row.action == ImportRowAction.excluded)
        .length,
  );
  final token = _planToken(
    document: document,
    mapping: mapping,
    rows: rows,
    globalIssues: globalIssues,
    evidence: evidence,
  );
  return ImportPreflightReport(
    sourceFileSha256: document.sha256,
    sourceFileName: document.displayName,
    sourceFormat: document.format!.wireName,
    sourceTimezone: resolveImportBatchTimezone(document, mapping),
    encoding: document.encoding,
    rows: List.unmodifiable(rows),
    summary: summary,
    planToken: token,
    globalIssues: globalIssues,
  );
}

Future<ImportMappingSuggestion> suggestImportMappingInTransaction(
  LedgerTx tx,
  ImportParsedDocument document, {
  ImportMapping? baseMapping,
}) async {
  baseMapping ??= ImportMapping();
  final state = await _LiveImportState.load(tx);
  final needs = <ImportMappingNeed>[];
  final accountMappings = <String, String>{...baseMapping.accountMappings};
  final categoryMappings = <String, String>{...baseMapping.categoryMappings};
  final tagMappings = <String, String>{...baseMapping.tagMappings};
  final seenAccountKeys = <String>{};
  final seenCategoryKeys = <String>{};
  final seenTagKeys = <String>{};

  for (final draft in document.rows) {
    if (!_isLogicalKind(draft.kind)) continue;
    final accountName = draft.accountName;
    final currency = draft.currencyCode;
    if (accountName != null && currency != null) {
      await _suggestAccount(
        state: state,
        baseMapping: baseMapping,
        mappings: accountMappings,
        needs: needs,
        seen: seenAccountKeys,
        name: accountName,
        currency: currency,
      );
      if (draft.kind == ImportRowKind.transfer &&
          draft.counterAccountName != null &&
          draft.counterCurrencyCode != null) {
        await _suggestAccount(
          state: state,
          baseMapping: baseMapping,
          mappings: accountMappings,
          needs: needs,
          seen: seenAccountKeys,
          name: draft.counterAccountName!,
          currency: draft.counterCurrencyCode!,
        );
      }
    }
    if (draft.categoryParentName != null && draft.categoryChildName != null) {
      final key = ImportScenarioKey.category(
        draft.kind,
        draft.categoryParentName!,
        draft.categoryChildName!,
      );
      if (seenCategoryKeys.add(key)) {
        final mappedId = categoryMappings[key];
        final mapped = mappedId == null ? null : state.category(mappedId);
        if (mappedId != null) {
          final problem = _categoryTargetProblem(
            state,
            mapped,
            draft.kind,
            draft.categoryParentName!,
            draft.categoryChildName!,
          );
          needs.add(
            ImportMappingNeed(
              kind: 'category',
              sourceKey: key,
              label: '${draft.categoryParentName} / ${draft.categoryChildName}',
              detail: problem,
              suggestionId: problem == null ? mappedId : null,
            ),
          );
        } else if (baseMapping.newCategories.containsKey(key)) {
          final problem = _newCategoryTargetProblem(
            state,
            baseMapping,
            draft.kind,
            baseMapping.newCategories[key]!,
          );
          if (problem != null) {
            needs.add(
              ImportMappingNeed(
                kind: 'category',
                sourceKey: key,
                label:
                    '${draft.categoryParentName} / ${draft.categoryChildName}',
                detail: problem,
              ),
            );
          }
        } else {
          final match = _autoCategory(
            state,
            draft.kind,
            draft.categoryParentName!,
            draft.categoryChildName!,
          );
          if (match.$1 != null) {
            final id = match.$1!.id;
            categoryMappings[key] = id;
            needs.add(
              ImportMappingNeed(
                kind: 'category',
                sourceKey: key,
                label:
                    '${draft.categoryParentName} / ${draft.categoryChildName}',
                suggestionId: id,
              ),
            );
          } else {
            needs.add(
              ImportMappingNeed(
                kind: 'category',
                sourceKey: key,
                label:
                    '${draft.categoryParentName} / ${draft.categoryChildName}',
                detail: match.$2,
                candidates: match.$3,
              ),
            );
          }
        }
      }
    }
    for (final tagName in draft.tagNames) {
      final key = ImportScenarioKey.tag(tagName);
      if (!seenTagKeys.add(key)) continue;
      final mappedId = tagMappings[key];
      final mapped = mappedId == null ? null : state.tag(mappedId);
      if (mappedId != null) {
        final problem = mapped == null
            ? '预设目标标签已删除'
            : mapped.metadata.isDeleted
            ? '预设目标标签已删除'
            : mapped.details.isHidden
            ? '预设目标标签已隐藏，不能作为新目标'
            : null;
        needs.add(
          ImportMappingNeed(
            kind: 'tag',
            sourceKey: key,
            label: tagName,
            detail: problem,
            suggestionId: problem == null ? mappedId : null,
          ),
        );
      } else if (!baseMapping.newTags.containsKey(key)) {
        final matches = state.liveTags
            .where((tag) => tag.nameKey == key)
            .toList();
        if (matches.length == 1 && !matches.single.details.isHidden) {
          tagMappings[key] = matches.single.id;
          needs.add(
            ImportMappingNeed(
              kind: 'tag',
              sourceKey: key,
              label: tagName,
              suggestionId: matches.single.id,
            ),
          );
        } else if (matches.length == 1 && matches.single.details.isHidden) {
          needs.add(
            ImportMappingNeed(
              kind: 'tag',
              sourceKey: key,
              label: tagName,
              detail: '同名标签已隐藏，不能自动匹配或新建同名标签',
              candidates: [matches.single.id],
            ),
          );
        } else {
          needs.add(
            ImportMappingNeed(
              kind: 'tag',
              sourceKey: key,
              label: tagName,
              detail: '未找到同名存活标签，请选择已有标签或明确批准新建',
            ),
          );
        }
      } else {
        final problem = _newTagTargetProblem(
          state,
          baseMapping,
          key,
          baseMapping.newTags[key]!,
        );
        if (problem != null) {
          needs.add(
            ImportMappingNeed(
              kind: 'tag',
              sourceKey: key,
              label: tagName,
              detail: problem,
            ),
          );
        }
      }
    }
  }
  return ImportMappingSuggestion(
    mapping: ImportMapping(
      accountMappings: accountMappings,
      newAccounts: baseMapping.newAccounts,
      categoryMappings: categoryMappings,
      newCategories: baseMapping.newCategories,
      tagMappings: tagMappings,
      newTags: baseMapping.newTags,
      duplicateDecisions: baseMapping.duplicateDecisions,
      excludedRowKeys: baseMapping.excludedRowKeys,
      timezoneOverride: baseMapping.timezoneOverride,
      timezoneConfirmed: baseMapping.timezoneConfirmed,
      dstPolicy: baseMapping.dstPolicy,
    ),
    needs: needs,
  );
}

Future<void> _suggestAccount({
  required _LiveImportState state,
  required ImportMapping baseMapping,
  required Map<String, String> mappings,
  required List<ImportMappingNeed> needs,
  required Set<String> seen,
  required String name,
  required String currency,
}) async {
  final key = ImportScenarioKey.account(name, currency);
  if (!seen.add(key)) return;
  final mappedId = mappings[key];
  final newSpec = baseMapping.newAccounts[key];
  if (mappedId != null && newSpec != null) {
    needs.add(
      ImportMappingNeed(
        kind: 'account',
        sourceKey: key,
        label: '$name · $currency',
        detail: '预设同时配置了已有账户映射和新建账户，请只保留一种',
      ),
    );
    return;
  }
  final mapped = mappedId == null ? null : state.account(mappedId);
  if (mappedId != null) {
    final problem = mapped == null
        ? '预设目标账户已删除或不存在'
        : mapped.metadata.isDeleted
        ? '预设目标账户已删除'
        : mapped.details.isHidden
        ? '预设目标账户已隐藏，不能接收导入交易'
        : mapped.kind != 'leaf' || mapped.parentId != null
        ? '预设目标不是独立叶子账户'
        : mapped.details.currencyCode != currency
        ? '预设目标币种为 ${mapped.details.currencyCode}，与来源 $currency 不一致'
        : null;
    needs.add(
      ImportMappingNeed(
        kind: 'account',
        sourceKey: key,
        label: '$name · $currency',
        detail: problem,
        suggestionId: problem == null ? mappedId : null,
      ),
    );
    return;
  }
  if (newSpec != null) {
    final problem = _newAccountTargetProblem(
      state,
      baseMapping,
      key,
      newSpec,
      currency,
    );
    if (problem != null) {
      needs.add(
        ImportMappingNeed(
          kind: 'account',
          sourceKey: key,
          label: '$name · $currency',
          detail: problem,
        ),
      );
    }
    return;
  }
  final folded = nameKey(name);
  final live = state.liveAccounts
      .where(
        (account) =>
            account.parentId == null &&
            account.kind == 'leaf' &&
            account.nameKey == folded,
      )
      .toList();
  if (live.length == 1 &&
      !live.single.details.isHidden &&
      live.single.details.currencyCode == currency) {
    mappings[key] = live.single.id;
    needs.add(
      ImportMappingNeed(
        kind: 'account',
        sourceKey: key,
        label: '$name · $currency',
        suggestionId: live.single.id,
      ),
    );
    return;
  }
  String detail;
  if (live.isEmpty) {
    detail = '未找到同名账户；账户默认不自动创建，请显式映射或批量确认新建';
  } else if (live.any((account) => account.details.isHidden)) {
    detail = '同名账户已隐藏，不能作为新目标';
  } else if (live.length > 1) {
    detail = '存在重名账户，必须人工选择';
  } else {
    detail =
        '同名账户币种为 ${live.single.details.currencyCode}，与来源 $currency 不一致，不能跨币种套用';
  }
  needs.add(
    ImportMappingNeed(
      kind: 'account',
      sourceKey: key,
      label: '$name · $currency',
      detail: detail,
      candidates: [for (final account in live) account.id],
    ),
  );
}

String? _newAccountTargetProblem(
  _LiveImportState state,
  ImportMapping baseMapping,
  String key,
  ImportNewAccountSpec spec,
  String sourceCurrency,
) {
  if (spec.currencyCode != sourceCurrency) {
    return '预设新建账户币种为 ${spec.currencyCode}，与来源 $sourceCurrency 不一致，系统不会自动换算';
  }
  try {
    validateAccountDetails(
      AccountDetails(
        name: spec.name,
        currencyCode: spec.currencyCode,
        accountType: _accountType(spec.accountType),
        nature: _accountNature(spec.nature),
        iconKey: spec.iconKey,
        colorArgb: spec.colorArgb,
        isHidden: false,
        includeInStatistics: spec.includeInStatistics,
        note: spec.note,
      ),
    );
    validateAmount(spec.openingAmountMinor);
    if (spec.openingOccurredAt < 0 ||
        spec.openingUtcOffsetMinutes < -840 ||
        spec.openingUtcOffsetMinutes > 840) {
      throw const ValidationFailure('期初时间或 UTC 偏移无效。');
    }
    Currency(spec.currencyCode);
  } on AppFailure {
    return '预设新建账户配置无效，请重新填写账户名称、币种、类型、真实期初日期与余额';
  }
  final folded = nameKey(spec.name);
  final existing = state.liveAccounts
      .where((account) => account.parentId == null && account.nameKey == folded)
      .toList();
  if (existing.isNotEmpty) {
    final hidden = existing.any((account) => account.details.isHidden);
    return hidden
        ? '预设新建账户“${spec.name}”与隐藏账户重名，不能命中隐藏项或重复新建'
        : '预设新建账户“${spec.name}”与现有账户重名，请改名或改选已有账户';
  }
  for (final entry in baseMapping.newAccounts.entries) {
    if (entry.key != key && nameKey(entry.value.name) == folded) {
      return '多个预设新建账户使用了同一名称“${spec.name}”，请分别命名或合并映射';
    }
  }
  return null;
}

String? _newTagTargetProblem(
  _LiveImportState state,
  ImportMapping baseMapping,
  String key,
  String name,
) {
  try {
    validateTagDetails(TagDetails(name: name));
  } on AppFailure {
    return '预设新建标签名称无效，请重新填写 1～64 个字符的名称';
  }
  final folded = nameKey(name);
  final existing = state.liveTags
      .where((tag) => tag.nameKey == folded)
      .toList();
  if (existing.isNotEmpty) {
    return existing.any((tag) => tag.details.isHidden)
        ? '预设新建标签“$name”与隐藏标签同名，不能命中隐藏项或重复新建'
        : '预设新建标签“$name”已存在，请直接映射已有标签';
  }
  for (final entry in baseMapping.newTags.entries) {
    if (entry.key != key && nameKey(entry.value) == folded) {
      return '多个预设新建标签使用了同一名称“$name”，请合并映射或分别命名';
    }
  }
  return null;
}

final class _LiveImportState {
  _LiveImportState({
    required this.tx,
    required this.accountsById,
    required this.categoriesById,
    required this.tagsById,
  });

  final LedgerTx tx;
  final Map<String, Account> accountsById;
  final Map<String, Category> categoriesById;
  final Map<String, Tag> tagsById;
  final Map<String, OpeningTransaction?> _openings = {};
  final Map<String, BalanceProjection?> _projections = {};

  List<Account> get liveAccounts =>
      accountsById.values.where((row) => !row.metadata.isDeleted).toList();
  List<Category> get liveCategories =>
      categoriesById.values.where((row) => !row.metadata.isDeleted).toList();
  List<Tag> get liveTags =>
      tagsById.values.where((row) => !row.metadata.isDeleted).toList();

  static Future<_LiveImportState> load(LedgerTx tx) async {
    final accounts = await tx.accounts(includeDeleted: true);
    final categories = await tx.categories(includeDeleted: true);
    final tags = await tx.tags(includeDeleted: true);
    return _LiveImportState(
      tx: tx,
      accountsById: {for (final row in accounts) row.id: row},
      categoriesById: {for (final row in categories) row.id: row},
      tagsById: {for (final row in tags) row.id: row},
    );
  }

  Future<OpeningTransaction?> opening(String accountId) async {
    if (_openings.containsKey(accountId)) return _openings[accountId];
    final value = await tx.opening(accountId);
    _openings[accountId] = value;
    return value;
  }

  Future<BalanceProjection?> projection(String accountId) async {
    if (_projections.containsKey(accountId)) return _projections[accountId];
    final value = await tx.projection(accountId);
    _projections[accountId] = value;
    return value;
  }
}

extension on _LiveImportState {
  Account? account(String? id) => id == null ? null : accountsById[id];
  Category? category(String? id) => id == null ? null : categoriesById[id];
  Tag? tag(String? id) => id == null ? null : tagsById[id];
}

final class _RowContext {
  const _RowContext({
    required this.draft,
    required this.identityHash,
    required this.effectKey,
  });

  final ImportRowDraft draft;
  final String identityHash;
  final String effectKey;
}

final class _ImportMappingChecks {
  const _ImportMappingChecks({
    required this.accountConflicts,
    required this.categoryConflicts,
    required this.tagConflicts,
  });

  final Map<String, String> accountConflicts;
  final Map<String, String> categoryConflicts;
  final Map<String, String> tagConflicts;
}

_ImportMappingChecks _buildImportMappingChecks({
  required ImportParsedDocument document,
  required ImportMapping mapping,
  required _LiveImportState state,
}) {
  final usedAccounts = <String>{};
  final usedCategories = <String>{};
  final usedTags = <String>{};

  void addCategory(String key) {
    final spec = mapping.newCategories[key];
    if (spec == null || !usedCategories.add(key)) return;
    if (spec.parentId != null) return;
    final parentKey = spec.newParentKey;
    if (parentKey != null) addCategory(parentKey);
  }

  for (final draft in document.rows) {
    if (draft.automaticallyExcluded ||
        mapping.excludedRowKeys.contains(draft.rowKey) ||
        !_isLogicalKind(draft.kind)) {
      continue;
    }
    if (draft.accountName != null && draft.currencyCode != null) {
      final key = ImportScenarioKey.account(
        draft.accountName!,
        draft.currencyCode!,
      );
      if (mapping.newAccounts.containsKey(key)) usedAccounts.add(key);
    }
    if (draft.kind == ImportRowKind.transfer &&
        draft.counterAccountName != null &&
        draft.counterCurrencyCode != null) {
      final key = ImportScenarioKey.account(
        draft.counterAccountName!,
        draft.counterCurrencyCode!,
      );
      if (mapping.newAccounts.containsKey(key)) usedAccounts.add(key);
    }
    if (draft.categoryParentName != null && draft.categoryChildName != null) {
      addCategory(
        ImportScenarioKey.category(
          draft.kind,
          draft.categoryParentName!,
          draft.categoryChildName!,
        ),
      );
    }
    for (final tagName in draft.tagNames) {
      final key = ImportScenarioKey.tag(tagName);
      if (mapping.newTags.containsKey(key)) usedTags.add(key);
    }
  }

  final accountConflicts = <String, String>{};
  final accountsByName = <String, List<String>>{};
  for (final key in usedAccounts) {
    final spec = mapping.newAccounts[key]!;
    accountsByName.putIfAbsent(nameKey(spec.name), () => []).add(key);
  }
  for (final group in accountsByName.values) {
    if (group.length < 2) continue;
    for (final key in group) {
      accountConflicts[key] = '多个来源账户被明确新建为同一名称；请为每个来源账户指定不同名称或映射已有账户。';
    }
  }

  final categoryConflicts = <String, String>{};
  final rootGroups = <String, List<String>>{};
  final conflictedRoots = <String>{};
  for (final key in usedCategories) {
    final spec = mapping.newCategories[key]!;
    if (spec.parentId != null || spec.newParentKey != null) continue;
    final folded = nameKey(spec.name);
    final groupKey = '${spec.kind.name}|$folded';
    rootGroups.putIfAbsent(groupKey, () => []).add(key);
    if (state.liveCategories.any(
      (category) =>
          category.details.level == 1 &&
          category.details.kind == spec.kind &&
          category.nameKey == folded,
    )) {
      conflictedRoots.add(key);
      categoryConflicts[key] = '同类型的一级分类“${spec.name}”已存在（含隐藏分类），不能重复新建。';
    }
  }
  for (final group in rootGroups.values) {
    if (group.length < 2) continue;
    for (final key in group) {
      conflictedRoots.add(key);
      categoryConflicts[key] = '多个来源分类被明确新建为同名一级分类；请合并映射或指定不同名称。';
    }
  }

  final childGroups = <String, List<String>>{};
  for (final key in usedCategories) {
    final spec = mapping.newCategories[key]!;
    if (spec.parentId == null && spec.newParentKey == null) continue;
    final parent = spec.parentId == null
        ? null
        : state.category(spec.parentId!);
    final newParentSpec = spec.newParentKey == null
        ? null
        : mapping.newCategories[spec.newParentKey!];
    final parentIdentity = spec.parentId != null
        ? ((parent != null &&
                  !parent.metadata.isDeleted &&
                  parent.details.level == 1)
              ? 'id:${parent.id}'
              : null)
        : (newParentSpec != null &&
                  newParentSpec.parentId == null &&
                  newParentSpec.newParentKey == null &&
                  newParentSpec.kind == spec.kind
              ? 'new:${newParentSpec.key}'
              : null);
    if (parentIdentity == null) continue;
    final folded = nameKey(spec.name);
    final groupKey = '${spec.kind.name}|$parentIdentity|$folded';
    childGroups.putIfAbsent(groupKey, () => []).add(key);
    if (spec.parentId != null) {
      final duplicate = state.liveCategories.any(
        (category) =>
            category.details.kind == spec.kind &&
            category.details.level == 2 &&
            category.details.parentId == spec.parentId &&
            category.nameKey == folded,
      );
      if (duplicate) {
        categoryConflicts[key] = '所选一级父类下已存在同名二级分类（含隐藏分类），不能重复新建。';
      }
    } else if (spec.newParentKey != null &&
        conflictedRoots.contains(spec.newParentKey)) {
      categoryConflicts[key] = '同时新建的一级父类名称存在冲突，请先调整父类配置。';
    }
  }
  for (final group in childGroups.values) {
    if (group.length < 2) continue;
    for (final key in group) {
      categoryConflicts[key] = '多个来源分类被明确新建为同一父类下的同名二级分类；请调整名称或映射已有分类。';
    }
  }

  final tagConflicts = <String, String>{};
  final tagsByName = <String, List<String>>{};
  for (final key in usedTags) {
    final name = mapping.newTags[key]!;
    final folded = nameKey(name);
    tagsByName.putIfAbsent(folded, () => []).add(key);
    final existing = state.liveTags
        .where((tag) => tag.nameKey == folded)
        .firstOrNull;
    if (existing != null) {
      tagConflicts[key] = existing.details.isHidden
          ? '同名标签“$name”已隐藏，不能命中隐藏项或重复新建。'
          : '同名标签“$name”已存在，请直接选择已有标签。';
    }
  }
  for (final group in tagsByName.values) {
    if (group.length < 2) continue;
    for (final key in group) {
      tagConflicts[key] = '多个来源标签被明确新建为同名标签；请合并映射或指定不同名称。';
    }
  }

  return _ImportMappingChecks(
    accountConflicts: accountConflicts,
    categoryConflicts: categoryConflicts,
    tagConflicts: tagConflicts,
  );
}

final class _ResolvedAccount {
  const _ResolvedAccount({
    required this.key,
    required this.displayName,
    required this.currency,
    required this.openingAt,
    this.existingId,
    this.newSpec,
  });

  final String key;
  final String displayName;
  final String currency;
  final int openingAt;
  final String? existingId;
  final ImportNewAccountSpec? newSpec;
}

final class _ResolvedCategory {
  const _ResolvedCategory({
    required this.key,
    required this.displayName,
    this.existingId,
    this.newSpec,
  });

  final String key;
  final String displayName;
  final String? existingId;
  final ImportNewCategorySpec? newSpec;
}

final class _ResolvedTag {
  const _ResolvedTag({
    required this.key,
    required this.name,
    this.existingId,
    required this.isNew,
  });

  final String key;
  final String name;
  final String? existingId;
  final bool isNew;
}

Future<ImportPreflightRow> _evaluateRow({
  required LedgerTx tx,
  required ImportParsedDocument document,
  required ImportMapping mapping,
  required TransactionEditScopePolicy policy,
  required _LiveImportState state,
  required _RowContext context,
  required Map<String, int> activeIdentityCounts,
  required _ImportMappingChecks mappingChecks,
  required List<String> evidence,
}) async {
  final draft = context.draft;
  final issues = <ImportRowIssue>[];
  final sourceSummary = _sourceSummary(draft);
  var rowCandidates = <ImportSimilarCandidate>[];
  ImportPreflightRow row({
    required ImportRowAction action,
    String? reason,
    String? accountId,
    String? counterAccountId,
    String? categoryId,
    int? occurredAt,
    int? utcOffsetMinutes,
    String? contentFingerprintHash,
    String? linkTransactionId,
    int? linkExpectedRevision,
    Map<String, String>? tagIdsByName,
  }) => ImportPreflightRow(
    rowKey: draft.rowKey,
    recordIndex: draft.recordIndex,
    startLine: draft.startLine,
    sourceSummary: sourceSummary,
    action: action,
    reason: reason,
    issues: issues,
    candidates: rowCandidates,
    accountId: accountId,
    counterAccountId: counterAccountId,
    categoryId: categoryId,
    occurredAt: occurredAt,
    utcOffsetMinutes: utcOffsetMinutes,
    amountMinor: draft.amountMinor,
    currencyCode: draft.currencyCode,
    counterAmountMinor: draft.counterAmountMinor,
    counterCurrencyCode: draft.counterCurrencyCode,
    note: draft.note,
    linkTransactionId: linkTransactionId,
    linkExpectedRevision: linkExpectedRevision,
    sourceIdentityHash: context.identityHash,
    effectKey: context.effectKey,
    contentFingerprintHash: contentFingerprintHash,
    tagIdsByName: tagIdsByName,
  );

  if (mapping.excludedRowKeys.contains(draft.rowKey)) {
    return row(action: ImportRowAction.excluded, reason: '用户在预检中显式排除该行。');
  }
  if (draft.automaticallyExcluded) {
    return row(
      action: ImportRowAction.excluded,
      reason: draft.automaticExclusionReason ?? '来源行不导入。',
    );
  }

  final identityKey = '${context.identityHash}|${context.effectKey}';
  if ((activeIdentityCounts[identityKey] ?? 0) > 1) {
    issues.add(
      const ImportRowIssue(
        code: 'source_identity_conflict',
        message: '来源交易号在本文件中异常重复；请显式排除冲突行后再确认。',
        field: 'sourceIdentity',
      ),
    );
  }
  if (draft.issues.isNotEmpty) issues.addAll(draft.issues);
  final existingLink = await tx.importLinkByIdentity(
    context.identityHash,
    context.effectKey,
  );
  if (existingLink != null && issues.isEmpty) {
    final target = await tx.transaction(existingLink.transactionId);
    evidence.add(
      'link:${existingLink.id}:${existingLink.metadata.revision}:'
      '${target?.metadata.revision ?? 0}',
    );
    return row(
      action: ImportRowAction.definiteDuplicate,
      reason: '已确定重复：相同来源身份已由批次 ${existingLink.batchId} 导入，可批量跳过。',
    );
  }

  if (!_isLogicalKind(draft.kind)) {
    if (issues.isEmpty) {
      issues.add(
        const ImportRowIssue(
          code: 'unsupported_kind',
          message: '该来源行没有本地等价交易语义，必须显式排除。',
          field: 'kind',
        ),
      );
    }
    return row(action: ImportRowAction.blocked);
  }
  if (draft.kind == ImportRowKind.transfer &&
      ((draft.amountMinor != null && draft.amountMinor! < 0) ||
          (draft.counterAmountMinor != null &&
              draft.counterAmountMinor! < 0))) {
    issues.add(
      const ImportRowIssue(
        code: 'negative_transfer_amount',
        message: '转账金额不能为负数；退款或冲销请使用收入/支出类型。',
        field: 'amount',
      ),
    );
  }

  final time = resolveImportTime(draft, mapping);
  if (time.issue != null) issues.add(time.issue!);
  final occurredAt = time.occurredAtMs;
  final offset = time.utcOffsetMinutes;

  _ResolvedAccount? primaryAccount;
  _ResolvedAccount? counterAccount;
  if (draft.accountName != null && draft.currencyCode != null) {
    primaryAccount = await _resolveAccount(
      draft: draft,
      name: draft.accountName!,
      currency: draft.currencyCode!,
      mapping: mapping,
      state: state,
      mappingChecks: mappingChecks,
      issues: issues,
      evidence: evidence,
      counter: false,
    );
  } else if (!issues.any((issue) => issue.code == 'account_required')) {
    issues.add(
      const ImportRowIssue(
        code: 'account_required',
        message: '来源行缺少账户名称或币种。',
        field: 'account',
      ),
    );
  }
  if (draft.kind == ImportRowKind.transfer) {
    if (draft.counterAccountName != null && draft.counterCurrencyCode != null) {
      counterAccount = await _resolveAccount(
        draft: draft,
        name: draft.counterAccountName!,
        currency: draft.counterCurrencyCode!,
        mapping: mapping,
        state: state,
        mappingChecks: mappingChecks,
        issues: issues,
        evidence: evidence,
        counter: true,
      );
    } else if (!issues.any(
      (issue) => issue.code == 'counter_account_required',
    )) {
      issues.add(
        const ImportRowIssue(
          code: 'counter_account_required',
          message: '转账缺少对方账户或币种。',
          field: 'counterAccount',
        ),
      );
    }
  }

  _ResolvedCategory? category;
  if (draft.categoryParentName != null && draft.categoryChildName != null) {
    category = await _resolveCategory(
      draft: draft,
      mapping: mapping,
      state: state,
      mappingChecks: mappingChecks,
      issues: issues,
      evidence: evidence,
    );
  } else if (!issues.any(
    (issue) =>
        issue.code == 'category_required' ||
        issue.code == 'invalid_category_path',
  )) {
    issues.add(
      const ImportRowIssue(
        code: 'category_required',
        message: '必须映射到同类型的二级分类。',
        field: 'category',
      ),
    );
  }

  final resolvedTags = await _resolveTags(
    draft: draft,
    mapping: mapping,
    state: state,
    mappingChecks: mappingChecks,
    issues: issues,
    evidence: evidence,
  );
  final tagIdsByName = {
    for (final tag in resolvedTags)
      if (tag.existingId != null) tag.key: tag.existingId!,
  };

  if (issues.isEmpty &&
      occurredAt != null &&
      offset != null &&
      primaryAccount != null &&
      counterAccount != null &&
      draft.kind == ImportRowKind.transfer &&
      ((primaryAccount.existingId != null &&
              counterAccount.existingId != null &&
              primaryAccount.existingId == counterAccount.existingId) ||
          (primaryAccount.existingId == null &&
              counterAccount.existingId == null &&
              primaryAccount.key == counterAccount.key))) {
    issues.add(
      const ImportRowIssue(
        code: 'same_account_transfer',
        message: '转出与转入账户不能相同，请在映射步骤改选其他账户。',
        field: 'counterAccount',
      ),
    );
  }
  if (issues.isEmpty &&
      occurredAt != null &&
      offset != null &&
      primaryAccount != null &&
      counterAccount != null &&
      draft.kind == ImportRowKind.transfer) {
    if (draft.counterCurrencyCode != null &&
        draft.currencyCode == draft.counterCurrencyCode &&
        draft.amountMinor != draft.counterAmountMinor) {
      issues.add(
        const ImportRowIssue(
          code: 'currency_mismatch',
          message: '同币种转账的转出与转入金额必须相等。',
          field: 'counterAmount',
        ),
      );
    }
  }

  if (issues.isEmpty &&
      occurredAt != null &&
      primaryAccount != null &&
      draft.amountMinor != null) {
    primaryAccount = await _checkOpeningBoundary(
      state: state,
      account: primaryAccount,
      occurredAt: occurredAt,
      issues: issues,
      counter: false,
      evidence: evidence,
    );
  }
  if (issues.isEmpty &&
      occurredAt != null &&
      counterAccount != null &&
      draft.counterAmountMinor != null) {
    counterAccount = await _checkOpeningBoundary(
      state: state,
      account: counterAccount,
      occurredAt: occurredAt,
      issues: issues,
      counter: true,
      evidence: evidence,
    );
  }

  final existingAccounts = <Account?>[
    if (primaryAccount?.existingId != null)
      state.account(primaryAccount!.existingId!),
    if (draft.kind == ImportRowKind.transfer &&
        counterAccount?.existingId != null)
      state.account(counterAccount!.existingId!),
  ];
  if (issues.isEmpty &&
      occurredAt != null &&
      offset != null &&
      draft.amountMinor != null &&
      !policy.allows(
        TransactionDetails(
          kind: _transactionKind(draft.kind),
          accountId: primaryAccount?.existingId ?? _placeholderId,
          currencyCode: draft.currencyCode ?? '',
          amountMinor: draft.amountMinor!,
          counterAccountId: counterAccount?.existingId,
          counterCurrencyCode: draft.counterCurrencyCode,
          counterAmountMinor: draft.counterAmountMinor,
          categoryId: category?.existingId,
          occurredAt: occurredAt,
          utcOffsetMinutes: offset,
          note: draft.note,
        ),
        existingAccounts,
      )) {
    issues.add(
      ImportRowIssue(
        code: 'edit_scope',
        message: '交易超出本地可编辑范围“${policy.scope.label}”；请调整设置或在预检中排除该行。',
        field: 'editScope',
      ),
    );
  }

  if (primaryAccount != null &&
      primaryAccount.existingId == null &&
      draft.kind != ImportRowKind.transfer &&
      occurredAt != null &&
      occurredAt <= primaryAccount.openingAt) {
    issues.add(
      const ImportRowIssue(
        code: 'opening_boundary',
        message: '交易必须严格晚于新建账户的真实期初时刻；请调整期初日期或排除该行。',
        field: 'occurredAt',
      ),
    );
  }
  if (primaryAccount != null &&
      primaryAccount.existingId == null &&
      draft.kind == ImportRowKind.transfer &&
      occurredAt != null &&
      occurredAt <= primaryAccount.openingAt) {
    issues.add(
      const ImportRowIssue(
        code: 'opening_boundary',
        message: '转账必须严格晚于新建转出账户的真实期初时刻。',
        field: 'occurredAt',
      ),
    );
  }
  if (counterAccount != null &&
      counterAccount.existingId == null &&
      occurredAt != null &&
      occurredAt <= counterAccount.openingAt) {
    issues.add(
      const ImportRowIssue(
        code: 'opening_boundary',
        message: '转账必须严格晚于新建转入账户的真实期初时刻。',
        field: 'occurredAt',
      ),
    );
  }

  String? fingerprint;
  if (issues.isEmpty &&
      occurredAt != null &&
      primaryAccount != null &&
      draft.amountMinor != null &&
      draft.currencyCode != null) {
    final primaryId = primaryAccount.existingId ?? 'new:${primaryAccount.key}';
    final counterId = draft.kind == ImportRowKind.transfer
        ? (counterAccount?.existingId ??
              (counterAccount == null ? null : 'new:${counterAccount.key}'))
        : null;
    if (draft.kind != ImportRowKind.transfer || counterId != null) {
      fingerprint = importContentFingerprintHash(
        kind: draft.kind.name,
        occurredAtMs: occurredAt,
        accountId: primaryId,
        currencyCode: draft.currencyCode!,
        amountMinor: draft.amountMinor!,
        counterAccountId: counterId,
        counterCurrencyCode: draft.kind == ImportRowKind.transfer
            ? draft.counterCurrencyCode
            : null,
        counterAmountMinor: draft.kind == ImportRowKind.transfer
            ? draft.counterAmountMinor
            : null,
      );
      if (primaryAccount.existingId != null) {
        final minuteStart = (occurredAt ~/ 60000) * 60000;
        final similar = await tx.findImportSimilarTransactions(
          startMs: minuteStart,
          endMs: minuteStart + 60000,
          kind: draft.kind.name,
          accountId: primaryAccount.existingId!,
          currencyCode: draft.currencyCode!,
          amountMinor: draft.amountMinor!,
        );
        for (final candidate in similar) {
          final candidateFingerprint = importContentFingerprintHash(
            kind: candidate.details.kind.name,
            occurredAtMs: candidate.details.occurredAt,
            accountId: candidate.details.accountId,
            currencyCode: candidate.details.currencyCode,
            amountMinor: candidate.details.amountMinor,
            counterAccountId: candidate.details.counterAccountId,
            counterCurrencyCode: candidate.details.counterCurrencyCode,
            counterAmountMinor: candidate.details.counterAmountMinor,
          );
          if (candidateFingerprint != fingerprint) continue;
          evidence.add('tx:${candidate.id}:${candidate.metadata.revision}');
          rowCandidates.add(
            ImportSimilarCandidate(
              transactionId: candidate.id,
              revision: candidate.metadata.revision,
              kind: candidate.details.kind,
              occurredAt: candidate.details.occurredAt,
              amountMinor: candidate.details.amountMinor,
              currencyCode: candidate.details.currencyCode,
              note: candidate.details.note,
            ),
          );
        }
      }
    }
  }

  if (issues.isNotEmpty) {
    return row(
      action: ImportRowAction.blocked,
      accountId: primaryAccount?.existingId,
      counterAccountId: counterAccount?.existingId,
      categoryId: category?.existingId,
      occurredAt: occurredAt,
      utcOffsetMinutes: offset,
      contentFingerprintHash: fingerprint,
      tagIdsByName: tagIdsByName,
    );
  }

  if (rowCandidates.isNotEmpty) {
    final decision = mapping.duplicateDecisions[draft.rowKey];
    if (decision == null) {
      issues.add(
        const ImportRowIssue(
          code: 'similar_candidate_decision_required',
          message: '发现仅相似交易（非确定重复），必须逐项选择“关联为重复”“仍然导入”或排除。',
          field: 'duplicate',
        ),
      );
      return row(
        action: ImportRowAction.needsDecision,
        accountId: primaryAccount?.existingId,
        counterAccountId: counterAccount?.existingId,
        categoryId: category?.existingId,
        occurredAt: occurredAt,
        utcOffsetMinutes: offset,
        contentFingerprintHash: fingerprint,
        tagIdsByName: tagIdsByName,
      );
    }
    if (decision.action == ImportDuplicateAction.linkExisting) {
      final target = rowCandidates
          .where(
            (candidate) =>
                candidate.transactionId == decision.existingTransactionId,
          )
          .firstOrNull;
      if (target == null) {
        issues.add(
          const ImportRowIssue(
            code: 'duplicate_target_missing',
            message: '所选关联交易已不在候选中，请重新预检后再决定。',
            field: 'duplicate',
          ),
        );
      } else if (decision.expectedRevision != target.revision) {
        issues.add(
          const ImportRowIssue(
            code: 'duplicate_target_changed',
            message: '所选关联交易在预检后已变化，请重新预检。',
            field: 'duplicate',
          ),
        );
      } else {
        final linked = await tx.transaction(target.transactionId);
        if (linked == null || linked.metadata.isDeleted) {
          issues.add(
            const ImportRowIssue(
              code: 'duplicate_target_missing',
              message: '所选关联交易已删除。',
              field: 'duplicate',
            ),
          );
        } else {
          final linkedAccounts = <Account?>[
            state.account(linked.details.accountId),
            if (linked.details.counterAccountId != null)
              state.account(linked.details.counterAccountId!),
          ];
          if (!policy.allows(linked.details, linkedAccounts)) {
            issues.add(
              const ImportRowIssue(
                code: 'edit_scope',
                message: '所选关联交易超出当前可编辑范围，不能追加来源链接。',
                field: 'editScope',
              ),
            );
          } else {
            return row(
              action: ImportRowAction.readyLink,
              accountId: linked.details.accountId,
              counterAccountId: linked.details.counterAccountId,
              categoryId: linked.details.categoryId,
              occurredAt: linked.details.occurredAt,
              utcOffsetMinutes: linked.details.utcOffsetMinutes,
              contentFingerprintHash: fingerprint,
              linkTransactionId: linked.id,
              linkExpectedRevision: linked.metadata.revision,
              tagIdsByName: tagIdsByName,
            );
          }
        }
      }
      return row(
        action: ImportRowAction.blocked,
        accountId: primaryAccount?.existingId,
        counterAccountId: counterAccount?.existingId,
        categoryId: category?.existingId,
        occurredAt: occurredAt,
        utcOffsetMinutes: offset,
        contentFingerprintHash: fingerprint,
        tagIdsByName: tagIdsByName,
      );
    }
  } else if (mapping.duplicateDecisions[draft.rowKey]?.action ==
      ImportDuplicateAction.linkExisting) {
    issues.add(
      const ImportRowIssue(
        code: 'duplicate_target_missing',
        message: '之前选择的重复交易已不再相似，请重新选择“仍然导入”或排除。',
        field: 'duplicate',
      ),
    );
    return row(
      action: ImportRowAction.blocked,
      accountId: primaryAccount?.existingId,
      counterAccountId: counterAccount?.existingId,
      categoryId: category?.existingId,
      occurredAt: occurredAt,
      utcOffsetMinutes: offset,
      contentFingerprintHash: fingerprint,
      tagIdsByName: tagIdsByName,
    );
  }

  return row(
    action: ImportRowAction.readyCreate,
    accountId: primaryAccount?.existingId,
    counterAccountId: counterAccount?.existingId,
    categoryId: category?.existingId,
    occurredAt: occurredAt,
    utcOffsetMinutes: offset,
    contentFingerprintHash: fingerprint,
    tagIdsByName: tagIdsByName,
  );
}

const _placeholderId = '00000000-0000-7000-8000-000000000000';

Future<_ResolvedAccount?> _resolveAccount({
  required ImportRowDraft draft,
  required String name,
  required String currency,
  required ImportMapping mapping,
  required _LiveImportState state,
  required _ImportMappingChecks mappingChecks,
  required List<ImportRowIssue> issues,
  required List<String> evidence,
  required bool counter,
}) async {
  final field = counter ? 'counterAccount' : 'account';
  final key = ImportScenarioKey.account(name, currency);
  final mappedId = mapping.accountMappings[key];
  final newSpec = mapping.newAccounts[key];
  if (mappedId != null && newSpec != null) {
    issues.add(
      ImportRowIssue(
        code: 'ambiguous_account_mapping',
        message: '同一来源账户同时映射到已有账户和新建账户，请只保留一种。',
        field: field,
      ),
    );
    return null;
  }
  if (newSpec != null) {
    final conflict = mappingChecks.accountConflicts[key];
    if (conflict != null) {
      issues.add(
        ImportRowIssue(
          code: 'new_account_name_conflict',
          message: conflict,
          field: field,
        ),
      );
      return null;
    }
    try {
      validateAccountDetails(
        AccountDetails(
          name: newSpec.name,
          currencyCode: newSpec.currencyCode,
          accountType: _accountType(newSpec.accountType),
          nature: _accountNature(newSpec.nature),
          iconKey: newSpec.iconKey,
          colorArgb: newSpec.colorArgb,
          isHidden: false,
          includeInStatistics: newSpec.includeInStatistics,
          note: newSpec.note,
        ),
      );
      validateAmount(newSpec.openingAmountMinor);
      if (newSpec.openingOccurredAt < 0 ||
          newSpec.openingUtcOffsetMinutes < -840 ||
          newSpec.openingUtcOffsetMinutes > 840) {
        throw const ValidationFailure('新建账户期初时间或偏移无效。');
      }
      Currency(newSpec.currencyCode);
    } on AppFailure catch (error) {
      issues.add(
        ImportRowIssue(
          code: 'invalid_new_account',
          message: '新建账户配置无效：${error.message}',
          field: field,
        ),
      );
      return null;
    }
    if (newSpec.currencyCode != currency) {
      issues.add(
        ImportRowIssue(
          code: 'currency_mismatch',
          message: '新建账户币种必须与来源币种 $currency 完全一致。',
          field: field,
        ),
      );
      return null;
    }
    final folded = nameKey(newSpec.name);
    if (state.liveAccounts.any(
      (account) => account.parentId == null && account.nameKey == folded,
    )) {
      issues.add(
        ImportRowIssue(
          code: 'new_account_name_conflict',
          message: '账户“${newSpec.name}”已存在（含隐藏账户），不能重复新建。',
          field: field,
        ),
      );
      return null;
    }
    return _ResolvedAccount(
      key: key,
      displayName: newSpec.name,
      currency: currency,
      openingAt: newSpec.openingOccurredAt,
      newSpec: newSpec,
    );
  }
  if (mappedId != null) {
    final account = state.account(mappedId);
    evidence.add(
      'account:$mappedId:${account?.metadata.revision ?? 0}:'
      '${account?.details.isHidden ?? true}:'
      '${account?.details.currencyCode ?? ''}',
    );
    if (account == null) {
      issues.add(
        ImportRowIssue(
          code: 'account_missing',
          message: '映射的本地账户不存在，请重新选择。',
          field: field,
        ),
      );
      return null;
    }
    if (account.metadata.isDeleted) {
      issues.add(
        ImportRowIssue(
          code: 'account_deleted',
          message: '映射的本地账户已删除，请重新选择。',
          field: field,
        ),
      );
      return null;
    }
    if (account.kind != 'leaf' || account.parentId != null) {
      issues.add(
        ImportRowIssue(
          code: 'account_not_leaf',
          message: '只能映射到独立叶子账户。',
          field: field,
        ),
      );
      return null;
    }
    if (account.details.isHidden) {
      issues.add(
        ImportRowIssue(
          code: 'account_hidden',
          message: '映射的本地账户已隐藏，隐藏账户不能作为新目标。',
          field: field,
        ),
      );
      return null;
    }
    if (account.details.currencyCode != currency) {
      issues.add(
        ImportRowIssue(
          code: 'currency_mismatch',
          message:
              '账户“${account.details.name}”币种为 ${account.details.currencyCode}，与来源 $currency 不一致，系统不会自动换算。',
          field: field,
        ),
      );
      return null;
    }
    return _ResolvedAccount(
      key: key,
      displayName: account.details.name,
      currency: account.details.currencyCode,
      openingAt: 0,
      existingId: account.id,
    );
  }

  final folded = nameKey(name);
  final matches = state.liveAccounts
      .where(
        (account) =>
            account.parentId == null &&
            account.kind == 'leaf' &&
            account.nameKey == folded,
      )
      .toList();
  if (matches.length == 1 &&
      !matches.single.details.isHidden &&
      matches.single.details.currencyCode == currency) {
    final account = matches.single;
    evidence.add('account:${account.id}:${account.metadata.revision}');
    return _ResolvedAccount(
      key: key,
      displayName: account.details.name,
      currency: account.details.currencyCode,
      openingAt: 0,
      existingId: account.id,
    );
  }
  final String message;
  if (matches.any((account) => account.details.isHidden)) {
    message = '同名账户已隐藏，不能作为新目标。';
  } else if (matches.length > 1) {
    message = '存在重名账户，必须人工选择。';
  } else if (matches.length == 1) {
    message =
        '同名账户币种为 ${matches.single.details.currencyCode}，与来源 $currency 不一致，必须人工选择或新建账户。';
  } else {
    message = '未找到对应账户，默认不自动创建；请映射已有账户或显式批准新建。';
  }
  issues.add(
    ImportRowIssue(
      code: 'account_mapping_required',
      message: message,
      field: field,
    ),
  );
  return null;
}

Future<_ResolvedAccount> _checkOpeningBoundary({
  required _LiveImportState state,
  required _ResolvedAccount account,
  required int occurredAt,
  required List<ImportRowIssue> issues,
  required bool counter,
  required List<String> evidence,
}) async {
  if (account.existingId == null) {
    return account;
  }
  final opening = await state.opening(account.existingId!);
  if (opening == null) {
    issues.add(
      ImportRowIssue(
        code: 'opening_missing',
        message: '映射账户缺少终身期初身份，无法安全导入。',
        field: counter ? 'counterAccount' : 'account',
      ),
    );
    return account;
  }
  evidence.add(
    'opening:${account.existingId}:${opening.metadata.revision}:'
    '${opening.occurredAt}:${opening.currencyCode}',
  );
  if (occurredAt <= opening.occurredAt) {
    issues.add(
      ImportRowIssue(
        code: 'opening_boundary',
        message:
            '交易发生时间必须严格晚于账户“${account.displayName}”的期初时刻；早于或等于期初均会阻断，系统不会前移期初。',
        field: counter ? 'counterAccount' : 'account',
      ),
    );
  }
  return account;
}

Future<_ResolvedCategory?> _resolveCategory({
  required ImportRowDraft draft,
  required ImportMapping mapping,
  required _LiveImportState state,
  required _ImportMappingChecks mappingChecks,
  required List<ImportRowIssue> issues,
  required List<String> evidence,
}) async {
  final parentName = draft.categoryParentName!;
  final childName = draft.categoryChildName!;
  final key = ImportScenarioKey.category(draft.kind, parentName, childName);
  final mappedId = mapping.categoryMappings[key];
  final newSpec = mapping.newCategories[key];
  if (mappedId != null && newSpec != null) {
    issues.add(
      const ImportRowIssue(
        code: 'ambiguous_category_mapping',
        message: '同一来源分类同时映射到已有分类和新建分类，请只保留一种。',
        field: 'category',
      ),
    );
    return null;
  }
  if (newSpec != null) {
    final conflict = mappingChecks.categoryConflicts[key];
    if (conflict != null) {
      issues.add(
        ImportRowIssue(
          code: 'new_category_name_conflict',
          message: conflict,
          field: 'category',
        ),
      );
      return null;
    }
    try {
      validateCategoryDetails(
        CategoryDetails(
          name: newSpec.name,
          kind: newSpec.kind,
          iconKey: newSpec.iconKey,
          colorArgb: newSpec.colorArgb,
          isHidden: false,
          note: newSpec.note,
        ),
      );
      if (newSpec.kind != _categoryKind(draft.kind)) {
        throw const InvalidCategory('新建分类类型必须与交易类型一致。');
      }
      if (newSpec.parentId != null && newSpec.newParentKey != null) {
        throw const InvalidCategory('新建二级分类只能指定已有父类或同时新建父类中的一种。');
      }
      if (newSpec.parentId != null) {
        final parent = state.category(newSpec.parentId!);
        if (parent == null ||
            parent.metadata.isDeleted ||
            parent.details.level != 1 ||
            parent.details.kind != newSpec.kind ||
            parent.details.isHidden) {
          throw const InvalidCategory('新建分类必须指定同类型、未隐藏的存活一级父类。');
        }
        evidence.add('category:${parent.id}:${parent.metadata.revision}');
      } else if (newSpec.newParentKey != null) {
        final parentSpec = mapping.newCategories[newSpec.newParentKey!];
        if (parentSpec == null ||
            parentSpec.kind != newSpec.kind ||
            parentSpec.parentId != null ||
            parentSpec.newParentKey != null) {
          throw const InvalidCategory('同时新建一级父类时必须提供有效的同类型父类配置。');
        }
        validateCategoryDetails(
          CategoryDetails(
            name: parentSpec.name,
            kind: parentSpec.kind,
            iconKey: parentSpec.iconKey,
            colorArgb: parentSpec.colorArgb,
            note: parentSpec.note,
          ),
        );
      } else {
        throw const InvalidCategory('新建二级分类必须指定同类型一级父类（已有父类或同时批准新建父类）。');
      }
    } on AppFailure catch (error) {
      issues.add(
        ImportRowIssue(
          code: 'invalid_new_category',
          message: '新建分类配置无效：${error.message}',
          field: 'category',
        ),
      );
      return null;
    }
    return _ResolvedCategory(
      key: key,
      displayName: '$parentName / ${newSpec.name}',
      newSpec: newSpec,
    );
  }
  if (mappedId != null) {
    final category = state.category(mappedId);
    final parent = category?.details.parentId == null
        ? null
        : state.category(category!.details.parentId!);
    evidence.add(
      'category:$mappedId:${category?.metadata.revision ?? 0}:'
      '${parent?.metadata.revision ?? 0}',
    );
    final problem = _categoryTargetProblem(
      state,
      category,
      draft.kind,
      parentName,
      childName,
    );
    if (problem != null) {
      issues.add(
        ImportRowIssue(
          code: 'invalid_category_target',
          message: problem,
          field: 'category',
        ),
      );
      return null;
    }
    return _ResolvedCategory(
      key: key,
      displayName: '$parentName / $childName',
      existingId: mappedId,
    );
  }
  final match = _autoCategory(state, draft.kind, parentName, childName);
  if (match.$1 != null) {
    final category = match.$1!;
    final parent = state.category(category.details.parentId!)!;
    evidence.add(
      'category:${category.id}:${category.metadata.revision}:'
      '${parent.metadata.revision}',
    );
    return _ResolvedCategory(
      key: key,
      displayName: '${parent.details.name} / ${category.details.name}',
      existingId: category.id,
    );
  }
  issues.add(
    ImportRowIssue(
      code: 'category_mapping_required',
      message: match.$2 ?? '未找到匹配的二级分类，请人工映射或批准新建。',
      field: 'category',
    ),
  );
  return null;
}

String? _categoryTargetProblem(
  _LiveImportState state,
  Category? category,
  ImportRowKind rowKind,
  String parentName,
  String childName,
) {
  if (category == null) return '映射的本地分类不存在，请重新选择';
  if (category.metadata.isDeleted) return '映射的本地分类已删除，请重新选择';
  if (category.details.kind != _categoryKind(rowKind)) {
    return '分类类型与交易类型不一致';
  }
  if (category.details.level != 2) return '交易必须映射到二级分类';
  final parent = state.category(category.details.parentId);
  if (parent == null || parent.metadata.isDeleted) {
    return '分类的一级父类已删除或不存在';
  }
  if (parent.details.level != 1 ||
      parent.details.kind != category.details.kind) {
    return '分类父级结构无效';
  }
  if (category.details.isHidden || parent.details.isHidden) {
    return '隐藏分类或其父类不能作为新目标';
  }
  return null;
}

String? _newCategoryTargetProblem(
  _LiveImportState state,
  ImportMapping mapping,
  ImportRowKind rowKind,
  ImportNewCategorySpec spec,
) {
  if (spec.kind != _categoryKind(rowKind)) {
    return '新建分类类型与来源交易类型不一致';
  }
  if (spec.parentId != null && spec.newParentKey != null) {
    return '新建分类不能同时指定已有父类与同时新建父类';
  }
  try {
    validateCategoryDetails(
      CategoryDetails(
        name: spec.name,
        kind: spec.kind,
        iconKey: spec.iconKey,
        colorArgb: spec.colorArgb,
        note: spec.note,
      ),
    );
  } on AppFailure catch (error) {
    return '新建分类配置无效：${error.message}';
  }
  if (spec.parentId != null) {
    final parent = state.category(spec.parentId);
    if (parent == null || parent.metadata.isDeleted) {
      return '预设引用的一级父类已删除或不存在，请重新选择父类';
    }
    if (parent.details.isHidden) {
      return '预设引用的一级父类已隐藏，不能作为新目标';
    }
    if (parent.details.level != 1 || parent.details.kind != spec.kind) {
      return '预设引用的一级父类类型或层级无效';
    }
    final folded = nameKey(spec.name);
    final duplicate = state.liveCategories.any(
      (category) =>
          category.details.kind == spec.kind &&
          category.details.level == 2 &&
          category.details.parentId == spec.parentId &&
          category.nameKey == folded,
    );
    if (duplicate) {
      return '所选一级父类下已存在同名二级分类（含隐藏分类）';
    }
    return null;
  }
  if (spec.newParentKey != null) {
    final parentSpec = mapping.newCategories[spec.newParentKey!];
    if (parentSpec == null ||
        parentSpec.kind != spec.kind ||
        parentSpec.parentId != null ||
        parentSpec.newParentKey != null) {
      return '同时新建的一级父类配置无效';
    }
    try {
      validateCategoryDetails(
        CategoryDetails(
          name: parentSpec.name,
          kind: parentSpec.kind,
          iconKey: parentSpec.iconKey,
          colorArgb: parentSpec.colorArgb,
          note: parentSpec.note,
        ),
      );
    } on AppFailure catch (error) {
      return '同时新建的一级父类配置无效：${error.message}';
    }
    final folded = nameKey(parentSpec.name);
    if (state.liveCategories.any(
      (category) =>
          category.details.level == 1 &&
          category.details.kind == parentSpec.kind &&
          category.nameKey == folded,
    )) {
      return '同时新建的一级父类“${parentSpec.name}”已存在（含隐藏分类），请调整名称或映射已有父类';
    }
    return null;
  }
  return '新建二级分类必须指定同类型一级父类（已有父类或同时批准新建父类）';
}

(Category?, String?, List<String>) _autoCategory(
  _LiveImportState state,
  ImportRowKind rowKind,
  String parentName,
  String childName,
) {
  final kind = _categoryKind(rowKind);
  final parentKey = nameKey(parentName);
  final childKey = nameKey(childName);
  final candidates = <Category>[];
  for (final category in state.liveCategories) {
    if (category.details.kind != kind ||
        category.details.level != 2 ||
        category.nameKey != childKey) {
      continue;
    }
    final parent = state.category(category.details.parentId);
    if (parent == null ||
        parent.metadata.isDeleted ||
        parent.details.kind != kind ||
        parent.details.level != 1 ||
        parent.nameKey != parentKey) {
      continue;
    }
    candidates.add(category);
  }
  if (candidates.length == 1) {
    final category = candidates.single;
    final parent = state.category(category.details.parentId)!;
    if (category.details.isHidden || parent.details.isHidden) {
      return (null, '匹配到的分类或其父类已隐藏，不能作为新目标', [category.id]);
    }
    return (category, null, [category.id]);
  }
  if (candidates.isNotEmpty) {
    return (
      null,
      '存在多个同名分类，必须人工选择',
      [for (final category in candidates) category.id],
    );
  }
  return (null, '未找到同名且未隐藏的两级分类，请人工映射或明确批准新建', const []);
}

Future<List<_ResolvedTag>> _resolveTags({
  required ImportRowDraft draft,
  required ImportMapping mapping,
  required _LiveImportState state,
  required _ImportMappingChecks mappingChecks,
  required List<ImportRowIssue> issues,
  required List<String> evidence,
}) async {
  final resolved = <_ResolvedTag>[];
  for (final name in draft.tagNames) {
    final key = ImportScenarioKey.tag(name);
    final mappedId = mapping.tagMappings[key];
    final newName = mapping.newTags[key];
    if (mappedId != null && newName != null) {
      issues.add(
        ImportRowIssue(
          code: 'ambiguous_tag_mapping',
          message: '标签“$name”同时映射到已有标签和新建标签，请只保留一种。',
          field: 'tag',
        ),
      );
      continue;
    }
    if (newName != null) {
      final conflict = mappingChecks.tagConflicts[key];
      if (conflict != null) {
        issues.add(
          ImportRowIssue(
            code: 'new_tag_name_conflict',
            message: conflict,
            field: 'tag',
          ),
        );
        continue;
      }
      try {
        validateTagDetails(TagDetails(name: newName));
      } on AppFailure catch (error) {
        issues.add(
          ImportRowIssue(
            code: 'invalid_new_tag',
            message: '新建标签“$newName”无效：${error.message}',
            field: 'tag',
          ),
        );
        continue;
      }
      resolved.add(_ResolvedTag(key: key, name: newName, isNew: true));
      continue;
    }
    if (mappedId != null) {
      final tag = state.tag(mappedId);
      evidence.add('tag:$mappedId:${tag?.metadata.revision ?? 0}');
      if (tag == null || tag.metadata.isDeleted) {
        issues.add(
          ImportRowIssue(
            code: 'tag_missing',
            message: '映射的标签“$name”不存在或已删除，请重新选择。',
            field: 'tag',
          ),
        );
      } else if (tag.details.isHidden) {
        issues.add(
          ImportRowIssue(
            code: 'tag_hidden',
            message: '标签“$name”已隐藏，不能作为新目标。',
            field: 'tag',
          ),
        );
      } else {
        resolved.add(
          _ResolvedTag(
            key: key,
            name: tag.details.name,
            existingId: tag.id,
            isNew: false,
          ),
        );
      }
      continue;
    }
    final matches = state.liveTags.where((tag) => tag.nameKey == key).toList();
    if (matches.length == 1 && !matches.single.details.isHidden) {
      final tag = matches.single;
      evidence.add('tag:${tag.id}:${tag.metadata.revision}');
      resolved.add(
        _ResolvedTag(
          key: key,
          name: tag.details.name,
          existingId: tag.id,
          isNew: false,
        ),
      );
    } else if (matches.length == 1 && matches.single.details.isHidden) {
      issues.add(
        ImportRowIssue(
          code: 'tag_hidden',
          message: '同名标签“$name”已隐藏，不能自动匹配或新建同名标签。',
          field: 'tag',
        ),
      );
    } else {
      issues.add(
        ImportRowIssue(
          code: 'tag_mapping_required',
          message: '未找到标签“$name”，请选择已有标签或明确批准新建。',
          field: 'tag',
        ),
      );
    }
  }
  return resolved;
}

Future<void> _validateAggregateBalances({
  required ImportParsedDocument document,
  required ImportMapping mapping,
  required _LiveImportState state,
  required List<ImportPreflightRow> rows,
  required List<ImportRowIssue> issues,
  required List<String> evidence,
}) async {
  final deltas = <String, BigInt>{};
  final newOpening = <String, ImportNewAccountSpec>{};
  final labels = <String, String>{};
  final drafts = {for (final draft in document.rows) draft.rowKey: draft};
  for (final row in rows.where(
    (row) => row.action == ImportRowAction.readyCreate,
  )) {
    final draft = drafts[row.rowKey];
    if (draft == null) continue;
    final primaryKey = ImportScenarioKey.account(
      draft.accountName!,
      draft.currencyCode!,
    );
    final primary = row.accountId ?? 'new:$primaryKey';
    if (row.accountId == null) {
      final spec = mapping.newAccounts[primaryKey];
      if (spec == null) continue;
      newOpening[primary] ??= spec;
      labels[primary] = spec.name;
    } else {
      labels[primary] =
          state.account(row.accountId!)?.details.name ?? row.accountId!;
    }
    final amount = BigInt.from(row.amountMinor ?? 0);
    if (draft.kind == ImportRowKind.income) {
      deltas[primary] = (deltas[primary] ?? BigInt.zero) + amount;
    } else {
      deltas[primary] = (deltas[primary] ?? BigInt.zero) - amount;
    }
    if (draft.kind == ImportRowKind.transfer) {
      final counterKey = ImportScenarioKey.account(
        draft.counterAccountName!,
        draft.counterCurrencyCode!,
      );
      final counter = row.counterAccountId ?? 'new:$counterKey';
      if (row.counterAccountId == null) {
        final spec = mapping.newAccounts[counterKey];
        if (spec == null) continue;
        newOpening[counter] ??= spec;
        labels[counter] = spec.name;
      } else {
        labels[counter] =
            state.account(row.counterAccountId!)?.details.name ??
            row.counterAccountId!;
      }
      deltas[counter] =
          (deltas[counter] ?? BigInt.zero) +
          BigInt.from(row.counterAmountMinor ?? 0);
    }
  }
  final accountIds = {...deltas.keys, ...newOpening.keys};
  for (final id in accountIds.toList()..sort()) {
    final BigInt base;
    if (newOpening.containsKey(id)) {
      base = BigInt.from(newOpening[id]!.openingAmountMinor);
    } else {
      final projection = await state.projection(id);
      if (projection == null) {
        issues.add(
          ImportRowIssue(
            code: 'projection_missing',
            message: '账户“${labels[id] ?? id}”缺少余额投影，无法完成导入。',
            field: 'balance',
          ),
        );
        continue;
      }
      evidence.add(
        'projection:$id:${projection.balanceMinor}:${projection.calculatedAt}',
      );
      base = BigInt.from(projection.balanceMinor);
    }
    final finalBalance = base + (deltas[id] ?? BigInt.zero);
    try {
      checkedBalance(finalBalance);
    } on AppFailure {
      issues.add(
        ImportRowIssue(
          code: 'balance_overflow',
          message: '账户“${labels[id] ?? id}”导入后的最终余额超过 int64 范围；请排除部分行后重新预检。',
          field: 'balance',
        ),
      );
    }
  }
}

String _sourceSummary(ImportRowDraft draft) {
  if (draft.kind == ImportRowKind.opening && draft.automaticallyExcluded) {
    return '第 ${draft.startLine} 行 · 期初（opening） · 不导入';
  }
  final amount = draft.amountMinor == null
      ? '金额无效'
      : '${draft.amountMinor} minor';
  return '第 ${draft.startLine} 行 · ${draft.kind.name} · '
      '${draft.accountName ?? '未知账户'} ${draft.currencyCode ?? '?'} · $amount';
}

bool _isLogicalKind(ImportRowKind kind) =>
    kind == ImportRowKind.income ||
    kind == ImportRowKind.expense ||
    kind == ImportRowKind.transfer;

TransactionKind _transactionKind(ImportRowKind kind) => switch (kind) {
  ImportRowKind.income => TransactionKind.income,
  ImportRowKind.expense => TransactionKind.expense,
  ImportRowKind.transfer => TransactionKind.transfer,
  _ => TransactionKind.expense,
};

CategoryKind _categoryKind(ImportRowKind kind) => switch (kind) {
  ImportRowKind.income => CategoryKind.income,
  ImportRowKind.transfer => CategoryKind.transfer,
  _ => CategoryKind.expense,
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

String _planToken({
  required ImportParsedDocument document,
  required ImportMapping mapping,
  required List<ImportPreflightRow> rows,
  required List<ImportRowIssue> globalIssues,
  required List<String> evidence,
}) {
  final payload = <Object?>[
    'import-plan-v1',
    document.sha256,
    document.format?.wireName,
    document.encoding.wireName,
    document.timezoneName,
    {
      'accounts': mapping.accountMappings,
      'newAccounts': {
        for (final entry in mapping.newAccounts.entries)
          entry.key: {
            'name': entry.value.name,
            'currency': entry.value.currencyCode,
            'type': entry.value.accountType.name,
            'nature': entry.value.nature.name,
            'openingAt': entry.value.openingOccurredAt,
            'openingAmount': entry.value.openingAmountMinor,
            'openingOffset': entry.value.openingUtcOffsetMinutes,
            'iconKey': entry.value.iconKey,
            'colorArgb': entry.value.colorArgb,
            'includeInStatistics': entry.value.includeInStatistics,
            'note': entry.value.note,
          },
      },
      'categories': mapping.categoryMappings,
      'newCategories': {
        for (final entry in mapping.newCategories.entries)
          entry.key: {
            'name': entry.value.name,
            'kind': entry.value.kind.name,
            'parentId': entry.value.parentId,
            'newParentKey': entry.value.newParentKey,
            'iconKey': entry.value.iconKey,
            'colorArgb': entry.value.colorArgb,
            'note': entry.value.note,
          },
      },
      'tags': mapping.tagMappings,
      'newTags': mapping.newTags,
      'decisions': {
        for (final entry in mapping.duplicateDecisions.entries)
          entry.key: {
            'action': entry.value.action.name,
            'transaction': entry.value.existingTransactionId,
            'revision': entry.value.expectedRevision,
          },
      },
      'excluded': mapping.excludedRowKeys.toList()..sort(),
      'timezone': mapping.timezoneOverride,
      'batchTimezone': resolveImportBatchTimezone(document, mapping),
      'timezoneConfirmed': mapping.timezoneConfirmed,
      'dstPolicy': mapping.dstPolicy.wireName,
    },
    [
      for (final row in rows)
        {
          'row': row.rowKey,
          'action': row.action.name,
          'account': row.accountId,
          'counter': row.counterAccountId,
          'category': row.categoryId,
          'at': row.occurredAt,
          'offset': row.utcOffsetMinutes,
          'amount': row.amountMinor,
          'currency': row.currencyCode,
          'counterAmount': row.counterAmountMinor,
          'counterCurrency': row.counterCurrencyCode,
          'identity': row.sourceIdentityHash,
          'fingerprint': row.contentFingerprintHash,
          'link': row.linkTransactionId,
          'linkRevision': row.linkExpectedRevision,
          'tags': row.tagIdsByName,
          'issues': [for (final issue in row.issues) issue.code],
        },
    ],
    [for (final issue in globalIssues) issue.code],
    evidence.toSet().toList()..sort(),
  ];
  return sha256
      .convert(utf8.encode(canonicalizeImportJson(payload)))
      .toString();
}
