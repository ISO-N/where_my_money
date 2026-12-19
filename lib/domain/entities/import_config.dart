import '../../core/errors/app_failure.dart';
import '../../core/text/name_normalizer.dart';
import '../../core/time/ledger_calendar.dart';
import '../value_objects/ledger_validation.dart';
import 'account.dart';
import 'category.dart';
import 'import_models.dart';

enum ImportDateTimePattern {
  iso8601('iso8601'),
  ymdHms('yyyy-MM-dd HH:mm:ss'),
  ymdHm('yyyy-MM-dd HH:mm'),
  ymdHmsOffset('yyyy-MM-dd HH:mm:ssXXX'),
  slashYmdHms('yyyy/MM/dd HH:mm:ss'),
  slashYmdHm('yyyy/MM/dd HH:mm');

  const ImportDateTimePattern(this.wireName);
  final String wireName;

  static ImportDateTimePattern? tryDecode(String value) {
    for (final item in values) {
      if (item.wireName == value) return item;
    }
    return null;
  }
}

enum ImportDateFormat {
  ymd('yyyy-MM-dd'),
  slashYmd('yyyy/MM/dd'),
  compactYmd('yyyyMMdd'),
  dmySlash('dd/MM/yyyy'),
  mdySlash('MM/dd/yyyy');

  const ImportDateFormat(this.wireName);
  final String wireName;

  static ImportDateFormat? tryDecode(String value) {
    for (final item in values) {
      if (item.wireName == value) return item;
    }
    return null;
  }
}

enum ImportTimeFormat {
  hms('HH:mm:ss'),
  hm('HH:mm');

  const ImportTimeFormat(this.wireName);
  final String wireName;

  static ImportTimeFormat? tryDecode(String value) {
    for (final item in values) {
      if (item.wireName == value) return item;
    }
    return null;
  }
}

final class ImportCustomColumns {
  const ImportCustomColumns({
    required this.date,
    this.time,
    this.timezone,
    required this.type,
    required this.account,
    required this.currency,
    required this.amount,
    this.counterAccount,
    this.counterCurrency,
    this.counterAmount,
    this.category,
    this.subCategory,
    this.tags,
    this.note,
    this.identity,
  });

  final String date;
  final String? time;
  final String? timezone;
  final String type;
  final String account;
  final String currency;
  final String amount;
  final String? counterAccount;
  final String? counterCurrency;
  final String? counterAmount;
  final String? category;
  final String? subCategory;
  final String? tags;
  final String? note;
  final String? identity;

  Map<String, Object?> toJson() => {
    'date': date,
    if (time != null) 'time': time,
    if (timezone != null) 'timezone': timezone,
    'type': type,
    'account': account,
    'currency': currency,
    'amount': amount,
    if (counterAccount != null) 'counterAccount': counterAccount,
    if (counterCurrency != null) 'counterCurrency': counterCurrency,
    if (counterAmount != null) 'counterAmount': counterAmount,
    if (category != null) 'category': category,
    if (subCategory != null) 'subCategory': subCategory,
    if (tags != null) 'tags': tags,
    if (note != null) 'note': note,
    if (identity != null) 'identity': identity,
  };

  static ImportCustomColumns fromJson(Object? value) {
    if (value is! Map) {
      throw const ValidationFailure('自定义 CSV 列映射必须是对象。', field: 'importConfig');
    }
    _rejectUnknownKeys(
      value,
      const {
        'date',
        'time',
        'timezone',
        'type',
        'account',
        'currency',
        'amount',
        'counterAccount',
        'counterCurrency',
        'counterAmount',
        'category',
        'subCategory',
        'tags',
        'note',
        'identity',
      },
      'importConfig',
      '自定义 CSV 列映射',
    );
    String requiredColumn(String key) {
      final raw = value[key];
      if (raw is! String || raw.trim().isEmpty) {
        throw ValidationFailure('自定义 CSV 缺少必需列映射：$key。', field: 'importConfig');
      }
      return raw.trim();
    }

    String? optionalColumn(String key) {
      final raw = value[key];
      if (raw == null) return null;
      if (raw is! String) {
        throw ValidationFailure(
          '自定义 CSV 列映射 $key 必须是字符串。',
          field: 'importConfig',
        );
      }
      final trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return ImportCustomColumns(
      date: requiredColumn('date'),
      time: optionalColumn('time'),
      timezone: optionalColumn('timezone'),
      type: requiredColumn('type'),
      account: requiredColumn('account'),
      currency: requiredColumn('currency'),
      amount: requiredColumn('amount'),
      counterAccount: optionalColumn('counterAccount'),
      counterCurrency: optionalColumn('counterCurrency'),
      counterAmount: optionalColumn('counterAmount'),
      category: optionalColumn('category'),
      subCategory: optionalColumn('subCategory'),
      tags: optionalColumn('tags'),
      note: optionalColumn('note'),
      identity: optionalColumn('identity'),
    );
  }
}

final class ImportCustomCsvConfig {
  ImportCustomCsvConfig({
    this.version = 1,
    this.delimiter = ',',
    this.headerRow = 1,
    required this.columns,
    this.dateTimeFormat,
    this.dateFormat,
    this.timeFormat,
    this.decimalSeparator = '.',
    this.thousandsSeparator,
    Map<String, ImportRowKind>? typeDictionary,
    this.timezone,
    this.timezoneColumn,
    this.tagSeparator = ';',
    this.sourceNamespace = 'custom_csv_v1',
  }) : typeDictionary = Map.unmodifiable(
         typeDictionary ?? defaultTypeDictionary,
       );

  static const Map<String, ImportRowKind> defaultTypeDictionary = {
    '收入': ImportRowKind.income,
    'income': ImportRowKind.income,
    '支出': ImportRowKind.expense,
    'expense': ImportRowKind.expense,
    '转账': ImportRowKind.transfer,
    'transfer': ImportRowKind.transfer,
    '余额调整': ImportRowKind.balanceModification,
    'balance modification': ImportRowKind.balanceModification,
    '不计收支': ImportRowKind.unsupported,
    'unsupported': ImportRowKind.unsupported,
  };

  final int version;
  final String delimiter;
  final int headerRow;
  final ImportCustomColumns columns;
  final ImportDateTimePattern? dateTimeFormat;
  final ImportDateFormat? dateFormat;
  final ImportTimeFormat? timeFormat;
  final String decimalSeparator;
  final String? thousandsSeparator;
  final Map<String, ImportRowKind> typeDictionary;
  final String? timezone;
  final String? timezoneColumn;
  final String tagSeparator;
  final String sourceNamespace;

  void validate() {
    if (version != 1) {
      throw const ValidationFailure('仅支持导入配置版本 1。', field: 'importConfig');
    }
    if (delimiter.runes.length != 1 ||
        delimiter.length != 1 ||
        '"\r\n'.contains(delimiter)) {
      throw const ValidationFailure(
        'CSV 分隔符必须是单个非引号、非换行字符。',
        field: 'importConfig',
      );
    }
    if (headerRow < 1 || headerRow > importMaxRawRows) {
      throw const ValidationFailure(
        '表头行号必须在 1 到 20000 之间。',
        field: 'importConfig',
      );
    }
    if ((dateTimeFormat == null) == (dateFormat == null)) {
      throw const ValidationFailure(
        '必须且只能选择完整日期时间格式或分列日期格式。',
        field: 'importConfig',
      );
    }
    if (dateFormat != null) {
      if (dateTimeFormat != null) {
        throw const ValidationFailure(
          '完整日期时间格式与分列日期格式不能同时设置。',
          field: 'importConfig',
        );
      }
      if (timeFormat != null && columns.time == null) {
        throw const ValidationFailure(
          '分列时间格式必须在列映射中指定 time。',
          field: 'importConfig',
        );
      }
    } else if (timeFormat != null) {
      throw const ValidationFailure(
        '使用完整日期时间格式时不能另设 timeFormat。',
        field: 'importConfig',
      );
    }
    if (decimalSeparator != '.' && decimalSeparator != ',') {
      throw const ValidationFailure(
        '金额小数分隔符只能是“.”或“,”。',
        field: 'importConfig',
      );
    }
    if (thousandsSeparator != null &&
        (thousandsSeparator!.runes.length != 1 ||
            thousandsSeparator == decimalSeparator ||
            thousandsSeparator == delimiter ||
            '\r\n"'.contains(thousandsSeparator!))) {
      throw const ValidationFailure(
        '金额千位分隔符无效，且不能与小数或 CSV 分隔符相同。',
        field: 'importConfig',
      );
    }
    if (tagSeparator.isEmpty ||
        tagSeparator.runes.length > 8 ||
        '\r\n'.contains(tagSeparator)) {
      throw const ValidationFailure(
        '标签分隔符必须是 1～8 个非换行字符。',
        field: 'importConfig',
      );
    }
    if (typeDictionary.isEmpty) {
      throw const ValidationFailure('类型字典不能为空。', field: 'importConfig');
    }
    final foldedTypes = <String>{};
    for (final entry in typeDictionary.entries) {
      if (entry.key.trim().isEmpty ||
          entry.key.runes.length > 64 ||
          entry.key.contains(String.fromCharCode(0))) {
        throw const ValidationFailure(
          '类型字典包含无效的来源类型名称。',
          field: 'importConfig',
        );
      }
      if (!foldedTypes.add(nameKey(entry.key))) {
        throw const ValidationFailure(
          '类型字典包含规范化后重复的来源类型名称。',
          field: 'importConfig',
        );
      }
      if (entry.value == ImportRowKind.opening) {
        throw const ValidationFailure(
          '导入不能把来源类型映射为本地期初（opening）。',
          field: 'importConfig',
        );
      }
    }
    if (timezone != null &&
        (timezoneColumn != null || columns.timezone != null)) {
      throw const ValidationFailure('固定时区与映射时区列只能二选一。', field: 'importConfig');
    }
    if (timezone != null) {
      LedgerCalendar(timezone!);
    }
    if (timezoneColumn != null &&
        columns.timezone != null &&
        timezoneColumn != columns.timezone) {
      throw const ValidationFailure(
        '时区列配置必须与 columns.timezone 一致。',
        field: 'importConfig',
      );
    }
    if (timezoneColumn != null && columns.timezone == null) {
      throw const ValidationFailure(
        '指定时区列时必须在列映射中包含 timezone。',
        field: 'importConfig',
      );
    }
    if (sourceNamespace.trim().isEmpty ||
        sourceNamespace.runes.length > 64 ||
        sourceNamespace.contains(String.fromCharCode(0))) {
      throw const ValidationFailure(
        '来源命名空间必须为 1～64 个字符。',
        field: 'importConfig',
      );
    }
    if (columns.subCategory != null && columns.category == null) {
      throw const ValidationFailure(
        '指定二级分类列时必须同时指定一级分类列。',
        field: 'importConfig',
      );
    }
    final requiredHeaders = {
      columns.date,
      columns.type,
      columns.account,
      columns.currency,
      columns.amount,
      if (columns.time != null) columns.time!,
      if (columns.timezone != null) columns.timezone!,
      if (columns.counterAccount != null) columns.counterAccount!,
      if (columns.counterCurrency != null) columns.counterCurrency!,
      if (columns.counterAmount != null) columns.counterAmount!,
      if (columns.category != null) columns.category!,
      if (columns.subCategory != null) columns.subCategory!,
      if (columns.tags != null) columns.tags!,
      if (columns.note != null) columns.note!,
      if (columns.identity != null) columns.identity!,
    };
    if (requiredHeaders.any((header) => header.trim().isEmpty)) {
      throw const ValidationFailure('列映射不能包含空表头名。', field: 'importConfig');
    }
    if (requiredHeaders.length !=
        requiredHeaders.map((header) => header.trim()).toSet().length) {
      throw const ValidationFailure('同一列不能映射到多个字段。', field: 'importConfig');
    }
  }

  bool matchesType(String value, ImportRowKind kind) =>
      lookupType(value) == kind;

  ImportRowKind? lookupType(String value) {
    final trimmed = value.trim();
    final exact = typeDictionary[trimmed];
    if (exact != null) return exact;
    final folded = nameKey(trimmed);
    for (final entry in typeDictionary.entries) {
      if (nameKey(entry.key) == folded) return entry.value;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'version': version,
    'delimiter': delimiter,
    'headerRow': headerRow,
    'columns': columns.toJson(),
    if (dateTimeFormat != null) 'dateTimeFormat': dateTimeFormat!.wireName,
    if (dateFormat != null) 'dateFormat': dateFormat!.wireName,
    if (timeFormat != null) 'timeFormat': timeFormat!.wireName,
    'decimalSeparator': decimalSeparator,
    if (thousandsSeparator != null) 'thousandsSeparator': thousandsSeparator,
    'typeDictionary': {
      for (final entry in typeDictionary.entries) entry.key: entry.value.name,
    },
    if (timezone != null) 'timezone': timezone,
    if (timezoneColumn != null) 'timezoneColumn': timezoneColumn,
    'tagSeparator': tagSeparator,
    'sourceNamespace': sourceNamespace,
  };

  static ImportCustomCsvConfig fromJson(Object? value) {
    if (value is! Map) {
      throw const ValidationFailure('自定义 CSV 配置必须是对象。', field: 'importConfig');
    }
    _rejectUnknownKeys(
      value,
      const {
        'version',
        'delimiter',
        'headerRow',
        'columns',
        'dateTimeFormat',
        'dateFormat',
        'timeFormat',
        'decimalSeparator',
        'thousandsSeparator',
        'typeDictionary',
        'timezone',
        'timezoneColumn',
        'tagSeparator',
        'sourceNamespace',
      },
      'importConfig',
      '自定义 CSV 配置',
    );
    final version = value['version'];
    if (version is! int) {
      throw const ValidationFailure(
        '自定义 CSV 配置缺少整数 version。',
        field: 'importConfig',
      );
    }
    final delimiter = value['delimiter'];
    final headerRow = value['headerRow'];
    if (delimiter is! String || headerRow is! int) {
      throw const ValidationFailure(
        '自定义 CSV 配置缺少分隔符或表头行。',
        field: 'importConfig',
      );
    }
    final rawDateTime = value['dateTimeFormat'];
    final rawDateFormat = value['dateFormat'];
    final rawTimeFormat = value['timeFormat'];
    ImportDateTimePattern? dateTimeFormat;
    if (rawDateTime != null) {
      if (rawDateTime is! String) {
        throw const ValidationFailure(
          'dateTimeFormat 必须是字符串。',
          field: 'importConfig',
        );
      }
      dateTimeFormat = ImportDateTimePattern.tryDecode(rawDateTime);
      if (dateTimeFormat == null) {
        throw const ValidationFailure('不支持的日期时间格式。', field: 'importConfig');
      }
    }
    ImportDateFormat? dateFormat;
    if (rawDateFormat != null) {
      if (rawDateFormat is! String) {
        throw const ValidationFailure(
          'dateFormat 必须是字符串。',
          field: 'importConfig',
        );
      }
      dateFormat = ImportDateFormat.tryDecode(rawDateFormat);
      if (dateFormat == null) {
        throw const ValidationFailure('不支持的日期格式。', field: 'importConfig');
      }
    }
    ImportTimeFormat? timeFormat;
    if (rawTimeFormat != null) {
      if (rawTimeFormat is! String) {
        throw const ValidationFailure(
          'timeFormat 必须是字符串。',
          field: 'importConfig',
        );
      }
      timeFormat = ImportTimeFormat.tryDecode(rawTimeFormat);
      if (timeFormat == null) {
        throw const ValidationFailure('不支持的时间格式。', field: 'importConfig');
      }
    }
    final rawTypes = value['typeDictionary'];
    if (rawTypes is! Map || rawTypes.isEmpty) {
      throw const ValidationFailure('类型字典必须是非空对象。', field: 'importConfig');
    }
    final typeDictionary = <String, ImportRowKind>{};
    for (final entry in rawTypes.entries) {
      if (entry.key is! String || entry.value is! String) {
        throw const ValidationFailure(
          '类型字典的键和值都必须是字符串。',
          field: 'importConfig',
        );
      }
      ImportRowKind? kind;
      for (final candidate in ImportRowKind.values) {
        if (candidate.name == entry.value) kind = candidate;
      }
      if (kind == null) {
        throw ValidationFailure(
          '不支持的导入类型：${entry.value}。',
          field: 'importConfig',
        );
      }
      typeDictionary[entry.key as String] = kind;
    }
    final decimalSeparator = value['decimalSeparator'] ?? '.';
    final thousandsSeparator = value['thousandsSeparator'];
    final tagSeparator = value['tagSeparator'] ?? ';';
    final sourceNamespace = value['sourceNamespace'] ?? 'custom_csv_v1';
    final timezone = value['timezone'];
    final timezoneColumn = value['timezoneColumn'];
    if (decimalSeparator is! String ||
        (thousandsSeparator != null && thousandsSeparator is! String) ||
        tagSeparator is! String ||
        sourceNamespace is! String ||
        (timezone != null && timezone is! String) ||
        (timezoneColumn != null && timezoneColumn is! String)) {
      throw const ValidationFailure('自定义 CSV 配置字段类型无效。', field: 'importConfig');
    }
    final config = ImportCustomCsvConfig(
      version: version,
      delimiter: delimiter,
      headerRow: headerRow,
      columns: ImportCustomColumns.fromJson(value['columns']),
      dateTimeFormat: dateTimeFormat,
      dateFormat: dateFormat,
      timeFormat: timeFormat,
      decimalSeparator: decimalSeparator,
      thousandsSeparator: thousandsSeparator as String?,
      typeDictionary: typeDictionary,
      timezone: timezone as String?,
      timezoneColumn: timezoneColumn as String?,
      tagSeparator: tagSeparator,
      sourceNamespace: sourceNamespace,
    );
    config.validate();
    return config;
  }
}

final class ImportPresetPayload {
  const ImportPresetPayload({
    required this.sourceFormat,
    required this.customConfig,
    required this.mapping,
    required this.timezone,
    required this.dstPolicy,
  });

  final ImportSourceFormat sourceFormat;
  final ImportCustomCsvConfig? customConfig;
  final ImportMapping mapping;
  final String? timezone;
  final ImportDstPolicy dstPolicy;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'sourceFormat': sourceFormat.wireName,
    if (customConfig != null) 'customConfig': customConfig!.toJson(),
    'mapping': serializeImportMapping(mapping),
    if (timezone != null) 'timezone': timezone,
    'dstPolicy': dstPolicy.wireName,
  };

  static ImportPresetPayload fromJson(Object? value) {
    if (value is! Map) {
      throw const ValidationFailure('导入预设配置必须是对象。', field: 'importPreset');
    }
    _rejectUnknownKeys(
      value,
      const {
        'schemaVersion',
        'sourceFormat',
        'customConfig',
        'mapping',
        'timezone',
        'dstPolicy',
      },
      'importPreset',
      '导入预设',
    );
    final schemaVersion = value['schemaVersion'];
    if (schemaVersion != 1) {
      throw const ValidationFailure('不支持的导入预设配置版本。', field: 'importPreset');
    }
    final rawFormat = value['sourceFormat'];
    if (rawFormat is! String) {
      throw const ValidationFailure('导入预设缺少来源格式。', field: 'importPreset');
    }
    final format = ImportSourceFormat.tryDecode(rawFormat);
    if (format == null) {
      throw ValidationFailure('不支持的导入来源格式：$rawFormat。', field: 'importPreset');
    }
    final customRaw = value['customConfig'];
    if (customRaw != null && format != ImportSourceFormat.customCsv) {
      throw ValidationFailure(
        '来源格式 ${format.label} 不应包含自定义 CSV 列配置。',
        field: 'importPreset',
      );
    }
    final customConfig = customRaw == null
        ? (format == ImportSourceFormat.customCsv
              ? throw const ValidationFailure(
                  '自定义 CSV 预设缺少列映射配置。',
                  field: 'importPreset',
                )
              : null)
        : ImportCustomCsvConfig.fromJson(customRaw);
    final mapping = deserializeImportMapping(value['mapping']);
    final timezone = value['timezone'];
    if (timezone != null && timezone is! String) {
      throw const ValidationFailure('导入预设时区必须是字符串。', field: 'importPreset');
    }
    if (timezone != null) LedgerCalendar(timezone as String);
    var dstPolicy = ImportDstPolicy.ask;
    final rawDst = value['dstPolicy'];
    if (rawDst != null) {
      if (rawDst is! String) {
        throw const ValidationFailure('导入预设夏令时处理方式无效。', field: 'importPreset');
      }
      try {
        dstPolicy = ImportDstPolicy.decode(rawDst);
      } on ArgumentError {
        throw ValidationFailure('导入预设夏令时处理方式无效。', field: 'importPreset');
      }
    }
    return ImportPresetPayload(
      sourceFormat: format,
      customConfig: customConfig,
      mapping: mapping,
      timezone: timezone as String?,
      dstPolicy: dstPolicy,
    );
  }
}

Map<String, Object?> serializeImportMapping(ImportMapping mapping) => {
  'accountMappings': mapping.accountMappings,
  'newAccounts': {
    for (final entry in mapping.newAccounts.entries)
      entry.key: {
        'name': entry.value.name,
        'currencyCode': entry.value.currencyCode,
        'accountType': entry.value.accountType.name,
        'nature': entry.value.nature.name,
        'openingOccurredAt': entry.value.openingOccurredAt,
        'openingAmountMinor': entry.value.openingAmountMinor,
        'openingUtcOffsetMinutes': entry.value.openingUtcOffsetMinutes,
        'iconKey': entry.value.iconKey,
        'colorArgb': entry.value.colorArgb,
        'includeInStatistics': entry.value.includeInStatistics,
        'note': entry.value.note,
      },
  },
  'categoryMappings': mapping.categoryMappings,
  'newCategories': {
    for (final entry in mapping.newCategories.entries)
      entry.key: {
        'name': entry.value.name,
        'kind': entry.value.kind.name,
        if (entry.value.parentId != null) 'parentId': entry.value.parentId,
        if (entry.value.newParentKey != null)
          'newParentKey': entry.value.newParentKey,
        'iconKey': entry.value.iconKey,
        'colorArgb': entry.value.colorArgb,
        'note': entry.value.note,
      },
  },
  'tagMappings': mapping.tagMappings,
  'newTags': mapping.newTags,
  if (mapping.timezoneOverride != null)
    'timezoneOverride': mapping.timezoneOverride,
  'timezoneConfirmed': mapping.timezoneConfirmed,
  'dstPolicy': mapping.dstPolicy.wireName,
};

ImportMapping deserializeImportMapping(Object? value) {
  if (value == null) return ImportMapping();
  if (value is! Map) {
    throw const ValidationFailure('导入映射配置必须是对象。', field: 'importPreset');
  }
  _rejectUnknownKeys(
    value,
    const {
      'accountMappings',
      'newAccounts',
      'categoryMappings',
      'newCategories',
      'tagMappings',
      'newTags',
      'timezoneOverride',
      'timezoneConfirmed',
      'dstPolicy',
    },
    'importPreset',
    '导入映射',
  );
  Map<String, String> stringMap(String key) {
    final raw = value[key];
    if (raw == null) return const {};
    if (raw is! Map) {
      throw ValidationFailure('$key 必须是对象。', field: 'importPreset');
    }
    final result = <String, String>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || entry.value is! String) {
        throw ValidationFailure('$key 只能包含字符串键值。', field: 'importPreset');
      }
      result[entry.key as String] = entry.value as String;
    }
    return result;
  }

  final newAccounts = <String, ImportNewAccountSpec>{};
  final rawAccounts = value['newAccounts'];
  if (rawAccounts != null && rawAccounts is! Map) {
    throw const ValidationFailure(
      'newAccounts 必须是对象映射。',
      field: 'importPreset',
    );
  }
  if (rawAccounts is Map) {
    for (final entry in rawAccounts.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const ValidationFailure(
          'newAccounts 必须是对象映射。',
          field: 'importPreset',
        );
      }
      final item = entry.value as Map;
      _rejectUnknownKeys(
        item,
        const {
          'name',
          'currencyCode',
          'accountType',
          'nature',
          'openingOccurredAt',
          'openingAmountMinor',
          'openingUtcOffsetMinutes',
          'iconKey',
          'colorArgb',
          'includeInStatistics',
          'note',
        },
        'importPreset',
        'newAccounts',
      );
      final accountType = ImportAccountType.values
          .where((candidate) => candidate.name == item['accountType'])
          .firstOrNull;
      final nature = ImportAccountNature.values
          .where((candidate) => candidate.name == item['nature'])
          .firstOrNull;
      if (accountType == null ||
          nature == null ||
          item['name'] is! String ||
          item['currencyCode'] is! String ||
          item['openingOccurredAt'] is! int ||
          item['openingAmountMinor'] is! int ||
          item['openingUtcOffsetMinutes'] is! int) {
        throw const ValidationFailure(
          'newAccounts 配置不完整。',
          field: 'importPreset',
        );
      }
      final iconKey = item['iconKey'] ?? 'wallet';
      final colorArgb = item['colorArgb'] ?? 4283215696;
      final includeInStatistics = item['includeInStatistics'] ?? true;
      final note = item['note'] ?? '';
      if (iconKey is! String ||
          colorArgb is! int ||
          includeInStatistics is! bool ||
          note is! String) {
        throw const ValidationFailure(
          'newAccounts 可选字段类型无效。',
          field: 'importPreset',
        );
      }
      final openingOccurredAt = item['openingOccurredAt'] as int;
      final openingAmountMinor = item['openingAmountMinor'] as int;
      final openingUtcOffsetMinutes = item['openingUtcOffsetMinutes'] as int;
      validateAccountDetails(
        AccountDetails(
          name: item['name'] as String,
          currencyCode: item['currencyCode'] as String,
          accountType: AccountType.values.byName(accountType.name),
          nature: AccountNature.values.byName(nature.name),
          iconKey: iconKey,
          colorArgb: colorArgb,
          includeInStatistics: includeInStatistics,
          note: note,
        ),
      );
      validateAmount(openingAmountMinor);
      if (openingOccurredAt < 0 ||
          openingUtcOffsetMinutes < -840 ||
          openingUtcOffsetMinutes > 840) {
        throw const ValidationFailure(
          'newAccounts 期初时间或 UTC 偏移无效。',
          field: 'importPreset',
        );
      }
      newAccounts[entry.key as String] = ImportNewAccountSpec(
        key: entry.key as String,
        name: item['name'] as String,
        currencyCode: item['currencyCode'] as String,
        accountType: accountType,
        nature: nature,
        openingOccurredAt: openingOccurredAt,
        openingAmountMinor: openingAmountMinor,
        openingUtcOffsetMinutes: openingUtcOffsetMinutes,
        iconKey: iconKey,
        colorArgb: colorArgb,
        includeInStatistics: includeInStatistics,
        note: note,
      );
    }
  }

  final newCategories = <String, ImportNewCategorySpec>{};
  final rawCategories = value['newCategories'];
  if (rawCategories != null && rawCategories is! Map) {
    throw const ValidationFailure(
      'newCategories 必须是对象映射。',
      field: 'importPreset',
    );
  }
  if (rawCategories is Map) {
    for (final entry in rawCategories.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const ValidationFailure(
          'newCategories 必须是对象映射。',
          field: 'importPreset',
        );
      }
      final item = entry.value as Map;
      _rejectUnknownKeys(
        item,
        const {
          'name',
          'kind',
          'parentId',
          'newParentKey',
          'iconKey',
          'colorArgb',
          'note',
        },
        'importPreset',
        'newCategories',
      );
      final kind = CategoryKind.values
          .where((candidate) => candidate.name == item['kind'])
          .firstOrNull;
      if (kind == null ||
          item['name'] is! String ||
          (item['parentId'] != null && item['parentId'] is! String) ||
          (item['newParentKey'] != null && item['newParentKey'] is! String)) {
        throw const ValidationFailure(
          'newCategories 配置不完整。',
          field: 'importPreset',
        );
      }
      if (item['parentId'] != null && item['newParentKey'] != null) {
        throw const ValidationFailure(
          'newCategories 只能指定已有父类或同时新建父类中的一种。',
          field: 'importPreset',
        );
      }
      final iconKey = item['iconKey'] ?? 'category';
      final colorArgb = item['colorArgb'] ?? 4283215696;
      final note = item['note'] ?? '';
      if (iconKey is! String || colorArgb is! int || note is! String) {
        throw const ValidationFailure(
          'newCategories 可选字段类型无效。',
          field: 'importPreset',
        );
      }
      validateCategoryDetails(
        CategoryDetails(
          name: item['name'] as String,
          kind: kind,
          iconKey: iconKey,
          colorArgb: colorArgb,
          note: note,
        ),
      );
      newCategories[entry.key as String] = ImportNewCategorySpec(
        key: entry.key as String,
        name: item['name'] as String,
        kind: kind,
        parentId: item['parentId'] as String?,
        newParentKey: item['newParentKey'] as String?,
        iconKey: iconKey,
        colorArgb: colorArgb,
        note: note,
      );
    }
  }

  final rawTimezone = value['timezoneOverride'];
  if (rawTimezone != null && rawTimezone is! String) {
    throw const ValidationFailure(
      'timezoneOverride 必须是字符串。',
      field: 'importPreset',
    );
  }
  final timezone = rawTimezone as String?;
  if (timezone != null) LedgerCalendar(timezone);
  final rawConfirmed = value['timezoneConfirmed'];
  if (rawConfirmed != null && rawConfirmed is! bool) {
    throw const ValidationFailure(
      'timezoneConfirmed 必须是布尔值。',
      field: 'importPreset',
    );
  }
  var dstPolicy = ImportDstPolicy.ask;
  final rawDst = value['dstPolicy'];
  if (rawDst != null && rawDst is! String) {
    throw const ValidationFailure('dstPolicy 必须是字符串。', field: 'importPreset');
  }
  if (rawDst is String) {
    try {
      dstPolicy = ImportDstPolicy.decode(rawDst);
    } on ArgumentError {
      throw ValidationFailure('不支持的夏令时处理方式。', field: 'importPreset');
    }
  }
  final newTags = stringMap('newTags');
  for (final name in newTags.values) {
    validateName(name);
  }
  return ImportMapping(
    accountMappings: stringMap('accountMappings'),
    newAccounts: newAccounts,
    categoryMappings: stringMap('categoryMappings'),
    newCategories: newCategories,
    tagMappings: stringMap('tagMappings'),
    newTags: newTags,
    timezoneOverride: timezone,
    timezoneConfirmed: rawConfirmed as bool? ?? false,
    dstPolicy: dstPolicy,
  );
}

void _rejectUnknownKeys(
  Map<dynamic, dynamic> value,
  Set<String> allowed,
  String field,
  String label,
) {
  for (final key in value.keys) {
    if (key is! String || !allowed.contains(key)) {
      throw ValidationFailure('$label包含未声明的配置字段：$key。', field: field);
    }
  }
}
