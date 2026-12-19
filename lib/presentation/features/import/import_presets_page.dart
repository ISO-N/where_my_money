import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../domain/entities/import_config.dart';
import '../../../domain/entities/import_models.dart';
import '../../shared/feedback.dart';

class ImportPresetsPage extends ConsumerStatefulWidget {
  const ImportPresetsPage({super.key});

  @override
  ConsumerState<ImportPresetsPage> createState() => _ImportPresetsPageState();
}

class _ImportPresetsPageState extends ConsumerState<ImportPresetsPage> {
  List<ImportPreset> _presets = const [];
  Object? _error;
  bool _loading = true;
  String? _notice;

  @override
  void initState() {
    super.initState();
    Future.microtask(_reload);
  }

  Future<void> _reload() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final result = await ref.read(importPresetServiceProvider).list();
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _loading = false;
          _presets = value;
        });
      case Failure(:final error):
        setState(() {
          _loading = false;
          _error = error;
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('导入预设')),
    body: RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            '导入预设只保存声明式列映射、格式、时区和映射配置，不执行脚本或公式。引用的账户、分类或标签被删除、隐藏后，预设不会被阻塞删除，重新加载时会在映射步骤标红提示重选。',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('create-import-preset'),
            onPressed: _loading ? null : () => _edit(null),
            icon: const Icon(Icons.add),
            label: const Text('新建导入预设'),
          ),
          if (_notice != null) ...[
            const SizedBox(height: 10),
            Text(_notice!, key: const Key('preset-notice')),
          ],
          if (_loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorNotice(_error!),
          ],
          if (!_loading && _error == null && _presets.isEmpty) ...[
            const SizedBox(height: 24),
            const Center(child: Text('还没有导入预设。可在向导映射步骤保存，或在此新建。')),
          ],
          for (final preset in _presets)
            Card(
              key: Key('import-preset-${preset.id}'),
              margin: const EdgeInsets.only(top: 12),
              child: ExpansionTile(
                title: Text(preset.name),
                subtitle: Text(
                  '${_formatLabel(preset.sourceFormat)} · 配置 v${preset.configVersion}',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectableText(
                    _prettyJson(preset.configJson),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: Key('edit-preset-${preset.id}'),
                        onPressed: () => _edit(preset),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('编辑'),
                      ),
                      OutlinedButton.icon(
                        key: Key('delete-preset-${preset.id}'),
                        onPressed: () => _delete(preset),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('软删除'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Future<void> _edit(ImportPreset? existing) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _PresetEditorDialog(existing: existing),
    );
    if (saved != true || !mounted) return;
    setState(() => _notice = existing == null ? '已创建导入预设。' : '已更新导入预设。');
    await _reload();
  }

  Future<void> _delete(ImportPreset preset) async {
    final confirmed = await confirmAction(
      context,
      '删除导入预设',
      '将软删除预设“${preset.name}”。已完成的导入批次和交易不受影响，对应主数据也不会被删除。',
      confirm: '确认删除',
    );
    if (!confirmed || !mounted) return;
    final result = await ref
        .read(importPresetServiceProvider)
        .delete(id: preset.id, expectedRevision: preset.metadata.revision);
    if (!mounted) return;
    switch (result) {
      case Success():
        setState(() => _notice = '已删除导入预设“${preset.name}”。');
        await _reload();
      case Failure(:final error):
        setState(() => _error = error);
    }
  }
}

class _PresetEditorDialog extends ConsumerStatefulWidget {
  const _PresetEditorDialog({this.existing});

  final ImportPreset? existing;

  @override
  ConsumerState<_PresetEditorDialog> createState() =>
      _PresetEditorDialogState();
}

class _PresetEditorDialogState extends ConsumerState<_PresetEditorDialog> {
  late final TextEditingController _name;
  late final TextEditingController _config;
  late final TextEditingController _version;
  late ImportSourceFormat _format;
  Object? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?.name ?? '');
    _version = TextEditingController(
      text: (existing?.configVersion ?? 1).toString(),
    );
    final decodedFormat = existing == null
        ? null
        : ImportSourceFormat.tryDecode(existing.sourceFormat);
    _format = decodedFormat ?? ImportSourceFormat.customCsv;
    _config = TextEditingController(
      text: existing == null
          ? _prettyJson(jsonEncode(_templateFor(_format)))
          : _prettyJson(existing.configJson),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _config.dispose();
    _version.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? '新建导入预设' : '编辑导入预设'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('preset-name-field'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: '预设名称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ImportSourceFormat>(
              key: const Key('preset-format-field'),
              initialValue: _format,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '来源格式',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final format in ImportSourceFormat.values)
                  DropdownMenuItem(
                    value: format,
                    child: Text(
                      format.displayLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        _format = value;
                        if (widget.existing == null) {
                          _config.text = _prettyJson(
                            jsonEncode(_templateFor(value)),
                          );
                        }
                      });
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('preset-version-field'),
              controller: _version,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '配置版本',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('preset-config-field'),
              controller: _config,
              minLines: 8,
              maxLines: 14,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: const InputDecoration(
                labelText: '声明式配置 JSON（不允许脚本或表达式）',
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
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('save-import-preset'),
        onPressed: _saving ? null : _save,
        child: Text(_saving ? '正在保存…' : '保存预设'),
      ),
    ],
  );

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final version = int.tryParse(_version.text.trim());
      if (version == null || version < 1) {
        throw const ValidationFailure(
          '配置版本必须是 >= 1 的整数。',
          field: 'configVersion',
        );
      }
      Object? decoded;
      try {
        decoded = jsonDecode(_config.text);
      } on FormatException {
        throw const ValidationFailure(
          '配置 JSON 格式无效，请检查双引号、逗号和括号是否完整。',
          field: 'config',
        );
      }
      if (decoded is! Map) {
        throw const ValidationFailure('配置 JSON 必须是对象。', field: 'config');
      }
      final config = Map<String, Object?>.from(decoded);
      final payload = ImportPresetPayload.fromJson(config);
      if (payload.sourceFormat != _format) {
        throw const ValidationFailure(
          'JSON 中的 sourceFormat 与上方选择的来源格式不一致，请同步修改后再保存。',
          field: 'importPreset',
        );
      }
      final service = ref.read(importPresetServiceProvider);
      final existing = widget.existing;
      final result = existing == null
          ? await service.create(
              name: _name.text,
              sourceFormat: _format,
              configVersion: version,
              config: config,
            )
          : await service.update(
              id: existing.id,
              expectedRevision: existing.metadata.revision,
              name: _name.text,
              sourceFormat: _format,
              configVersion: version,
              config: config,
            );
      if (!mounted) return;
      switch (result) {
        case Success():
          Navigator.pop(context, true);
        case Failure(:final error):
          setState(() {
            _saving = false;
            _error = error;
          });
      }
    } on AppFailure catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error;
        });
      }
    }
  }
}

String _prettyJson(String value) {
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(value));
  } on FormatException {
    return value;
  }
}

String _formatLabel(String wireName) =>
    ImportSourceFormat.tryDecode(wireName)?.displayLabel ?? wireName;

Map<String, Object?> _templateFor(ImportSourceFormat format) =>
    switch (format) {
      ImportSourceFormat.customCsv => ImportPresetPayload(
        sourceFormat: format,
        customConfig: ImportCustomCsvConfig(
          columns: const ImportCustomColumns(
            date: '日期',
            type: '类型',
            account: '账户',
            currency: '币种',
            amount: '金额',
            category: '一级分类',
            subCategory: '二级分类',
          ),
          dateTimeFormat: ImportDateTimePattern.ymdHms,
          timezone: 'Asia/Shanghai',
        ),
        mapping: ImportMapping(),
        timezone: 'Asia/Shanghai',
        dstPolicy: ImportDstPolicy.ask,
      ).toJson(),
      _ => ImportPresetPayload(
        sourceFormat: format,
        customConfig: null,
        mapping: ImportMapping(),
        timezone: null,
        dstPolicy: ImportDstPolicy.ask,
      ).toJson(),
    };
