import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/text/name_normalizer.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/import_config.dart';
import '../../../domain/entities/import_models.dart';
import '../../../domain/value_objects/currency.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';

Future<ImportCustomCsvConfig?> showCustomCsvConfigDialog(
  BuildContext context, {
  ImportCustomCsvConfig? initial,
}) => showDialog<ImportCustomCsvConfig>(
  context: context,
  builder: (context) => _CustomCsvConfigDialog(initial: initial),
);

Future<ImportNewAccountSpec?> showNewImportAccountDialog(
  BuildContext context, {
  required String key,
  required String sourceName,
  required String currencyCode,
  required String timezone,
}) => showDialog<ImportNewAccountSpec>(
  context: context,
  builder: (context) => _NewAccountDialog(
    keyValue: key,
    sourceName: sourceName,
    currencyCode: currencyCode,
    timezone: timezone,
  ),
);

Future<({ImportNewCategorySpec child, ImportNewCategorySpec? parent})?>
showNewImportCategoryDialog(
  BuildContext context, {
  required String key,
  required CategoryKind kind,
  required String initialName,
  required List<Category> roots,
}) =>
    showDialog<({ImportNewCategorySpec child, ImportNewCategorySpec? parent})>(
      context: context,
      builder: (context) => _NewCategoryDialog(
        keyValue: key,
        kind: kind,
        initialName: initialName,
        roots: roots,
      ),
    );

Future<String?> showImportTimezoneDialog(
  BuildContext context, {
  required String initial,
}) => showDialog<String>(
  context: context,
  builder: (context) => _TimezoneDialog(initial: initial),
);

Future<int?> showImportFeeSplitDialog(
  BuildContext context, {
  required int totalMinor,
  required String currencyCode,
  int? initialFeeMinor,
}) => showDialog<int>(
  context: context,
  builder: (context) => _FeeSplitDialog(
    totalMinor: totalMinor,
    currencyCode: currencyCode,
    initialFeeMinor: initialFeeMinor,
  ),
);

Future<ImportPaymentSplitDecision?> showImportPaymentSplitDialog(
  BuildContext context, {
  required int totalMinor,
  required String currencyCode,
  required List<Account> eligibleAccounts,
  ImportPaymentSplitDecision? initial,
}) => showDialog<ImportPaymentSplitDecision>(
  context: context,
  builder: (context) => _PaymentSplitDialog(
    totalMinor: totalMinor,
    currencyCode: currencyCode,
    eligibleAccounts: eligibleAccounts,
    initial: initial,
  ),
);

Future<String?> showNewImportTagDialog(
  BuildContext context, {
  required String initialName,
}) => showDialog<String>(
  context: context,
  builder: (context) => _NewTagDialog(initialName: initialName),
);

Future<String?> showSaveImportPresetDialog(
  BuildContext context, {
  String initialName = '',
}) => showDialog<String>(
  context: context,
  builder: (context) => _PresetNameDialog(initialName: initialName),
);

class _CustomCsvConfigDialog extends StatefulWidget {
  const _CustomCsvConfigDialog({this.initial});
  final ImportCustomCsvConfig? initial;

  @override
  State<_CustomCsvConfigDialog> createState() => _CustomCsvConfigDialogState();
}

class _CustomCsvConfigDialogState extends State<_CustomCsvConfigDialog> {
  late final TextEditingController _headerRow;
  late final TextEditingController _dateFormat;
  late final TextEditingController _decimal;
  late final TextEditingController _thousands;
  late final TextEditingController _timezone;
  late final TextEditingController _tagSeparator;
  late final TextEditingController _namespace;
  late final TextEditingController _types;
  late final TextEditingController _customDelimiter;
  late final Map<String, TextEditingController> _columns;
  late String _delimiterChoice;
  bool _splitDate = false;
  ImportDateTimePattern _dateTimePattern = ImportDateTimePattern.ymdHms;
  ImportDateFormat _datePattern = ImportDateFormat.ymd;
  ImportTimeFormat _timePattern = ImportTimeFormat.hms;
  Object? _error;

  static const _columnKeys = [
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
  ];

  static const _columnLabels = {
    'date': '日期/日期时间列',
    'time': '时间列（可选）',
    'timezone': '时区列（可选）',
    'type': '类型列',
    'account': '账户列',
    'currency': '币种列',
    'amount': '金额列',
    'counterAccount': '对方账户列（可选）',
    'counterCurrency': '对方币种列（可选）',
    'counterAmount': '对方金额列（可选）',
    'category': '一级分类列（可选）',
    'subCategory': '二级分类列（可选）',
    'tags': '标签列（可选）',
    'note': '备注列（可选）',
    'identity': '来源交易号列（可选）',
  };

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final delimiter = initial?.delimiter ?? ',';
    if (const {',', ';', '\t', '|'}.contains(delimiter)) {
      _delimiterChoice = delimiter;
      _customDelimiter = TextEditingController();
    } else {
      _delimiterChoice = 'custom';
      _customDelimiter = TextEditingController(text: delimiter);
    }
    _splitDate = initial?.dateFormat != null;
    _dateTimePattern = initial?.dateTimeFormat ?? ImportDateTimePattern.ymdHms;
    _datePattern = initial?.dateFormat ?? ImportDateFormat.ymd;
    _timePattern = initial?.timeFormat ?? ImportTimeFormat.hms;
    _headerRow = TextEditingController(
      text: (initial?.headerRow ?? 1).toString(),
    );
    _dateFormat = TextEditingController(
      text: (initial?.dateTimeFormat ?? ImportDateTimePattern.ymdHms).wireName,
    );
    _decimal = TextEditingController(text: initial?.decimalSeparator ?? '.');
    _thousands = TextEditingController(text: initial?.thousandsSeparator ?? '');
    _timezone = TextEditingController(text: initial?.timezone ?? '');
    _tagSeparator = TextEditingController(text: initial?.tagSeparator ?? ';');
    _namespace = TextEditingController(
      text: initial?.sourceNamespace ?? 'custom_csv_v1',
    );
    _types = TextEditingController(
      text: _formatTypeDictionary(
        initial?.typeDictionary ?? ImportCustomCsvConfig.defaultTypeDictionary,
      ),
    );
    final columns = initial?.columns;
    final initialColumns = {
      'date': columns?.date ?? '日期',
      'time': columns?.time ?? '',
      'timezone': columns?.timezone ?? '',
      'type': columns?.type ?? '类型',
      'account': columns?.account ?? '账户',
      'currency': columns?.currency ?? '币种',
      'amount': columns?.amount ?? '金额',
      'counterAccount': columns?.counterAccount ?? '',
      'counterCurrency': columns?.counterCurrency ?? '',
      'counterAmount': columns?.counterAmount ?? '',
      'category': columns?.category ?? '一级分类',
      'subCategory': columns?.subCategory ?? '二级分类',
      'tags': columns?.tags ?? '',
      'note': columns?.note ?? '备注',
      'identity': columns?.identity ?? '',
    };
    _columns = {
      for (final key in _columnKeys)
        key: TextEditingController(text: initialColumns[key]!),
    };
  }

  @override
  void dispose() {
    _headerRow.dispose();
    _dateFormat.dispose();
    _decimal.dispose();
    _thousands.dispose();
    _timezone.dispose();
    _tagSeparator.dispose();
    _namespace.dispose();
    _types.dispose();
    _customDelimiter.dispose();
    for (final controller in _columns.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return AlertDialog(
      title: const Text('声明式 CSV 配置'),
      content: SizedBox(
        width: 560,
        height: media.size.height * 0.68,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('只支持固定字段、格式、字典和时区声明；不会执行脚本、正则或表达式。'),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: const Key('custom-delimiter'),
                initialValue: _delimiterChoice,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: '分隔符',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: ',', child: Text('逗号 ,')),
                  DropdownMenuItem(value: ';', child: Text('分号 ;')),
                  DropdownMenuItem(value: '\t', child: Text('制表符 Tab')),
                  DropdownMenuItem(value: '|', child: Text('竖线 |')),
                  DropdownMenuItem(value: 'custom', child: Text('自定义单个字符')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _delimiterChoice = value);
                  }
                },
              ),
              if (_delimiterChoice == 'custom') ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('custom-delimiter-value'),
                  controller: _customDelimiter,
                  maxLength: 2,
                  decoration: const InputDecoration(
                    labelText: '自定义分隔符（单个字符）',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                key: const Key('custom-header-row'),
                controller: _headerRow,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '表头行号（从 1 开始）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('日期与时间分列'),
                value: _splitDate,
                onChanged: (value) => setState(() => _splitDate = value),
              ),
              if (_splitDate) ...[
                DropdownButtonFormField<ImportDateFormat>(
                  initialValue: _datePattern,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '日期格式',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final item in ImportDateFormat.values)
                      DropdownMenuItem(
                        value: item,
                        child: Text(
                          item.wireName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _datePattern = value);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<ImportTimeFormat>(
                  initialValue: _timePattern,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '时间格式',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final item in ImportTimeFormat.values)
                      DropdownMenuItem(
                        value: item,
                        child: Text(
                          item.wireName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _timePattern = value);
                  },
                ),
              ] else
                DropdownButtonFormField<ImportDateTimePattern>(
                  initialValue: _dateTimePattern,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '日期时间格式',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final item in ImportDateTimePattern.values)
                      DropdownMenuItem(
                        value: item,
                        child: Text(
                          item.wireName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _dateTimePattern = value);
                  },
                ),
              const SizedBox(height: 10),
              for (final key in _columnKeys) ...[
                TextField(
                  key: Key('custom-column-$key'),
                  controller: _columns[key],
                  decoration: InputDecoration(
                    labelText: _columnLabels[key],
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('custom-decimal'),
                      controller: _decimal,
                      decoration: const InputDecoration(
                        labelText: '小数分隔符',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('custom-thousands'),
                      controller: _thousands,
                      decoration: const InputDecoration(
                        labelText: '千位分隔符（可空）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('custom-timezone'),
                controller: _timezone,
                decoration: const InputDecoration(
                  labelText: '固定 IANA 时区（可空）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('custom-tag-separator'),
                controller: _tagSeparator,
                decoration: const InputDecoration(
                  labelText: '标签分隔符',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('custom-namespace'),
                controller: _namespace,
                decoration: const InputDecoration(
                  labelText: '强来源命名空间',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('custom-types'),
                controller: _types,
                minLines: 5,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: '类型字典（每行：来源值=income/expense/transfer/balanceModification/unsupported）',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  failureMessage(_error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('save-custom-config'),
          onPressed: _save,
          child: const Text('应用配置'),
        ),
      ],
    );
  }

  void _save() {
    try {
      final header = int.tryParse(_headerRow.text.trim());
      if (header == null) {
        throw const ValidationFailure('表头行号必须是整数。', field: 'importConfig');
      }
      final types = <String, ImportRowKind>{};
      for (final line in _types.text.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        final separator = trimmed.indexOf('=');
        if (separator <= 0 || separator == trimmed.length - 1) {
          throw const ValidationFailure(
            '类型字典每行必须是“来源值=类型”。',
            field: 'importConfig',
          );
        }
        final key = trimmed.substring(0, separator).trim();
        final value = trimmed.substring(separator + 1).trim();
        ImportRowKind? kind;
        for (final candidate in ImportRowKind.values) {
          if (candidate.name == value) kind = candidate;
          if (value == 'balance modification') {
            kind = ImportRowKind.balanceModification;
          }
        }
        if (kind == null) {
          throw ValidationFailure('不支持的导入类型：$value。', field: 'importConfig');
        }
        types[key] = kind;
      }
      final timezone = _timezone.text.trim();
      final timezoneColumn = _columns['timezone']!.text.trim();
      final delimiter = _delimiterChoice == 'custom'
          ? _customDelimiter.text
          : _delimiterChoice;
      final config = ImportCustomCsvConfig(
        delimiter: delimiter,
        headerRow: header,
        columns: ImportCustomColumns(
          date: _columns['date']!.text.trim(),
          time: _columns['time']!.text.trim().isEmpty
              ? null
              : _columns['time']!.text.trim(),
          timezone: _columns['timezone']!.text.trim().isEmpty
              ? null
              : _columns['timezone']!.text.trim(),
          type: _columns['type']!.text.trim(),
          account: _columns['account']!.text.trim(),
          currency: _columns['currency']!.text.trim(),
          amount: _columns['amount']!.text.trim(),
          counterAccount: _columns['counterAccount']!.text.trim().isEmpty
              ? null
              : _columns['counterAccount']!.text.trim(),
          counterCurrency: _columns['counterCurrency']!.text.trim().isEmpty
              ? null
              : _columns['counterCurrency']!.text.trim(),
          counterAmount: _columns['counterAmount']!.text.trim().isEmpty
              ? null
              : _columns['counterAmount']!.text.trim(),
          category: _columns['category']!.text.trim().isEmpty
              ? null
              : _columns['category']!.text.trim(),
          subCategory: _columns['subCategory']!.text.trim().isEmpty
              ? null
              : _columns['subCategory']!.text.trim(),
          tags: _columns['tags']!.text.trim().isEmpty
              ? null
              : _columns['tags']!.text.trim(),
          note: _columns['note']!.text.trim().isEmpty
              ? null
              : _columns['note']!.text.trim(),
          identity: _columns['identity']!.text.trim().isEmpty
              ? null
              : _columns['identity']!.text.trim(),
        ),
        dateTimeFormat: _splitDate ? null : _dateTimePattern,
        dateFormat: _splitDate ? _datePattern : null,
        timeFormat: _splitDate ? _timePattern : null,
        decimalSeparator: _decimal.text.trim(),
        thousandsSeparator: _thousands.text.trim().isEmpty
            ? null
            : _thousands.text.trim(),
        typeDictionary: types,
        timezone: timezone.isEmpty ? null : timezone,
        timezoneColumn: timezoneColumn.isEmpty ? null : timezoneColumn,
        tagSeparator: _tagSeparator.text.trim(),
        sourceNamespace: _namespace.text.trim(),
      );
      config.validate();
      Navigator.pop(context, config);
    } on AppFailure catch (error) {
      setState(() => _error = error);
    }
  }
}

String _formatTypeDictionary(Map<String, ImportRowKind> dictionary) =>
    dictionary.entries
        .map((entry) => '${entry.key}=${entry.value.name}')
        .join('\n');

class _NewAccountDialog extends StatefulWidget {
  const _NewAccountDialog({
    required this.keyValue,
    required this.sourceName,
    required this.currencyCode,
    required this.timezone,
  });

  final String keyValue;
  final String sourceName;
  final String currencyCode;
  final String timezone;

  @override
  State<_NewAccountDialog> createState() => _NewAccountDialogState();
}

class _NewAccountDialogState extends State<_NewAccountDialog> {
  late final TextEditingController _name;
  late final TextEditingController _currency;
  late final TextEditingController _date;
  late final TextEditingController _time;
  late final TextEditingController _amount;
  ImportAccountType? _type;
  ImportAccountNature _nature = ImportAccountNature.asset;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.sourceName);
    _currency = TextEditingController(text: widget.currencyCode);
    _date = TextEditingController();
    _time = TextEditingController(text: '00:00');
    _amount = TextEditingController(text: '0.00');
  }

  @override
  void dispose() {
    _name.dispose();
    _currency.dispose();
    _date.dispose();
    _time.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('明确新建账户'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('账户默认不自动创建。确认后，新账户、真实期初和导入交易会在同一事务内写入；撤销批次不会删除它。'),
            const SizedBox(height: 10),
            TextField(
              key: const Key('new-account-name'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: '账户名称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('new-account-currency'),
              controller: _currency,
              decoration: const InputDecoration(
                labelText: '币种（必须与来源完全一致）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<ImportAccountType>(
              key: const Key('new-account-type'),
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '账户类型（必选）',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final type in ImportAccountType.values)
                  DropdownMenuItem(
                    value: type,
                    child: Text(
                      _accountTypeLabel(type),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _type = value),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<ImportAccountNature>(
              initialValue: _nature,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '资产/负债性质',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: ImportAccountNature.asset,
                  child: Text('资产'),
                ),
                DropdownMenuItem(
                  value: ImportAccountNature.liability,
                  child: Text('负债'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _nature = value);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('new-account-opening-date'),
              controller: _date,
              decoration: const InputDecoration(
                labelText: '真实期初日期（yyyy-MM-dd，必填）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('new-account-opening-time'),
                    controller: _time,
                    decoration: const InputDecoration(
                      labelText: '期初时间 HH:mm',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('new-account-opening-amount'),
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: '真实期初余额',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '期初时间按 ${widget.timezone} 解释；导入交易必须严格晚于该时刻。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                failureMessage(_error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('confirm-new-account'),
        onPressed: _save,
        child: const Text('确认新建并映射'),
      ),
    ],
  );

  void _save() {
    try {
      final name = _importName(_name.text, '账户名称');
      final currency = _currency.text.trim();
      if (!Currency.supportedCodes.contains(currency)) {
        throw const ValidationFailure('币种必须是应用支持的三位大写代码。');
      }
      if (widget.currencyCode.isNotEmpty && currency != widget.currencyCode) {
        throw ValidationFailure(
          '新建账户币种必须与来源币种 ${widget.currencyCode} 完全一致，系统不会自动换算。',
          field: 'currency',
        );
      }
      final type = _type;
      if (type == null) {
        throw const ValidationFailure('必须明确选择账户类型。');
      }
      final dateMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$')
          .firstMatch(_date.text.trim());
      final timeMatch = RegExp(r'^(\d{2}):(\d{2})$')
          .firstMatch(_time.text.trim());
      if (dateMatch == null || timeMatch == null) {
        throw const ValidationFailure('期初日期必须是 yyyy-MM-dd，时间必须是 HH:mm。');
      }
      final date = LocalDate(
        int.parse(dateMatch.group(1)!),
        int.parse(dateMatch.group(2)!),
        int.parse(dateMatch.group(3)!),
      );
      final hour = int.parse(timeMatch.group(1)!);
      final minute = int.parse(timeMatch.group(2)!);
      final calendar = LedgerCalendar(widget.timezone);
      final resolved = calendar.resolveLocalDateTime(date, hour, minute);
      if (resolved.skipped || resolved.adjusted) {
        throw ValidationFailure(
          '期初时间“${_date.text.trim()} ${_time.text.trim()}”在时区 '
          '${widget.timezone} 中处于夏令时跳过或回拨重复时段，请改选明确有效的本地时刻。',
          field: 'time',
        );
      }
      final amount = MoneyParser().parse(_amount.text.trim());
      switch (amount) {
        case Failure(:final error):
          throw ValidationFailure(_importAmountMessage(error));
        case Success(:final value):
          Navigator.pop(
            context,
            ImportNewAccountSpec(
              key: widget.keyValue,
              name: name,
              currencyCode: currency,
              accountType: type,
              nature: _nature,
              openingOccurredAt: resolved.scheduledAtMs,
              openingAmountMinor: value,
              openingUtcOffsetMinutes: calendar.offsetMinutesAt(
                resolved.scheduledAtMs,
              ),
            ),
          );
      }
    } on AppFailure catch (error) {
      setState(() => _error = error);
    }
  }
}

String _accountTypeLabel(ImportAccountType type) => switch (type) {
  ImportAccountType.cash => '现金',
  ImportAccountType.bank => '银行账户',
  ImportAccountType.creditCard => '信用卡',
  ImportAccountType.investment => '投资账户',
  ImportAccountType.receivable => '应收账户',
  ImportAccountType.payable => '应付账户',
  ImportAccountType.other => '其他',
};

class _NewCategoryDialog extends StatefulWidget {
  const _NewCategoryDialog({
    required this.keyValue,
    required this.kind,
    required this.initialName,
    required this.roots,
  });

  final String keyValue;
  final CategoryKind kind;
  final String initialName;
  final List<Category> roots;

  @override
  State<_NewCategoryDialog> createState() => _NewCategoryDialogState();
}

class _NewCategoryDialogState extends State<_NewCategoryDialog> {
  late final TextEditingController _name;
  final _newParent = TextEditingController();
  String? _parentId;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
    if (widget.roots.isNotEmpty) _parentId = widget.roots.first.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _newParent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('明确新建二级分类'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('new-category-name'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: '二级分类名称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const Key('new-category-parent'),
              initialValue: _parentId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '同类型一级父类（必选或同时新建）',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final root in widget.roots)
                  DropdownMenuItem(
                    value: root.id,
                    child: Text(
                      root.details.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _parentId = value),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('new-category-parent-name'),
              controller: _newParent,
              decoration: const InputDecoration(
                labelText: '或同时新建一级父类名称（填写后优先）',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                failureMessage(_error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('confirm-new-category'),
        onPressed: _save,
        child: const Text('确认新建并映射'),
      ),
    ],
  );

  void _save() {
    try {
      final childName = _importName(_name.text, '二级分类名称');
      ImportNewCategorySpec? parent;
      String? parentKey;
      final newParentName = _newParent.text.trim();
      if (newParentName.isNotEmpty) {
        final name = _importName(newParentName, '一级父类名称');
        parentKey = 'new-parent:${widget.kind.name}:${nameKey(name)}';
        parent = ImportNewCategorySpec(
          key: parentKey,
          name: name,
          kind: widget.kind,
        );
      } else if (_parentId == null) {
        throw const InvalidCategory('必须指定同类型一级父类，或同时明确新建父类。');
      }
      Navigator.pop(context, (
        child: ImportNewCategorySpec(
          key: widget.keyValue,
          name: childName,
          kind: widget.kind,
          parentId: parent == null ? _parentId : null,
          newParentKey: parentKey,
        ),
        parent: parent,
      ));
    } on AppFailure catch (error) {
      setState(() => _error = error);
    }
  }
}

class _TimezoneDialog extends StatefulWidget {
  const _TimezoneDialog({required this.initial});
  final String initial;

  @override
  State<_TimezoneDialog> createState() => _TimezoneDialogState();
}

class _TimezoneDialogState extends State<_TimezoneDialog> {
  late final TextEditingController _value;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _value = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('指定批次时区'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('请输入 IANA 时区名，例如 Asia/Shanghai。系统不会默认为 UTC。'),
          const SizedBox(height: 10),
          TextField(
            key: const Key('timezone-override-field'),
            controller: _value,
            decoration: const InputDecoration(
              labelText: 'IANA 时区',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              failureMessage(_error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('confirm-timezone-override'),
        onPressed: () {
          try {
            final value = _value.text.trim();
            if (value.isEmpty) {
              throw const ValidationFailure('时区不能为空。', field: 'timezone');
            }
            LedgerCalendar(value);
            Navigator.pop(context, value);
          } on AppFailure catch (error) {
            setState(() => _error = error);
          }
        },
        child: const Text('确认时区'),
      ),
    ],
  );
}

class _NewTagDialog extends StatefulWidget {
  const _NewTagDialog({required this.initialName});
  final String initialName;

  @override
  State<_NewTagDialog> createState() => _NewTagDialogState();
}

class _NewTagDialogState extends State<_NewTagDialog> {
  late final TextEditingController _name;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('明确新建标签'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('只有在此明确确认后才会新建标签；同名隐藏标签仍会阻断，不能被命中。'),
          const SizedBox(height: 10),
          TextField(
            key: const Key('new-import-tag-name'),
            controller: _name,
            decoration: const InputDecoration(
              labelText: '标签名称',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              failureMessage(_error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('confirm-new-import-tag'),
        onPressed: () {
          try {
            Navigator.pop(context, _importName(_name.text, '标签名称'));
          } on AppFailure catch (error) {
            setState(() => _error = error);
          }
        },
        child: const Text('确认新建并映射'),
      ),
    ],
  );
}

class _PresetNameDialog extends StatefulWidget {
  const _PresetNameDialog({required this.initialName});
  final String initialName;

  @override
  State<_PresetNameDialog> createState() => _PresetNameDialogState();
}

class _PresetNameDialogState extends State<_PresetNameDialog> {
  late final TextEditingController _name;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('保存为导入预设'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('wizard-preset-name-field'),
            controller: _name,
            decoration: const InputDecoration(
              labelText: '预设名称',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              failureMessage(_error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('confirm-save-wizard-preset'),
        onPressed: () {
          try {
            Navigator.pop(context, _importName(_name.text, '预设名称'));
          } on AppFailure catch (error) {
            setState(() => _error = error);
          }
        },
        child: const Text('保存预设'),
      ),
    ],
  );
}

String _importName(String value, String label) {
  try {
    return validateName(value);
  } on AppFailure {
    throw ValidationFailure('$label必须为 1～64 个字符且不能包含空字符。', field: 'name');
  }
}

String _importAmountMessage(AppFailure error) => error is AmountOverflow
    ? '金额超出允许范围（绝对值最大 9999999999999.99）。'
    : '金额必须是纯十进制数字，且最多保留两位小数。';

class _FeeSplitDialog extends StatefulWidget {
  const _FeeSplitDialog({
    required this.totalMinor,
    required this.currencyCode,
    this.initialFeeMinor,
  });

  final int totalMinor;
  final String currencyCode;
  final int? initialFeeMinor;

  @override
  State<_FeeSplitDialog> createState() => _FeeSplitDialogState();
}

class _FeeSplitDialogState extends State<_FeeSplitDialog> {
  late final TextEditingController _fee;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialFeeMinor;
    _fee = TextEditingController(
      text: initial == null ? '' : formatMinorInt(initial, grouping: false),
    );
  }

  @override
  void dispose() {
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('设置含手续费拆分'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '来源总额：${formatMinorInt(widget.totalMinor)} ${widget.currencyCode}',
          ),
          const SizedBox(height: 8),
          const Text(
            '手续费必须大于 0 且严格小于总额。确认后主交易金额按“总额 - 手续费”生成，手续费作为独立支出交易落地；系统不会自动反推。',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('fee-split-amount'),
            controller: _fee,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '精确手续费（${widget.currencyCode}）',
              border: const OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              failureMessage(_error!),
              key: const Key('fee-split-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('confirm-fee-split'),
        onPressed: _save,
        child: const Text('应用手续费拆分'),
      ),
    ],
  );

  void _save() {
    try {
      final parsed = MoneyParser().parse(_fee.text.trim());
      switch (parsed) {
        case Failure(:final error):
          throw ValidationFailure(_importAmountMessage(error), field: 'fee');
        case Success(:final value):
          if (value <= 0 || value >= widget.totalMinor) {
            throw ValidationFailure(
              '手续费必须大于 0 且严格小于总额 '
              '${formatMinorInt(widget.totalMinor)} ${widget.currencyCode}。',
              field: 'fee',
            );
          }
          Navigator.pop(context, value);
      }
    } on AppFailure catch (error) {
      setState(() => _error = error);
    }
  }
}

final class _PaymentSplitEditor {
  _PaymentSplitEditor({this.accountId, String amount = ''})
    : amount = TextEditingController(text: amount);

  String? accountId;
  final TextEditingController amount;

  void dispose() => amount.dispose();
}

class _PaymentSplitDialog extends StatefulWidget {
  const _PaymentSplitDialog({
    required this.totalMinor,
    required this.currencyCode,
    required this.eligibleAccounts,
    this.initial,
  });

  final int totalMinor;
  final String currencyCode;
  final List<Account> eligibleAccounts;
  final ImportPaymentSplitDecision? initial;

  @override
  State<_PaymentSplitDialog> createState() => _PaymentSplitDialogState();
}

class _PaymentSplitDialogState extends State<_PaymentSplitDialog> {
  final List<_PaymentSplitEditor> _components = [];
  Object? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null && initial.components.isNotEmpty) {
      for (final component in initial.components) {
        _components.add(
          _PaymentSplitEditor(
            accountId: component.accountId,
            amount: formatMinorInt(
              component.amountMinor.abs(),
              grouping: false,
            ),
          ),
        );
      }
    } else {
      _components
        ..add(_PaymentSplitEditor())
        ..add(_PaymentSplitEditor());
    }
  }

  @override
  void dispose() {
    for (final component in _components) {
      component.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = math.min(520.0, math.max(240.0, media.size.width - 80));
    final height = math.min(media.size.height * 0.68, 560.0);
    return AlertDialog(
      insetPadding: const EdgeInsets.all(12),
      title: const Text('设置多账户拆分'),
      content: SizedBox(
        width: width,
        height: height,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '来源金额：${formatMinorInt(widget.totalMinor.abs())} ${widget.currencyCode}',
              ),
              const SizedBox(height: 6),
              const Text(
                '每个组件必须选择存活、未隐藏的同币种独立叶子账户，金额均为正数且精确合计等于来源金额；退款行会由系统统一按负号冲销。组件不全时不会保存。',
              ),
              const SizedBox(height: 10),
              for (var index = 0; index < _components.length; index++) ...[
                Card(
                  key: Key('payment-split-row-$index'),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DialogAccountDropdown(
                          fieldKey: Key('payment-split-account-$index'),
                          label: '组件 ${index + 1} 账户',
                          accounts: widget.eligibleAccounts,
                          value: _components[index].accountId,
                          onChanged: (value) => setState(() {
                            _components[index].accountId = value;
                            _error = null;
                          }),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                key: Key('payment-split-amount-$index'),
                                controller: _components[index].amount,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) {
                                  if (_error != null) {
                                    setState(() => _error = null);
                                  }
                                },
                                decoration: InputDecoration(
                                  labelText: '组件金额（${widget.currencyCode}）',
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              key: Key('remove-payment-split-$index'),
                              tooltip: '移除组件',
                              onPressed: _components.length <= 2
                                  ? null
                                  : () => _removeComponent(index),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('add-payment-split'),
                  onPressed: () => setState(() {
                    _components.add(_PaymentSplitEditor());
                    _error = null;
                  }),
                  icon: const Icon(Icons.add),
                  label: const Text('添加组件'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  failureMessage(_error!),
                  key: const Key('payment-split-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('confirm-payment-split'),
          onPressed: _save,
          child: const Text('确认精确拆分'),
        ),
      ],
    );
  }

  void _removeComponent(int index) {
    final removed = _components.removeAt(index);
    removed.dispose();
    setState(() => _error = null);
  }

  void _save() {
    try {
      if (_components.length < 2) {
        throw const ValidationFailure('多账户拆分至少需要两个组件。', field: 'split');
      }
      final accounts = <String>{};
      final eligibleIds = {
        for (final account in widget.eligibleAccounts) account.id,
      };
      final components = <ImportPaymentSplitComponent>[];
      var sum = BigInt.zero;
      for (var index = 0; index < _components.length; index++) {
        final editor = _components[index];
        final accountId = editor.accountId;
        if (accountId == null) {
          throw ValidationFailure('请为组件 ${index + 1} 选择账户。', field: 'split');
        }
        if (!eligibleIds.contains(accountId)) {
          throw ValidationFailure(
            '组件 ${index + 1} 的账户已失效、隐藏、非叶子或币种不一致，请重新选择。',
            field: 'split',
          );
        }
        if (!accounts.add(accountId)) {
          throw const ValidationFailure('同一账户不能在拆分组件中重复出现。', field: 'split');
        }
        final parsed = MoneyParser().parse(editor.amount.text.trim());
        final int amount;
        switch (parsed) {
          case Failure(:final error):
            throw ValidationFailure(
              '组件 ${index + 1}：${_importAmountMessage(error)}',
              field: 'split',
            );
          case Success(:final value):
            amount = value;
        }
        if (amount <= 0) {
          throw ValidationFailure('组件 ${index + 1} 金额必须大于 0。', field: 'split');
        }
        sum += BigInt.from(amount);
        components.add(
          ImportPaymentSplitComponent(
            accountId: accountId,
            amountMinor: amount,
          ),
        );
      }
      final expected = BigInt.from(widget.totalMinor.abs());
      if (sum != expected) {
        throw ValidationFailure(
          '组件金额合计 ${formatMinor(sum)} 与来源金额 '
          '${formatMinor(expected)} ${widget.currencyCode} 不一致；不会反推或自动补齐。',
          field: 'split',
        );
      }
      Navigator.pop(
        context,
        ImportPaymentSplitDecision(components: components),
      );
    } on AppFailure catch (error) {
      setState(() => _error = error);
    }
  }
}

class _DialogAccountDropdown extends StatelessWidget {
  const _DialogAccountDropdown({
    required this.fieldKey,
    required this.label,
    required this.accounts,
    required this.value,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final List<Account> accounts;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final hasValue = accounts.any((account) => account.id == value);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: fieldKey,
          value: hasValue ? value : null,
          hint: const Text('选择叶子账户', overflow: TextOverflow.ellipsis),
          isExpanded: true,
          isDense: true,
          items: [
            for (final account in accounts)
              DropdownMenuItem<String>(
                value: account.id,
                child: Text(
                  '${account.details.name} · ${account.details.currencyCode}',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}
