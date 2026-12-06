import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_picker_page.dart';
import '../../tags/views/tag_picker_page.dart';
import '../view_models/scheduled_plan_form_controller.dart';

/// Creates or edits one recurring plan.
///
/// The transaction fields come from the shared template controller, so the plan
/// form validates amounts, currencies, accounts, categories and tags exactly like
/// an ordinary template. The rule section is the only plan specific part.
class ScheduledPlanFormPage extends StatefulWidget {
  const ScheduledPlanFormPage({super.key, required this.store, this.planId});

  final LedgerStore store;
  final int? planId;

  @override
  State<ScheduledPlanFormPage> createState() => _ScheduledPlanFormPageState();
}

class _ScheduledPlanFormPageState extends State<ScheduledPlanFormPage> {
  late final ScheduledPlanFormController _controller;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _controller = ScheduledPlanFormController(
      store: widget.store,
      planId: widget.planId,
    );
    _controller.addListener(_onChanged);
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
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final fields = _controller.fields!;
    final category = await Navigator.of(context).push<Category>(
      MaterialPageRoute<Category>(
        builder: (BuildContext context) => CategoryPickerPage(
          store: widget.store,
          kind: fields.kind,
          selectedId: fields.category?.id,
        ),
      ),
    );
    if (!mounted || category == null) {
      return;
    }
    fields.setCategory(category);
  }

  Future<void> _pickTags() async {
    final fields = _controller.fields!;
    final hiddenOwned = <int>{
      for (final tag in fields.selectedTags)
        if (tag.hidden) tag.id,
    };
    final selected = await Navigator.of(context).push<Set<int>>(
      MaterialPageRoute<Set<int>>(
        builder: (BuildContext context) => TagPickerPage(
          store: widget.store,
          selectedIds: fields.tagIds,
          originalHiddenIds: hiddenOwned,
          maxSelection: 10,
        ),
      ),
    );
    if (!mounted || selected == null) {
      return;
    }
    fields.setTags(selected);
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
          title: '放弃未保存的计划',
          message: '表单还有未保存的内容，离开后将丢失。计划、模板和期次都不会改变。',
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
          title: Text(_controller.isEditing ? '编辑计划' : '新建计划'),
          actions: <Widget>[
            TextButton(
              key: const Key('planSave'),
              onPressed: _controller.isSubmitting || _controller.isLoading
                  ? null
                  : _save,
              child: const Text('保存计划'),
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
    final fields = _controller.fields!;
    final errors = <String, String>{
      ...fields.fieldErrors,
      ..._controller.fieldErrors,
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        if (_controller.existingPlan?.template.hasUnavailableReference ?? false)
          _HiddenReferenceNotice(
            plan: _controller.existingPlan!,
          ),
        TextField(
          key: const Key('planName'),
          controller: fields.nameController,
          enabled: !_controller.isSubmitting,
          decoration: InputDecoration(
            labelText: '计划名称',
            errorText: errors['name'],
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
          selected: <TransactionKind>{fields.kind},
          onSelectionChanged: _controller.isSubmitting
              ? null
              : (Set<TransactionKind> selection) =>
                    fields.setKind(selection.first),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          key: const Key('planSource'),
          initialValue: fields.accounts
                  .any((account) => account.id == fields.sourceId)
              ? fields.sourceId
              : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: fields.isTransfer ? '转出账户' : '账户',
            errorText: errors['sourceAccountId'],
          ),
          items: <DropdownMenuItem<int>>[
            for (final account in fields.accounts)
              DropdownMenuItem<int>(
                value: account.id,
                child: Text(
                  '${account.name} (${account.currency.code})'
                  '${account.effectivelyHidden ? ' · 已隐藏' : ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _controller.isSubmitting ? null : fields.setSource,
        ),
        if (fields.requiresDestination) ...<Widget>[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            key: const Key('planDestination'),
            initialValue: fields.accounts.any(
              (account) =>
                  account.id == fields.destinationId &&
                  account.id != fields.sourceId,
            )
                ? fields.destinationId
                : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: '转入账户',
              errorText: errors['destinationAccountId'],
            ),
            items: <DropdownMenuItem<int>>[
              for (final account in fields.accounts)
                if (account.id != fields.sourceId)
                  DropdownMenuItem<int>(
                    value: account.id,
                    child: Text(
                      '${account.name} (${account.currency.code})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
            ],
            onChanged: _controller.isSubmitting
                ? null
                : fields.setDestination,
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          key: const Key('planAmount'),
          controller: fields.amountController,
          enabled: !_controller.isSubmitting,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: fields.isTransfer ? '转出金额' : '金额',
            suffixText: fields.source?.currency.code,
            errorText: errors['amount'],
          ),
        ),
        if (fields.requiresDestination && fields.isCrossCurrency) ...<Widget>[
          const SizedBox(height: 16),
          TextField(
            key: const Key('planDestinationAmount'),
            controller: fields.destinationAmountController,
            enabled: !_controller.isSubmitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '实收金额',
              suffixText: fields.destination?.currency.code,
              errorText: errors['destinationAmount'],
            ),
          ),
        ],
        const SizedBox(height: 16),
        InkWell(
          key: const Key('planCategory'),
          onTap: _controller.isSubmitting ? null : _pickCategory,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '分类',
              suffixIcon: const Icon(Icons.chevron_right),
              errorText: errors['categoryId'],
            ),
            child: Text(fields.category?.name ?? '选择分类'),
          ),
        ),
        const SizedBox(height: 16),
        InkWell(
          key: const Key('planTags'),
          onTap: _controller.isSubmitting ? null : _pickTags,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '标签',
              suffixIcon: const Icon(Icons.chevron_right),
              helperText: '可选，最多 10 个',
              errorText: errors['tagIds'],
            ),
            child: Text(
              fields.selectedTags.isEmpty
                  ? '选择标签'
                  : fields.selectedTags.map((tag) => tag.name).join('、'),
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('planNote'),
          controller: fields.noteController,
          enabled: !_controller.isSubmitting,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: '备注'),
        ),
        const SizedBox(height: 24),
        Text('重复规则', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<ScheduledFrequency>(
          key: const Key('planFrequency'),
          segments: const <ButtonSegment<ScheduledFrequency>>[
            ButtonSegment<ScheduledFrequency>(
              value: ScheduledFrequency.daily,
              label: Text('每日'),
            ),
            ButtonSegment<ScheduledFrequency>(
              value: ScheduledFrequency.weekly,
              label: Text('每周'),
            ),
            ButtonSegment<ScheduledFrequency>(
              value: ScheduledFrequency.monthly,
              label: Text('每月'),
            ),
            ButtonSegment<ScheduledFrequency>(
              value: ScheduledFrequency.yearly,
              label: Text('每年'),
            ),
            ButtonSegment<ScheduledFrequency>(
              value: ScheduledFrequency.everyNDays,
              label: Text('每 N 天'),
            ),
          ],
          selected: <ScheduledFrequency>{_controller.frequency},
          onSelectionChanged: _controller.isSubmitting
              ? null
              : (Set<ScheduledFrequency> selection) =>
                    _controller.setFrequency(selection.first),
        ),
        if (_controller.usesWeekdays) ...<Widget>[
          const SizedBox(height: 12),
          _weekdayChips(context, errors),
        ],
        if (_controller.usesMonthDays) ...<Widget>[
          const SizedBox(height: 12),
          _monthDayChips(context, errors),
        ],
        if (_controller.usesYearlyDate) ...<Widget>[
          const SizedBox(height: 12),
          _yearlyPicker(context, errors),
        ],
        if (_controller.usesInterval) ...<Widget>[
          const SizedBox(height: 12),
          TextField(
            key: const Key('planIntervalDays'),
            controller: _controller.intervalController,
            enabled: !_controller.isSubmitting,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: '间隔天数',
              helperText: '从开始日按自然日计算',
              errorText: errors['intervalDays'],
            ),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          key: const Key('planStartDate'),
          controller: _controller.startDateController,
          enabled: !_controller.isSubmitting,
          decoration: InputDecoration(
            labelText: '开始日期',
            hintText: 'YYYY-MM-DD',
            errorText: errors['startDate'],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('planEndDate'),
          controller: _controller.endDateController,
          enabled: !_controller.isSubmitting,
          decoration: InputDecoration(
            labelText: '结束日期（可空）',
            hintText: 'YYYY-MM-DD',
            errorText: errors['endDate'],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('planTime'),
          controller: _controller.timeController,
          enabled: !_controller.isSubmitting,
          decoration: InputDecoration(
            labelText: '入账时间',
            hintText: 'HH:mm',
            errorText: errors['time'],
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: const Key('planTimezone'),
          initialValue: _controller.timezoneIds.contains(_controller.timezoneId)
              ? _controller.timezoneId
              : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: '计划时区',
            errorText: errors['timezone'],
          ),
          items: <DropdownMenuItem<String>>[
            for (final zone in _controller.timezoneIds)
              DropdownMenuItem<String>(
                value: zone,
                child: Text(zone, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _controller.isSubmitting
              ? null
              : (String? zone) {
                  if (zone != null) {
                    _controller.setTimezone(zone);
                  }
                },
        ),
        const SizedBox(height: 8),
        Text(
          '期次按计划时区的当地日期与时间计算；开始日和结束日都包含当天。',
          style: Theme.of(context).textTheme.bodySmall,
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
          key: const Key('planSubmit'),
          onPressed: _controller.isSubmitting ? null : _save,
          child: _controller.isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存计划'),
        ),
      ],
    );
  }

  Widget _weekdayChips(BuildContext context, Map<String, String> errors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 8,
          children: <Widget>[
            for (var weekday = 1; weekday <= 7; weekday++)
              FilterChip(
                key: Key('planWeekday$weekday'),
                label: Text('周${_weekdayLabel(weekday)}'),
                selected: _controller.weekdays.contains(weekday),
                onSelected: _controller.isSubmitting
                    ? null
                    : (bool selected) =>
                          _controller.setWeekday(weekday, selected),
              ),
          ],
        ),
        if (errors['weekdays'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              errors['weekdays']!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Widget _monthDayChips(BuildContext context, Map<String, String> errors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (var day = 1; day <= 28; day++)
              FilterChip(
                key: Key('planMonthDay$day'),
                label: Text('$day'),
                selected: _controller.monthDays.contains(
                  MonthDayOption.fixedDay(day),
                ),
                onSelected: _controller.isSubmitting
                    ? null
                    : (bool selected) => _controller.setMonthDay(
                        MonthDayOption.fixedDay(day),
                        selected,
                      ),
              ),
            for (final option in <MonthDayOption>[
              const MonthDayOption.monthEnd(),
              const MonthDayOption.secondLastDay(),
              const MonthDayOption.thirdLastDay(),
            ])
              FilterChip(
                key: Key('planMonthDayOption${option.storedValue}'),
                label: Text(option.label),
                selected: _controller.monthDays.contains(option),
                onSelected: _controller.isSubmitting
                    ? null
                    : (bool selected) =>
                          _controller.setMonthDay(option, selected),
              ),
          ],
        ),
        if (errors['monthDays'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              errors['monthDays']!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Widget _yearlyPicker(BuildContext context, Map<String, String> errors) {
    final yearly = _controller.yearlyDate ??
        const YearlyDate(1, 1);
    return Row(
      children: <Widget>[
        Expanded(
          child: DropdownButtonFormField<int>(
            key: const Key('planYearlyMonth'),
            initialValue: yearly.month,
            decoration: const InputDecoration(labelText: '月份'),
            items: <DropdownMenuItem<int>>[
              for (var month = 1; month <= 12; month++)
                DropdownMenuItem<int>(value: month, child: Text('$month 月')),
            ],
            onChanged: _controller.isSubmitting
                ? null
                : (int? month) => _controller.setYearlyDate(
                    month ?? yearly.month,
                    yearly.day,
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<int>(
            key: const Key('planYearlyDay'),
            initialValue: yearly.day,
            decoration: const InputDecoration(labelText: '日'),
            items: <DropdownMenuItem<int>>[
              for (var day = 1; day <= 31; day++)
                DropdownMenuItem<int>(value: day, child: Text('$day')),
            ],
            onChanged: _controller.isSubmitting
                ? null
                : (int? day) => _controller.setYearlyDate(
                    yearly.month,
                    day ?? yearly.day,
                  ),
          ),
        ),
      ],
    );
  }

  static String _weekdayLabel(int weekday) {
    const labels = <String>['一', '二', '三', '四', '五', '六', '日'];
    return labels[weekday - 1];
  }
}

/// Explains which saved references are hidden and may still be kept.
class _HiddenReferenceNotice extends StatelessWidget {
  const _HiddenReferenceNotice({required this.plan});

  final ScheduledPlanView plan;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labels = <String>[
      if (plan.template.sourceAccountHidden) '来源账户',
      if (plan.template.destinationAccountHidden) '转入账户',
      if (plan.template.categoryHidden) '分类',
      for (final tag in plan.tags)
        if (tag.hidden) '标签「${tag.name}」',
    ];
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          '${labels.join('、')}已隐藏。可以保留原引用后保存，'
          '但不能把隐藏项换成其他选择；需要先恢复对象。',
          style: TextStyle(color: scheme.onErrorContainer),
        ),
      ),
    );
  }
}
