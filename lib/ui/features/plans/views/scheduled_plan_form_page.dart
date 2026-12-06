import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/layout.dart';
import '../../../core/pickers.dart';
import '../../../core/selectors.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_picker_page.dart';
import '../../tags/views/tag_picker_page.dart';
import '../view_models/scheduled_plan_form_controller.dart';
import '../../../core/motion.dart';

/// Creates or edits one recurring plan.
///
/// The transaction fields come from the shared template controller, so the plan
/// form validates amounts, currencies, accounts, categories and tags exactly like
/// an ordinary template. The page is split into three groups on one page:
/// transaction content, recurrence rule, and time and time zone.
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
    final category = await showCategoryPicker(
      context,
      store: widget.store,
      kind: fields.kind,
      selectedId: fields.category?.id,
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
    final selected = await showTagPicker(
      context,
      store: widget.store,
      selectedIds: fields.tagIds,
      originalHiddenIds: hiddenOwned,
      maxSelection: 10,
    );
    if (!mounted || selected == null) {
      return;
    }
    fields.setTags(selected);
  }

  /// Opens the calendar picker and writes the chosen day back as `YYYY-MM-DD`.
  Future<void> _pickDate(TextEditingController controller) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOf(controller.text) ?? _today(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (picked == null || !mounted) {
      return;
    }
    controller.text = formatLocalDate(
      DateTime.utc(picked.year, picked.month, picked.day),
    );
  }

  /// Opens the clock picker and writes the chosen minute back as `HH:mm`.
  Future<void> _pickTime() async {
    final minute = _minuteOf(_controller.timeController.text) ?? 9 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (picked == null || !mounted) {
      return;
    }
    _controller.timeController.text =
        '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';
  }

  /// Opens the same searchable time zone page the transaction form uses.
  Future<void> _pickTimezone() async {
    final zone = await Navigator.of(context).push<String>(
      ledgerPageRoute<String>(
        builder: (BuildContext context) => TimeZonePickerPage(
          timeService: widget.store.timeService,
          selectedZoneId: _controller.timezoneId,
        ),
      ),
    );
    if (zone != null && mounted) {
      _controller.setTimezone(zone);
    }
  }

  DateTime? _dateOf(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
    if (match == null) {
      return null;
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  DateTime _today() {
    final wall = widget.store.timeService.deviceNow().localWall;
    return DateTime(wall.year, wall.month, wall.day);
  }

  int? _minuteOf(String text) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text.trim());
    if (match == null) {
      return null;
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) {
      return null;
    }
    return hour * 60 + minute;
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

  /// Asks before leaving a plan form that still has unsaved input.
  Future<bool> _confirmLeave() async {
    final discard = await confirmDestructive(
      context,
      title: '放弃未保存的计划',
      message: '表单还有未保存的内容，离开后将丢失。计划、模板和期次都不会改变。',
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
      title: _controller.isEditing ? '编辑计划' : '新建计划',
      submitKey: const Key('planSave'),
      submitLabel: '保存计划',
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
    final existingPlan = _controller.existingPlan;
    final notice =
        existingPlan != null && existingPlan.template.hasUnavailableReference
        ? _HiddenReferenceNotice(plan: existingPlan)
        : null;
    final transactionSection = FormSection(
      sectionKey: const Key('planTransactionSection'),
      title: '交易内容',
      icon: Icons.receipt_long_outlined,
      children: <Widget>[
        TextField(
          key: const Key('planName'),
          controller: fields.nameController,
          enabled: !_controller.isSubmitting,
          decoration: InputDecoration(
            labelText: '计划名称',
            errorText: errors['name'],
          ),
        ),
        // Three two-character labels fit a 320dp window once the redundant
        // selected tick is gone, so the row never scrolls sideways.
        SegmentedButton<TransactionKind>(
          showSelectedIcon: false,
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
        AccountSelectorField(
          fieldKey: const Key('planSource'),
          label: fields.isTransfer ? '转出账户' : '账户',
          accounts: fields.accounts,
          value: fields.sourceId,
          error: errors['sourceAccountId'],
          enabled: !_controller.isSubmitting,
          onChanged: _controller.isSubmitting ? null : fields.setSource,
        ),
        if (fields.requiresDestination)
          AccountSelectorField(
            fieldKey: const Key('planDestination'),
            label: '转入账户',
            accounts: fields.accounts,
            value: fields.destinationId,
            error: errors['destinationAccountId'],
            excludeId: fields.sourceId,
            enabled: !_controller.isSubmitting,
            onChanged: _controller.isSubmitting ? null : fields.setDestination,
          ),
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
        if (fields.requiresDestination && fields.isCrossCurrency)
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
        CategoryField(
          fieldKey: const Key('planCategory'),
          category: fields.category,
          placeholder: '选择分类',
          enabled: !_controller.isSubmitting,
          error: errors['categoryId'],
          onTap: _pickCategory,
        ),
        TagField(
          fieldKey: const Key('planTags'),
          tags: fields.selectedTags,
          enabled: !_controller.isSubmitting,
          error: errors['tagIds'],
          helper: '可选，最多 10 个',
          onTap: _pickTags,
        ),
        TextField(
          key: const Key('planNote'),
          controller: fields.noteController,
          enabled: !_controller.isSubmitting,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: '备注'),
        ),
      ],
    );
    final ruleSection = FormSection(
      sectionKey: const Key('planRuleSection'),
      title: '重复规则',
      icon: Icons.event_repeat_outlined,
      summary: _ruleSummary(),
      // The frequency and its day options fold away, leaving the one line
      // summary above on screen.
      collapsible: true,
      initiallyExpanded: true,
      children: <Widget>[
        // Five options flow onto a second line instead of scrolling sideways,
        // which keeps all of them reachable at 320dp.
        Wrap(
          key: const Key('planFrequency'),
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final frequency in ScheduledFrequency.values)
              ChoiceChip(
                key: Key('planFrequency_${frequency.name}'),
                label: Text(_frequencyLabel(frequency)),
                selected: _controller.frequency == frequency,
                onSelected: _controller.isSubmitting
                    ? null
                    : (bool selected) {
                        if (selected) {
                          _controller.setFrequency(frequency);
                        }
                      },
              ),
          ],
        ),
        if (_controller.usesWeekdays) _weekdayChips(context, errors),
        if (_controller.usesMonthDays) _monthDayGrid(context, errors),
        if (_controller.usesYearlyDate) _yearlyPicker(context, errors),
        if (_controller.usesInterval)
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
        if (errors['weekdays'] != null) FieldErrorText(errors['weekdays']),
        if (errors['monthDays'] != null) FieldErrorText(errors['monthDays']),
      ],
    );
    final timeSection = FormSection(
      sectionKey: const Key('planTimeSection'),
      title: '时间与时区',
      icon: Icons.schedule,
      summary: _timeSummary(),
      children: <Widget>[
        InkWell(
          key: const Key('planStartDate'),
          onTap: _controller.isSubmitting
              ? null
              : () => _pickDate(_controller.startDateController),
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '开始日期',
              suffixIcon: const Icon(Icons.event),
              errorText: errors['startDate'],
            ),
            child: Text(
              _controller.startDateController.text.trim().isEmpty
                  ? '选择开始日期'
                  : _controller.startDateController.text,
            ),
          ),
        ),
        InkWell(
          key: const Key('planEndDate'),
          onTap: _controller.isSubmitting
              ? null
              : () => _pickDate(_controller.endDateController),
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '结束日期（可空）',
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_controller.endDateController.text.trim().isNotEmpty)
                    IconButton(
                      key: const Key('planEndDateClear'),
                      tooltip: '清除结束日期',
                      onPressed: _controller.isSubmitting
                          ? null
                          : () => _controller.endDateController.clear(),
                      icon: const Icon(Icons.clear),
                    ),
                  const Icon(Icons.event_busy),
                ],
              ),
              errorText: errors['endDate'],
            ),
            child: Text(
              _controller.endDateController.text.trim().isEmpty
                  ? '不设结束日期'
                  : _controller.endDateController.text,
            ),
          ),
        ),
        InkWell(
          key: const Key('planTime'),
          onTap: _controller.isSubmitting ? null : _pickTime,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '入账时间',
              suffixIcon: const Icon(Icons.schedule),
              errorText: errors['time'],
            ),
            child: Text(
              _controller.timeController.text.trim().isEmpty
                  ? '选择入账时间'
                  : _controller.timeController.text,
            ),
          ),
        ),
        InkWell(
          key: const Key('planTimezone'),
          onTap: _controller.isSubmitting ? null : _pickTimezone,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '计划时区',
              suffixIcon: const Icon(Icons.public),
              errorText: errors['timezone'],
            ),
            child: Text(
              _controller.timezoneId,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        Text(
          '期次按计划时区的当地日期与时间计算；开始日和结束日都包含当天。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
    // Wide windows pair the transaction content with the rule and the schedule
    // groups, so the three groups stay on one screen instead of scrolling.
    if (Breakpoints.of(context) == ResponsiveClass.expanded) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: <Widget>[
          ?notice,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: transactionSection),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[ruleSection, timeSection],
                ),
              ),
            ],
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: <Widget>[?notice, transactionSection, ruleSection, timeSection],
    );
  }

  /// Short label of one frequency, shared by the chips and the summary.
  static String _frequencyLabel(ScheduledFrequency frequency) {
    return switch (frequency) {
      ScheduledFrequency.daily => '每日',
      ScheduledFrequency.weekly => '每周',
      ScheduledFrequency.monthly => '每月',
      ScheduledFrequency.yearly => '每年',
      ScheduledFrequency.everyNDays => '每 N 天',
    };
  }

  /// One line summary of the recurrence rule shown in the group header.
  String _ruleSummary() {
    final parts = <String>[_frequencyLabel(_controller.frequency)];
    if (_controller.usesWeekdays && _controller.weekdays.isNotEmpty) {
      final days = _controller.weekdays.toList()..sort();
      parts.add(days.map((int day) => '周${_weekdayLabel(day)}').join('、'));
    }
    if (_controller.usesMonthDays) {
      final options = _controller.monthDays.toList()
        ..sort(
          (MonthDayOption a, MonthDayOption b) =>
              a.storedValue.compareTo(b.storedValue),
        );
      parts.add(
        options.isEmpty
            ? '未选日期'
            : '已选 ${options.map((MonthDayOption option) => option.label).join('、')}',
      );
    }
    if (_controller.usesYearlyDate) {
      final yearly = _controller.yearlyDate;
      if (yearly != null) {
        parts.add('${yearly.month} 月 ${yearly.day} 日');
      }
    }
    if (_controller.usesInterval) {
      final days = _controller.intervalController.text.trim();
      parts.add(days.isEmpty ? '未填间隔' : '间隔 $days 天');
    }
    return parts.join(' · ');
  }

  /// One line summary of the schedule shown in the group header.
  String _timeSummary() {
    final start = _controller.startDateController.text.trim();
    final end = _controller.endDateController.text.trim();
    final time = _controller.timeController.text.trim();
    return <String>[
      if (start.isEmpty) '未设开始日' else start,
      if (end.isNotEmpty) '至 $end',
      if (time.isNotEmpty) time,
      _controller.timezoneId,
    ].join(' · ');
  }

  Widget _weekdayChips(BuildContext context, Map<String, String> errors) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (var weekday = 1; weekday <= 7; weekday++)
          FilterChip(
            key: Key('planWeekday$weekday'),
            label: Text('周${_weekdayLabel(weekday)}'),
            selected: _controller.weekdays.contains(weekday),
            onSelected: _controller.isSubmitting
                ? null
                : (bool selected) => _controller.setWeekday(weekday, selected),
          ),
      ],
    );
  }

  /// Month days as a seven column day grid plus the three relative options.
  ///
  /// Every cell keeps a 48dp row height and the grid never scrolls sideways, so
  /// all 28 fixed days stay visible at 320dp; the three relative options keep
  /// their full label instead of being squeezed into a one character cell.
  Widget _monthDayGrid(BuildContext context, Map<String, String> errors) {
    final fixedDays = <MonthDayOption>[
      for (var day = 1; day <= 28; day++) MonthDayOption.fixedDay(day),
    ];
    const relativeDays = <MonthDayOption>[
      MonthDayOption.monthEnd(),
      MonthDayOption.secondLastDay(),
      MonthDayOption.thirdLastDay(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: fixedDays.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: kMinTouchTarget,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemBuilder: (BuildContext context, int index) {
            final option = fixedDays[index];
            final selected = _controller.monthDays.contains(option);
            return _MonthDayCell(
              key: Key('planMonthDay${option.storedValue}'),
              label: option.label,
              selected: selected,
              onTap: _controller.isSubmitting
                  ? null
                  : () => _controller.setMonthDay(option, !selected),
            );
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final option in relativeDays)
              FilterChip(
                key: Key('planMonthDay${option.storedValue}'),
                label: Text(option.label),
                selected: _controller.monthDays.contains(option),
                onSelected: _controller.isSubmitting
                    ? null
                    : (bool selected) =>
                          _controller.setMonthDay(option, selected),
              ),
          ],
        ),
      ],
    );
  }

  Widget _yearlyPicker(BuildContext context, Map<String, String> errors) {
    final yearly = _controller.yearlyDate ?? const YearlyDate(1, 1);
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

/// One selectable cell of the month day grid.
class _MonthDayCell extends StatelessWidget {
  const _MonthDayCell({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? scheme.secondary : scheme.outlineVariant,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            // Seven columns leave a narrow cell at 320dp, so the label scales
            // down instead of being cut to an unreadable ellipsis.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected ? scheme.onSecondaryContainer : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
