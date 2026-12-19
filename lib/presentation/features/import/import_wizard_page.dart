import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/text/name_normalizer.dart';
import '../../../data/backup/platform_file_adapter.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/import_config.dart';
import '../../../domain/entities/import_models.dart';
import '../../../domain/entities/tag.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import 'import_wizard_dialogs.dart';

enum _WizardStep {
  fileEncoding('文件与编码'),
  formatPreset('格式与预设'),
  mapping('映射'),
  preflight('预检'),
  decisions('重复与特殊项'),
  confirm('确认提交'),
  result('结果');

  const _WizardStep(this.label);
  final String label;
}

enum _PreflightFilter {
  all('全部'),
  ready('可导入'),
  definite('确定重复'),
  similar('待决定'),
  blocked('阻断'),
  excluded('已排除');

  const _PreflightFilter(this.label);
  final String label;
}

enum _DecisionFilter {
  similar('仅相似待决定'),
  blocked('阻断/特殊项'),
  duplicates('已确定重复'),
  excluded('已排除'),
  ready('已就绪');

  const _DecisionFilter(this.label);
  final String label;
}

typedef _PickerOption<T> = ({T value, String title, String subtitle});

class ImportWizardPage extends ConsumerStatefulWidget {
  const ImportWizardPage({super.key});

  @override
  ConsumerState<ImportWizardPage> createState() => _ImportWizardPageState();
}

class _ImportWizardPageState extends ConsumerState<ImportWizardPage> {
  static const _preflightPageSize = 10;

  _WizardStep _step = _WizardStep.fileEncoding;

  PlatformPickedFile? _picked;
  ImportDecodedSource? _decoded;
  ImportTextEncoding? _selectedEncoding;
  bool _encodingNeedsChoice = false;

  ImportSourceFormat? _format;
  ImportCustomCsvConfig? _customConfig;
  List<ImportPreset> _presets = const [];
  String? _presetId;
  Object? _presetError;
  bool _presetsLoading = false;

  ImportParsedDocument? _document;
  ImportMapping _mapping = ImportMapping();
  ImportMappingSuggestion? _suggestion;
  ImportPreflightReport? _preflight;
  ImportCommitResult? _commitResult;

  String? _batchId;
  bool _staleFailure = false;
  bool _commitConfirmed = false;
  bool _definiteDuplicatesAcknowledged = false;
  String? _mappingSearch = '';
  _PreflightFilter _preflightFilter = _PreflightFilter.all;
  int _preflightPage = 0;
  _DecisionFilter _decisionFilter = _DecisionFilter.similar;

  bool _picking = false;
  bool _decoding = false;
  bool _parsing = false;
  bool _suggesting = false;
  bool _preflighting = false;
  bool _committing = false;
  Object? _error;
  String? _notice;

  bool get _busy =>
      _picking ||
      _decoding ||
      _parsing ||
      _suggesting ||
      _preflighting ||
      _committing;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadPresets);
  }

  @override
  void dispose() {
    final picked = _picked;
    _picked = null;
    if (picked != null) unawaited(picked.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts =
        ref.watch(accountsProvider).asData?.value ??
        const <AccountWithBalance>[];
    final categories =
        ref.watch(categoriesProvider).asData?.value ?? const <Category>[];
    final tags = ref.watch(tagsProvider).asData?.value ?? const <Tag>[];
    final ledgerTimezone =
        ref.watch(ledgerCalendarProvider).asData?.value.timezoneName ??
        'Etc/UTC';

    return PopScope(
      canPop:
          !_busy &&
          (_step == _WizardStep.fileEncoding || _step == _WizardStep.result),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('导入账单'),
          leading: IconButton(
            key: const Key('wizard-back'),
            onPressed: _busy ? null : _goBack,
            tooltip: '返回',
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _stepStrip(context),
                  if (_busy)
                    const LinearProgressIndicator(key: Key('wizard-progress')),
                  if (_error != null && !_encodingNeedsChoice)
                    _errorBanner(context),
                  Expanded(
                    child: _stepBody(
                      context,
                      accounts: accounts,
                      categories: categories,
                      tags: tags,
                      ledgerTimezone: ledgerTimezone,
                    ),
                  ),
                  _footer(
                    context,
                    accounts: accounts,
                    categories: categories,
                    tags: tags,
                    ledgerTimezone: ledgerTimezone,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepStrip(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = _step.index;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 58),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < _WizardStep.values.length; index++) ...[
              if (index > 0) const SizedBox(width: 6),
              Builder(
                builder: (context) {
                  final item = _WizardStep.values[index];
                  final active = index == current;
                  final completed = index < current;
                  final background = active
                      ? scheme.primaryContainer
                      : completed
                      ? scheme.secondaryContainer
                      : scheme.surfaceContainerHighest;
                  final foreground = active
                      ? scheme.onPrimaryContainer
                      : completed
                      ? scheme.onSecondaryContainer
                      : scheme.onSurfaceVariant;
                  return Container(
                    key: Key('wizard-step-${item.name}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${index + 1}. ${item.label}',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: foreground),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _errorBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              failureMessage(_error!),
              key: const Key('wizard-error'),
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            if (_staleFailure)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('wizard-repreflight-stale'),
                  onPressed: _busy ? null : () => _runPreflight(advance: true),
                  child: const Text('重新预检'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _noticeBanner(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          text,
          key: const Key('wizard-notice'),
          style: TextStyle(color: scheme.onSecondaryContainer),
        ),
      ),
    );
  }

  Widget _stepBody(
    BuildContext context, {
    required List<AccountWithBalance> accounts,
    required List<Category> categories,
    required List<Tag> tags,
    required String ledgerTimezone,
  }) {
    final body = switch (_step) {
      _WizardStep.fileEncoding => _buildFileStep(context),
      _WizardStep.formatPreset => _buildFormatStep(context, ledgerTimezone),
      _WizardStep.mapping => _buildMappingStep(
        context,
        accounts: accounts,
        categories: categories,
        tags: tags,
      ),
      _WizardStep.preflight => _buildPreflightStep(
        context,
        ledgerTimezone: ledgerTimezone,
      ),
      _WizardStep.decisions => _buildDecisionsStep(
        context,
        ledgerTimezone: ledgerTimezone,
      ),
      _WizardStep.confirm => _buildConfirmStep(
        context,
        ledgerTimezone: ledgerTimezone,
        categories: categories,
      ),
      _WizardStep.result => _buildResultStep(context),
    };
    return KeyedSubtree(
      key: ValueKey('import-step-${_step.name}'),
      child: body,
    );
  }

  Widget _buildFileStep(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text('选择账单文件', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text(
        '文件只从 Android 系统文件选择器复制到应用私有临时目录；原始 URI 或绝对路径不会写入账本。'
        '文件上限 64 MiB、原始行上限 20,000、逻辑交易上限 10,000。CSV 单元格始终按纯文本处理，不会作为公式或脚本执行。',
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const Key('wizard-pick-file'),
        onPressed: _busy ? null : _pickFile,
        icon: const Icon(Icons.file_open_outlined),
        label: Text(_picked == null ? '选择账单文件（CSV/TSV）' : '重新选择文件'),
      ),
      if (_picked != null) ...[
        const SizedBox(height: 14),
        Card(
          key: const Key('wizard-file-card'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _picked!.displayName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (_decoded != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${_formatBytes(_decoded!.byteLength)} · '
                    '${_decoded!.encoding.label} · '
                    '${_format?.label ?? '未识别内置格式，下一步请选择格式或配置自定义 CSV'}',
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    '文件 SHA-256：${_decoded!.sha256}',
                    key: const Key('wizard-file-sha256'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('尚未成功解码。'),
                  ),
              ],
            ),
          ),
        ),
      ],
      if (_encodingNeedsChoice) ...[
        const SizedBox(height: 12),
        Card(
          key: const Key('wizard-encoding-card'),
          color: Theme.of(context).colorScheme.errorContainer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '需要显式选择中文编码',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '无 BOM 且严格 UTF-8 解码失败时，系统不会使用替换字符容错。'
                  '请显式选择 GBK 或 GB18030（含四字节序列）后重试；带 UTF-8 BOM 的文件不能被按 GBK/GB18030 解读。',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
                if (_error is ImportEncodingSelectionRequired ||
                    _error is ImportEncodingFailure) ...[
                  const SizedBox(height: 8),
                  Text(
                    failureMessage(_error!),
                    key: const Key('wizard-encoding-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                _LabeledDropdown<ImportTextEncoding>(
                  buttonKey: const Key('wizard-encoding-select'),
                  label: '显式编码',
                  value: _selectedEncoding,
                  hint: '请选择 GBK 或 GB18030',
                  items: const [
                    (value: ImportTextEncoding.gbk, label: 'GBK'),
                    (value: ImportTextEncoding.gb18030, label: 'GB18030'),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _selectedEncoding = value;
                          _error = null;
                        }),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: const Key('wizard-decode-retry'),
                    onPressed: _busy || _selectedEncoding == null
                        ? null
                        : _decodePickedFile,
                    child: const Text('按所选编码重试解码'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      if (_notice != null) ...[
        const SizedBox(height: 12),
        _noticeBanner(context, _notice!),
      ],
    ],
  );

  Widget _buildFormatStep(
    BuildContext context,
    String ledgerTimezone,
  ) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text('格式与预设', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text('先确认来源格式；可选用已有导入预设。预设只保存声明式配置与映射，不执行脚本或表达式。'),
      if (_notice != null) ...[
        const SizedBox(height: 12),
        _noticeBanner(context, _notice!),
      ],
      const SizedBox(height: 14),
      _LabeledDropdown<ImportSourceFormat>(
        buttonKey: const Key('wizard-format-select'),
        label: '来源格式',
        value: _format,
        hint: '请选择来源格式',
        items: [
          for (final format in ImportSourceFormat.values)
            (value: format, label: format.label),
        ],
        onChanged: _busy ? null : _selectFormat,
      ),
      if (_format == ImportSourceFormat.customCsv) ...[
        const SizedBox(height: 12),
        Card(
          key: const Key('wizard-custom-config-card'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '通用自定义 CSV 配置',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  _customConfig == null
                      ? '尚未配置。必须声明分隔符、表头行、列映射、日期/金额格式、类型字典与时区后才可解析。'
                      : _customConfigSummary(_customConfig!),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('wizard-custom-config'),
                    onPressed: _busy ? null : _configureCustomCsv,
                    icon: const Icon(Icons.tune),
                    label: Text(
                      _customConfig == null ? '配置自定义 CSV' : '编辑自定义 CSV 配置',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      const SizedBox(height: 14),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('导入预设', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                _presetsLoading
                    ? '正在读取导入预设…'
                    : '可用预设 ${_presets.length} 个。预设中已删除、隐藏或跨币种的目标会在映射步骤标红提示重选。',
              ),
              if (_presetError != null) ErrorNotice(_presetError!),
              const SizedBox(height: 10),
              _LabeledDropdown<String>(
                buttonKey: const Key('wizard-preset-select'),
                label: '选择导入预设（可选）',
                value: _presetId ?? '',
                items: [
                  (value: '', label: '不使用预设'),
                  for (final preset in _presets)
                    (
                      value: preset.id,
                      label:
                          '${preset.name} · ${_formatWireLabel(preset.sourceFormat)}',
                    ),
                ],
                onChanged: _busy ? null : _selectPreset,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('wizard-refresh-presets'),
                  onPressed: _busy ? null : _loadPresets,
                  icon: const Icon(Icons.refresh),
                  label: const Text('刷新预设列表'),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      _batchResolutionCard(context, ledgerTimezone),
    ],
  );

  Widget _batchResolutionCard(BuildContext context, String ledgerTimezone) {
    final timezone = _effectiveTimezone(ledgerTimezone);
    final fixedCustomTimezone =
        _format == ImportSourceFormat.customCsv &&
        _customConfig?.timezone?.trim().isNotEmpty == true;
    final hasOverride =
        _mapping.timezoneOverride?.trim().isNotEmpty == true &&
        !fixedCustomTimezone;
    return Card(
      key: const Key('wizard-batch-resolution-card'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('批次时区与夏令时', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text('当前批次时区：$timezone'),
            Text(
              fixedCustomTimezone
                  ? _mapping.timezoneConfirmed
                        ? '时区由声明式自定义 CSV 配置固定，并已显式确认。'
                        : '时区由声明式自定义 CSV 配置固定；请显式确认后继续。'
                  : _mapping.timezoneConfirmed
                  ? '已显式确认该批次时区。'
                  : '尚未显式确认。ezBookkeeping 等缺失时区来源必须确认；系统不会静默默认 UTC。'
                        'WMM 行内含 IANA 时区与 UTC 时刻或来源列自带 IANA 时区时，可不额外覆盖。',
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('wizard-confirm-timezone'),
                onPressed: _busy
                    ? null
                    : () => _confirmTimezone(ledgerTimezone),
                icon: const Icon(Icons.public),
                label: Text(
                  _mapping.timezoneConfirmed ? '更改/重新确认批次时区' : '显式确认批次时区',
                ),
              ),
            ),
            if (hasOverride) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('wizard-clear-timezone-override'),
                  onPressed: _busy ? null : _clearTimezoneOverride,
                  icon: const Icon(Icons.layers_clear_outlined),
                  label: const Text('清除时区覆盖，改用来源或账本时区'),
                ),
              ),
            ],
            const SizedBox(height: 10),
            _LabeledDropdown<ImportDstPolicy>(
              buttonKey: const Key('wizard-dst-policy'),
              label: '夏令时歧义处理',
              value: _mapping.dstPolicy,
              items: [
                for (final policy in ImportDstPolicy.values)
                  (value: policy, label: policy.label),
              ],
              onChanged: _busy ? null : _changeDstPolicy,
            ),
            const SizedBox(height: 6),
            const Text(
              '选择“询问”时，不存在的本地时间或回拨重复时刻会被阻断；请在此明确选择较早、较晚或顺延策略，或在预检/重复与特殊项中排除相应行。',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConfirmStep(
    BuildContext context, {
    required String ledgerTimezone,
    required List<Category> categories,
  }) {
    final report = _preflight;
    if (report == null) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('尚未生成预检结果，请返回预检。'),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => _goToStep(_WizardStep.preflight),
              child: const Text('返回预检'),
            ),
          ),
        ],
      );
    }
    final mapping = _mapping;
    final timezone = _effectiveTimezone(ledgerTimezone);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('确认整批提交', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          '提交时会在单个本地写事务内重新读取账户、规则、来源链接与 revision 并复核全部前置条件。'
          '若与预检结果发生漂移，整批回滚且不会留下部分成功的数据。',
        ),
        const SizedBox(height: 14),
        Card(
          key: const Key('wizard-confirm-summary'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  report.sourceFileName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_formatWireLabel(report.sourceFormat)} · ${report.encoding.label} · $timezone',
                ),
                const SizedBox(height: 8),
                Text(
                  '来源 ${report.summary.sourceRows} 行：新建 ${report.summary.readyCreate} · '
                  '关联 ${report.summary.readyLink} · 确定重复跳过 ${report.summary.definiteDuplicates} · '
                  '排除 ${report.summary.excluded}',
                ),
                const SizedBox(height: 4),
                Text('夏令时处理：${mapping.dstPolicy.label}'),
                const SizedBox(height: 4),
                SelectableText(
                  '来源文件 SHA-256：${report.sourceFileSha256}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        if (mapping.newAccounts.isNotEmpty) ...[
          const SizedBox(height: 14),
          _approvedTargetsCard(
            context,
            title: '已明确批准新建的账户（${mapping.newAccounts.length}）',
            entries: [
              for (final spec in mapping.newAccounts.values)
                '• ${spec.name} · ${spec.currencyCode} · ${_accountTypeText(spec.accountType)} · '
                    '期初 ${formatLocalDateTime(spec.openingOccurredAt, timezone, includeSeconds: false)} · '
                    '余额 ${formatMinorInt(spec.openingAmountMinor)} ${spec.currencyCode}',
              '注：新账户及其真实期初在同一事务内创建；整批撤销不会删除它们。',
            ],
          ),
        ],
        if (mapping.newCategories.isNotEmpty) ...[
          const SizedBox(height: 14),
          _approvedTargetsCard(
            context,
            title: '已明确批准新建的分类（${mapping.newCategories.length}）',
            entries: [
              for (final spec in mapping.newCategories.values)
                '• ${_categoryKindText(spec.kind)} · ${spec.name}'
                    '${spec.parentId != null ? '（父类：${_categoryLabel(categories, spec.parentId!)}）' : ''}'
                    '${spec.newParentKey != null ? '（同时新建一级父类：${mapping.newCategories[spec.newParentKey!]?.name ?? spec.newParentKey}）' : ''}',
            ],
          ),
        ],
        if (mapping.newTags.isNotEmpty) ...[
          const SizedBox(height: 14),
          _approvedTargetsCard(
            context,
            title: '已明确批准新建的标签（${mapping.newTags.length}）',
            entries: [for (final name in mapping.newTags.values) '• $name'],
          ),
        ],
        if (mapping.duplicateDecisions.isNotEmpty) ...[
          const SizedBox(height: 14),
          _approvedTargetsCard(
            context,
            title: '相似交易裁决（${mapping.duplicateDecisions.length}）',
            entries: [
              for (final entry in mapping.duplicateDecisions.entries)
                '• ${entry.key}：${entry.value.action == ImportDuplicateAction.linkExisting ? '关联为重复（只追加来源链接，不新建交易）' : '仍然导入（新建交易）'}',
            ],
          ),
        ],
        if (mapping.excludedRowKeys.isNotEmpty) ...[
          const SizedBox(height: 14),
          _approvedTargetsCard(
            context,
            title: '用户显式排除的行（${mapping.excludedRowKeys.length}）',
            entries: [
              for (final rowKey in mapping.excludedRowKeys.toList()..sort())
                '• $rowKey',
            ],
          ),
        ],
        const SizedBox(height: 12),
        Card(
          color: Theme.of(context).colorScheme.tertiaryContainer,
          child: CheckboxListTile(
            key: const Key('wizard-commit-confirm-check'),
            value: _commitConfirmed,
            onChanged: _busy
                ? null
                : (value) => setState(() => _commitConfirmed = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            title: Text(
              '我已核对预检结果，确认在同一事务内整批提交；任一失败将全部回滚。',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onTertiaryContainer,
              ),
            ),
          ),
        ),
        if (_notice != null) ...[
          const SizedBox(height: 12),
          _noticeBanner(context, _notice!),
        ],
      ],
    );
  }

  Widget _approvedTargetsCard(
    BuildContext context, {
    required String title,
    required List<String> entries,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          for (final entry in entries) Text(entry),
        ],
      ),
    ),
  );

  Widget _buildResultStep(BuildContext context) {
    final result = _commitResult;
    if (result == null) {
      return const Center(child: Text('没有可显示的提交结果。'));
    }
    final batch = result.batch;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          color: result.alreadyCommitted
              ? scheme.secondaryContainer
              : scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  result.alreadyCommitted ? '该批次此前已提交' : '导入已整批提交',
                  key: const Key('wizard-result-title'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  result.alreadyCommitted
                      ? '已按同一批次 UUID 返回原批次结果，没有重复写入任何数据。'
                      : '交易、标签关系、来源链接、批次摘要与余额投影已在一个事务内提交，并通过全量余额/引用审计。',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          key: const Key('wizard-result-summary'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  batch.sourceFileName ?? '未命名文件',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '新建 ${result.createdTransactionIds.length} 条 · '
                  '关联旧交易 ${result.linkedTransactionIds.length} 条 · '
                  '确定重复跳过 ${result.skippedSourceRows} 条 · '
                  '排除 ${result.excludedSourceRows} 条',
                ),
                const SizedBox(height: 6),
                Text(
                  '${_formatWireLabel(batch.sourceFormat)} · ${batch.sourceEncoding} · ${batch.sourceTimezone}',
                ),
                const SizedBox(height: 4),
                SelectableText('批次 UUID：${batch.id}'),
                SelectableText(
                  '来源文件 SHA-256：${batch.sourceFileSha256}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                const Text('已创建的账户、分类、标签和预设均会保留；如需撤回本批新建交易，可在“导入记录”中整批撤销。'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _footer(
    BuildContext context, {
    required List<AccountWithBalance> accounts,
    required List<Category> categories,
    required List<Tag> tags,
    required String ledgerTimezone,
  }) {
    final buttons = <Widget>[];
    switch (_step) {
      case _WizardStep.fileEncoding:
        buttons.add(
          FilledButton(
            key: const Key('wizard-next-format'),
            onPressed: _busy || _decoded == null
                ? null
                : () => _goToStep(_WizardStep.formatPreset),
            child: const Text('下一步：格式与预设'),
          ),
        );
        break;
      case _WizardStep.formatPreset:
        buttons.addAll([
          TextButton(
            key: const Key('wizard-prev-file'),
            onPressed: _busy ? null : () => _goToStep(_WizardStep.fileEncoding),
            child: const Text('上一步'),
          ),
          FilledButton(
            key: const Key('wizard-parse-next'),
            onPressed: _busy || !_canParse ? null : _parseAndEnterMapping,
            child: const Text('解析并进入映射'),
          ),
        ]);
        break;
      case _WizardStep.mapping:
        buttons.addAll([
          TextButton(
            key: const Key('wizard-prev-format'),
            onPressed: _busy ? null : () => _goToStep(_WizardStep.formatPreset),
            child: const Text('上一步'),
          ),
          FilledButton(
            key: const Key('wizard-run-preflight'),
            onPressed: _busy || _document == null
                ? null
                : () => _runPreflight(advance: true),
            child: const Text('运行预检'),
          ),
        ]);
        break;
      case _WizardStep.preflight:
        buttons.addAll([
          TextButton(
            key: const Key('wizard-prev-mapping'),
            onPressed: _busy ? null : () => _goToStep(_WizardStep.mapping),
            child: const Text('上一步'),
          ),
          FilledButton(
            key: const Key('wizard-next-decisions'),
            onPressed: _busy || _preflight == null ? null : _enterDecisions,
            child: const Text('下一步：重复与特殊项'),
          ),
        ]);
        break;
      case _WizardStep.decisions:
        buttons.addAll([
          TextButton(
            key: const Key('wizard-prev-preflight'),
            onPressed: _busy ? null : () => _goToStep(_WizardStep.preflight),
            child: const Text('上一步'),
          ),
          FilledButton(
            key: const Key('wizard-next-confirm'),
            onPressed: _busy || _preflight?.canCommit != true
                ? null
                : () => _goToStep(_WizardStep.confirm),
            child: const Text('下一步：确认提交'),
          ),
        ]);
        break;
      case _WizardStep.confirm:
        buttons.addAll([
          TextButton(
            key: const Key('wizard-prev-decisions'),
            onPressed: _busy ? null : () => _goToStep(_WizardStep.decisions),
            child: const Text('上一步'),
          ),
          FilledButton(
            key: const Key('wizard-submit-import'),
            onPressed:
                _busy ||
                    !_commitConfirmed ||
                    _staleFailure ||
                    _preflight?.canCommit != true
                ? null
                : _submit,
            child: Text(_committing ? '正在校验/写入/审计…' : '确认整批提交'),
          ),
        ]);
        break;
      case _WizardStep.result:
        buttons.addAll([
          TextButton(
            key: const Key('wizard-return-data'),
            onPressed: _busy ? null : _leaveWizard,
            child: const Text('返回数据管理'),
          ),
          FilledButton(
            key: const Key('wizard-open-batches'),
            onPressed: _busy
                ? null
                : () => context.push('/settings/data/import/batches'),
            child: const Text('查看导入记录'),
          ),
        ]);
        break;
    }
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 2,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: buttons,
          ),
        ),
      ),
    );
  }

  bool get _canParse =>
      _decoded != null &&
      _format != null &&
      (_format != ImportSourceFormat.customCsv || _customConfig != null);

  Future<void> _loadPresets() async {
    if (!mounted) return;
    setState(() {
      _presetsLoading = true;
      _presetError = null;
    });
    final result = await ref.read(importPresetServiceProvider).list();
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _presetsLoading = false;
          _presets = value;
          if (_presetId != null &&
              !value.any((preset) => preset.id == _presetId)) {
            _presetId = null;
          }
        });
      case Failure(:final error):
        setState(() {
          _presetsLoading = false;
          _presetError = error;
        });
    }
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    setState(() {
      _picking = true;
      _error = null;
      _notice = null;
    });
    final PlatformFilePickResult picked;
    try {
      picked = await ref
          .read(platformFileAdapterProvider)
          .pickFile(
            mimeType: '*/*',
            acceptedExtensions: const ['.csv', '.tsv', '.txt'],
            maxBytes: importMaxFileBytes,
          );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = error;
      });
      return;
    }
    if (!mounted) {
      if (picked is PlatformFilePicked) await picked.file.dispose();
      return;
    }
    if (picked is PlatformFilePickCancelled) {
      setState(() {
        _picking = false;
        _notice = _picked == null ? '已取消选择文件，尚未读取任何账单。' : '已取消重新选择，保留当前文件。';
      });
      return;
    }
    final selection = (picked as PlatformFilePicked).file;
    final previous = _picked;
    setState(() {
      _picking = false;
      _picked = selection;
      _decoded = null;
      _selectedEncoding = null;
      _encodingNeedsChoice = false;
      _format = null;
      _customConfig = null;
      _presetId = null;
      _document = null;
      _mapping = ImportMapping();
      _suggestion = null;
      _preflight = null;
      _commitResult = null;
      _batchId = null;
      _staleFailure = false;
      _commitConfirmed = false;
      _definiteDuplicatesAcknowledged = false;
      _mappingSearch = '';
      _error = null;
      _notice = null;
    });
    if (previous != null) await previous.dispose();
    await _decodePickedFile();
  }

  Future<void> _decodePickedFile() async {
    final picked = _picked;
    if (picked == null || _busy) return;
    setState(() {
      _decoding = true;
      _error = null;
      _notice = null;
      _encodingNeedsChoice = false;
    });
    final result = await ref
        .read(importServiceProvider)
        .decodeFile(
          privateFilePath: picked.file.path,
          displayName: picked.displayName,
          encoding: _selectedEncoding,
        );
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        final detected = ref.read(importServiceProvider).detectFormat(value);
        setState(() {
          _decoding = false;
          _decoded = value;
          _selectedEncoding = value.encoding;
          _encodingNeedsChoice = false;
          _format = detected;
          _customConfig = null;
          _document = null;
          _suggestion = null;
          _preflight = null;
          _commitResult = null;
          _batchId = null;
          _staleFailure = false;
          _commitConfirmed = false;
          _error = null;
          _notice = detected == null
              ? '未识别内置格式。下一步请手动选择 WMM CSV v1、ezBookkeeping CSV/TSV，或配置通用自定义 CSV。'
              : null;
        });
      case Failure(:final error):
        final encodingProblem =
            error is ImportEncodingSelectionRequired ||
            (error is ImportEncodingFailure &&
                error.canRetryWithAnotherEncoding);
        setState(() {
          _decoding = false;
          _decoded = null;
          _document = null;
          _encodingNeedsChoice = encodingProblem;
          if (error is ImportEncodingSelectionRequired) {
            _selectedEncoding = null;
          }
          _error = error;
        });
    }
  }

  void _selectFormat(ImportSourceFormat? format) {
    if (format == null) return;
    setState(() {
      _format = format;
      _mapping = _mapping.copyWith(
        excludedRowKeys: const {},
        duplicateDecisions: const {},
        clearTimezoneOverride: true,
        timezoneConfirmed: false,
      );
      _presetId = null;
      _document = null;
      _suggestion = null;
      _preflight = null;
      _commitResult = null;
      _batchId = null;
      _staleFailure = false;
      _commitConfirmed = false;
      _definiteDuplicatesAcknowledged = false;
      _error = null;
      _notice = null;
      if (format != ImportSourceFormat.customCsv) {
        _customConfig = null;
      }
    });
  }

  Future<void> _configureCustomCsv() async {
    final config = await showCustomCsvConfigDialog(
      context,
      initial: _customConfig,
    );
    if (config == null || !mounted) return;
    setState(() {
      _customConfig = config;
      _format = ImportSourceFormat.customCsv;
      _mapping = _mapping.copyWith(
        excludedRowKeys: const {},
        duplicateDecisions: const {},
        clearTimezoneOverride: true,
        timezoneConfirmed: false,
      );
      _presetId = null;
      _document = null;
      _suggestion = null;
      _preflight = null;
      _commitResult = null;
      _batchId = null;
      _staleFailure = false;
      _commitConfirmed = false;
      _definiteDuplicatesAcknowledged = false;
      _error = null;
      _notice = '已应用声明式自定义 CSV 配置。';
    });
  }

  Future<void> _selectPreset(String? id) async {
    if (id == null || id.isEmpty) {
      setState(() {
        _presetId = null;
        _notice = null;
        _error = null;
      });
      return;
    }
    final preset = _presets.where((item) => item.id == id).firstOrNull;
    if (preset == null) return;
    try {
      final payload = ImportPresetPayload.fromJson(preset.config);
      final fixedCustomTimezone =
          payload.sourceFormat == ImportSourceFormat.customCsv &&
          payload.customConfig?.timezone?.trim().isNotEmpty == true;
      final loadedMapping = payload.mapping.copyWith(
        timezoneOverride: fixedCustomTimezone
            ? null
            : (payload.timezone ?? payload.mapping.timezoneOverride),
        clearTimezoneOverride: fixedCustomTimezone,
        timezoneConfirmed: false,
        dstPolicy: payload.dstPolicy,
      );
      if (!mounted) return;
      setState(() {
        _presetId = preset.id;
        _format = payload.sourceFormat;
        _customConfig = payload.customConfig;
        _mapping = loadedMapping;
        _document = null;
        _suggestion = null;
        _preflight = null;
        _commitResult = null;
        _batchId = null;
        _staleFailure = false;
        _commitConfirmed = false;
        _definiteDuplicatesAcknowledged = false;
        _mappingSearch = '';
        _error = null;
        _notice = '已加载预设“${preset.name}”。请确认格式与时区；失效的账户/分类/标签目标会在映射步骤标红。';
      });
    } on AppFailure catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = ValidationFailure(
            '预设配置无效，请重新编辑该预设后再试。',
            field: 'importPreset',
          ),
        );
      }
    }
  }

  Future<void> _parseAndEnterMapping() async {
    final decoded = _decoded;
    final format = _format;
    if (decoded == null || format == null || _busy) return;
    if (format == ImportSourceFormat.customCsv && _customConfig == null) {
      setState(
        () => _error = const ValidationFailure(
          '请先配置声明式自定义 CSV。',
          field: 'importConfig',
        ),
      );
      return;
    }
    setState(() {
      _parsing = true;
      _error = null;
      _notice = null;
    });
    final result = await ref
        .read(importServiceProvider)
        .parseDecoded(
          source: decoded,
          format: format,
          customConfig: format == ImportSourceFormat.customCsv
              ? _customConfig
              : null,
        );
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        var nextMapping = _mapping;
        if ((format == ImportSourceFormat.ezBookkeepingCsv ||
                format == ImportSourceFormat.ezBookkeepingTsv) &&
            (nextMapping.timezoneOverride == null ||
                nextMapping.timezoneOverride!.trim().isEmpty)) {
          nextMapping = nextMapping.copyWith(
            timezoneOverride: value.timezoneName,
          );
        }
        setState(() {
          _parsing = false;
          _document = value;
          _mapping = nextMapping;
          _suggestion = null;
          _preflight = null;
          _commitResult = null;
          _batchId = null;
          _staleFailure = false;
          _commitConfirmed = false;
          _definiteDuplicatesAcknowledged = false;
          _mappingSearch = '';
          _error = null;
          _notice = null;
          _step = _WizardStep.mapping;
        });
        await _refreshSuggestion();
      case Failure(:final error):
        setState(() {
          _parsing = false;
          _error = error;
        });
    }
  }

  Future<void> _refreshSuggestion({bool rerunPreflight = false}) async {
    final document = _document;
    if (document == null) return;
    setState(() {
      _suggesting = true;
      _error = null;
    });
    final result = await ref
        .read(importServiceProvider)
        .suggestMapping(document, baseMapping: _mapping);
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _suggesting = false;
          _mapping = value.mapping;
          _suggestion = value;
        });
        if (rerunPreflight) await _runPreflight(advance: false);
      case Failure(:final error):
        setState(() {
          _suggesting = false;
          _error = error;
        });
    }
  }

  Future<void> _changeMapping(
    ImportMapping next, {
    bool refreshSuggestion = true,
    bool rerunPreflight = false,
  }) async {
    setState(() {
      _mapping = next;
      _preflight = null;
      _batchId = null;
      _staleFailure = false;
      _commitConfirmed = false;
      _definiteDuplicatesAcknowledged = false;
      _error = null;
      _notice = null;
    });
    if (refreshSuggestion) {
      await _refreshSuggestion(rerunPreflight: rerunPreflight);
    } else if (rerunPreflight) {
      await _runPreflight(advance: false);
    }
  }

  Future<void> _runPreflight({required bool advance}) async {
    final document = _document;
    if (document == null || _busy) return;
    setState(() {
      _preflighting = true;
      _error = null;
      _notice = null;
      _batchId = null;
      _staleFailure = false;
      _commitConfirmed = false;
      _definiteDuplicatesAcknowledged = false;
      _mappingSearch = '';
    });
    final result = await ref
        .read(importServiceProvider)
        .preflight(document, _mapping);
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _preflighting = false;
          _preflight = value;
          _preflightPage = 0;
          _preflightFilter = _PreflightFilter.all;
          _error = null;
          if (advance) {
            _step = _WizardStep.preflight;
          } else if (_step == _WizardStep.decisions &&
              _decisionFilterCount(_decisionFilter) == 0) {
            _decisionFilter = _defaultDecisionFilter(value);
          }
        });
      case Failure(:final error):
        setState(() {
          _preflighting = false;
          _error = error;
        });
    }
  }

  Future<void> _confirmTimezone(String ledgerTimezone) async {
    final fixedCustomTimezone =
        _format == ImportSourceFormat.customCsv &&
        _customConfig?.timezone?.trim().isNotEmpty == true;
    if (fixedCustomTimezone) {
      final timezone = _customConfig!.timezone!.trim();
      final next = _mapping.copyWith(timezoneConfirmed: true);
      await _changeMapping(
        next,
        refreshSuggestion: false,
        rerunPreflight: _preflight != null,
      );
      if (mounted) {
        setState(() => _notice = '已显式确认自定义配置固定时区：$timezone。');
      }
      return;
    }
    final value = await showImportTimezoneDialog(
      context,
      initial: _effectiveTimezone(ledgerTimezone),
    );
    if (value == null || !mounted) return;
    final next = _mapping.copyWith(
      timezoneOverride: value,
      timezoneConfirmed: true,
    );
    await _changeMapping(
      next,
      refreshSuggestion: false,
      rerunPreflight: _preflight != null,
    );
    if (mounted) {
      setState(() => _notice = '已显式确认批次时区：$value。');
    }
  }

  Future<void> _clearTimezoneOverride() async {
    final next = _mapping.copyWith(
      clearTimezoneOverride: true,
      timezoneConfirmed: false,
    );
    await _changeMapping(
      next,
      refreshSuggestion: false,
      rerunPreflight: _preflight != null,
    );
    if (mounted) {
      setState(() => _notice = '已清除批次时区覆盖；缺少时区的行会要求重新确认。');
    }
  }

  Future<void> _changeDstPolicy(ImportDstPolicy? policy) async {
    if (policy == null) return;
    final next = _mapping.copyWith(dstPolicy: policy);
    await _changeMapping(
      next,
      refreshSuggestion: false,
      rerunPreflight: _preflight != null,
    );
  }

  Widget _buildMappingStep(
    BuildContext context, {
    required List<AccountWithBalance> accounts,
    required List<Category> categories,
    required List<Tag> tags,
  }) {
    final needs = _suggestion?.needs ?? const <ImportMappingNeed>[];
    final query = nameKey(_mappingSearch ?? '');
    final filtered = query.isEmpty
        ? needs
        : needs
              .where(
                (need) =>
                    nameKey(need.label).contains(query) ||
                    nameKey(need.detail ?? '').contains(query) ||
                    nameKey(need.sourceKey).contains(query),
              )
              .toList();
    final unresolved = needs
        .where((need) => need.detail != null || need.suggestionId == null)
        .length;
    final unresolvedAccounts = needs
        .where(
          (need) =>
              need.kind == 'account' &&
              (need.detail != null || need.suggestionId == null),
        )
        .toList();
    final ledgerTimezone =
        ref.watch(ledgerCalendarProvider).asData?.value.timezoneName ??
        'Etc/UTC';

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '映射账户、分类与标签',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  '名称匹配复用统一 trim/NFKC/casefold；隐藏和已删除对象不会作为新目标。'
                  '多币种只按精确币种匹配，绝不自动套用汇率。当前还有 $unresolved 项需要人工确认。',
                ),
                if (_notice != null) ...[
                  const SizedBox(height: 10),
                  _noticeBanner(context, _notice!),
                ],
                const SizedBox(height: 12),
                TextField(
                  key: const Key('wizard-mapping-search'),
                  onChanged: (value) => setState(() => _mappingSearch = value),
                  decoration: const InputDecoration(
                    labelText: '搜索待映射账户、分类或标签',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('wizard-mapping-refresh'),
                      onPressed: _busy ? null : _refreshSuggestion,
                      icon: const Icon(Icons.refresh),
                      label: const Text('刷新匹配'),
                    ),
                    if (unresolvedAccounts.isNotEmpty)
                      FilledButton.tonalIcon(
                        key: const Key('wizard-batch-new-accounts'),
                        onPressed: _busy
                            ? null
                            : () => _batchCreateNewAccounts(
                                unresolvedAccounts,
                                ledgerTimezone: ledgerTimezone,
                              ),
                        icon: const Icon(Icons.add_card),
                        label: Text('批量明确新建账户（${unresolvedAccounts.length}）'),
                      ),
                    OutlinedButton.icon(
                      key: const Key('wizard-save-preset'),
                      onPressed: _busy || _format == null ? null : _savePreset,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('保存为导入预设'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _batchResolutionCard(context, ledgerTimezone),
                if (_mapping.newAccounts.isNotEmpty ||
                    _mapping.newCategories.isNotEmpty ||
                    _mapping.newTags.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _newTargetsSummary(context),
                ],
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
        if (filtered.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('当前搜索没有需要处理的映射；可直接运行预检，或在预检中处理阻断项。')),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _mappingNeedCard(
                  context,
                  filtered[index],
                  accounts: accounts,
                  categories: categories,
                  tags: tags,
                  ledgerTimezone: ledgerTimezone,
                ),
                childCount: filtered.length,
              ),
            ),
          ),
      ],
    );
  }

  Widget _newTargetsSummary(BuildContext context) {
    final entries = <Widget>[];
    for (final entry in _mapping.newAccounts.entries) {
      entries.add(
        _newTargetRow(
          context,
          label:
              '新账户：${entry.value.name} · ${entry.value.currencyCode} · '
              '${_accountTypeText(entry.value.accountType)} · '
              '期初 ${formatMinorInt(entry.value.openingAmountMinor)}',
          onRemove: () => _removeNewAccount(entry.key),
          key: ValueKey('new-account-target-${entry.key}'),
        ),
      );
    }
    for (final entry in _mapping.newCategories.entries) {
      entries.add(
        _newTargetRow(
          context,
          label:
              '新分类（${_categoryKindText(entry.value.kind)}）：${entry.value.name}',
          onRemove: () => _removeNewCategory(entry.key),
          key: ValueKey('new-category-target-${entry.key}'),
        ),
      );
    }
    for (final entry in _mapping.newTags.entries) {
      entries.add(
        _newTargetRow(
          context,
          label: '新标签：${entry.value}',
          onRemove: () => _removeNewTag(entry.key),
          key: ValueKey('new-tag-target-${entry.key}'),
        ),
      );
    }
    return Card(
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '已明确批准新建（提交时创建；撤销批次不会删除）',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            ...entries,
          ],
        ),
      ),
    );
  }

  Widget _newTargetRow(
    BuildContext context, {
    required Key key,
    required String label,
    required VoidCallback onRemove,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label),
        TextButton(onPressed: _busy ? null : onRemove, child: const Text('移除')),
      ],
    ),
  );

  Widget _mappingNeedCard(
    BuildContext context,
    ImportMappingNeed need, {
    required List<AccountWithBalance> accounts,
    required List<Category> categories,
    required List<Tag> tags,
    required String ledgerTimezone,
  }) {
    final unresolved = need.detail != null || need.suggestionId == null;
    final scheme = Theme.of(context).colorScheme;
    final target = _mappingTargetLabel(need, accounts, categories, tags);
    final kindLabel = switch (need.kind) {
      'account' => '账户',
      'category' => '分类',
      'tag' => '标签',
      _ => need.kind,
    };
    return Card(
      key: Key('mapping-need-${need.kind}-${need.sourceKey}'),
      margin: const EdgeInsets.only(bottom: 12),
      color: unresolved ? scheme.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(label: Text(kindLabel)),
                Text(
                  need.label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: unresolved ? scheme.onErrorContainer : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              unresolved
                  ? '需要处理：${need.detail ?? '请选择已有目标或明确批准新建'}'
                  : '已匹配：$target',
              style: TextStyle(
                color: unresolved
                    ? scheme.onErrorContainer
                    : scheme.onSurfaceVariant,
                fontWeight: unresolved ? FontWeight.w600 : null,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (need.kind == 'account') ...[
                  OutlinedButton(
                    key: Key('map-account-existing-${need.sourceKey}'),
                    onPressed: _busy
                        ? null
                        : () =>
                              _chooseExistingAccount(need, accounts: accounts),
                    child: const Text('选择已有账户'),
                  ),
                  FilledButton.tonal(
                    key: Key('map-account-new-${need.sourceKey}'),
                    onPressed: _busy
                        ? null
                        : () => _createNewAccount(
                            need,
                            ledgerTimezone: ledgerTimezone,
                          ),
                    child: const Text('明确新建账户'),
                  ),
                  if (_hasMappingTarget(need))
                    TextButton(
                      key: Key('clear-account-mapping-${need.sourceKey}'),
                      onPressed: _busy ? null : () => _clearNeedMapping(need),
                      child: const Text('清除映射'),
                    ),
                ] else if (need.kind == 'category') ...[
                  OutlinedButton(
                    key: Key('map-category-existing-${need.sourceKey}'),
                    onPressed: _busy
                        ? null
                        : () => _chooseExistingCategory(
                            need,
                            categories: categories,
                          ),
                    child: const Text('选择已有分类'),
                  ),
                  FilledButton.tonal(
                    key: Key('map-category-new-${need.sourceKey}'),
                    onPressed: _busy
                        ? null
                        : () =>
                              _createNewCategory(need, categories: categories),
                    child: const Text('明确新建分类'),
                  ),
                  if (_hasMappingTarget(need))
                    TextButton(
                      key: Key('clear-category-mapping-${need.sourceKey}'),
                      onPressed: _busy ? null : () => _clearNeedMapping(need),
                      child: const Text('清除映射'),
                    ),
                ] else if (need.kind == 'tag') ...[
                  OutlinedButton(
                    key: Key('map-tag-existing-${need.sourceKey}'),
                    onPressed: _busy
                        ? null
                        : () => _chooseExistingTag(need, tags: tags),
                    child: const Text('选择已有标签'),
                  ),
                  FilledButton.tonal(
                    key: Key('map-tag-new-${need.sourceKey}'),
                    onPressed: _busy ? null : () => _createNewTag(need),
                    child: const Text('明确新建标签'),
                  ),
                  if (_hasMappingTarget(need))
                    TextButton(
                      key: Key('clear-tag-mapping-${need.sourceKey}'),
                      onPressed: _busy ? null : () => _clearNeedMapping(need),
                      child: const Text('清除映射'),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _mappingTargetLabel(
    ImportMappingNeed need,
    List<AccountWithBalance> accounts,
    List<Category> categories,
    List<Tag> tags,
  ) {
    final id = need.suggestionId;
    if (id == null) return '';
    return switch (need.kind) {
      'account' => _accountLabel(accounts, id),
      'category' => _categoryLabel(categories, id),
      'tag' =>
        tags
                .where((tag) => tag.id == id)
                .map((tag) => tag.details.name)
                .firstOrNull ??
            '已失效目标（$id）',
      _ => id,
    };
  }

  bool _hasMappingTarget(ImportMappingNeed need) {
    final mapped = switch (need.kind) {
      'account' => _mapping.accountMappings.containsKey(need.sourceKey),
      'category' => _mapping.categoryMappings.containsKey(need.sourceKey),
      'tag' => _mapping.tagMappings.containsKey(need.sourceKey),
      _ => false,
    };
    final newTarget = switch (need.kind) {
      'account' => _mapping.newAccounts.containsKey(need.sourceKey),
      'category' => _mapping.newCategories.containsKey(need.sourceKey),
      'tag' => _mapping.newTags.containsKey(need.sourceKey),
      _ => false,
    };
    return mapped || newTarget;
  }

  String? _accountCurrencyForKey(String key) {
    for (final draft in _document?.rows ?? const <ImportRowDraft>[]) {
      if (draft.accountName != null &&
          draft.currencyCode != null &&
          ImportScenarioKey.account(draft.accountName!, draft.currencyCode!) ==
              key) {
        return draft.currencyCode;
      }
      if (draft.counterAccountName != null &&
          draft.counterCurrencyCode != null &&
          ImportScenarioKey.account(
                draft.counterAccountName!,
                draft.counterCurrencyCode!,
              ) ==
              key) {
        return draft.counterCurrencyCode;
      }
    }
    final parts = key.split('|');
    return parts.length >= 2 ? parts.last : null;
  }

  String _accountSourceName(String key) {
    for (final draft in _document?.rows ?? const <ImportRowDraft>[]) {
      if (draft.accountName != null &&
          draft.currencyCode != null &&
          ImportScenarioKey.account(draft.accountName!, draft.currencyCode!) ==
              key) {
        return draft.accountName!;
      }
      if (draft.counterAccountName != null &&
          draft.counterCurrencyCode != null &&
          ImportScenarioKey.account(
                draft.counterAccountName!,
                draft.counterCurrencyCode!,
              ) ==
              key) {
        return draft.counterAccountName!;
      }
    }
    return key;
  }

  ({String parent, String child, ImportRowKind kind})? _categorySource(
    String key,
  ) {
    for (final draft in _document?.rows ?? const <ImportRowDraft>[]) {
      final parent = draft.categoryParentName;
      final child = draft.categoryChildName;
      if (parent != null &&
          child != null &&
          ImportScenarioKey.category(draft.kind, parent, child) == key) {
        return (parent: parent, child: child, kind: draft.kind);
      }
    }
    final parts = key.split('|');
    if (parts.length == 3) {
      final kind = ImportRowKind.values
          .where((item) => item.name == parts[0])
          .firstOrNull;
      if (kind != null) {
        return (parent: parts[1], child: parts[2], kind: kind);
      }
    }
    return null;
  }

  Future<void> _chooseExistingAccount(
    ImportMappingNeed need, {
    required List<AccountWithBalance> accounts,
  }) async {
    final currency = _accountCurrencyForKey(need.sourceKey);
    final eligible =
        accounts
            .map((row) => row.account)
            .where(
              (account) =>
                  !account.metadata.isDeleted &&
                  account.kind == 'leaf' &&
                  account.parentId == null &&
                  !account.details.isHidden &&
                  account.details.currencyCode == currency,
            )
            .toList()
          ..sort((left, right) => left.nameKey.compareTo(right.nameKey));
    if (eligible.isEmpty) {
      setState(() => _notice = '没有币种为 ${currency ?? '未知'} 的可用账户；请使用“明确新建账户”。');
      return;
    }
    final picked = await _showPicker<String>(
      context,
      title: '选择已有账户',
      hint: '搜索账户名称或币种',
      options: [
        for (final account in eligible)
          (
            value: account.id,
            title: account.details.name,
            subtitle:
                '${account.details.currencyCode} · ${_accountTypeTextForAccountType(account.details.accountType)}',
          ),
      ],
    );
    if (picked == null || !mounted) return;
    final accountMappings = {
      ..._mapping.accountMappings,
      need.sourceKey: picked,
    };
    final newAccounts = {..._mapping.newAccounts}..remove(need.sourceKey);
    await _changeMapping(
      _mapping.copyWith(
        accountMappings: accountMappings,
        newAccounts: newAccounts,
      ),
    );
  }

  Future<void> _createNewAccount(
    ImportMappingNeed need, {
    required String ledgerTimezone,
  }) async {
    final currency = _accountCurrencyForKey(need.sourceKey) ?? '';
    final spec = await showNewImportAccountDialog(
      context,
      key: need.sourceKey,
      sourceName: _accountSourceName(need.sourceKey),
      currencyCode: currency,
      timezone: _effectiveTimezone(ledgerTimezone),
    );
    if (spec == null || !mounted) return;
    final accountMappings = {..._mapping.accountMappings}
      ..remove(need.sourceKey);
    final newAccounts = {..._mapping.newAccounts, need.sourceKey: spec};
    await _changeMapping(
      _mapping.copyWith(
        accountMappings: accountMappings,
        newAccounts: newAccounts,
      ),
    );
  }

  Future<void> _batchCreateNewAccounts(
    List<ImportMappingNeed> needs, {
    required String ledgerTimezone,
  }) async {
    final confirmed = await confirmAction(
      context,
      '批量明确新建账户',
      '将逐个为 ${needs.length} 个来源账户填写账户类型、币种、真实期初日期与余额。'
          '所有来源交易必须严格晚于期初时刻；取消任意一个会停止后续账户确认，已确认项保留在映射中。',
      confirm: '逐个配置',
    );
    if (!confirmed || !mounted) return;
    var mapping = _mapping;
    for (final need in needs) {
      if (!mounted) return;
      final currency = _accountCurrencyForKey(need.sourceKey) ?? '';
      final spec = await showNewImportAccountDialog(
        context,
        key: need.sourceKey,
        sourceName: _accountSourceName(need.sourceKey),
        currencyCode: currency,
        timezone: _effectiveTimezone(ledgerTimezone),
      );
      if (spec == null || !mounted) break;
      final accountMappings = {...mapping.accountMappings}
        ..remove(need.sourceKey);
      mapping = mapping.copyWith(
        accountMappings: accountMappings,
        newAccounts: {...mapping.newAccounts, need.sourceKey: spec},
      );
    }
    await _changeMapping(mapping);
  }

  Future<void> _chooseExistingCategory(
    ImportMappingNeed need, {
    required List<Category> categories,
  }) async {
    final source = _categorySource(need.sourceKey);
    final kind = source == null ? null : _categoryKindFor(source.kind);
    final byId = {for (final category in categories) category.id: category};
    final eligible = categories.where((category) {
      if (category.metadata.isDeleted ||
          category.details.isHidden ||
          category.details.level != 2 ||
          category.details.kind != kind) {
        return false;
      }
      final parent = byId[category.details.parentId];
      return parent != null &&
          !parent.metadata.isDeleted &&
          !parent.details.isHidden &&
          parent.details.level == 1 &&
          parent.details.kind == kind;
    }).toList();
    eligible.sort((left, right) {
      final leftParent = byId[left.details.parentId]!;
      final rightParent = byId[right.details.parentId]!;
      final parentCompare = leftParent.nameKey.compareTo(rightParent.nameKey);
      return parentCompare != 0
          ? parentCompare
          : left.nameKey.compareTo(right.nameKey);
    });
    if (eligible.isEmpty) {
      setState(() => _notice = '没有同类型且未隐藏的二级分类；请使用“明确新建分类”。');
      return;
    }
    final picked = await _showPicker<String>(
      context,
      title: '选择已有二级分类',
      hint: '搜索分类名称',
      options: [
        for (final category in eligible)
          (
            value: category.id,
            title:
                '${byId[category.details.parentId]!.details.name} / ${category.details.name}',
            subtitle: _categoryKindText(category.details.kind),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    final categoryMappings = {
      ..._mapping.categoryMappings,
      need.sourceKey: picked,
    };
    final newCategories = {..._mapping.newCategories}..remove(need.sourceKey);
    await _changeMapping(
      _mapping.copyWith(
        categoryMappings: categoryMappings,
        newCategories: newCategories,
      ),
    );
  }

  Future<void> _createNewCategory(
    ImportMappingNeed need, {
    required List<Category> categories,
  }) async {
    final source = _categorySource(need.sourceKey);
    final kind = _categoryKindFor(source?.kind ?? ImportRowKind.expense);
    final roots =
        categories
            .where(
              (category) =>
                  !category.metadata.isDeleted &&
                  !category.details.isHidden &&
                  category.details.level == 1 &&
                  category.details.kind == kind,
            )
            .toList()
          ..sort((left, right) => left.nameKey.compareTo(right.nameKey));
    final picked = await showNewImportCategoryDialog(
      context,
      key: need.sourceKey,
      kind: kind,
      initialName: source?.child ?? need.label,
      roots: roots,
    );
    if (picked == null || !mounted) return;
    final categoryMappings = {..._mapping.categoryMappings}
      ..remove(need.sourceKey);
    final newCategories = {
      ..._mapping.newCategories,
      need.sourceKey: picked.child,
    };
    if (picked.parent != null) {
      categoryMappings.remove(picked.parent!.key);
      newCategories[picked.parent!.key] = picked.parent!;
    }
    await _changeMapping(
      _mapping.copyWith(
        categoryMappings: categoryMappings,
        newCategories: newCategories,
      ),
    );
  }

  Future<void> _chooseExistingTag(
    ImportMappingNeed need, {
    required List<Tag> tags,
  }) async {
    final eligible =
        tags
            .where((tag) => !tag.metadata.isDeleted && !tag.details.isHidden)
            .toList()
          ..sort((left, right) => left.nameKey.compareTo(right.nameKey));
    if (eligible.isEmpty) {
      setState(() => _notice = '没有可用的未隐藏标签；请使用“明确新建标签”。');
      return;
    }
    final picked = await _showPicker<String>(
      context,
      title: '选择已有标签',
      hint: '搜索标签名称',
      options: [
        for (final tag in eligible)
          (value: tag.id, title: tag.details.name, subtitle: '未隐藏标签'),
      ],
    );
    if (picked == null || !mounted) return;
    final tagMappings = {..._mapping.tagMappings, need.sourceKey: picked};
    final newTags = {..._mapping.newTags}..remove(need.sourceKey);
    await _changeMapping(
      _mapping.copyWith(tagMappings: tagMappings, newTags: newTags),
    );
  }

  Future<void> _createNewTag(ImportMappingNeed need) async {
    final name = await showNewImportTagDialog(context, initialName: need.label);
    if (name == null || !mounted) return;
    final tagMappings = {..._mapping.tagMappings}..remove(need.sourceKey);
    final newTags = {..._mapping.newTags, need.sourceKey: name};
    await _changeMapping(
      _mapping.copyWith(tagMappings: tagMappings, newTags: newTags),
    );
  }

  Future<void> _clearNeedMapping(ImportMappingNeed need) async {
    switch (need.kind) {
      case 'account':
        await _changeMapping(
          _mapping.copyWith(
            accountMappings: {..._mapping.accountMappings}
              ..remove(need.sourceKey),
            newAccounts: {..._mapping.newAccounts}..remove(need.sourceKey),
          ),
        );
      case 'category':
        await _changeMapping(
          _mapping.copyWith(
            categoryMappings: {..._mapping.categoryMappings}
              ..remove(need.sourceKey),
            newCategories: {..._mapping.newCategories}..remove(need.sourceKey),
          ),
        );
      case 'tag':
        await _changeMapping(
          _mapping.copyWith(
            tagMappings: {..._mapping.tagMappings}..remove(need.sourceKey),
            newTags: {..._mapping.newTags}..remove(need.sourceKey),
          ),
        );
    }
  }

  Future<void> _removeNewAccount(String key) async {
    await _changeMapping(
      _mapping.copyWith(newAccounts: {..._mapping.newAccounts}..remove(key)),
    );
  }

  Future<void> _removeNewCategory(String key) async {
    final next = {..._mapping.newCategories}..remove(key);
    next.removeWhere((_, spec) => spec.newParentKey == key);
    await _changeMapping(_mapping.copyWith(newCategories: next));
  }

  Future<void> _removeNewTag(String key) async {
    await _changeMapping(
      _mapping.copyWith(newTags: {..._mapping.newTags}..remove(key)),
    );
  }

  Future<void> _savePreset() async {
    final format = _format;
    if (format == null || _busy) return;
    final name = await showSaveImportPresetDialog(context);
    if (name == null || !mounted) return;
    final payload = ImportPresetPayload(
      sourceFormat: format,
      customConfig: format == ImportSourceFormat.customCsv
          ? _customConfig
          : null,
      mapping: _mapping,
      timezone: _mapping.timezoneOverride,
      dstPolicy: _mapping.dstPolicy,
    );
    final result = await ref
        .read(importPresetServiceProvider)
        .create(name: name, sourceFormat: format, config: payload.toJson());
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _presetId = value.id;
          _presets = [..._presets, value]
            ..sort((left, right) => left.nameKey.compareTo(right.nameKey));
          _notice = '已保存导入预设“${value.name}”。';
          _error = null;
        });
      case Failure(:final error):
        setState(() => _error = error);
    }
  }

  Future<T?> _showPicker<T>(
    BuildContext context, {
    required String title,
    required String hint,
    required List<_PickerOption<T>> options,
  }) => showDialog<T>(
    context: context,
    builder: (context) =>
        _SearchPickerDialog<T>(title: title, hint: hint, options: options),
  );

  Widget _buildPreflightStep(
    BuildContext context, {
    required String ledgerTimezone,
  }) {
    final report = _preflight;
    if (report == null) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('还没有预检结果。请从映射步骤运行预检。'),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _busy ? null : () => _runPreflight(advance: false),
              child: const Text('运行预检'),
            ),
          ),
        ],
      );
    }
    final filtered = _filteredPreflightRows();
    final totalPages = math.max(
      1,
      (filtered.length + _preflightPageSize - 1) ~/ _preflightPageSize,
    );
    final currentPage = _preflightPage.clamp(0, totalPages - 1);
    final start = currentPage * _preflightPageSize;
    final end = math.min(start + _preflightPageSize, filtered.length);
    final pageRows = start >= filtered.length
        ? const <ImportPreflightRow>[]
        : filtered.sublist(start, end);
    final timezone = _effectiveTimezone(ledgerTimezone);
    final accounts =
        ref.watch(accountsProvider).asData?.value ??
        const <AccountWithBalance>[];
    final categories =
        ref.watch(categoriesProvider).asData?.value ?? const <Category>[];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('预检摘要与分页卡片', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('预检只计算计划和风险，不写入账本。卡片只渲染当前页；已确定重复与仅相似待决定严格区分。'),
        const SizedBox(height: 12),
        _preflightSummaryCard(context, report),
        if (report.globalIssues.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '批次级阻断',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                  for (final issue in report.globalIssues)
                    Text(
                      '• ${issue.message}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        _batchResolutionCard(context, ledgerTimezone),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final filter in _PreflightFilter.values)
              ChoiceChip(
                key: Key('preflight-filter-${filter.name}'),
                selected: _preflightFilter == filter,
                label: Text(
                  '${filter.label}（${_preflightFilterCount(report, filter)}）',
                ),
                onSelected: (_) => setState(() {
                  _preflightFilter = filter;
                  _preflightPage = 0;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (pageRows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('当前筛选条件下没有记录。')),
          )
        else
          for (final row in pageRows)
            _preflightCard(
              context,
              row,
              timezone: timezone,
              accounts: accounts,
              categories: categories,
            ),
        if (filtered.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                key: const Key('preflight-prev-page'),
                onPressed: currentPage == 0
                    ? null
                    : () => setState(() => _preflightPage = currentPage - 1),
                icon: const Icon(Icons.chevron_left),
                label: const Text('上一页'),
              ),
              Text(
                '第 ${currentPage + 1} / $totalPages 页 · '
                '${start + 1}-$end / ${filtered.length}',
                key: const Key('preflight-page-label'),
              ),
              OutlinedButton.icon(
                key: const Key('preflight-next-page'),
                onPressed: currentPage >= totalPages - 1
                    ? null
                    : () => setState(() => _preflightPage = currentPage + 1),
                icon: const Icon(Icons.chevron_right),
                label: const Text('下一页'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _preflightSummaryCard(
    BuildContext context,
    ImportPreflightReport report,
  ) {
    final summary = report.summary;
    final entries = <(String, int)>[
      ('来源行', summary.sourceRows),
      ('待新建', summary.readyCreate),
      ('将关联', summary.readyLink),
      ('确定重复', summary.definiteDuplicates),
      ('仅相似待决定', summary.needsDecision),
      ('已阻断', summary.blocked),
      ('已排除', summary.excluded),
    ];
    return Card(
      key: const Key('preflight-summary'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              report.sourceFileName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '${_formatWireLabel(report.sourceFormat)} · ${report.encoding.label} · '
              '${report.sourceTimezone}',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, count) in entries)
                  Chip(label: Text('$label $count')),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              report.canCommit
                  ? '当前预检无阻断项，可进入重复与特殊项复核后提交。'
                  : '当前仍有阻断项或待裁决相似交易；请先处理，或在预检中排除相应行后重新预检。',
              style: TextStyle(
                color: report.canCommit
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preflightCard(
    BuildContext context,
    ImportPreflightRow row, {
    required String timezone,
    required List<AccountWithBalance> accounts,
    required List<Category> categories,
  }) {
    final draft = _draftFor(row.rowKey);
    final autoExcluded = draft?.automaticallyExcluded == true;
    final canToggle =
        row.action != ImportRowAction.definiteDuplicate && !autoExcluded;
    final excluded = _mapping.excludedRowKeys.contains(row.rowKey);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: Key('preflight-row-${row.rowKey}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        key: PageStorageKey('preflight-expansion-${row.rowKey}'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: Text('第 ${row.recordIndex} 条 · ${_actionLabel(row.action)}'),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(row.sourceSummary),
        ),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Chip(label: Text(_actionLabel(row.action))),
              Chip(label: Text('原始行 ${row.startLine}')),
              if (row.amountMinor != null && row.currencyCode != null)
                Chip(
                  label: Text(
                    '${formatMinorInt(row.amountMinor!)} ${row.currencyCode}',
                  ),
                ),
              if (row.occurredAt != null)
                Chip(
                  label: Text(formatLocalDateTime(row.occurredAt!, timezone)),
                ),
              if (row.linkExpectedRevision != null)
                Chip(label: Text('目标 revision ${row.linkExpectedRevision}')),
            ],
          ),
          if (row.reason != null) ...[
            const SizedBox(height: 8),
            Text(row.reason!),
          ],
          for (final issue in row.issues) ...[
            const SizedBox(height: 6),
            Text(
              '• ${issue.message}',
              style: TextStyle(
                color: scheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (row.candidates.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('仅相似候选（不会自动跳过或合并）：'),
            for (final candidate in row.candidates)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '• ${formatLocalDateTime(candidate.occurredAt, timezone)} · '
                  '${formatMinorInt(candidate.amountMinor)} ${candidate.currencyCode} · '
                  'revision ${candidate.revision}'
                  '${candidate.note.isEmpty ? '' : ' · ${candidate.note}'}',
                ),
              ),
          ],
          const SizedBox(height: 8),
          Text(
            '账户：${row.accountId == null ? (row.action == ImportRowAction.readyCreate ? '将在提交时按映射新建' : '尚未映射到已有账户或新建账户') : _accountLabel(accounts, row.accountId!)}',
          ),
          if (row.counterAccountId != null)
            Text('对方账户：${_accountLabel(accounts, row.counterAccountId!)}'),
          if (row.categoryId != null)
            Text('分类：${_categoryLabel(categories, row.categoryId!)}'),
          if (row.counterAmountMinor != null && row.counterCurrencyCode != null)
            Text(
              '对方金额：${formatMinorInt(row.counterAmountMinor!)} ${row.counterCurrencyCode}',
            ),
          if (row.sourceIdentityHash != null)
            Text(
              '来源身份散列：${row.sourceIdentityHash}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (row.contentFingerprintHash != null)
            Text(
              '语义指纹（仅弱提示）：${row.contentFingerprintHash}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canToggle)
                OutlinedButton.icon(
                  key: Key('preflight-toggle-exclude-${row.rowKey}'),
                  onPressed: _busy ? null : () => _toggleExcluded(row.rowKey),
                  icon: Icon(
                    excluded ? Icons.undo : Icons.remove_circle_outline,
                  ),
                  label: Text(excluded ? '取消排除' : '排除该行'),
                ),
              if (row.action == ImportRowAction.needsDecision)
                FilledButton.tonal(
                  key: Key('preflight-go-decisions-${row.rowKey}'),
                  onPressed: _busy ? null : _enterDecisions,
                  child: const Text('前往重复裁决'),
                ),
              if (row.accountId == null ||
                  row.action == ImportRowAction.blocked)
                TextButton(
                  key: Key('preflight-go-mapping-${row.rowKey}'),
                  onPressed: _busy
                      ? null
                      : () => _goToStep(_WizardStep.mapping),
                  child: const Text('返回映射调整'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDecisionsStep(
    BuildContext context, {
    required String ledgerTimezone,
  }) {
    final report = _preflight;
    if (report == null) {
      return const Center(child: Text('尚未生成预检结果，请返回预检。'));
    }
    final filtered = _filteredDecisionRows();
    final definiteCount = report.summary.definiteDuplicates;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '重复与特殊项裁决',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                const Text(
                  '“已确定重复”来自强来源身份或同文件记录身份，可批量跳过；“仅相似待决定”只是语义指纹候选，绝不自动跳过或合并，必须逐项明确选择“关联为重复”“仍然导入”或排除。',
                ),
                if (_notice != null) ...[
                  const SizedBox(height: 10),
                  _noticeBanner(context, _notice!),
                ],
                if (definiteCount > 0) ...[
                  const SizedBox(height: 12),
                  Card(
                    key: const Key('definite-duplicates-card'),
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '已确定重复 $definiteCount 条',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '这些行与已有来源链接精确匹配；提交时自动跳过且不创建交易。批量跳过不会影响仅相似候选。',
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.tonalIcon(
                              key: const Key('wizard-skip-definite-duplicates'),
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                      _definiteDuplicatesAcknowledged = true;
                                      _notice =
                                          '已确认批量跳过 $definiteCount 条已确定重复；提交时不会写入重复交易。';
                                    }),
                              icon: Icon(
                                _definiteDuplicatesAcknowledged
                                    ? Icons.check_circle
                                    : Icons.skip_next,
                              ),
                              label: Text(
                                _definiteDuplicatesAcknowledged
                                    ? '已确认批量跳过'
                                    : '批量跳过已确定重复（$definiteCount）',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                _batchResolutionCard(context, ledgerTimezone),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final filter in _DecisionFilter.values)
                      ChoiceChip(
                        key: Key('decision-filter-${filter.name}'),
                        selected: _decisionFilter == filter,
                        label: Text(
                          '${filter.label}（${_decisionFilterCount(filter)}）',
                        ),
                        onSelected: (_) =>
                            setState(() => _decisionFilter = filter),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
        if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  report.canCommit
                      ? '当前分类没有待处理项，可进入确认提交。'
                      : '当前分类没有待处理项，请切换上方筛选并处理全部阻断项。',
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _decisionCard(
                  context,
                  filtered[index],
                  timezone: _effectiveTimezone(ledgerTimezone),
                ),
                childCount: filtered.length,
              ),
            ),
          ),
      ],
    );
  }

  Widget _decisionCard(
    BuildContext context,
    ImportPreflightRow row, {
    required String timezone,
  }) {
    final draft = _draftFor(row.rowKey);
    final autoExcluded = draft?.automaticallyExcluded == true;
    final excluded = _mapping.excludedRowKeys.contains(row.rowKey);
    final scheme = Theme.of(context).colorScheme;
    final canToggle =
        row.action != ImportRowAction.definiteDuplicate && !autoExcluded;
    return Card(
      key: Key('decision-row-${row.rowKey}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(label: Text(_actionLabel(row.action))),
                Text(
                  '第 ${row.recordIndex} 条',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(row.sourceSummary),
            if (row.reason != null) ...[
              const SizedBox(height: 4),
              Text(row.reason!),
            ],
            for (final issue in row.issues) ...[
              const SizedBox(height: 5),
              Text('• ${issue.message}', style: TextStyle(color: scheme.error)),
            ],
            if (row.action == ImportRowAction.needsDecision) ...[
              const SizedBox(height: 10),
              const Text('仅相似候选交易（需逐项明确裁决）：'),
              for (final candidate in row.candidates) ...[
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${formatLocalDateTime(candidate.occurredAt, timezone)} · '
                          '${formatMinorInt(candidate.amountMinor)} ${candidate.currencyCode} · '
                          'revision ${candidate.revision}',
                        ),
                        if (candidate.note.isNotEmpty)
                          Text('备注：${candidate.note}'),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            key: Key(
                              'decision-link-${row.rowKey}-${candidate.transactionId}',
                            ),
                            onPressed: _busy
                                ? null
                                : () => _setDuplicateDecision(
                                    row.rowKey,
                                    ImportDuplicateDecision.linkExisting(
                                      existingTransactionId:
                                          candidate.transactionId,
                                      expectedRevision: candidate.revision,
                                    ),
                                  ),
                            child: const Text('关联为重复（只加来源链接）'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    key: Key('decision-still-import-${row.rowKey}'),
                    onPressed: _busy
                        ? null
                        : () => _setDuplicateDecision(
                            row.rowKey,
                            const ImportDuplicateDecision.stillImport(),
                          ),
                    child: const Text('仍然导入（新建交易）'),
                  ),
                  if (canToggle)
                    OutlinedButton(
                      key: Key('decision-exclude-${row.rowKey}'),
                      onPressed: _busy
                          ? null
                          : () => _toggleExcluded(row.rowKey),
                      child: const Text('排除该行'),
                    ),
                ],
              ),
            ] else if (canToggle) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_mapping.duplicateDecisions.containsKey(row.rowKey))
                    TextButton(
                      key: Key('decision-clear-${row.rowKey}'),
                      onPressed: _busy
                          ? null
                          : () => _clearDuplicateDecision(row.rowKey),
                      child: const Text('清除重复裁决并重新判断'),
                    ),
                  OutlinedButton.icon(
                    key: Key('decision-toggle-exclude-${row.rowKey}'),
                    onPressed: _busy ? null : () => _toggleExcluded(row.rowKey),
                    icon: Icon(
                      excluded ? Icons.undo : Icons.remove_circle_outline,
                    ),
                    label: Text(excluded ? '取消排除' : '显式排除该行'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _goToStep(_WizardStep.mapping),
                    child: const Text('返回映射调整'),
                  ),
                ],
              ),
            ] else if (row.action == ImportRowAction.excluded) ...[
              const SizedBox(height: 6),
              const Text('该行仅展示，不导入。'),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _setDuplicateDecision(
    String rowKey,
    ImportDuplicateDecision decision,
  ) async {
    final excluded = {..._mapping.excludedRowKeys}..remove(rowKey);
    final decisions = {..._mapping.duplicateDecisions, rowKey: decision};
    await _changeMapping(
      _mapping.copyWith(
        excludedRowKeys: excluded,
        duplicateDecisions: decisions,
      ),
      refreshSuggestion: false,
      rerunPreflight: true,
    );
  }

  Future<void> _clearDuplicateDecision(String rowKey) async {
    final decisions = {..._mapping.duplicateDecisions}..remove(rowKey);
    await _changeMapping(
      _mapping.copyWith(duplicateDecisions: decisions),
      refreshSuggestion: false,
      rerunPreflight: true,
    );
  }

  Future<void> _toggleExcluded(String rowKey) async {
    final excluded = {..._mapping.excludedRowKeys};
    final decisions = {..._mapping.duplicateDecisions};
    if (excluded.contains(rowKey)) {
      excluded.remove(rowKey);
    } else {
      excluded.add(rowKey);
      decisions.remove(rowKey);
    }
    await _changeMapping(
      _mapping.copyWith(
        excludedRowKeys: excluded,
        duplicateDecisions: decisions,
      ),
      refreshSuggestion: false,
      rerunPreflight: true,
    );
  }

  Future<void> _submit() async {
    final document = _document;
    final report = _preflight;
    if (document == null ||
        report == null ||
        !_commitConfirmed ||
        _busy ||
        !report.canCommit) {
      return;
    }
    final batchId = _batchId ??= ref.read(idGeneratorProvider).generate().value;
    setState(() {
      _committing = true;
      _error = null;
      _notice = null;
      _staleFailure = false;
    });
    final result = await ref
        .read(importServiceProvider)
        .commit(
          ImportCommitCommand(
            document: document,
            mapping: _mapping,
            expectedPlanToken: report.planToken,
            batchId: batchId,
          ),
        );
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        final picked = _picked;
        _picked = null;
        setState(() {
          _committing = false;
          _commitResult = value;
          _error = null;
          _notice = null;
          _staleFailure = false;
          _step = _WizardStep.result;
        });
        if (picked != null) unawaited(picked.dispose());
      case Failure(:final error):
        final stale = error is ImportPreviewStale;
        setState(() {
          _committing = false;
          _error = error;
          _staleFailure = stale;
          _notice = stale
              ? null
              : '整批事务已回滚，未写入任何部分数据。可使用同一批次 UUID 安全重试，或返回预检重新核对。';
        });
    }
  }

  void _enterDecisions() {
    final report = _preflight;
    setState(() {
      _step = _WizardStep.decisions;
      _error = null;
      _notice = null;
      if (report != null) _decisionFilter = _defaultDecisionFilter(report);
    });
  }

  void _goToStep(_WizardStep step) {
    if (_busy) return;
    setState(() {
      _step = step;
      _error = null;
      _notice = null;
    });
  }

  void _goBack() {
    if (_busy) return;
    switch (_step) {
      case _WizardStep.fileEncoding:
      case _WizardStep.result:
        _leaveWizard();
      case _WizardStep.formatPreset:
        _goToStep(_WizardStep.fileEncoding);
      case _WizardStep.mapping:
        _goToStep(_WizardStep.formatPreset);
      case _WizardStep.preflight:
        _goToStep(_WizardStep.mapping);
      case _WizardStep.decisions:
        _goToStep(_WizardStep.preflight);
      case _WizardStep.confirm:
        _goToStep(_WizardStep.decisions);
    }
  }

  void _leaveWizard() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/settings/data');
    }
  }

  String _effectiveTimezone(String ledgerTimezone) {
    if (_format == ImportSourceFormat.customCsv &&
        _customConfig?.timezone?.trim().isNotEmpty == true) {
      return _customConfig!.timezone!.trim();
    }
    final override = _mapping.timezoneOverride?.trim();
    if (override != null && override.isNotEmpty) return override;
    return _document?.timezoneName ?? ledgerTimezone;
  }

  ImportRowDraft? _draftFor(String rowKey) {
    for (final draft in _document?.rows ?? const <ImportRowDraft>[]) {
      if (draft.rowKey == rowKey) return draft;
    }
    return null;
  }

  List<ImportPreflightRow> _filteredPreflightRows() {
    final rows = _preflight?.rows ?? const <ImportPreflightRow>[];
    return switch (_preflightFilter) {
      _PreflightFilter.all => rows,
      _PreflightFilter.ready =>
        rows
            .where(
              (row) =>
                  row.action == ImportRowAction.readyCreate ||
                  row.action == ImportRowAction.readyLink,
            )
            .toList(),
      _PreflightFilter.definite =>
        rows
            .where((row) => row.action == ImportRowAction.definiteDuplicate)
            .toList(),
      _PreflightFilter.similar =>
        rows
            .where((row) => row.action == ImportRowAction.needsDecision)
            .toList(),
      _PreflightFilter.blocked =>
        rows.where((row) => row.action == ImportRowAction.blocked).toList(),
      _PreflightFilter.excluded =>
        rows.where((row) => row.action == ImportRowAction.excluded).toList(),
    };
  }

  int _preflightFilterCount(
    ImportPreflightReport report,
    _PreflightFilter filter,
  ) => switch (filter) {
    _PreflightFilter.all => report.summary.sourceRows,
    _PreflightFilter.ready => report.summary.emitted,
    _PreflightFilter.definite => report.summary.definiteDuplicates,
    _PreflightFilter.similar => report.summary.needsDecision,
    _PreflightFilter.blocked => report.summary.blocked,
    _PreflightFilter.excluded => report.summary.excluded,
  };

  List<ImportPreflightRow> _filteredDecisionRows() {
    final rows = _preflight?.rows ?? const <ImportPreflightRow>[];
    return switch (_decisionFilter) {
      _DecisionFilter.similar =>
        rows
            .where((row) => row.action == ImportRowAction.needsDecision)
            .toList(),
      _DecisionFilter.blocked =>
        rows.where((row) => row.action == ImportRowAction.blocked).toList(),
      _DecisionFilter.duplicates =>
        rows
            .where((row) => row.action == ImportRowAction.definiteDuplicate)
            .toList(),
      _DecisionFilter.excluded =>
        rows.where((row) => row.action == ImportRowAction.excluded).toList(),
      _DecisionFilter.ready =>
        rows
            .where(
              (row) =>
                  row.action == ImportRowAction.readyCreate ||
                  row.action == ImportRowAction.readyLink,
            )
            .toList(),
    };
  }

  int _decisionFilterCount(_DecisionFilter filter) {
    final rows = _preflight?.rows ?? const <ImportPreflightRow>[];
    return switch (filter) {
      _DecisionFilter.similar =>
        rows.where((row) => row.action == ImportRowAction.needsDecision).length,
      _DecisionFilter.blocked =>
        rows.where((row) => row.action == ImportRowAction.blocked).length,
      _DecisionFilter.duplicates =>
        rows
            .where((row) => row.action == ImportRowAction.definiteDuplicate)
            .length,
      _DecisionFilter.excluded =>
        rows.where((row) => row.action == ImportRowAction.excluded).length,
      _DecisionFilter.ready =>
        rows
            .where(
              (row) =>
                  row.action == ImportRowAction.readyCreate ||
                  row.action == ImportRowAction.readyLink,
            )
            .length,
    };
  }

  _DecisionFilter _defaultDecisionFilter(ImportPreflightReport report) {
    if (report.summary.needsDecision > 0) return _DecisionFilter.similar;
    if (report.summary.blocked > 0) return _DecisionFilter.blocked;
    if (report.summary.definiteDuplicates > 0) {
      return _DecisionFilter.duplicates;
    }
    if (report.summary.excluded > 0) return _DecisionFilter.excluded;
    return _DecisionFilter.ready;
  }
}

class _LabeledDropdown<T> extends StatelessWidget {
  const _LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.buttonKey,
    this.hint,
  });

  final String label;
  final T? value;
  final List<({T value, String label})> items;
  final ValueChanged<T?>? onChanged;
  final Key? buttonKey;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final hasValue = items.any((item) => item.value == value);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          key: buttonKey,
          value: hasValue ? value : null,
          hint: hint == null
              ? null
              : Text(hint!, overflow: TextOverflow.ellipsis),
          isExpanded: true,
          isDense: true,
          items: [
            for (final item in items)
              DropdownMenuItem<T>(
                value: item.value,
                child: Text(
                  item.label,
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

class _SearchPickerDialog<T> extends StatefulWidget {
  const _SearchPickerDialog({
    required this.title,
    required this.hint,
    required this.options,
  });

  final String title;
  final String hint;
  final List<_PickerOption<T>> options;

  @override
  State<_SearchPickerDialog<T>> createState() => _SearchPickerDialogState<T>();
}

class _SearchPickerDialogState<T> extends State<_SearchPickerDialog<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final folded = nameKey(_query);
    final filtered = folded.isEmpty
        ? widget.options
        : widget.options
              .where(
                (option) =>
                    nameKey(option.title).contains(folded) ||
                    nameKey(option.subtitle).contains(folded),
              )
              .toList();
    final height = math.min(MediaQuery.sizeOf(context).height * 0.68, 560.0);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 520,
        height: height,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    key: const Key('picker-close'),
                    onPressed: () => Navigator.pop(context),
                    tooltip: '关闭',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('picker-search'),
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  labelText: widget.hint,
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('没有匹配的可用目标。'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final option = filtered[index];
                          return ListTile(
                            key: ValueKey('picker-option-${option.value}'),
                            title: Text(option.title),
                            subtitle: option.subtitle.isEmpty
                                ? null
                                : Text(option.subtitle),
                            onTap: () => Navigator.pop(context, option.value),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _actionLabel(ImportRowAction action) => switch (action) {
  ImportRowAction.readyCreate => '可新建交易',
  ImportRowAction.readyLink => '将关联已有交易',
  ImportRowAction.definiteDuplicate => '已确定重复（将跳过）',
  ImportRowAction.needsDecision => '仅相似待决定',
  ImportRowAction.blocked => '已阻断',
  ImportRowAction.excluded => '已排除',
};

String _accountLabel(List<AccountWithBalance> accounts, String id) {
  final account = accounts
      .where((row) => row.account.id == id)
      .map((row) => row.account)
      .firstOrNull;
  return account == null
      ? '已失效或不可用账户（$id）'
      : '${account.details.name} · ${account.details.currencyCode}';
}

String _categoryLabel(List<Category> categories, String id) {
  final category = categories.where((item) => item.id == id).firstOrNull;
  if (category == null) return '已失效或不可用分类（$id）';
  final parent = categories
      .where((item) => item.id == category.details.parentId)
      .firstOrNull;
  return parent == null
      ? category.details.name
      : '${parent.details.name} / ${category.details.name}';
}

String _formatWireLabel(String wireName) =>
    ImportSourceFormat.tryDecode(wireName)?.label ?? wireName;

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MiB（$bytes 字节）';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KiB（$bytes 字节）';
  }
  return '$bytes 字节';
}

String _customConfigSummary(ImportCustomCsvConfig config) {
  final delimiter = switch (config.delimiter) {
    ',' => '逗号',
    ';' => '分号',
    '\t' => 'Tab',
    '|' => '竖线',
    ' ' => '空格',
    _ => config.delimiter,
  };
  final dateFormat =
      config.dateTimeFormat?.wireName ??
      '${config.dateFormat?.wireName ?? '?'} + ${config.timeFormat?.wireName ?? 'HH:mm:ss'}';
  final timezoneColumn = config.timezoneColumn ?? config.columns.timezone;
  final timezone =
      config.timezone ??
      (timezoneColumn == null ? '无（必须显式确认批次时区）' : '列 $timezoneColumn');
  return '分隔符：$delimiter · 表头第 ${config.headerRow} 行 · 日期格式：$dateFormat · '
      '小数分隔符：${config.decimalSeparator} · 时区：$timezone · 标签分隔符：${config.tagSeparator}';
}

String _accountTypeText(ImportAccountType type) => switch (type) {
  ImportAccountType.cash => '现金',
  ImportAccountType.bank => '银行账户',
  ImportAccountType.creditCard => '信用卡',
  ImportAccountType.investment => '投资账户',
  ImportAccountType.receivable => '应收账户',
  ImportAccountType.payable => '应付账户',
  ImportAccountType.other => '其他',
};

String _accountTypeTextForAccountType(AccountType type) => switch (type) {
  AccountType.cash => '现金',
  AccountType.bank => '银行账户',
  AccountType.creditCard => '信用卡',
  AccountType.investment => '投资账户',
  AccountType.receivable => '应收账户',
  AccountType.payable => '应付账户',
  AccountType.other => '其他',
};

String _categoryKindText(CategoryKind kind) => switch (kind) {
  CategoryKind.income => '收入',
  CategoryKind.expense => '支出',
  CategoryKind.transfer => '转账',
};

CategoryKind _categoryKindFor(ImportRowKind kind) => switch (kind) {
  ImportRowKind.income => CategoryKind.income,
  ImportRowKind.transfer => CategoryKind.transfer,
  _ => CategoryKind.expense,
};
