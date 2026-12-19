import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/money/money_parser.dart';
import '../../core/text/name_normalizer.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/import_config.dart';
import '../entities/import_models.dart';
import '../value_objects/currency.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/wmm_csv_contract.dart';
import 'import_platform_csv_parser.dart';
import 'import_rfc4180_parser.dart';

const ezBookkeepingCsvHeader = [
  'Time',
  'Timezone',
  'Type',
  'Category',
  'Sub Category',
  'Account',
  'Account Currency',
  'Amount',
  'Account2',
  'Account2 Currency',
  'Account2 Amount',
  'Geographic Location',
  'Tags',
  'Description',
];

ImportSourceFormat? detectBuiltinImportFormat(String text) {
  List<ImportCsvRecord>? comma;
  try {
    comma = ImportRfc4180Parser(
      delimiter: ',',
      maxRecords: importMaxRawRows + 256,
    ).parse(text);
  } on AppFailure {
    comma = null;
  }
  if (comma != null && comma.isNotEmpty) {
    if (_sameStrings(comma.first.fields, wmmCsvV1Header)) {
      return ImportSourceFormat.wmmCsvV1;
    }
    if (_sameStrings(comma.first.fields, ezBookkeepingCsvHeader)) {
      return ImportSourceFormat.ezBookkeepingCsv;
    }
    final platform = detectPlatformImportFormat(comma);
    if (platform != null) return platform;
  }
  if (text.contains('\t')) {
    try {
      final tab = ImportRfc4180Parser(delimiter: '\t').parse(text);
      if (tab.isNotEmpty &&
          _sameStrings(tab.first.fields, ezBookkeepingCsvHeader)) {
        return ImportSourceFormat.ezBookkeepingTsv;
      }
    } on AppFailure {
      // The caller will surface the parser error with the selected format.
    }
  }
  return null;
}

final class ImportFormatParser {
  const ImportFormatParser();

  ImportParsedDocument parse({
    required ImportDecodedSource source,
    required ImportSourceFormat format,
    ImportCustomCsvConfig? customConfig,
    String ledgerTimezone = 'Etc/UTC',
  }) {
    if (source.byteLength <= 0 || source.text.isEmpty) {
      throw const ImportFormatFailure('导入文件为空。', field: 'file');
    }
    if (source.byteLength > importMaxFileBytes ||
        source.text.length > importMaxFileBytes) {
      throw const ImportLimitExceeded('导入文件超过 64 MiB 上限。', field: 'file');
    }
    final delimiter = switch (format) {
      ImportSourceFormat.wmmCsvV1 => ',',
      ImportSourceFormat.ezBookkeepingCsv => ',',
      ImportSourceFormat.ezBookkeepingTsv => '\t',
      ImportSourceFormat.wechatPayCsvV1 ||
      ImportSourceFormat.alipayWebCsvV1 ||
      ImportSourceFormat.alipayAppCsvV1 => ',',
      ImportSourceFormat.customCsv => customConfig?.delimiter ?? ',',
    };
    final headerRow = format == ImportSourceFormat.customCsv
        ? (customConfig?.headerRow ?? 1)
        : 1;
    final records = ImportRfc4180Parser(
      delimiter: delimiter,
      maxRecords: format.requiresOfficialHeader
          ? importMaxRawRows + 256
          : importMaxRawRows + headerRow,
    ).parse(source.text);
    final effectiveTimezone = switch (format) {
      ImportSourceFormat.wmmCsvV1 ||
      ImportSourceFormat.ezBookkeepingCsv ||
      ImportSourceFormat.ezBookkeepingTsv => ledgerTimezone,
      ImportSourceFormat.wechatPayCsvV1 ||
      ImportSourceFormat.alipayWebCsvV1 ||
      ImportSourceFormat.alipayAppCsvV1 => 'Asia/Shanghai',
      ImportSourceFormat.customCsv =>
        customConfig?.timezone?.trim().isNotEmpty == true
            ? customConfig!.timezone!.trim()
            : ledgerTimezone,
    };
    final drafts = switch (format) {
      ImportSourceFormat.wmmCsvV1 => _parseWmm(
        records,
        ledgerTimezone: ledgerTimezone,
      ),
      ImportSourceFormat.ezBookkeepingCsv ||
      ImportSourceFormat.ezBookkeepingTsv => _parseEzBookkeeping(records),
      ImportSourceFormat.wechatPayCsvV1 ||
      ImportSourceFormat.alipayWebCsvV1 ||
      ImportSourceFormat.alipayAppCsvV1 => parsePlatformCsv(
        records: records,
        format: format,
      ),
      ImportSourceFormat.customCsv => _parseCustom(
        records,
        customConfig ??
            (throw const ValidationFailure(
              '自定义 CSV 缺少声明式配置。',
              field: 'importConfig',
            )),
      ),
    };
    final logicalCount = drafts
        .where(
          (row) =>
              !row.automaticallyExcluded &&
              (row.kind == ImportRowKind.income ||
                  row.kind == ImportRowKind.expense ||
                  row.kind == ImportRowKind.transfer),
        )
        .length;
    if (logicalCount > importMaxLogicalTransactions) {
      throw const ImportLimitExceeded(
        '逻辑交易数超过 10,000 条上限。',
        field: 'logicalRows',
      );
    }
    final inferredTimezone = _singleSourceTimezone(drafts);
    final documentTimezone = switch (format) {
      ImportSourceFormat.wmmCsvV1 =>
        inferredTimezone ?? _safeTimezone(ledgerTimezone),
      ImportSourceFormat.ezBookkeepingCsv ||
      ImportSourceFormat.ezBookkeepingTsv => _safeTimezone(effectiveTimezone),
      ImportSourceFormat.wechatPayCsvV1 ||
      ImportSourceFormat.alipayWebCsvV1 ||
      ImportSourceFormat.alipayAppCsvV1 =>
        inferredTimezone ?? _safeTimezone(effectiveTimezone),
      ImportSourceFormat.customCsv =>
        customConfig?.timezone?.trim().isNotEmpty == true
            ? _safeTimezone(effectiveTimezone)
            : inferredTimezone ?? _safeTimezone(ledgerTimezone),
    };
    return ImportParsedDocument(
      displayName: source.displayName,
      byteLength: source.byteLength,
      sha256: source.sha256,
      encoding: source.encoding,
      format: format,
      delimiter: delimiter,
      timezoneName: documentTimezone,
      rows: drafts,
      configuration: {
        'delimiter': delimiter,
        'headerRow': headerRow,
        if (format.requiresOfficialHeader) 'officialFormat': format.wireName,
        if (customConfig != null) 'custom': customConfig.toJson(),
      },
    );
  }

  List<ImportRowDraft> _parseWmm(
    List<ImportCsvRecord> records, {
    required String ledgerTimezone,
  }) {
    if (records.isEmpty ||
        !_sameStrings(records.first.fields, wmmCsvV1Header)) {
      throw const ImportFormatFailure(
        '文件不符合 where_my_money CSV v1 的 21 列固定表头。',
        field: 'header',
      );
    }
    final rows = records.skip(1).toList();
    _checkDataRowCount(rows.length);
    if (rows.isEmpty) {
      throw const ImportFormatFailure('CSV 文件没有数据行。', field: 'rows');
    }
    final result = <ImportRowDraft>[];
    for (var i = 0; i < rows.length; i++) {
      final record = rows[i];
      final rowNumber = i + 1;
      final rawContent = jsonEncode(record.fields);
      final base = _rowBase(rowNumber, record, rawContent);
      if (record.fields.length != wmmCsvV1Header.length) {
        result.add(
          ImportRowDraft(
            rowKey: '$base:main',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.unsupported,
            issues: [
              ImportRowIssue(
                code: 'column_count',
                message:
                    'WMM CSV v1 每行必须恰好 21 列，第 ${record.startLine} 行实际为 ${record.fields.length} 列。',
                field: 'columns',
              ),
            ],
          ),
        );
        continue;
      }
      final fields = record.fields;
      final kindToken = fields[2].trim();
      if (kindToken == 'opening') {
        result.add(
          ImportRowDraft(
            rowKey: '$base:main',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.opening,
            automaticallyExcluded: true,
            automaticExclusionReason: '期初（opening）行仅展示，不导入。',
          ),
        );
        continue;
      }
      final issues = <ImportRowIssue>[];
      final kind = switch (kindToken) {
        'income' => ImportRowKind.income,
        'expense' => ImportRowKind.expense,
        'transfer' => ImportRowKind.transfer,
        _ => null,
      };
      if (kind == null) {
        issues.add(
          ImportRowIssue(
            code: 'unsupported_kind',
            message: '不支持的交易类型“$kindToken”。',
            field: 'kind',
          ),
        );
      }
      if (fields[0].trim() != '1') {
        issues.add(
          ImportRowIssue(
            code: 'unsupported_schema_version',
            message: '仅支持 schema_version=1 的 WMM CSV。',
            field: 'schema_version',
          ),
        );
      }

      final sourceTransactionId = fields[1].trim();
      var validSourceId = false;
      try {
        UuidV7.parse(sourceTransactionId);
        validSourceId = true;
      } on AppFailure {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_source_uuid',
            message: '来源交易 ID 不是有效 UUIDv7。',
            field: 'transaction_id',
          ),
        );
      }
      final timezoneText = fields[4].trim();
      int? occurredAtMs;
      int? offset;
      try {
        occurredAtMs = _parseIsoInstant(fields[3]);
        if (occurredAtMs == null) {
          issues.add(
            const ImportRowIssue(
              code: 'invalid_date_time',
              message: 'occurred_at_utc 不是有效 UTC 时间。',
              field: 'occurredAt',
            ),
          );
        }
        final calendar = LedgerCalendar(timezoneText);
        if (occurredAtMs != null) {
          offset = calendar.offsetMinutesAt(occurredAtMs);
        }
      } on AppFailure {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_timezone',
            message: 'ledger_timezone 不是有效的 IANA 时区。',
            field: 'timezone',
          ),
        );
      }

      final amountMinor = _parseWmmAmount(
        fields[8],
        fields[9],
        issues,
        minorField: 'amount_minor',
      );
      final accountName = _unprotectWmmFormula(fields[6]).trim();
      final currency = fields[7].trim();
      if (accountName.isEmpty) {
        issues.add(
          const ImportRowIssue(
            code: 'account_required',
            message: 'WMM CSV 账户名称为空。',
            field: 'account',
          ),
        );
      }
      if (!_isCurrency(currency)) {
        issues.add(
          ImportRowIssue(
            code: 'invalid_currency',
            message: '币种“$currency”不是应用支持的三位大写币种代码。',
            field: 'currency',
          ),
        );
      }

      String? parent;
      String? child;
      final categoryPath = _unprotectWmmFormula(fields[16]).trim();
      if (kind != null) {
        final separator = categoryPath.indexOf(' / ');
        if (separator <= 0 ||
            separator + 3 >= categoryPath.length ||
            categoryPath.indexOf(' / ', separator + 3) >= 0) {
          issues.add(
            const ImportRowIssue(
              code: 'invalid_category_path',
              message: 'category_path 必须是“一级分类 / 二级分类”两级结构。',
              field: 'category',
            ),
          );
        } else {
          parent = categoryPath.substring(0, separator).trim();
          child = categoryPath.substring(separator + 3).trim();
        }
      }

      String? counterName;
      String? counterCurrency;
      int? counterAmount;
      if (kind == ImportRowKind.transfer) {
        counterName = _unprotectWmmFormula(fields[11]).trim();
        counterCurrency = fields[12].trim();
        counterAmount = _parseWmmAmount(
          fields[13],
          fields[14],
          issues,
          minorField: 'counter_amount_minor',
        );
        if (counterName.isEmpty) {
          issues.add(
            const ImportRowIssue(
              code: 'counter_account_required',
              message: '转账缺少对方账户名称。',
              field: 'counterAccount',
            ),
          );
        }
        if (!_isCurrency(counterCurrency)) {
          issues.add(
            ImportRowIssue(
              code: 'invalid_currency',
              message: '对方币种“$counterCurrency”不是应用支持的三位大写币种代码。',
              field: 'counterCurrency',
            ),
          );
        }
      } else if (kind != null &&
          (fields[10].trim().isNotEmpty ||
              fields[11].trim().isNotEmpty ||
              fields[12].trim().isNotEmpty ||
              fields[13].trim().isNotEmpty ||
              fields[14].trim().isNotEmpty)) {
        issues.add(
          const ImportRowIssue(
            code: 'unexpected_counter_fields',
            message: '非转账行不应包含对方账户字段。',
            field: 'counterAccount',
          ),
        );
      }

      final note = _unprotectWmmFormula(fields[17]);
      if (note.runes.length > 1000 || note.contains(String.fromCharCode(0))) {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_note',
            message: '备注超过 1000 个字符或包含空字符。',
            field: 'note',
          ),
        );
      }
      result.add(
        ImportRowDraft(
          rowKey: '$base:main',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: kind ?? ImportRowKind.unsupported,
          strongSourceNamespace: validSourceId ? 'where_my_money.csv.v1' : null,
          strongSourceId: validSourceId ? sourceTransactionId : null,
          accountName: accountName.isEmpty ? null : accountName,
          currencyCode: _isCurrency(currency) ? currency : null,
          amountMinor: amountMinor,
          counterAccountName: counterName?.isEmpty == true ? null : counterName,
          counterCurrencyCode: _isCurrency(counterCurrency ?? '')
              ? counterCurrency
              : null,
          counterAmountMinor: counterAmount,
          categoryParentName: parent,
          categoryChildName: child,
          note: note,
          occurredAtMs: occurredAtMs,
          utcOffsetMinutes: offset,
          sourceTimezoneName: timezoneText,
          issues: issues,
        ),
      );
    }
    return result;
  }

  List<ImportRowDraft> _parseEzBookkeeping(List<ImportCsvRecord> records) {
    if (records.isEmpty ||
        !_sameStrings(records.first.fields, ezBookkeepingCsvHeader)) {
      throw const ImportFormatFailure(
        '文件不符合 ezBookkeeping 的 14 列固定表头。',
        field: 'header',
      );
    }
    final rows = records.skip(1).toList();
    _checkDataRowCount(rows.length);
    if (rows.isEmpty) {
      throw const ImportFormatFailure('CSV 文件没有数据行。', field: 'rows');
    }
    final result = <ImportRowDraft>[];
    for (var i = 0; i < rows.length; i++) {
      final record = rows[i];
      final rowNumber = i + 1;
      final rawContent = jsonEncode(record.fields);
      final base = _rowBase(rowNumber, record, rawContent);
      if (record.fields.length != ezBookkeepingCsvHeader.length) {
        result.add(
          ImportRowDraft(
            rowKey: '$base:main',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.unsupported,
            issues: [
              ImportRowIssue(
                code: 'column_count',
                message:
                    'ezBookkeeping 每行必须恰好 14 列，第 ${record.startLine} 行实际为 ${record.fields.length} 列。',
                field: 'columns',
              ),
            ],
          ),
        );
        continue;
      }
      final fields = record.fields;
      final issues = <ImportRowIssue>[];
      final typeToken = fields[2].trim();
      ImportRowKind? kind;
      switch (typeToken.toLowerCase()) {
        case 'income':
          kind = ImportRowKind.income;
          break;
        case 'expense':
          kind = ImportRowKind.expense;
          break;
        case 'transfer':
          kind = ImportRowKind.transfer;
          break;
        case 'balance modification':
          kind = ImportRowKind.balanceModification;
          issues.add(
            const ImportRowIssue(
              code: 'unsupported_balance_modification',
              message: 'Balance Modification 与本地期初语义不等价；不会自动转换为期初，请显式排除。',
              field: 'type',
            ),
          );
          break;
        default:
          issues.add(
            ImportRowIssue(
              code: 'unsupported_kind',
              message: '不支持的 ezBookkeeping 类型“$typeToken”。',
              field: 'type',
            ),
          );
          break;
      }
      final effectiveKind = kind ?? ImportRowKind.unsupported;

      ImportLocalDateTime? local;
      try {
        local = _parseYmdHms(fields[0]);
        if (local == null) {
          issues.add(
            const ImportRowIssue(
              code: 'invalid_date_time',
              message: 'Time 必须为 yyyy-MM-dd HH:mm:ss。',
              field: 'occurredAt',
            ),
          );
        }
      } on FormatException {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_date_time',
            message: 'Time 必须为 yyyy-MM-dd HH:mm:ss。',
            field: 'occurredAt',
          ),
        );
      }

      int? explicitOffset;
      final timezoneText = fields[1].trim();
      if (timezoneText.isNotEmpty && timezoneText != 'TIMEZONE_NOT_AVAILABLE') {
        explicitOffset = _parseOffset(timezoneText);
        if (explicitOffset == null) {
          issues.add(
            ImportRowIssue(
              code: 'invalid_time_offset',
              message: 'Timezone“$timezoneText”必须为 ±HH:MM。',
              field: 'timezone',
            ),
          );
        }
      }

      final amount = _parsePlainDecimal(fields[7], issues, 'amount');
      final accountName = fields[5].trim();
      final currency = fields[6].trim();
      if (accountName.isEmpty) {
        issues.add(
          const ImportRowIssue(
            code: 'account_required',
            message: '账户名称为空。',
            field: 'account',
          ),
        );
      }
      if (!_isCurrency(currency)) {
        issues.add(
          ImportRowIssue(
            code: 'invalid_currency',
            message: '币种“$currency”不是应用支持的三位大写币种代码。',
            field: 'currency',
          ),
        );
      }

      String? counterName;
      String? counterCurrency;
      int? counterAmount;
      final hasCounterFields =
          fields[8].trim().isNotEmpty ||
          fields[9].trim().isNotEmpty ||
          fields[10].trim().isNotEmpty;
      if (effectiveKind == ImportRowKind.transfer) {
        counterName = fields[8].trim();
        counterCurrency = fields[9].trim();
        counterAmount = _parsePlainDecimal(fields[10], issues, 'counterAmount');
        if (counterName.isEmpty) {
          issues.add(
            const ImportRowIssue(
              code: 'counter_account_required',
              message: 'Transfer 缺少 Account2。',
              field: 'counterAccount',
            ),
          );
        }
        if (!_isCurrency(counterCurrency)) {
          issues.add(
            ImportRowIssue(
              code: 'invalid_currency',
              message: 'Account2 Currency“$counterCurrency”无效。',
              field: 'counterCurrency',
            ),
          );
        }
      } else if (effectiveKind != ImportRowKind.balanceModification &&
          hasCounterFields) {
        issues.add(
          const ImportRowIssue(
            code: 'unsupported_counter_fields',
            message: '非转账行包含 Account2 字段；当前模型无法等价保存，请显式排除。',
            field: 'counterAccount',
          ),
        );
      }
      if (fields[11].trim().isNotEmpty) {
        issues.add(
          const ImportRowIssue(
            code: 'unsupported_geographic_location',
            message: '地理坐标在当前交易模型中没有等价字段，不会静默丢弃，请显式排除该行。',
            field: 'location',
          ),
        );
      }

      String? parent;
      String? child;
      if (effectiveKind == ImportRowKind.income ||
          effectiveKind == ImportRowKind.expense ||
          effectiveKind == ImportRowKind.transfer) {
        parent = fields[3].trim();
        child = fields[4].trim();
        if (parent.isEmpty || child.isEmpty) {
          issues.add(
            const ImportRowIssue(
              code: 'category_required',
              message: '分类和子分类不能为空。',
              field: 'category',
            ),
          );
        }
      }

      final tags = <String>[];
      final seenTags = <String>{};
      for (final raw in fields[12].split(';')) {
        final name = raw.trim();
        if (name.isEmpty) continue;
        if (seenTags.add(nameKey(name))) tags.add(name);
      }
      final note = fields[13];
      if (note.runes.length > 1000 || note.contains(String.fromCharCode(0))) {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_note',
            message: 'Description 超过 1000 个字符或包含空字符。',
            field: 'note',
          ),
        );
      }
      result.add(
        ImportRowDraft(
          rowKey: '$base:main',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: effectiveKind,
          accountName: accountName.isEmpty ? null : accountName,
          currencyCode: _isCurrency(currency) ? currency : null,
          amountMinor: amount,
          counterAccountName: counterName?.isEmpty == true ? null : counterName,
          counterCurrencyCode: _isCurrency(counterCurrency ?? '')
              ? counterCurrency
              : null,
          counterAmountMinor: counterAmount,
          categoryParentName: parent?.isEmpty == true ? null : parent,
          categoryChildName: child?.isEmpty == true ? null : child,
          tagNames: tags,
          note: note,
          localDateTime: local,
          explicitOffsetMinutes: explicitOffset,
          sourceTimezoneName: null,
          issues: issues,
        ),
      );
    }
    return result;
  }

  List<ImportRowDraft> _parseCustom(
    List<ImportCsvRecord> records,
    ImportCustomCsvConfig config,
  ) {
    config.validate();
    if (config.headerRow > records.length) {
      throw ImportFormatFailure(
        '配置的表头行 ${config.headerRow} 超出文件记录数。',
        field: 'headerRow',
      );
    }
    final header = records[config.headerRow - 1].fields;
    final headerLower = <String, int>{};
    for (var i = 0; i < header.length; i++) {
      final key = header[i].trim();
      if (key.isEmpty) {
        throw ImportFormatFailure(
          '表头第 ${i + 1} 列为空，无法建立声明式映射。',
          field: 'header',
        );
      }
      if (headerLower.containsKey(key)) {
        throw ImportFormatFailure('表头存在重复列名“$key”，无法建立声明式映射。', field: 'header');
      }
      headerLower[key] = i;
    }
    final columns = config.columns;
    final mapped = <String>[
      columns.date,
      if (columns.time != null) columns.time!,
      if (columns.timezone != null) columns.timezone!,
      columns.type,
      columns.account,
      columns.currency,
      columns.amount,
      if (columns.counterAccount != null) columns.counterAccount!,
      if (columns.counterCurrency != null) columns.counterCurrency!,
      if (columns.counterAmount != null) columns.counterAmount!,
      if (columns.category != null) columns.category!,
      if (columns.subCategory != null) columns.subCategory!,
      if (columns.tags != null) columns.tags!,
      if (columns.note != null) columns.note!,
      if (columns.identity != null) columns.identity!,
    ];
    for (final name in mapped) {
      if (!headerLower.containsKey(name)) {
        throw ImportFormatFailure('声明式列映射引用了不存在的表头“$name”。', field: 'columns');
      }
    }
    final rows = records.skip(config.headerRow).toList();
    _checkDataRowCount(rows.length);
    if (rows.isEmpty) {
      throw const ImportFormatFailure('CSV 文件没有数据行。', field: 'rows');
    }
    final result = <ImportRowDraft>[];
    for (var i = 0; i < rows.length; i++) {
      final record = rows[i];
      final rowNumber = i + 1;
      final rawContent = jsonEncode(record.fields);
      final base = _rowBase(rowNumber, record, rawContent);
      if (record.fields.length != header.length) {
        result.add(
          ImportRowDraft(
            rowKey: '$base:main',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.unsupported,
            issues: [
              ImportRowIssue(
                code: 'column_count',
                message:
                    '第 ${record.startLine} 行有 ${record.fields.length} 列，表头有 ${header.length} 列。',
                field: 'columns',
              ),
            ],
          ),
        );
        continue;
      }
      String cell(String? headerName) {
        if (headerName == null) return '';
        return record.fields[headerLower[headerName]!].trim();
      }

      final issues = <ImportRowIssue>[];
      final typeToken = cell(columns.type);
      final kind = config.lookupType(typeToken);
      if (kind == null) {
        issues.add(
          ImportRowIssue(
            code: 'unsupported_kind',
            message: '类型“$typeToken”不在声明式类型字典中。',
            field: 'type',
          ),
        );
      } else if (kind == ImportRowKind.balanceModification ||
          kind == ImportRowKind.unsupported) {
        issues.add(
          ImportRowIssue(
            code: 'unsupported_kind',
            message: '类型“$typeToken”在当前模型中没有等价语义，请显式排除该行。',
            field: 'type',
          ),
        );
      }
      final effectiveKind = kind ?? ImportRowKind.unsupported;

      ImportLocalDateTime? local;
      int? explicitOffset;
      final dateCell = cell(columns.date);
      if (config.dateTimeFormat != null) {
        final parsed = _parseCustomDateTime(dateCell, config.dateTimeFormat!);
        local = parsed.local;
        explicitOffset = parsed.offsetMinutes;
      } else {
        final datePart = _parseCustomDate(dateCell, config.dateFormat!);
        final timeText = cell(columns.time);
        final timePart = timeText.isEmpty
            ? const (0, 0, 0)
            : _parseCustomTime(timeText, config.timeFormat);
        if (datePart != null && timePart != null) {
          local = ImportLocalDateTime(
            year: datePart.$1,
            month: datePart.$2,
            day: datePart.$3,
            hour: timePart.$1,
            minute: timePart.$2,
            second: timePart.$3,
          );
        }
      }
      if (local == null) {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_date_time',
            message: '日期时间不符合声明式日期格式。',
            field: 'occurredAt',
          ),
        );
      }

      String? sourceTimezone;
      final timezoneCell = cell(columns.timezone);
      if (explicitOffset == null && timezoneCell.isNotEmpty) {
        final parsedOffset = _parseOffset(timezoneCell);
        if (parsedOffset != null) {
          explicitOffset = parsedOffset;
        } else {
          try {
            LedgerCalendar(timezoneCell);
            sourceTimezone = timezoneCell;
          } on AppFailure {
            issues.add(
              ImportRowIssue(
                code: 'invalid_timezone',
                message: '时区列“$timezoneCell”既不是 ±HH:MM 也不是有效 IANA 时区。',
                field: 'timezone',
              ),
            );
          }
        }
      } else if (explicitOffset == null && config.timezone != null) {
        sourceTimezone = config.timezone;
      }
      final timezoneRequiresConfirmation =
          explicitOffset == null &&
          (sourceTimezone == null || config.timezone != null);

      final amount = _parseCustomAmount(
        cell(columns.amount),
        config,
        issues,
        'amount',
      );
      final accountName = cell(columns.account);
      final currency = cell(columns.currency);
      if (accountName.isEmpty) {
        issues.add(
          const ImportRowIssue(
            code: 'account_required',
            message: '账户列为空。',
            field: 'account',
          ),
        );
      }
      if (!_isCurrency(currency)) {
        issues.add(
          ImportRowIssue(
            code: 'invalid_currency',
            message: '币种“$currency”不是应用支持的三位大写币种代码。',
            field: 'currency',
          ),
        );
      }

      String? counterName;
      String? counterCurrency;
      int? counterAmount;
      final hasCounter =
          columns.counterAccount != null ||
          columns.counterCurrency != null ||
          columns.counterAmount != null;
      final counterValuesPresent =
          cell(columns.counterAccount).isNotEmpty ||
          cell(columns.counterCurrency).isNotEmpty ||
          cell(columns.counterAmount).isNotEmpty;
      if (effectiveKind == ImportRowKind.transfer) {
        counterName = cell(columns.counterAccount);
        counterCurrency = cell(columns.counterCurrency);
        if (columns.counterAmount == null) {
          issues.add(
            const ImportRowIssue(
              code: 'counter_amount_required',
              message: '转账必须映射 Account2 金额列。',
              field: 'counterAmount',
            ),
          );
        } else {
          counterAmount = _parseCustomAmount(
            cell(columns.counterAmount),
            config,
            issues,
            'counterAmount',
          );
        }
        if (counterName.isEmpty) {
          issues.add(
            const ImportRowIssue(
              code: 'counter_account_required',
              message: '转账缺少对方账户。',
              field: 'counterAccount',
            ),
          );
        }
        if (!_isCurrency(counterCurrency)) {
          issues.add(
            const ImportRowIssue(
              code: 'invalid_currency',
              message: '对方币种不是应用支持的三位大写币种代码。',
              field: 'counterCurrency',
            ),
          );
        }
      } else if (hasCounter && counterValuesPresent) {
        issues.add(
          const ImportRowIssue(
            code: 'unexpected_counter_fields',
            message: '非转账行包含对方账户字段。',
            field: 'counterAccount',
          ),
        );
      }

      String? parent;
      String? child;
      if (effectiveKind == ImportRowKind.income ||
          effectiveKind == ImportRowKind.expense ||
          effectiveKind == ImportRowKind.transfer) {
        parent = cell(columns.category);
        if (columns.subCategory != null) {
          child = cell(columns.subCategory);
        } else {
          final separator = parent.indexOf(' / ');
          if (separator > 0 && separator + 3 < parent.length) {
            child = parent.substring(separator + 3).trim();
            parent = parent.substring(0, separator).trim();
          } else {
            child = null;
          }
        }
        if (parent.isEmpty || child == null || child.isEmpty) {
          issues.add(
            const ImportRowIssue(
              code: 'category_required',
              message: '必须提供“一级分类 / 二级分类”两级分类。',
              field: 'category',
            ),
          );
        }
      }

      final tags = <String>[];
      final seenTags = <String>{};
      final tagText = cell(columns.tags);
      if (tagText.isNotEmpty) {
        for (final raw in tagText.split(config.tagSeparator)) {
          final name = raw.trim();
          if (name.isEmpty) continue;
          if (seenTags.add(nameKey(name))) tags.add(name);
        }
      }
      final note = columns.note == null
          ? ''
          : record.fields[headerLower[columns.note!]!];
      if (note.runes.length > 1000 || note.contains(String.fromCharCode(0))) {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_note',
            message: '备注超过 1000 个字符或包含空字符。',
            field: 'note',
          ),
        );
      }
      final identityValue = cell(columns.identity);
      final validIdentity =
          identityValue.isNotEmpty &&
          identityValue.runes.length <= 256 &&
          !identityValue.contains(String.fromCharCode(0));
      if (identityValue.isNotEmpty && !validIdentity) {
        issues.add(
          const ImportRowIssue(
            code: 'invalid_source_identity',
            message: '来源交易号超过 256 个字符或包含空字符。',
            field: 'identity',
          ),
        );
      }
      result.add(
        ImportRowDraft(
          rowKey: '$base:main',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: effectiveKind,
          strongSourceNamespace: validIdentity ? config.sourceNamespace : null,
          strongSourceId: validIdentity ? identityValue : null,
          accountName: accountName.isEmpty ? null : accountName,
          currencyCode: _isCurrency(currency) ? currency : null,
          amountMinor: amount,
          counterAccountName: counterName?.isEmpty == true ? null : counterName,
          counterCurrencyCode: _isCurrency(counterCurrency ?? '')
              ? counterCurrency
              : null,
          counterAmountMinor: counterAmount,
          categoryParentName: parent?.isEmpty == true ? null : parent,
          categoryChildName: child?.isEmpty == true ? null : child,
          tagNames: tags,
          note: note,
          localDateTime: local,
          sourceTimezoneName: sourceTimezone,
          explicitOffsetMinutes: explicitOffset,
          timezoneLockedByConfig:
              explicitOffset == null && config.timezone != null,
          timezoneRequiresConfirmation: timezoneRequiresConfirmation,
          issues: issues,
        ),
      );
    }
    return result;
  }
}

String _rowBase(int rowNumber, ImportCsvRecord record, String rawContent) =>
    'record:$rowNumber';

void _checkDataRowCount(int count) {
  if (count > importMaxRawRows) {
    throw const ImportLimitExceeded('CSV 数据行数超过 20,000 行上限。', field: 'rows');
  }
}

bool _sameStrings(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

bool _isCurrency(String value) {
  final trimmed = value.trim();
  return RegExp(r'^[A-Z]{3}$').hasMatch(trimmed) &&
      Currency.supportedCodes.contains(trimmed);
}

String _safeTimezone(String value) {
  try {
    return LedgerCalendar(value).timezoneName;
  } on AppFailure {
    return 'Etc/UTC';
  }
}

String? _singleSourceTimezone(List<ImportRowDraft> drafts) {
  String? found;
  for (final draft in drafts) {
    final raw = draft.sourceTimezoneName?.trim();
    if (raw == null || raw.isEmpty) continue;
    final String zone;
    try {
      zone = LedgerCalendar(raw).timezoneName;
    } on AppFailure {
      continue;
    }
    if (found != null && found != zone) return null;
    found = zone;
  }
  return found;
}

int? _parseWmmAmount(
  String minorText,
  String amountText,
  List<ImportRowIssue> issues, {
  required String minorField,
}) {
  final minorBig = BigInt.tryParse(minorText.trim());
  if (minorBig == null ||
      minorBig < BigInt.from(-maxInt64) - BigInt.one ||
      minorBig > BigInt.from(maxInt64)) {
    issues.add(
      ImportRowIssue(
        code: 'invalid_amount',
        message: '$minorField 必须是 int64 十进制整数。',
        field: minorField,
      ),
    );
    return null;
  }
  try {
    validateAmount(minorBig.toInt());
  } on AppFailure catch (error) {
    issues.add(
      ImportRowIssue(
        code: 'amount_overflow',
        message: _amountFailureMessage(error),
        field: minorField,
      ),
    );
    return null;
  }
  final parsed = MoneyParser().parse(amountText.trim());
  switch (parsed) {
    case Success(:final value):
      if (value != minorBig.toInt()) {
        issues.add(
          ImportRowIssue(
            code: 'amount_mismatch',
            message: '$minorField 与金额文本不一致。',
            field: minorField,
          ),
        );
        return null;
      }
      return value;
    case Failure(:final error):
      issues.add(
        ImportRowIssue(
          code: 'invalid_amount',
          message: _amountFailureMessage(error),
          field: minorField,
        ),
      );
      return null;
  }
}

int? _parsePlainDecimal(String raw, List<ImportRowIssue> issues, String field) {
  final normalized = raw.trim().startsWith('+')
      ? raw.trim().substring(1)
      : raw.trim();
  final parsed = MoneyParser().parse(normalized);
  switch (parsed) {
    case Success(:final value):
      return value;
    case Failure(:final error):
      issues.add(
        ImportRowIssue(
          code: 'invalid_amount',
          message: _amountFailureMessage(error),
          field: field,
        ),
      );
      return null;
  }
}

int? _parseIsoInstant(String raw) {
  final value = raw.trim();
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d+)?(Z|[+-]\d{2}:\d{2})$',
  ).firstMatch(value);
  if (match == null) return null;
  final local = _checkedLocal(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6)!),
  );
  if (local == null) return null;
  final zone = match.group(7)!;
  if (zone != 'Z' && _parseOffset(zone) == null) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  final utc = parsed.toUtc().millisecondsSinceEpoch;
  return utc < 0 ? null : utc;
}

ImportLocalDateTime? _parseYmdHms(String raw) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})$')
      .firstMatch(raw.trim());
  if (match == null) return null;
  return _checkedLocal(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6)!),
  );
}

int? _parseOffset(String raw) {
  final match = RegExp(r'^([+-])(\d{2}):?(\d{2})$').firstMatch(raw.trim());
  if (match == null) return null;
  final hours = int.parse(match.group(2)!);
  final minutes = int.parse(match.group(3)!);
  if (hours > 14 || minutes > 59) return null;
  final total = hours * 60 + minutes;
  if (total > 840) return null;
  return match.group(1) == '-' ? -total : total;
}

final class _CustomDateTime {
  const _CustomDateTime(this.local, this.offsetMinutes);
  final ImportLocalDateTime? local;
  final int? offsetMinutes;
}

_CustomDateTime _parseCustomDateTime(
  String raw,
  ImportDateTimePattern pattern,
) {
  final value = raw.trim();
  switch (pattern) {
    case ImportDateTimePattern.iso8601:
      final match = RegExp(
        r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})?$',
      ).firstMatch(value);
      if (match == null) return const _CustomDateTime(null, null);
      final local = _checkedLocal(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
        int.parse(match.group(6)!),
      );
      final zone = match.group(7);
      int? offset;
      if (zone == 'Z') {
        offset = 0;
      } else if (zone != null) {
        offset = _parseOffset(zone);
        if (offset == null) return const _CustomDateTime(null, null);
      }
      return _CustomDateTime(local, offset);
    case ImportDateTimePattern.ymdHms:
      return _CustomDateTime(_parseYmdHms(value), null);
    case ImportDateTimePattern.ymdHm:
      final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$')
          .firstMatch(value);
      if (match == null) return const _CustomDateTime(null, null);
      return _CustomDateTime(
        _checkedLocal(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
          int.parse(match.group(4)!),
          int.parse(match.group(5)!),
          0,
        ),
        null,
      );
    case ImportDateTimePattern.ymdHmsOffset:
      final match = RegExp(
        r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2}) ([+-]\d{2}:\d{2})$',
      ).firstMatch(value);
      if (match == null) return const _CustomDateTime(null, null);
      final offset = _parseOffset(match.group(7)!);
      if (offset == null) return const _CustomDateTime(null, null);
      return _CustomDateTime(
        _checkedLocal(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
          int.parse(match.group(4)!),
          int.parse(match.group(5)!),
          int.parse(match.group(6)!),
        ),
        offset,
      );
    case ImportDateTimePattern.slashYmdHms:
      final match = RegExp(r'^(\d{4})/(\d{2})/(\d{2}) (\d{2}):(\d{2}):(\d{2})$')
          .firstMatch(value);
      if (match == null) return const _CustomDateTime(null, null);
      return _CustomDateTime(
        _checkedLocal(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
          int.parse(match.group(4)!),
          int.parse(match.group(5)!),
          int.parse(match.group(6)!),
        ),
        null,
      );
    case ImportDateTimePattern.slashYmdHm:
      final match = RegExp(r'^(\d{4})/(\d{2})/(\d{2}) (\d{2}):(\d{2})$')
          .firstMatch(value);
      if (match == null) return const _CustomDateTime(null, null);
      return _CustomDateTime(
        _checkedLocal(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
          int.parse(match.group(4)!),
          int.parse(match.group(5)!),
          0,
        ),
        null,
      );
  }
}

(int, int, int)? _parseCustomDate(String raw, ImportDateFormat format) {
  final value = raw.trim();
  final RegExp pattern;
  final List<int> order;
  switch (format) {
    case ImportDateFormat.ymd:
      pattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
      order = const [1, 2, 3];
    case ImportDateFormat.slashYmd:
      pattern = RegExp(r'^(\d{4})/(\d{2})/(\d{2})$');
      order = const [1, 2, 3];
    case ImportDateFormat.compactYmd:
      pattern = RegExp(r'^(\d{4})(\d{2})(\d{2})$');
      order = const [1, 2, 3];
    case ImportDateFormat.dmySlash:
      pattern = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$');
      order = const [3, 2, 1];
    case ImportDateFormat.mdySlash:
      pattern = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$');
      order = const [3, 1, 2];
  }
  final match = pattern.firstMatch(value);
  if (match == null) return null;
  final year = int.parse(match.group(order[0])!);
  final month = int.parse(match.group(order[1])!);
  final day = int.parse(match.group(order[2])!);
  final checked = _checkedLocal(year, month, day, 0, 0, 0);
  return checked == null ? null : (checked.year, checked.month, checked.day);
}

(int, int, int)? _parseCustomTime(String raw, ImportTimeFormat? format) {
  final effective = format ?? ImportTimeFormat.hms;
  final pattern = effective == ImportTimeFormat.hms
      ? RegExp(r'^(\d{2}):(\d{2}):(\d{2})$')
      : RegExp(r'^(\d{2}):(\d{2})$');
  final match = pattern.firstMatch(raw.trim());
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  final second = match.groupCount >= 3 ? int.parse(match.group(3)!) : 0;
  if (hour > 23 || minute > 59 || second > 59) return null;
  return (hour, minute, second);
}

ImportLocalDateTime? _checkedLocal(
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
) {
  if (year < 1 ||
      year > 9999 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59 ||
      second < 0 ||
      second > 59) {
    return null;
  }
  final date = DateTime.utc(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  return ImportLocalDateTime(
    year: year,
    month: month,
    day: day,
    hour: hour,
    minute: minute,
    second: second,
  );
}

int? _parseCustomAmount(
  String raw,
  ImportCustomCsvConfig config,
  List<ImportRowIssue> issues,
  String field,
) {
  var value = raw.trim();
  if (value.isEmpty) {
    issues.add(
      ImportRowIssue(code: 'invalid_amount', message: '金额列为空。', field: field),
    );
    return null;
  }
  var negative = false;
  if (value.startsWith('-') || value.startsWith('+')) {
    negative = value.startsWith('-');
    value = value.substring(1);
    if (value.isEmpty) {
      issues.add(
        ImportRowIssue(
          code: 'invalid_amount',
          message: '金额符号后必须包含数字。',
          field: field,
        ),
      );
      return null;
    }
  }
  final decimalIndex = value.indexOf(config.decimalSeparator);
  String integerPart;
  String? fraction;
  if (decimalIndex >= 0) {
    if (value.indexOf(config.decimalSeparator, decimalIndex + 1) >= 0) {
      issues.add(
        ImportRowIssue(
          code: 'invalid_amount',
          message: '金额包含多个小数分隔符。',
          field: field,
        ),
      );
      return null;
    }
    integerPart = value.substring(0, decimalIndex);
    fraction = value.substring(decimalIndex + config.decimalSeparator.length);
    if (fraction.isEmpty ||
        fraction.length > 2 ||
        !RegExp(r'^\d+$').hasMatch(fraction)) {
      issues.add(
        ImportRowIssue(
          code: 'invalid_amount',
          message: '金额最多保留两位小数。',
          field: field,
        ),
      );
      return null;
    }
  } else {
    integerPart = value;
  }
  if (integerPart.isEmpty) integerPart = '0';
  final thousands = config.thousandsSeparator;
  String digits;
  if (thousands != null) {
    final groups = integerPart.split(thousands);
    if (groups.length > 1) {
      if (groups.first.isEmpty ||
          groups.first.length > 3 ||
          !RegExp(r'^\d+$').hasMatch(groups.first) ||
          groups
              .skip(1)
              .any(
                (group) =>
                    group.length != 3 || !RegExp(r'^\d+$').hasMatch(group),
              )) {
        issues.add(
          ImportRowIssue(
            code: 'invalid_amount',
            message: '金额千位分组格式无效。',
            field: field,
          ),
        );
        return null;
      }
    }
    digits = groups.join();
  } else {
    digits = integerPart;
  }
  if (!RegExp(r'^\d+$').hasMatch(digits)) {
    issues.add(
      ImportRowIssue(
        code: 'invalid_amount',
        message: '金额必须是纯十进制数字。',
        field: field,
      ),
    );
    return null;
  }
  final normalized =
      '${negative ? '-' : ''}$digits${fraction == null ? '' : '.$fraction'}';
  final parsed = MoneyParser().parse(normalized);
  switch (parsed) {
    case Success(:final value):
      return value;
    case Failure(:final error):
      issues.add(
        ImportRowIssue(
          code: 'invalid_amount',
          message: _amountFailureMessage(error),
          field: field,
        ),
      );
      return null;
  }
}

String _amountFailureMessage(AppFailure error) => error is AmountOverflow
    ? '金额超出允许范围（绝对值最大 9999999999999.99）。'
    : '金额必须是纯十进制数字，且最多保留两位小数。';

String _unprotectWmmFormula(String value) {
  if (value.startsWith("'") &&
      value.length > 1 &&
      value.substring(1).trimLeft().isNotEmpty &&
      '=+-@'.contains(value.substring(1).trimLeft()[0])) {
    return value.substring(1);
  }
  return value;
}
