import 'package:material_ui/material_ui.dart';

import '../plans_deps.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../core/layout.dart';
import '../../../core/selectors.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_picker_page.dart';
import '../../tags/views/tag_picker_page.dart';
import '../view_models/template_form_controller.dart';

/// Creates or edits one ordinary template.
///
/// This form uses its own controller and save action: it never occupies a
/// transaction draft slot, never adds images and never writes a transaction.
class TemplateFormPage extends StatefulWidget {
  const TemplateFormPage({super.key, required this.deps, this.templateId});

  final PlansDeps deps;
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
      accountRepository: widget.deps.accounts,
      categories: widget.deps.categories,
      tags: widget.deps.tags,
      templates: widget.deps.templates,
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
    final category = await showCategoryPicker(
      context,
      categories: widget.deps.categories,
      icons: widget.deps.icons,
      mediaFiles: widget.deps.mediaFiles,
      picker: widget.deps.picker,
      kind: _controller.kind,
      selectedId: _controller.category?.id,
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
    final selected = await showTagPicker(
      context,
      tags: widget.deps.tags,
      selectedIds: _controller.tagIds,
      originalHiddenIds: hiddenOwned,
      maxSelection: 10,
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

  /// Asks before leaving a template form that still has unsaved input.
  Future<bool> _confirmLeave() async {
    final discard = await confirmDestructive(
      context,
      title: '放弃未保存的模板',
      message: '表单还有未保存的内容，离开后将丢失。模板不会保存，也不影响流水。',
      confirmLabel: '放弃',
    );
    if (!discard || !mounted) {
      return false;
    }
    setState(() => _allowPop = true);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: _controller.isEditing ? '编辑模板' : '新建模板',
      submitKey: const Key('templateSave'),
      submitLabel: '保存模板',
      onSubmit: _controller.isSubmitting || _controller.isLoading
          ? null
          : _save,
      submitting: _controller.isSubmitting,
      formError: _controller.formError,
      canLeave:
          _allowPop || (!_controller.isDirty && !_controller.isSubmitting),
      onLeaveBlocked: _confirmLeave,
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    return AsyncSection<bool>(
      part: _controller.part,
      isEmpty: false,
      onRetry: _controller.load,
      fallbackMessage: '无法读取模板',
      child: Builder(builder: _buildLoadedBody),
    );
  }

  Widget _buildLoadedBody(BuildContext context) {
    final existing = _controller.existing;
    // The transaction content stays on the left; the references a template
    // records on top of it sit on the right once the window is wide enough.
    final content = <Widget>[
      TextField(
        key: const Key('templateName'),
        controller: _controller.nameController,
        enabled: !_controller.isSubmitting,
        decoration: InputDecoration(
          labelText: '模板名称',
          errorText: _controller.fieldErrors['name'],
        ),
      ),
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
        // Three two-character labels fit a 320dp window once the redundant
        // selected tick is gone, so no horizontal scrolling is needed.
        showSelectedIcon: false,
        selected: <TransactionKind>{_controller.kind},
        onSelectionChanged: _controller.isSubmitting
            ? null
            : (Set<TransactionKind> selection) =>
                  _controller.setKind(selection.first),
      ),
      AccountSelectorField(
        fieldKey: const Key('templateSource'),
        label: _controller.isTransfer ? '转出账户' : '账户',
        accounts: _controller.accounts,
        value: _controller.sourceId,
        error: _controller.fieldErrors['sourceAccountId'],
        onChanged: _controller.isSubmitting ? null : _controller.setSource,
        enabled: !_controller.isSubmitting,
      ),
      if (_controller.requiresDestination)
        AccountSelectorField(
          fieldKey: const Key('templateDestination'),
          label: '转入账户',
          accounts: _controller.accounts,
          value: _controller.destinationId,
          error: _controller.fieldErrors['destinationAccountId'],
          excludeId: _controller.sourceId,
          onChanged: _controller.isSubmitting
              ? null
              : _controller.setDestination,
          enabled: !_controller.isSubmitting,
        ),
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
      if (_controller.requiresDestination && _controller.isCrossCurrency)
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
    ];
    final references = <Widget>[
      CategoryField(
        fieldKey: const Key('templateCategory'),
        category: _controller.category,
        placeholder: '选择分类',
        enabled: !_controller.isSubmitting,
        error: _controller.fieldErrors['categoryId'],
        onTap: _pickCategory,
      ),
      TagField(
        fieldKey: const Key('templateTags'),
        tags: _controller.selectedTags,
        enabled: !_controller.isSubmitting,
        error: _controller.fieldErrors['tagIds'],
        helper: '可选，最多 10 个',
        onTap: _pickTags,
      ),
      TextField(
        key: const Key('templateNote'),
        controller: _controller.noteController,
        enabled: !_controller.isSubmitting,
        minLines: 1,
        maxLines: 3,
        decoration: const InputDecoration(labelText: '备注'),
      ),
    ];
    final twoColumn = Breakpoints.of(context) != ResponsiveClass.compact;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        if (existing != null && existing.hasUnavailableReference)
          _HiddenReferenceCard(view: existing),
        if (twoColumn)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: _column(content)),
              const SizedBox(width: 20),
              Expanded(child: _column(references)),
            ],
          )
        else
          _column(<Widget>[...content, ...references]),
      ],
    );
  }

  /// Stacks [children] with the standard gap, so one and two column bodies
  /// share the same rhythm.
  Widget _column(List<Widget> children) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var index = 0; index < children.length; index++) ...<Widget>[
          if (index > 0) const SizedBox(height: 16),
          children[index],
        ],
      ],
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
