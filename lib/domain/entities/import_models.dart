import 'dart:convert';

import '../../core/text/name_normalizer.dart';
import '../value_objects/revision.dart';
import 'category.dart';
import 'logical_transaction.dart';

const importMaxFileBytes = 64 * 1024 * 1024;
const importMaxRawRows = 20000;
const importMaxLogicalTransactions = 10000;
const importParserVersion = 1;
const importNormalizationVersion = 1;

enum ImportSourceFormat {
  wmmCsvV1('wmm_csv_v1', 'where_my_money CSV v1'),
  ezBookkeepingCsv('ezbookkeeping_csv', 'ezBookkeeping CSV'),
  ezBookkeepingTsv('ezbookkeeping_tsv', 'ezBookkeeping TSV'),
  wechatPayCsvV1('wechat_pay_csv_v1', '微信支付 CSV', '官方 11 列表头'),
  alipayWebCsvV1('alipay_web_csv_v1', '支付宝 CSV', '网页版 16 列表头'),
  alipayAppCsvV1('alipay_app_csv_v1', '支付宝 CSV', 'App 版 12 列表头'),
  customCsv('custom_csv', '通用自定义 CSV');

  const ImportSourceFormat(this.wireName, this.label, [this.variantLabel]);

  final String wireName;
  final String label;
  final String? variantLabel;

  bool get isWechatPay => this == ImportSourceFormat.wechatPayCsvV1;
  bool get isAlipay =>
      this == ImportSourceFormat.alipayWebCsvV1 ||
      this == ImportSourceFormat.alipayAppCsvV1;
  bool get requiresOfficialHeader => isWechatPay || isAlipay;
  String get displayLabel =>
      variantLabel == null ? label : '$label · $variantLabel';

  static ImportSourceFormat? tryDecode(String value) {
    for (final format in values) {
      if (format.wireName == value) return format;
    }
    return null;
  }
}

enum ImportTextEncoding {
  utf8('utf-8', 'UTF-8'),
  gbk('gbk', 'GBK'),
  gb18030('gb18030', 'GB18030');

  const ImportTextEncoding(this.wireName, this.label);

  final String wireName;
  final String label;

  static ImportTextEncoding decode(String value) {
    for (final encoding in values) {
      if (encoding.wireName == value) return encoding;
    }
    throw ArgumentError.value(value, 'encoding', '不支持的文本编码');
  }
}

enum ImportRowKind {
  income,
  expense,
  transfer,
  opening,
  balanceModification,
  unsupported,
}

enum ImportDuplicateAction { stillImport, linkExisting }

enum ImportTransferSide { outgoing, incoming }

enum ImportRowSpecialKind {
  refund('退款/冲销'),
  fee('手续费拆分'),
  neutralExcluded('中性/不计收支排除'),
  nonPostedExcluded('非入账状态排除'),
  transferSingleSide('单侧转账'),
  transferPairCandidate('转账配对'),
  sourceIdentityConflict('同号冲突'),
  paymentSplit('多账户拆分'),
  feeSplitRequired('总额含手续费待拆分');

  const ImportRowSpecialKind(this.label);
  final String label;
}

enum ImportRowAction {
  readyCreate,
  readyLink,
  definiteDuplicate,
  needsDecision,
  blocked,
  excluded,
}

enum ImportDstPolicy {
  ask('ask', '遇到夏令时歧义时询问'),
  earlier('earlier', '重复时刻采用较早实例'),
  later('later', '重复时刻采用较晚实例'),
  shiftForward('shift_forward', '不存在时刻顺延到首个有效时间');

  const ImportDstPolicy(this.wireName, this.label);

  final String wireName;
  final String label;

  static ImportDstPolicy decode(String value) {
    for (final policy in values) {
      if (policy.wireName == value) return policy;
    }
    throw ArgumentError.value(value, 'dstPolicy', '不支持的夏令时处理方式');
  }
}

final class ImportLimits {
  const ImportLimits({
    this.maxFileBytes = importMaxFileBytes,
    this.maxRawRows = importMaxRawRows,
    this.maxLogicalTransactions = importMaxLogicalTransactions,
  });

  final int maxFileBytes;
  final int maxRawRows;
  final int maxLogicalTransactions;
}

final class ImportDecodedSource {
  const ImportDecodedSource({
    required this.displayName,
    required this.byteLength,
    required this.sha256,
    required this.encoding,
    required this.text,
  });

  final String displayName;
  final int byteLength;
  final String sha256;
  final ImportTextEncoding encoding;
  final String text;
}

final class ImportCsvRecord {
  const ImportCsvRecord({
    required this.recordIndex,
    required this.startLine,
    required this.endLine,
    required this.fields,
  });

  /// One-based data-record position, excluding the configured header row.
  final int recordIndex;
  final int startLine;
  final int endLine;
  final List<String> fields;
}

final class ImportLocalDateTime {
  const ImportLocalDateTime({
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.minute,
    required this.second,
  });

  final int year;
  final int month;
  final int day;
  final int hour;
  final int minute;
  final int second;

  String get sortable =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}T'
      '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}:'
      '${second.toString().padLeft(2, '0')}';
}

final class ImportRowIssue {
  const ImportRowIssue({
    required this.code,
    required this.message,
    this.field,
    this.canExclude = true,
  });

  final String code;
  final String message;
  final String? field;
  final bool canExclude;
}

/// One local transaction effect produced by a single source record.
///
/// Most formats produce only `main`. Official bill adapters may add `fee`,
/// `refund` or `split_*` effects while all effects keep the same source
/// identity hash and differ by [effectKey].
final class ImportRowEffectSpec {
  const ImportRowEffectSpec({
    required this.effectKey,
    required this.kind,
    this.accountName,
    this.currencyCode,
    this.amountMinor,
    this.counterAccountName,
    this.counterCurrencyCode,
    this.counterAmountMinor,
    this.categoryParentName,
    this.categoryChildName,
    this.note = '',
    this.accountIdOverride,
    this.isFee = false,
    this.isSplitComponent = false,
  });

  final String effectKey;
  final ImportRowKind kind;
  final String? accountName;
  final String? currencyCode;
  final int? amountMinor;
  final String? counterAccountName;
  final String? counterCurrencyCode;
  final int? counterAmountMinor;
  final String? categoryParentName;
  final String? categoryChildName;
  final String note;
  final String? accountIdOverride;
  final bool isFee;
  final bool isSplitComponent;

  ImportRowEffectSpec copyWith({
    String? effectKey,
    ImportRowKind? kind,
    String? accountName,
    String? currencyCode,
    int? amountMinor,
    String? counterAccountName,
    String? counterCurrencyCode,
    int? counterAmountMinor,
    String? categoryParentName,
    String? categoryChildName,
    String? note,
    String? accountIdOverride,
    bool? isFee,
    bool? isSplitComponent,
  }) => ImportRowEffectSpec(
    effectKey: effectKey ?? this.effectKey,
    kind: kind ?? this.kind,
    accountName: accountName ?? this.accountName,
    currencyCode: currencyCode ?? this.currencyCode,
    amountMinor: amountMinor ?? this.amountMinor,
    counterAccountName: counterAccountName ?? this.counterAccountName,
    counterCurrencyCode: counterCurrencyCode ?? this.counterCurrencyCode,
    counterAmountMinor: counterAmountMinor ?? this.counterAmountMinor,
    categoryParentName: categoryParentName ?? this.categoryParentName,
    categoryChildName: categoryChildName ?? this.categoryChildName,
    note: note ?? this.note,
    accountIdOverride: accountIdOverride ?? this.accountIdOverride,
    isFee: isFee ?? this.isFee,
    isSplitComponent: isSplitComponent ?? this.isSplitComponent,
  );
}

String importEffectDecisionKey(String rowKey, String effectKey) =>
    effectKey == 'main' ? rowKey : '$rowKey:$effectKey';

final class ImportRowDraft {
  ImportRowDraft({
    required this.rowKey,
    required this.recordIndex,
    required this.startLine,
    required this.rawContent,
    required this.kind,
    this.strongSourceNamespace,
    this.strongSourceId,
    this.accountName,
    this.currencyCode,
    this.amountMinor,
    this.counterAccountName,
    this.counterCurrencyCode,
    this.counterAmountMinor,
    this.categoryParentName,
    this.categoryChildName,
    List<String>? tagNames,
    this.note = '',
    this.occurredAtMs,
    this.utcOffsetMinutes,
    this.localDateTime,
    this.sourceTimezoneName,
    this.explicitOffsetMinutes,
    this.timezoneLockedByConfig = false,
    this.timezoneRequiresConfirmation = false,
    this.automaticallyExcluded = false,
    this.automaticExclusionReason,
    List<ImportRowIssue>? issues,
    List<ImportRowEffectSpec>? effectSpecs,
    Set<ImportRowSpecialKind>? specialKinds,
    this.specialDetail,
    this.requiresExplicitAccountMapping = false,
    this.isTransferSideRecord = false,
    this.transferSide,
    this.transferLinkKey,
    this.requiresPaymentSplit = false,
    this.feeIncludedInAmount = false,
  }) : tagNames = List.unmodifiable(tagNames ?? const []),
       issues = List.unmodifiable(issues ?? const []),
       effectSpecs = List.unmodifiable(effectSpecs ?? const []),
       specialKinds = Set.unmodifiable(specialKinds ?? const {});

  final String rowKey;
  final int recordIndex;
  final int startLine;
  final String rawContent;
  final ImportRowKind kind;
  final String? strongSourceNamespace;
  final String? strongSourceId;
  final String? accountName;
  final String? currencyCode;
  final int? amountMinor;
  final String? counterAccountName;
  final String? counterCurrencyCode;
  final int? counterAmountMinor;
  final String? categoryParentName;
  final String? categoryChildName;
  final List<String> tagNames;
  final String note;
  final int? occurredAtMs;
  final int? utcOffsetMinutes;
  final ImportLocalDateTime? localDateTime;
  final String? sourceTimezoneName;
  final int? explicitOffsetMinutes;
  final bool timezoneLockedByConfig;
  final bool timezoneRequiresConfirmation;
  final bool automaticallyExcluded;
  final String? automaticExclusionReason;
  final List<ImportRowIssue> issues;
  final List<ImportRowEffectSpec> effectSpecs;
  final Set<ImportRowSpecialKind> specialKinds;
  final String? specialDetail;
  final bool requiresExplicitAccountMapping;
  final bool isTransferSideRecord;
  final ImportTransferSide? transferSide;
  final String? transferLinkKey;
  final bool requiresPaymentSplit;
  final bool feeIncludedInAmount;

  bool get hasFatalDraftIssue => issues.isNotEmpty;

  List<ImportRowEffectSpec> get effectiveEffectSpecs {
    if (effectSpecs.isNotEmpty) return effectSpecs;
    return [
      ImportRowEffectSpec(
        effectKey: 'main',
        kind: kind,
        accountName: accountName,
        currencyCode: currencyCode,
        amountMinor: amountMinor,
        counterAccountName: counterAccountName,
        counterCurrencyCode: counterCurrencyCode,
        counterAmountMinor: counterAmountMinor,
        categoryParentName: categoryParentName,
        categoryChildName: categoryChildName,
        note: note,
      ),
    ];
  }

  ImportRowDraft copyWith({
    int? occurredAtMs,
    int? utcOffsetMinutes,
    ImportLocalDateTime? localDateTime,
    String? sourceTimezoneName,
    int? explicitOffsetMinutes,
    bool? timezoneLockedByConfig,
    bool? timezoneRequiresConfirmation,
    List<ImportRowIssue>? issues,
    List<ImportRowEffectSpec>? effectSpecs,
    Set<ImportRowSpecialKind>? specialKinds,
    String? specialDetail,
    bool? requiresExplicitAccountMapping,
    bool? isTransferSideRecord,
    ImportTransferSide? transferSide,
    String? transferLinkKey,
    bool? requiresPaymentSplit,
    bool? feeIncludedInAmount,
  }) => ImportRowDraft(
    rowKey: rowKey,
    recordIndex: recordIndex,
    startLine: startLine,
    rawContent: rawContent,
    kind: kind,
    strongSourceNamespace: strongSourceNamespace,
    strongSourceId: strongSourceId,
    accountName: accountName,
    currencyCode: currencyCode,
    amountMinor: amountMinor,
    counterAccountName: counterAccountName,
    counterCurrencyCode: counterCurrencyCode,
    counterAmountMinor: counterAmountMinor,
    categoryParentName: categoryParentName,
    categoryChildName: categoryChildName,
    tagNames: tagNames,
    note: note,
    occurredAtMs: occurredAtMs ?? this.occurredAtMs,
    utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
    localDateTime: localDateTime ?? this.localDateTime,
    sourceTimezoneName: sourceTimezoneName ?? this.sourceTimezoneName,
    explicitOffsetMinutes: explicitOffsetMinutes ?? this.explicitOffsetMinutes,
    timezoneLockedByConfig:
        timezoneLockedByConfig ?? this.timezoneLockedByConfig,
    timezoneRequiresConfirmation:
        timezoneRequiresConfirmation ?? this.timezoneRequiresConfirmation,
    automaticallyExcluded: automaticallyExcluded,
    automaticExclusionReason: automaticExclusionReason,
    issues: issues ?? this.issues,
    effectSpecs: effectSpecs ?? this.effectSpecs,
    specialKinds: specialKinds ?? this.specialKinds,
    specialDetail: specialDetail ?? this.specialDetail,
    requiresExplicitAccountMapping:
        requiresExplicitAccountMapping ?? this.requiresExplicitAccountMapping,
    isTransferSideRecord: isTransferSideRecord ?? this.isTransferSideRecord,
    transferSide: transferSide ?? this.transferSide,
    transferLinkKey: transferLinkKey ?? this.transferLinkKey,
    requiresPaymentSplit: requiresPaymentSplit ?? this.requiresPaymentSplit,
    feeIncludedInAmount: feeIncludedInAmount ?? this.feeIncludedInAmount,
  );
}

final class ImportParsedDocument {
  ImportParsedDocument({
    required this.displayName,
    required this.byteLength,
    required this.sha256,
    required this.encoding,
    required this.format,
    required this.delimiter,
    required this.timezoneName,
    List<ImportRowDraft>? rows,
    Map<String, Object?>? configuration,
  }) : rows = List.unmodifiable(rows ?? const []),
       configuration = Map.unmodifiable(configuration ?? const {});

  final String displayName;
  final int byteLength;
  final String sha256;
  final ImportTextEncoding encoding;
  final ImportSourceFormat? format;
  final String? delimiter;
  final String timezoneName;
  final List<ImportRowDraft> rows;
  final Map<String, Object?> configuration;
}

final class ImportNewAccountSpec {
  const ImportNewAccountSpec({
    required this.key,
    required this.name,
    required this.currencyCode,
    required this.accountType,
    required this.nature,
    required this.openingOccurredAt,
    required this.openingAmountMinor,
    required this.openingUtcOffsetMinutes,
    this.iconKey = 'wallet',
    this.colorArgb = 4283215696,
    this.includeInStatistics = true,
    this.note = '',
  });

  final String key;
  final String name;
  final String currencyCode;
  final ImportAccountType accountType;
  final ImportAccountNature nature;
  final int openingOccurredAt;
  final int openingAmountMinor;
  final int openingUtcOffsetMinutes;
  final String iconKey;
  final int colorArgb;
  final bool includeInStatistics;
  final String note;
}

enum ImportAccountType {
  cash,
  bank,
  creditCard,
  investment,
  receivable,
  payable,
  other,
}

enum ImportAccountNature { asset, liability }

final class ImportNewCategorySpec {
  const ImportNewCategorySpec({
    required this.key,
    required this.name,
    required this.kind,
    this.parentId,
    this.newParentKey,
    this.iconKey = 'category',
    this.colorArgb = 4283215696,
    this.note = '',
  });

  final String key;
  final String name;
  final CategoryKind kind;
  final String? parentId;
  final String? newParentKey;
  final String iconKey;
  final int colorArgb;
  final String note;
}

final class ImportDuplicateDecision {
  const ImportDuplicateDecision.linkExisting({
    required this.existingTransactionId,
    required this.expectedRevision,
  }) : action = ImportDuplicateAction.linkExisting;

  const ImportDuplicateDecision.stillImport()
    : action = ImportDuplicateAction.stillImport,
      existingTransactionId = null,
      expectedRevision = null;

  final ImportDuplicateAction action;
  final String? existingTransactionId;
  final int? expectedRevision;
}

final class ImportTransferPairDecision {
  const ImportTransferPairDecision({
    required this.partnerRowKey,
    required this.currentSide,
  });

  final String partnerRowKey;
  final ImportTransferSide currentSide;
}

final class ImportPaymentSplitComponent {
  const ImportPaymentSplitComponent({
    required this.accountId,
    required this.amountMinor,
  });

  final String accountId;
  final int amountMinor;
}

final class ImportPaymentSplitDecision {
  ImportPaymentSplitDecision({
    required Iterable<ImportPaymentSplitComponent> components,
  }) : components = List.unmodifiable(components);

  final List<ImportPaymentSplitComponent> components;
}

final class ImportMapping {
  ImportMapping({
    Map<String, String>? accountMappings,
    Map<String, ImportNewAccountSpec>? newAccounts,
    Map<String, String>? categoryMappings,
    Map<String, ImportNewCategorySpec>? newCategories,
    Map<String, String>? tagMappings,
    Map<String, String>? newTags,
    Map<String, ImportDuplicateDecision>? duplicateDecisions,
    Set<String>? excludedRowKeys,
    Map<String, String>? transferCounterAccountMappings,
    Map<String, ImportTransferPairDecision>? transferPairDecisions,
    Map<String, ImportPaymentSplitDecision>? paymentSplitDecisions,
    Map<String, int>? feeAmountDecisions,
    this.timezoneOverride,
    this.timezoneConfirmed = false,
    this.dstPolicy = ImportDstPolicy.ask,
  }) : accountMappings = Map.unmodifiable(accountMappings ?? const {}),
       newAccounts = Map.unmodifiable(newAccounts ?? const {}),
       categoryMappings = Map.unmodifiable(categoryMappings ?? const {}),
       newCategories = Map.unmodifiable(newCategories ?? const {}),
       tagMappings = Map.unmodifiable(tagMappings ?? const {}),
       newTags = Map.unmodifiable(newTags ?? const {}),
       duplicateDecisions = Map.unmodifiable(duplicateDecisions ?? const {}),
       excludedRowKeys = Set.unmodifiable(excludedRowKeys ?? const {}),
       transferCounterAccountMappings = Map.unmodifiable(
         transferCounterAccountMappings ?? const {},
       ),
       transferPairDecisions = Map.unmodifiable(
         transferPairDecisions ?? const {},
       ),
       paymentSplitDecisions = Map.unmodifiable(
         paymentSplitDecisions ?? const {},
       ),
       feeAmountDecisions = Map.unmodifiable(feeAmountDecisions ?? const {});

  final Map<String, String> accountMappings;
  final Map<String, ImportNewAccountSpec> newAccounts;
  final Map<String, String> categoryMappings;
  final Map<String, ImportNewCategorySpec> newCategories;
  final Map<String, String> tagMappings;
  final Map<String, String> newTags;
  final Map<String, ImportDuplicateDecision> duplicateDecisions;
  final Set<String> excludedRowKeys;
  final Map<String, String> transferCounterAccountMappings;
  final Map<String, ImportTransferPairDecision> transferPairDecisions;
  final Map<String, ImportPaymentSplitDecision> paymentSplitDecisions;
  final Map<String, int> feeAmountDecisions;
  final String? timezoneOverride;
  final bool timezoneConfirmed;
  final ImportDstPolicy dstPolicy;

  ImportMapping copyWith({
    Map<String, String>? accountMappings,
    Map<String, ImportNewAccountSpec>? newAccounts,
    Map<String, String>? categoryMappings,
    Map<String, ImportNewCategorySpec>? newCategories,
    Map<String, String>? tagMappings,
    Map<String, String>? newTags,
    Map<String, ImportDuplicateDecision>? duplicateDecisions,
    Set<String>? excludedRowKeys,
    Map<String, String>? transferCounterAccountMappings,
    Map<String, ImportTransferPairDecision>? transferPairDecisions,
    Map<String, ImportPaymentSplitDecision>? paymentSplitDecisions,
    Map<String, int>? feeAmountDecisions,
    String? timezoneOverride,
    bool? timezoneConfirmed,
    ImportDstPolicy? dstPolicy,
    bool clearTimezoneOverride = false,
  }) => ImportMapping(
    accountMappings: accountMappings ?? this.accountMappings,
    newAccounts: newAccounts ?? this.newAccounts,
    categoryMappings: categoryMappings ?? this.categoryMappings,
    newCategories: newCategories ?? this.newCategories,
    tagMappings: tagMappings ?? this.tagMappings,
    newTags: newTags ?? this.newTags,
    duplicateDecisions: duplicateDecisions ?? this.duplicateDecisions,
    excludedRowKeys: excludedRowKeys ?? this.excludedRowKeys,
    transferCounterAccountMappings:
        transferCounterAccountMappings ?? this.transferCounterAccountMappings,
    transferPairDecisions: transferPairDecisions ?? this.transferPairDecisions,
    paymentSplitDecisions: paymentSplitDecisions ?? this.paymentSplitDecisions,
    feeAmountDecisions: feeAmountDecisions ?? this.feeAmountDecisions,
    timezoneOverride: clearTimezoneOverride
        ? null
        : (timezoneOverride ?? this.timezoneOverride),
    timezoneConfirmed: timezoneConfirmed ?? this.timezoneConfirmed,
    dstPolicy: dstPolicy ?? this.dstPolicy,
  );
}

final class ImportScenarioKey {
  const ImportScenarioKey._();

  static String account(String name, String currencyCode) =>
      '${nameKey(name)}|$currencyCode';

  static String category(
    ImportRowKind kind,
    String parentName,
    String childName,
  ) => '${kind.name}|${nameKey(parentName)}|${nameKey(childName)}';

  static String tag(String name) => nameKey(name);
}

final class ImportMappingNeed {
  const ImportMappingNeed({
    required this.kind,
    required this.sourceKey,
    required this.label,
    this.detail,
    this.suggestionId,
    this.candidates = const [],
  });

  final String kind;
  final String sourceKey;
  final String label;
  final String? detail;
  final String? suggestionId;
  final List<String> candidates;
}

final class ImportMappingSuggestion {
  ImportMappingSuggestion({
    required this.mapping,
    required List<ImportMappingNeed> needs,
  }) : needs = List.unmodifiable(needs);

  final ImportMapping mapping;
  final List<ImportMappingNeed> needs;
}

final class ImportSimilarCandidate {
  const ImportSimilarCandidate({
    required this.transactionId,
    required this.revision,
    required this.kind,
    required this.occurredAt,
    required this.amountMinor,
    required this.currencyCode,
    required this.note,
  });

  final String transactionId;
  final int revision;
  final TransactionKind kind;
  final int occurredAt;
  final int amountMinor;
  final String currencyCode;
  final String note;
}

final class ImportPreflightEffect {
  ImportPreflightEffect({
    required this.effectKey,
    required this.action,
    this.kind = ImportRowKind.unsupported,
    this.reason,
    List<ImportRowIssue>? issues,
    List<ImportSimilarCandidate>? candidates,
    this.accountId,
    this.counterAccountId,
    this.categoryId,
    this.occurredAt,
    this.utcOffsetMinutes,
    this.amountMinor,
    this.currencyCode,
    this.counterAmountMinor,
    this.counterCurrencyCode,
    this.note,
    this.linkTransactionId,
    this.linkExpectedRevision,
    this.sourceIdentityHash,
    this.contentFingerprintHash,
    Map<String, String>? tagIdsByName,
    this.transactionGroupKey,
    this.primaryInGroup = true,
    this.isFee = false,
    this.isSplitComponent = false,
    this.accountScenarioKey,
    this.counterAccountScenarioKey,
    this.categoryScenarioKey,
  }) : issues = List.unmodifiable(issues ?? const []),
       candidates = List.unmodifiable(candidates ?? const []),
       tagIdsByName = Map.unmodifiable(tagIdsByName ?? const {});

  final String effectKey;
  final ImportRowAction action;
  final ImportRowKind kind;
  final String? reason;
  final List<ImportRowIssue> issues;
  final List<ImportSimilarCandidate> candidates;
  final String? accountId;
  final String? counterAccountId;
  final String? categoryId;
  final int? occurredAt;
  final int? utcOffsetMinutes;
  final int? amountMinor;
  final String? currencyCode;
  final int? counterAmountMinor;
  final String? counterCurrencyCode;
  final String? note;
  final String? linkTransactionId;
  final int? linkExpectedRevision;
  final String? sourceIdentityHash;
  final String? contentFingerprintHash;
  final Map<String, String> tagIdsByName;
  final String? transactionGroupKey;
  final bool primaryInGroup;
  final bool isFee;
  final bool isSplitComponent;
  final String? accountScenarioKey;
  final String? counterAccountScenarioKey;
  final String? categoryScenarioKey;

  bool get isBlocking =>
      action == ImportRowAction.blocked ||
      action == ImportRowAction.needsDecision;

  bool get createsTransaction =>
      action == ImportRowAction.readyCreate && primaryInGroup;
}

final class ImportPreflightRow {
  ImportPreflightRow({
    required this.rowKey,
    required this.recordIndex,
    required this.startLine,
    required this.sourceSummary,
    required this.action,
    this.reason,
    List<ImportRowIssue>? issues,
    List<ImportSimilarCandidate>? candidates,
    this.accountId,
    this.counterAccountId,
    this.categoryId,
    this.occurredAt,
    this.utcOffsetMinutes,
    this.amountMinor,
    this.currencyCode,
    this.counterAmountMinor,
    this.counterCurrencyCode,
    this.note,
    this.linkTransactionId,
    this.linkExpectedRevision,
    this.sourceIdentityHash,
    this.effectKey,
    this.contentFingerprintHash,
    Map<String, String>? tagIdsByName,
    List<ImportPreflightEffect>? effects,
    Set<ImportRowSpecialKind>? specialKinds,
    this.specialDetail,
    this.transferLinkKey,
    this.transferSide,
    this.pairedRowKey,
  }) : issues = List.unmodifiable(issues ?? const []),
       candidates = List.unmodifiable(candidates ?? const []),
       tagIdsByName = Map.unmodifiable(tagIdsByName ?? const {}),
       effects = List.unmodifiable(effects ?? const []),
       specialKinds = Set.unmodifiable(specialKinds ?? const {});

  final String rowKey;
  final int recordIndex;
  final int startLine;
  final String sourceSummary;
  final ImportRowAction action;
  final String? reason;
  final List<ImportRowIssue> issues;
  final List<ImportSimilarCandidate> candidates;
  final String? accountId;
  final String? counterAccountId;
  final String? categoryId;
  final int? occurredAt;
  final int? utcOffsetMinutes;
  final int? amountMinor;
  final String? currencyCode;
  final int? counterAmountMinor;
  final String? counterCurrencyCode;
  final String? note;
  final String? linkTransactionId;
  final int? linkExpectedRevision;
  final String? sourceIdentityHash;
  final String? effectKey;
  final String? contentFingerprintHash;

  /// Keyed by normalized tag name (`nameKey`).
  final Map<String, String> tagIdsByName;
  final List<ImportPreflightEffect> effects;
  final Set<ImportRowSpecialKind> specialKinds;
  final String? specialDetail;
  final String? transferLinkKey;
  final ImportTransferSide? transferSide;
  final String? pairedRowKey;

  List<ImportPreflightEffect> get effectiveEffects {
    if (effects.isNotEmpty) return effects;
    return [
      ImportPreflightEffect(
        effectKey: effectKey ?? 'main',
        action: action,
        reason: reason,
        issues: issues,
        candidates: candidates,
        accountId: accountId,
        counterAccountId: counterAccountId,
        categoryId: categoryId,
        occurredAt: occurredAt,
        utcOffsetMinutes: utcOffsetMinutes,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        counterAmountMinor: counterAmountMinor,
        counterCurrencyCode: counterCurrencyCode,
        note: note,
        linkTransactionId: linkTransactionId,
        linkExpectedRevision: linkExpectedRevision,
        sourceIdentityHash: sourceIdentityHash,
        contentFingerprintHash: contentFingerprintHash,
        tagIdsByName: tagIdsByName,
      ),
    ];
  }

  bool get isBlocking =>
      action == ImportRowAction.blocked ||
      action == ImportRowAction.needsDecision;
}

final class ImportPreflightSummary {
  const ImportPreflightSummary({
    required this.sourceRows,
    required this.readyCreate,
    required this.readyLink,
    required this.definiteDuplicates,
    required this.needsDecision,
    required this.blocked,
    required this.excluded,
    this.logicalEffects = 0,
  });

  final int sourceRows;
  final int readyCreate;
  final int readyLink;
  final int definiteDuplicates;
  final int needsDecision;
  final int blocked;
  final int excluded;
  final int logicalEffects;

  int get emitted => readyCreate + readyLink;
}

final class ImportPreflightReport {
  ImportPreflightReport({
    required this.sourceFileSha256,
    required this.sourceFileName,
    required this.sourceFormat,
    required this.sourceTimezone,
    required this.encoding,
    required this.rows,
    required this.summary,
    required this.planToken,
    List<ImportRowIssue>? globalIssues,
  }) : globalIssues = List.unmodifiable(globalIssues ?? const []);

  final String sourceFileSha256;
  final String sourceFileName;
  final String sourceFormat;
  final String sourceTimezone;
  final ImportTextEncoding encoding;
  final List<ImportPreflightRow> rows;
  final ImportPreflightSummary summary;
  final String planToken;
  final List<ImportRowIssue> globalIssues;

  bool get canCommit =>
      globalIssues.isEmpty && !rows.any((row) => row.isBlocking);
}

final class ImportCommitCommand {
  const ImportCommitCommand({
    required this.document,
    required this.mapping,
    required this.expectedPlanToken,
    required this.batchId,
  });

  final ImportParsedDocument document;
  final ImportMapping mapping;
  final String expectedPlanToken;
  final String batchId;
}

final class ImportCommitResult {
  ImportCommitResult({
    required this.batch,
    required this.createdTransactionIds,
    required this.linkedTransactionIds,
    required this.skippedSourceRows,
    required this.excludedSourceRows,
    required this.alreadyCommitted,
  });

  final ImportBatch batch;
  final List<String> createdTransactionIds;
  final List<String> linkedTransactionIds;
  final int skippedSourceRows;
  final int excludedSourceRows;
  final bool alreadyCommitted;
}

enum ImportBatchStatus {
  committed('committed'),
  reverted('reverted');

  const ImportBatchStatus(this.wireName);
  final String wireName;
}

final class ImportPreset {
  const ImportPreset({
    required this.metadata,
    required this.name,
    required this.nameKey,
    required this.sourceFormat,
    required this.configVersion,
    required this.configJson,
  });

  final RowMetadata metadata;
  final String name;
  final String nameKey;
  final String sourceFormat;
  final int configVersion;
  final String configJson;
  String get id => metadata.id;

  Map<String, Object?> get config {
    final decoded = jsonDecode(configJson);
    if (decoded is! Map) {
      throw const FormatException('导入预设配置不是 JSON 对象。');
    }
    return Map<String, Object?>.from(decoded);
  }
}

final class ImportBatch {
  const ImportBatch({
    required this.metadata,
    required this.sourceFormat,
    required this.parserVersion,
    required this.normalizationVersion,
    required this.sourceFileSha256,
    required this.sourceFileBytes,
    required this.sourceFileName,
    required this.sourceEncoding,
    required this.sourceTimezone,
    required this.configurationJson,
    required this.status,
    required this.sourceRowCount,
    required this.createdTransactionCount,
    required this.linkedExistingTransactionCount,
    required this.emittedTransactionCount,
    required this.skippedSourceRowCount,
    required this.excludedSourceRowCount,
  });

  final RowMetadata metadata;
  final String sourceFormat;
  final int parserVersion;
  final int normalizationVersion;
  final String sourceFileSha256;
  final int sourceFileBytes;
  final String? sourceFileName;
  final String sourceEncoding;
  final String sourceTimezone;
  final String configurationJson;
  final ImportBatchStatus status;
  final int sourceRowCount;
  final int createdTransactionCount;
  final int linkedExistingTransactionCount;
  final int emittedTransactionCount;
  final int skippedSourceRowCount;
  final int excludedSourceRowCount;

  String get id => metadata.id;
}

final class TransactionImportLink {
  const TransactionImportLink({
    required this.metadata,
    required this.batchId,
    required this.transactionId,
    required this.sourceIdentityHash,
    required this.effectKey,
    required this.contentFingerprintHash,
    required this.createdTransaction,
  });

  final RowMetadata metadata;
  final String batchId;
  final String transactionId;
  final String sourceIdentityHash;
  final String effectKey;
  final String contentFingerprintHash;
  final bool createdTransaction;
  String get id => metadata.id;
}

final class ImportBatchTransactionPreview {
  ImportBatchTransactionPreview({
    required this.link,
    required this.transaction,
    required this.tags,
    required this.liveAttachmentCount,
    required this.otherBatchLinkCount,
    required this.manuallyModified,
    bool? createdByBatch,
  }) : createdByBatch = createdByBatch ?? link.createdTransaction;

  final TransactionImportLink link;
  final LogicalTransaction? transaction;
  final List<String> tags;
  final int liveAttachmentCount;
  final int otherBatchLinkCount;
  final bool manuallyModified;
  final bool createdByBatch;
}

final class ImportBatchRevertPreview {
  ImportBatchRevertPreview({
    required this.batch,
    required this.transactions,
    required List<String> blockingReasons,
  }) : blockingReasons = List.unmodifiable(blockingReasons);

  final ImportBatch batch;
  final List<ImportBatchTransactionPreview> transactions;
  final List<String> blockingReasons;
  bool get canRevert => blockingReasons.isEmpty;
  Map<String, int> get expectedTransactionRevisions => {
    for (final item in transactions)
      if (item.link.createdTransaction &&
          item.transaction != null &&
          !item.transaction!.metadata.isDeleted)
        item.transaction!.id: item.transaction!.metadata.revision,
  };
}

final class ImportRevertCommand {
  const ImportRevertCommand({
    required this.batchId,
    required this.expectedBatchRevision,
    required this.expectedTransactionRevisions,
  });

  final String batchId;
  final int expectedBatchRevision;
  final Map<String, int> expectedTransactionRevisions;
}

final class ImportRevertResult {
  const ImportRevertResult({
    required this.batch,
    required this.revertedTransactionIds,
    required this.removedLinkCount,
    required this.alreadyReverted,
  });

  final ImportBatch batch;
  final List<String> revertedTransactionIds;
  final int removedLinkCount;
  final bool alreadyReverted;
}
