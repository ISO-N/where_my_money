import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_picker_page.dart';
import '../../tags/views/tag_picker_page.dart';
import '../view_models/template_form_controller.dart';

/// Creates or edits one ordinary template.
///
/// This form uses its own controller and save action: it never occupies a
/// transaction draft slot, never adds images and never writes a transaction.
class TemplateFormPage extends StatefulWidget {
  const TemplateFormPage({super.key, required this.store, this.templateId});

  final LedgerStore store;
  final int? templateId;

  @override
  State<TemplateFormPage> createState() => _TemplateFormPageState();
}

class _TemplateFormPageState extends State<TemplateFormPage> {
  late final TemplateFormController _controller;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _controller = TemplateFormController(
      store: widget.store,
      templateId: widget.templateId,
    );
    _controller.addListener(_onChanged);
    // Typing changes the dirty state and must rebuild the PopScope decision.
    _controller.nameController.addListener(_onChanged);
    _controller.amountController.addListener(_onChanged);
    _controller.destinationAmountController.addListener(_onChanged);
    _controller.noteController.addListener(_onChanged);
    _controller.load();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.nameController.removeListener(_onChanged);
    _controller.amountController.removeListener(_onChanged);
    _controller.destinationAmountController.removeListener(_onChanged);
    _controller.noteController.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final category = await Navigator.of(context).push<Category>(
      MaterialPageRoute<Category>(
        builder: (BuildContext context) => CategoryPickerPage(
          store: widget.store,
          kind: _controller.kind,
          selectedId: _controller.category?.id,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    if (category != null) {
      _controller.setCategory(category);
    }
  }

  Future<void> _pickTags() async {
    final hiddenOwned = <int>{
      for (final tag in _controller.selectedTags)
        if (tag.hidden) tag.id,
    };
    final selected = await Navigator.of(context).push<Set<int>>(
      MaterialPageRoute<Set<int>>(
        builder: (BuildContext context) => TagPickerPage(
          store: widget.store,
          selectedIds: _controller.tagIds,
          originalHiddenIds: hiddenOwned,
          maxSelection: 10,
        ),
      ),
    );
    if (!mounted || selected == null) {
      return;
    }
    _controller.setTags(selected);
  }

  Future<void> _save() async {
    final saved = await _controller.save();
    if (!mounted) {
      return;
    }
    if (!saved) {
      if (_controller.formError != null) {
        showMessage(context, _controller.formError!);
      }
      return;
    }
    setState(() => _allowPop = true);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop:
          _allowPop || (!_controller.isDirty && !_controller.isSubmitting),
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) {
          return;
        }
        final discard = await confirmDestructive(
          context,
          title: '放弃未保存的模板',
          message: '表单还有未保存的内容，离开后将丢失。模板不会保存，也不影响流水。',
          confirmLabel: '放弃',
        );
        if (!discard || !context.mounted) {
          return;
        }
        setState(() => _allowPop = true);
        Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_controller.isEditing ? '编辑模板' : '新建模板'),
          actions: <Widget>[
            TextButton(
              key: const Key('templateSave'),
              onPressed: _controller.isSubmitting || _controller.isLoading
                  ? null
                  : _save,
              child: const Text('保存模板'),
            ),
          ],
        ),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_controller.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_controller.loadError != null) {
      return ErrorView(
        message: _controller.loadError!,
        onRetry: _controller.load,
      );
    }
    final existing = _controller.existing;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        if (existing != null && existing.hasUnavailableReference)
          _HiddenReferenceCard(view: existing),
        TextField(
          key: const Key('templateName'),
          controller: _controller.nameController,
          enabled: !_controller.isSubmitting,
          decoration: InputDecoration(
            labelText: '模板名称',
            errorText: _controller.fieldErrors['name'],
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton<TransactionKind>(
          segments: const <ButtonSegment<TransactionKind>>[
            ButtonSegment<TransactionKind>(
              value: TransactionKind.expense,
              label: Text('支出'),
            ),
            ButtonSegment<TransactionKind>(
              value: TransactionKind.income,
              label: Text('收入'),
            ),
            ButtonSegment<TransactionKind>(
              value: TransactionKind.transfer,
              label: Text('转账'),
            ),
          ],
          selected: <TransactionKind>{_controller.kind},
          onSelectionChanged: _controller.isSubmitting
              ? null
              : (Set<TransactionKind> selection) =>
                    _controller.setKind(selection.first),
        ),
        const SizedBox(height: 16),
        _accountDropdown(
          fieldKey: const Key('templateSource'),
          label: _controller.isTransfer ? '转出账户' : '账户',
          value: _controller.sourceId,
          error: _controller.fieldErrors['sourceAccountId'],
          onChanged: _controller.isSubmitting ? null : _controller.setSource,
        ),
        if (_controller.requiresDestination) ...<Widget>[
          const SizedBox(height: 16),
          _accountDropdown(
            fieldKey: const Key('templateDestination'),
            label: '转入账户',
            value: _controller.destinationId,
            error: _controller.fieldErrors['destinationAccountId'],
            excludeId: _controller.sourceId,
            onChanged: _controller.isSubmitting
                ? null
                : _controller.setDestination,
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          key: const Key('templateAmount'),
          controller: _controller.amountController,
          enabled: !_controller.isSubmitting,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: _controller.isTransfer ? '转出金额' : '金额',
            suffixText: _controller.source?.currency.code,
            errorText: _controller.fieldErrors['amount'],
          ),
        ),
        if (_controller.requiresDestination &&
            _controller.isCrossCurrency) ...<Widget>[
          const SizedBox(height: 16),
          TextField(
            key: const Key('templateDestinationAmount'),
            controller: _controller.destinationAmountController,
            enabled: !_controller.isSubmitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '实收金额',
              suffixText: _controller.destination?.currency.code,
              errorText: _controller.fieldErrors['destinationAmount'],
            ),
          ),
        ],
        const SizedBox(height: 16),
        InkWell(
          key: const Key('templateCategory'),
          onTap: _controller.isSubmitting ? null : _pickCategory,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '分类',
              suffixIcon: const Icon(Icons.chevron_right),
              errorText: _controller.fieldErrors['categoryId'],
            ),
            child: Text(
              _controller.category?.name ?? '选择分类',
              style: _controller.category == null
                  ? TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 16),
        InkWell(
          key: const Key('templateTags'),
          onTap: _controller.isSubmitting ? null : _pickTags,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '标签',
              suffixIcon: const Icon(Icons.chevron_right),
              errorText: _controller.fieldErrors['tagIds'],
              helperText: '可选，最多 10 个',
            ),
            child: Text(
              _controller.selectedTags.isEmpty
                  ? '选择标签'
                  : _controller.selectedTags
                        .map((tag) => tag.name)
                        .join('、'),
              style: _controller.selectedTags.isEmpty
                  ? TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('templateNote'),
          controller: _controller.noteController,
          enabled: !_controller.isSubmitting,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: '备注'),
        ),
        const SizedBox(height: 24),
        if (_controller.formError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _controller.formError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        FilledButton(
          key: const Key('templateSubmit'),
          onPressed: _controller.isSubmitting ? null : _save,
          child: _controller.isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存模板'),
        ),
      ],
    );
  }

  Widget _accountDropdown({
    required String label,
    required int? value,
    required ValueChanged<int?>? onChanged,
    String? error,
    int? excludeId,
    Key? fieldKey,
  }) {
    final accounts = _controller.accounts
        .where((account) => account.id != excludeId)
        .toList();
    final hasValue = accounts.any((account) => account.id == value);
    return DropdownButtonFormField<int>(
      key: fieldKey,
      initialValue: hasValue ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, errorText: error),
      items: <DropdownMenuItem<int>>[
        for (final account in accounts)
          DropdownMenuItem<int>(
            value: account.id,
            child: Text(
              '${account.groupName == null ? '' : '${account.groupName} / '}'
              '${account.name} (${account.currency.code})'
              '${account.effectivelyHidden ? ' · 已隐藏' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

/// Explains which saved references are hidden and may still be kept.
class _HiddenReferenceCard extends StatelessWidget {
  const _HiddenReferenceCard({required this.view});

  final TransactionTemplateView view;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labels = <String>[
      if (view.sourceAccountHidden) '来源账户',
      if (view.destinationAccountHidden) '转入账户',
      if (view.categoryHidden) '分类',
      for (final tag in view.tags)
        if (tag.hidden) '标签「${tag.name}」',
    ];
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          '${labels.join('、')}已隐藏。可以保留原引用后保存，'
          '但不能把这些隐藏项增加到其他模板；换成新引用前需要先恢复对象。',
          style: TextStyle(color: scheme.onErrorContainer),
        ),
      ),
    );
  }
}
