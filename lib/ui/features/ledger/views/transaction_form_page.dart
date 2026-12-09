import 'package:material_ui/material_ui.dart';

import '../ledger_deps.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/batch_transaction.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/services/adjustment_rules.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../../domain/models/transaction_draft.dart';
import '../../../core/layout.dart';
import '../../../core/media_widgets.dart';
import '../../../core/pickers.dart';
import '../../../core/selectors.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_picker_page.dart';
import '../../plans/views/template_picker_page.dart';
import '../view_models/template_application_controller.dart';
import '../../tags/views/tag_picker_page.dart';
import 'attachment_manager_page.dart';
import '../view_models/transaction_form_controller.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
import '../../../core/date_fields.dart';

/// Create or edit one transaction of any kind.
///
/// With [collectItemKey] set the page works in collect mode: it validates the
/// fields, returns an immutable [BatchPendingItem] to the batch list and never
/// writes a transaction.
class TransactionFormPage extends StatefulWidget {
  const TransactionFormPage({
    super.key,
    required this.deps,
    this.transactionId,
    this.initialKind,
    this.initialAccountId,
    this.initialOccurredAt,
    this.pendingItem,
    this.collectItemKey,
    this.collectJoinSequence,
    this.templateApplicationId,
  });

  final LedgerDeps deps;
  final int? transactionId;
  final TransactionKind? initialKind;
  final int? initialAccountId;

  /// Optional date, time and zone prefill for a brand new transaction.
  ///
  /// Used by the reconciliation page so an adjustment targets the balance at
  /// the minute the user is checking. It never overrides an edited record or a
  /// pending batch snapshot.
  final LedgerTime? initialOccurredAt;

  /// Pending snapshot to edit when opened from the batch list.
  final BatchPendingItem? pendingItem;

  /// Stable key of the pending item in collect mode.
  final String? collectItemKey;

  /// Join sequence reserved for this pending item in collect mode.
  final int? collectJoinSequence;

  /// Visible template to apply when opened from its detail page.
  ///
  /// The application reads the copy first, resolves the stored new draft before
  /// prefilling and never writes a transaction by itself.
  final int? templateApplicationId;

  bool get collectOnly => collectItemKey != null;

  @override
  State<TransactionFormPage> createState() => _TransactionFormPageState();
}

class _TransactionFormPageState extends State<TransactionFormPage> {
  late final TransactionFormController _controller;
  bool _allowPop = false;

  /// Incremented on every blocked save so the body shakes once.
  int _shakeTrigger = 0;
  final GlobalKey _sourceFieldKey = GlobalKey();
  final GlobalKey _amountFieldKey = GlobalKey();
  final GlobalKey _categoryFieldKey = GlobalKey();
  final GlobalKey _tagFieldKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _controller = TransactionFormController(
      transactions: widget.deps.transactions,
      accountRepository: widget.deps.accounts,
      categories: widget.deps.categories,
      tags: widget.deps.tags,
      drafts: widget.deps.drafts,
      timeService: widget.deps.timeService,
      mediaFiles: widget.deps.mediaFiles,
      currencies: widget.deps.currencies,
      settings: widget.deps.settings,
      picker: widget.deps.picker,
      media: widget.deps.media,
      exchangeRates: widget.deps.exchangeRates,
      transactionId: widget.transactionId,
      initialKind: widget.initialKind,
      initialAccountId: widget.initialAccountId,
      initialOccurredAt: widget.initialOccurredAt,
      pendingItem: widget.pendingItem,
      collectOnly: widget.collectOnly,
    );
    _controller.amountController.addListener(_onAmountChanged);
    _controller.destinationAmountController.addListener(_onAmountChanged);
    _controller.targetController.addListener(_onTargetChanged);
    _controller.noteController.addListener(_onAmountChanged);
    _loadForm();
  }

  Future<void> _loadForm() async {
    await _controller.load();
    if (!mounted || widget.collectOnly) {
      return;
    }
    final templateId = widget.templateApplicationId;
    if (templateId != null) {
      await _applyTemplateById(templateId, fromTemplateEntry: true);
      return;
    }
    final draft = _controller.recoverableDraft;
    if (draft == null) {
      await _adoptRecoveredImages();
      return;
    }
    final restore = await _askResumeDraft(draft);
    if (!mounted) {
      return;
    }
    if (restore) {
      final report = await _controller.restoreDraft(draft);
      if (!mounted) {
        return;
      }
      if (report.hasProblems) {
        showMessage(context, report.problems.first);
      }
    } else {
      await _controller.discardDraft();
    }
    await _adoptRecoveredImages();
  }

  /// Adopts picker results recovered after an interrupted session.
  Future<void> _adoptRecoveredImages() async {
    final accepted = await _controller.recoverLostImages();
    if (accepted > 0 && mounted) {
      showMessage(context, '已恢复上次选择的 $accepted 张图片');
    }
  }

  /// Opens the template picker of an already open new entry form.
  Future<void> _pickTemplate() async {
    final templateId = await showTemplatePicker(
      context,
      templates: widget.deps.templates,
    );
    if (!mounted || templateId == null) {
      return;
    }
    await _applyTemplateById(templateId, fromTemplateEntry: false);
  }

  /// Reads one template copy and settles the stored new draft first.
  ///
  /// Nothing is overwritten before the user answered: the draft choice, then
  /// (for an already filled form) the field replacement confirmation.
  Future<void> _applyTemplateById(
    int templateId, {
    required bool fromTemplateEntry,
  }) async {
    final application = TemplateApplicationController(
      templates: widget.deps.templates,
      templateApplication: widget.deps.templateApplication,
      drafts: widget.deps.drafts,
      timeService: widget.deps.timeService,
    );
    final TemplateApplicationStart start;
    try {
      start = await application.start(templateId);
    } on LedgerFailure catch (failure) {
      if (mounted) {
        showMessage(context, failure.message);
        if (fromTemplateEntry) {
          Navigator.of(context).pop();
        }
      }
      return;
    }
    if (!mounted) {
      return;
    }

    TemplateApplicationResult? result;
    if (start.requiresDraftChoice) {
      final choice = await _askDraftChoice(start.draft!);
      if (!mounted) {
        return;
      }
      if (choice == null || choice == TemplateDraftChoice.cancel) {
        // Closing the dialog or cancelling keeps every stored value; a form
        // opened for this template has nothing to keep alive.
        if (fromTemplateEntry) {
          Navigator.of(context).pop();
        }
        return;
      }
      result = await application.choose(start, choice);
      if (!mounted) {
        return;
      }
      if (result.isFailed) {
        showMessage(context, result.error!);
        return;
      }
      if (result.isResumeDraft) {
        final report = await _controller.restoreDraft(result.draft!);
        if (!mounted) {
          return;
        }
        if (report.hasProblems) {
          showMessage(context, report.problems.first);
        }
        await _adoptRecoveredImages();
        return;
      }
    } else {
      result = application.readyWithoutDraft(start);
    }

    final seed = result.seed;
    final occurredAt = result.occurredAt;
    if (seed == null || occurredAt == null) {
      return;
    }
    // Selecting another template over current input must be confirmed; images
    // already chosen stay with the form.
    if (!fromTemplateEntry && _controller.isDirty) {
      final replace = await confirmDestructive(
        context,
        title: '替换当前输入',
        message:
            '将用「${seed.templateName}」替换已填写的交易字段和发生时间，'
            '已选图片会保留。',
        confirmLabel: '替换',
      );
      if (!replace || !mounted) {
        return;
      }
    }
    await _controller.applyTemplateSeed(seed, occurredAt: occurredAt);
    if (!mounted) {
      return;
    }
    if (seed.hasIssues) {
      showMessage(context, '模板中的部分引用已隐藏，保存流水前请修正');
    }
    await _adoptRecoveredImages();
  }

  /// Asks the explicit three way question about the stored new draft.
  ///
  /// A dismissed dialog returns null, which the caller treats exactly like
  /// cancel: nothing is deleted, overwritten or prefilled.
  Future<TemplateDraftChoice?> _askDraftChoice(TransactionDraft draft) {
    return showDialog<TemplateDraftChoice>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('已有未完成的记账草稿'),
        content: const Text('新建流水已保存过草稿。请选择继续旧草稿、丢弃后套用模板，或取消本次套用。'),
        actions: <Widget>[
          TextButton(
            key: const Key('templateDraftCancel'),
            onPressed: () =>
                Navigator.of(context).pop(TemplateDraftChoice.cancel),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('templateDraftContinue'),
            onPressed: () =>
                Navigator.of(context).pop(TemplateDraftChoice.continueOldDraft),
            child: const Text('继续旧草稿'),
          ),
          FilledButton(
            key: const Key('templateDraftDiscard'),
            onPressed: () =>
                Navigator.of(context).pop(TemplateDraftChoice.discardAndApply),
            child: const Text('丢弃后套用'),
          ),
        ],
      ),
    );
  }

  /// Asks whether the stored snapshot of this slot should be resumed.
  Future<bool> _askResumeDraft(TransactionDraft draft) async {
    final resume = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('继续上次的输入'),
        content: Text(
          draft.slot.kind == DraftSlotKind.edit
              ? '这笔流水上次编辑的内容已自动保存，是否继续？'
              : '上次未保存的输入已自动保存，是否继续？',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('draftDiscard'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('丢弃'),
          ),
          FilledButton(
            key: const Key('draftResume'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('继续'),
          ),
        ],
      ),
    );
    return resume ?? false;
  }

  @override
  void dispose() {
    _controller.amountController.removeListener(_onAmountChanged);
    _controller.destinationAmountController.removeListener(_onAmountChanged);
    _controller.targetController.removeListener(_onTargetChanged);
    _controller.noteController.removeListener(_onAmountChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onAmountChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onTargetChanged() {
    _controller.setTargetText(_controller.targetController.text);
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _pickDateTime() async {
    final date = await showLedgerDatePicker(
      context,
      initialDate: _controller.date,
    );
    if (date == null || !mounted) {
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: _controller.time,
    );
    if (time == null) {
      return;
    }
    _controller.setDateTime(date, time);
  }

  Future<void> _pickTimezone() async {
    final zone = await Navigator.of(context).push<String>(
      ledgerPageRoute<String>(
        builder: (BuildContext context) => TimeZonePickerPage(
          timeService: widget.deps.timeService,
          selectedZoneId: _controller.timezoneId,
        ),
      ),
    );
    if (zone != null) {
      _controller.setTimezoneId(zone);
    }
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
    await _controller.reloadCategories();
    if (category != null) {
      _controller.setCategory(category);
    }
  }

  Future<void> _pickTags() async {
    final originalHiddenIds = <int>{
      for (final tag
          in _controller.existingItem?.tags ?? const <TransactionTag>[])
        if (tag.hidden) tag.id,
    };
    final selected = await showTagPicker(
      context,
      tags: widget.deps.tags,
      selectedIds: _controller.tagIds,
      originalHiddenIds: originalHiddenIds,
      maxSelection: kMaxTransactionTags,
    );
    await _controller.reloadTags();
    if (selected != null) {
      _controller.setTags(selected);
    }
  }

  Future<void> _save() async {
    if (widget.collectOnly) {
      final collected = await _controller.collect(
        itemKey: widget.collectItemKey!,
        joinSequence: widget.collectJoinSequence!,
      );
      final item = collected.pendingItem;
      if (!collected.succeeded || item == null || !mounted) {
        return;
      }
      setState(() => _allowPop = true);
      Navigator.of(context).pop(item);
      return;
    }
    var result = await _controller.save();
    var attempts = 0;
    while (result.needsConfirmation && result.preview != null && attempts < 3) {
      final preview = result.preview!;
      final confirmed = await _confirmAdjustment(preview);
      if (!confirmed || !mounted) {
        return;
      }
      result = await _controller.save(
        confirmedDifference: preview.storableDifference,
      );
      attempts++;
    }
    if (!result.succeeded) {
      _onSaveBlocked();
      return;
    }
    if (!mounted) {
      return;
    }
    landedHaptic();
    setState(() => _allowPop = true);
    Navigator.of(context).pop(true);
  }

  /// Reports a blocked save: one heavy tick, the first offending field scrolled
  /// to the golden zone and one short damping shake of the form body.
  void _onSaveBlocked() {
    blockedHaptic();
    final errors = _controller.fieldErrors;
    final GlobalKey? target = switch (true) {
      _
          when errors.containsKey('amount') ||
              errors.containsKey('targetBalance') ||
              errors.containsKey('destinationAmount') =>
        _amountFieldKey,
      _ when errors.containsKey('sourceAccountId') => _sourceFieldKey,
      _ when errors.containsKey('categoryId') => _categoryFieldKey,
      _ when errors.containsKey('tagIds') => _tagFieldKey,
      _ => null,
    };
    setState(() => _shakeTrigger++);
    final fieldContext = target?.currentContext;
    if (fieldContext != null) {
      Scrollable.ensureVisible(
        fieldContext,
        alignment: 0.3,
        duration: const Duration(milliseconds: 250),
        curve: kMotionEmphasizedDecelerate,
      );
    }
  }

  Future<bool> _confirmAdjustment(AdjustmentPreview preview) async {
    final currency = _controller.source!.currency;
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('调整差额已变化'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('预览后账本发生了变化，请确认新的调整内容。'),
            const SizedBox(height: 12),
            InfoRow(
              label: '调整前',
              value: Money.formatWithSymbol(preview.balanceBefore, currency),
            ),
            InfoRow(
              label: '目标余额',
              value: Money.formatWithSymbol(preview.targetBalance, currency),
            ),
            InfoRow(
              label: '差额',
              value: Money.formatWithSymbol(preview.difference, currency),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('返回修改'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认保存'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// Asks before leaving a form that still has unsaved input.
  Future<bool> _confirmLeave() async {
    final discard = await confirmDestructive(
      context,
      title: '放弃未保存的更改',
      message: '表单还有未保存的内容，离开后将丢失。',
      confirmLabel: '放弃',
    );
    if (!discard || !mounted) {
      return false;
    }
    // With automatic saving on, the abandoned edits are the kept snapshot, so
    // discarding them means dropping the slot. With it off the stored snapshot
    // predates this form and stays resumable.
    if (_controller.autoSaveDraft) {
      await _controller.discardDraft();
    }
    if (!mounted) {
      return false;
    }
    setState(() => _allowPop = true);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? child) {
        return FormScaffold(
          title: widget.collectOnly
              ? (_controller.isEditingPendingItem ? '编辑待提交项' : '添加待提交项')
              : (_controller.isEditing ? '编辑流水' : '记一笔'),
          submitKey: const Key('transactionSave'),
          submitLabel: widget.collectOnly
              ? (_controller.isEditingPendingItem ? '更新待提交项' : '加入待提交列表')
              : (_controller.isEditing ? '保存修改' : '保存流水'),
          onSubmit: _save,
          submitting: _controller.isSubmitting,
          formError: _controller.formError,
          canLeave:
              _allowPop || (!_controller.isDirty && !_controller.isSubmitting),
          onLeaveBlocked: _confirmLeave,
          actions: <Widget>[
            if (!widget.collectOnly &&
                !_controller.isEditing &&
                widget.templateApplicationId == null)
              IconButton(
                key: const Key('transactionUseTemplate'),
                onPressed: _controller.isSubmitting ? null : _pickTemplate,
                icon: const Icon(Icons.bookmarks_outlined),
                tooltip: '使用模板',
              ),
          ],
          body: AsyncSection<bool>(
            part: _controller.part,
            isEmpty: false,
            onRetry: _controller.load,
            fallbackMessage: '流水表单加载失败',
            child: Builder(builder: _buildForm),
          ),
        );
      },
    );
  }

  Widget _buildForm(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final source = _controller.source;
    final currency = source?.currency;
    final occurred = _controller.occurredTime;
    // `localWall` is UTC tagged wall clock components; compare like with like.
    final selectedWall = DateTime.utc(
      _controller.date.year,
      _controller.date.month,
      _controller.date.day,
      _controller.time.hour,
      _controller.time.minute,
    );
    final normalizedNote = !occurred.localWall.isAtSameMomentAs(selectedWall);
    final selectedTags = _controller.selectedTags;

    return MotionShake(
      trigger: _shakeTrigger,
      child: ListView(
        key: const Key('transactionFormList'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          if (_controller.templateIssueMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                key: const Key('transactionTemplateIssues'),
                color: scheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(Icons.info_outline, color: scheme.onErrorContainer),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _controller.templateIssueMessage!,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_controller.currencyReviewMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                key: const Key('transactionCurrencyReview'),
                color: scheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.info_outline, color: scheme.onErrorContainer),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _controller.currencyReviewMessage!,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<TransactionKind>(
              segments: <ButtonSegment<TransactionKind>>[
                for (final kind in TransactionKind.values)
                  ButtonSegment<TransactionKind>(
                    value: kind,
                    label: Text(kind.label),
                    icon: Icon(_iconForKind(kind), size: 18),
                  ),
              ],
              selected: <TransactionKind>{_controller.kind},
              onSelectionChanged: _controller.isSubmitting
                  ? null
                  : (Set<TransactionKind> selection) {
                      selectionHaptic();
                      _controller.setKind(selection.first);
                    },
            ),
          ),
          const SizedBox(height: 16),
          KeyedSubtree(
            key: _sourceFieldKey,
            child: AccountSelectorField(
              fieldKey: const Key('transactionSource'),
              label: _accountLabel(),
              accounts: _controller.accounts,
              value: _controller.sourceId,
              onChanged: _controller.isSubmitting
                  ? null
                  : _controller.setSource,
              error: _controller.fieldErrors['sourceAccountId'],
              enabled: !_controller.isSubmitting,
            ),
          ),
          // The destination account only exists for a transfer; the reveal keeps
          // the fields below sliding instead of jumping.
          MotionAnimatedSize(
            child: _controller.requiresDestination
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: AccountSelectorField(
                      fieldKey: const Key('transactionDestination'),
                      label: '转入账户',
                      accounts: _controller.accounts,
                      value: _controller.destinationId,
                      onChanged: _controller.isSubmitting
                          ? null
                          : _controller.setDestination,
                      error: _controller.fieldErrors['destinationAccountId'],
                      excludeId: _controller.sourceId,
                      enabled: !_controller.isSubmitting,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          KeyedSubtree(
            key: _amountFieldKey,
            child: _controller.isAdjustment
                ? _amountField(
                    fieldKey: const Key('transactionTarget'),
                    controller: _controller.targetController,
                    label: '目标余额',
                    currency: currency,
                    error: _controller.fieldErrors['targetBalance'],
                    helper: '目标余额可以为零或负数',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _amountField(
                        fieldKey: const Key('transactionAmount'),
                        controller: _controller.amountController,
                        label: _controller.kind == TransactionKind.transfer
                            ? '转出金额'
                            : '金额',
                        currency: currency,
                        error: _controller.fieldErrors['amount'],
                        // Reference only: never part of validation or saving.
                        helper: _controller.baseCurrencyReference,
                      ),
                      MotionAnimatedSize(
                        child:
                            _controller.requiresDestination &&
                                _controller.isCrossCurrency
                            ? Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: _amountField(
                                  fieldKey: const Key(
                                    'transactionDestinationAmount',
                                  ),
                                  controller:
                                      _controller.destinationAmountController,
                                  label: '实收金额',
                                  currency: _controller.destination?.currency,
                                  error: _controller
                                      .fieldErrors['destinationAmount'],
                                  helper: _destinationHelper(),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
          ),
          MotionAnimatedSize(
            child: _controller.isAdjustment
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _AdjustmentPreviewCard(
                      controller: _controller,
                      collectMode: widget.collectOnly,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          MotionAnimatedSize(
            child: _controller.requiresCategory
                ? Padding(
                    key: _categoryFieldKey,
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        CategoryField(
                          fieldKey: const Key('transactionCategory'),
                          category: _controller.category,
                          placeholder: '选择${_controller.kind.label}分类',
                          enabled: !_controller.isSubmitting,
                          error: _controller.fieldErrors['categoryId'],
                          onTap: _pickCategory,
                        ),
                        if (!_controller.hasSelectableCategories)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, left: 12),
                            child: Text(
                              '当前类型暂无可用分类，可在选择器中添加预设或新建。',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          KeyedSubtree(
            key: _tagFieldKey,
            child: TagField(
              fieldKey: const Key('transactionTags'),
              tags: selectedTags,
              enabled: !_controller.isSubmitting,
              error: _controller.fieldErrors['tagIds'],
              helper: selectedTags.isEmpty
                  ? '可选，最多 $kMaxTransactionTags 个'
                  : '已选 ${selectedTags.length} / $kMaxTransactionTags',
              onTap: _pickTags,
            ),
          ),
          const SizedBox(height: 16),
          LedgerDateField(
            label: '发生时间',
            value:
                '${occurred.localDate} ${occurred.localTimeLabel}'
                '${normalizedNote ? '（按所选时区）' : ''}',
            onTap: _pickDateTime,
            enabled: !_controller.isSubmitting,
          ),
          const SizedBox(height: 16),
          FormSection(
            sectionKey: const Key('transactionMoreSection'),
            title: '时区、备注与图片',
            summary: _lowFrequencySummary(),
            icon: Icons.more_horiz,
            collapsible: true,
            initiallyExpanded: false,
            children: <Widget>[
              InkWell(
                key: const Key('transactionTimezone'),
                onTap: _controller.isSubmitting ? null : _pickTimezone,
                borderRadius: BorderRadius.circular(8),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: '记录时区',
                    suffixIcon: Icon(Icons.public),
                  ),
                  child: Text(
                    '${_controller.timezoneId} (UTC${occurred.offsetLabel})',
                  ),
                ),
              ),
              TextField(
                key: const Key('transactionNote'),
                controller: _controller.noteController,
                enabled: !_controller.isSubmitting,
                decoration: const InputDecoration(labelText: '备注（可选）'),
                maxLines: 2,
              ),
              _attachmentField(context),
            ],
          ),
        ],
      ),
    );
  }

  /// One line that reports what the collapsed low frequency area holds.
  String _lowFrequencySummary() {
    final occurred = _controller.occurredTime;
    final note = _controller.noteController.text.trim();
    final attachments = _controller.attachments.length;
    return <String>[
      '${_controller.timezoneId} (UTC${occurred.offsetLabel})',
      note.isEmpty ? '无备注' : '备注已填',
      if (attachments > 0) '图片 $attachments 张',
    ].join(' · ');
  }

  /// Shows the selected image count and thumbnails, and opens the manager.
  Widget _attachmentField(BuildContext context) {
    final attachments = _controller.attachments;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      key: const Key('transactionAttachments'),
      borderRadius: BorderRadius.circular(8),
      onTap: _controller.isSubmitting ? null : () => _openAttachments(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: '图片',
          suffixIcon: const Icon(Icons.chevron_right),
          errorText: _controller.attachmentError,
          helperText: '可选，最多 $kMaxTransactionAttachments 张',
        ),
        child: attachments.isEmpty
            ? Text('添加图片', style: TextStyle(color: scheme.onSurfaceVariant))
            : Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: attachments.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const SizedBox(width: 8),
                        itemBuilder: (BuildContext context, int index) {
                          return MediaThumbnailTile(
                            key: Key('formAttachment_$index'),
                            store: widget.deps.mediaFiles,
                            relativePath: attachments[index].relativePath,
                            mimeType: attachments[index].mimeType,
                            size: 56,
                            onTap: () => Navigator.of(context).push<void>(
                              ledgerPageRoute<void>(
                                builder: (BuildContext context) =>
                                    AttachmentPreviewPage(
                                      deps: widget.deps,
                                      relativePath:
                                          attachments[index].relativePath,
                                      mimeType: attachments[index].mimeType,
                                    ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${attachments.length}/$kMaxTransactionAttachments',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _openAttachments(BuildContext context) async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            AttachmentManagerPage(deps: widget.deps, controller: _controller),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Widget _amountField({
    required TextEditingController controller,
    required String label,
    required Currency? currency,
    String? error,
    String? helper,
    Key? fieldKey,
  }) {
    // The amount text carries the transaction type color and crossfades when the
    // type changes, so the switch never flashes a different color.
    final scheme = Theme.of(context).colorScheme;
    final tone = switch (_controller.kind) {
      TransactionKind.income => kIncomeMoneyColor,
      TransactionKind.expense => kExpenseMoneyColor,
      TransactionKind.transfer ||
      TransactionKind.adjustment => scheme.onSurface,
    };
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: tone),
      duration: motionDuration(context, const Duration(milliseconds: 150)),
      curve: kMotionStandard,
      builder: (BuildContext context, Color? color, Widget? child) {
        return TextField(
          key: fieldKey,
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          enabled: !_controller.isSubmitting,
          style: withTabularFigures(
            Theme.of(context).textTheme.bodyLarge?.copyWith(color: color),
          ),
          decoration: InputDecoration(
            labelText: label,
            suffixText: currency?.code,
            errorText: error,
            helperText: helper,
          ),
        );
      },
    );
  }

  /// Rate derived from the entered amounts plus the live suggestion note.
  String? _destinationHelper() {
    final parts = <String>[
      if (_rateText() case final String rate) rate,
      if (_controller.rateSuggestionHint case final String hint) hint,
    ];
    return parts.isEmpty ? null : parts.join('\n');
  }

  String? _rateText() {
    final source = _controller.source;
    final destination = _controller.destination;
    if (source == null || destination == null || !_controller.isCrossCurrency) {
      return null;
    }
    final sourceAmount = Money.parse(
      _controller.amountController.text,
      source.currency,
    );
    final destinationAmount = Money.parse(
      _controller.destinationAmountController.text,
      destination.currency,
    );
    if (!sourceAmount.isValid || !destinationAmount.isValid) {
      return null;
    }
    return Money.formatConversionRate(
      sourceMinor: sourceAmount.minorAmount!,
      source: source.currency,
      destinationMinor: destinationAmount.minorAmount!,
      destination: destination.currency,
    );
  }

  String _accountLabel() {
    return switch (_controller.kind) {
      TransactionKind.transfer => '转出账户',
      TransactionKind.adjustment => '调整账户',
      _ => '账户',
    };
  }

  IconData _iconForKind(TransactionKind kind) {
    return switch (kind) {
      TransactionKind.expense => Icons.north_east,
      TransactionKind.income => Icons.south_west,
      TransactionKind.transfer => Icons.swap_horiz,
      TransactionKind.adjustment => Icons.tune,
    };
  }
}

class _AdjustmentPreviewCard extends StatelessWidget {
  const _AdjustmentPreviewCard({
    required this.controller,
    this.collectMode = false,
  });

  final TransactionFormController controller;

  /// In collect mode the shown difference is a preparation hint; the batch
  /// save recomputes it against the whole batch before anything is written.
  final bool collectMode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currency = controller.source?.currency;
    final preview = controller.preview;
    final existing = controller.existingItem?.record;
    if (currency == null) {
      return const SizedBox.shrink();
    }
    final difference = controller.keepDifference && existing != null
        ? BigInt.from(existing.amountMinor)
        : preview?.difference;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _PreviewRow(
              label: '调整前余额',
              value: preview == null
                  ? '—'
                  : Money.formatWithSymbol(preview.balanceBefore, currency),
            ),
            const SizedBox(height: 12),
            _PreviewRow(
              label: controller.keepDifference ? '已记差额' : '差额',
              value: difference == null
                  ? '—'
                  : Money.formatWithSymbol(difference, currency),
              emphasized: true,
              color: difference != null && difference.isNegative
                  ? scheme.error
                  : scheme.primary,
            ),
            if (preview != null && !preview.isStorable)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('差额超出可保存范围', style: TextStyle(color: scheme.error)),
              ),
            if (controller.keepDifference)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '沿用已记录的差额，修改时间或备注不会重算',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (collectMode)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '保存整批时会按同批全部流水重新计算差额',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (preview != null && preview.difference == BigInt.zero)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '目标余额与调整前一致，将保存一笔零差额调整',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.label,
    required this.value,
    this.color,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: emphasized
                ? theme.textTheme.titleSmall
                : theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style:
                (emphasized
                        ? theme.textTheme.titleLarge
                        : theme.textTheme.titleSmall)
                    ?.copyWith(
                      color: color,
                      fontWeight: emphasized ? FontWeight.w700 : null,
                    ),
          ),
        ),
      ],
    );
    if (!emphasized) {
      return row;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: row,
    );
  }
}
