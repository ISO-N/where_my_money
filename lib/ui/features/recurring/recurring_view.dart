import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/recurring.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../entries/entry_editor.dart';
import 'recurring_view_model.dart';

String _date(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class RecurringView extends StatefulWidget {
  const RecurringView(this.store, {super.key});
  final MoneyRepository store;
  @override
  State<RecurringView> createState() => _RecurringViewState();
}

class _RecurringViewState extends State<RecurringView> {
  late final model = RecurringViewModel(widget.store);
  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    await tryWrite(context, () => model.run(action));
  }

  Future<void> _edit([RecurringRule? rule]) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RecurringRuleEditor(widget.store, rule: rule),
      ),
    );
    if (mounted) await _run(() => widget.store.processRecurring());
  }

  Future<void> _confirm(RecurringTask task) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EntryEditor(
          widget.store,
          template: task.rule.template,
          recurringTask: task,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('周期交易'),
        actions: [
          IconButton(
            tooltip: '补齐到期事项',
            onPressed: model.busy
                ? null
                : () => _run(() => widget.store.processRecurring()),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: '新建周期规则',
            onPressed: model.busy || model.data.accounts.isEmpty
                ? null
                : () => _edit(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: ReadingArea(
        child: ListView(
          padding: padding,
          children: [
            Text('打开应用或回到前台时补齐到期事项。待确认和失败项在保存前不影响余额与统计。', style: context.small),
            if (model.busy) const LinearProgressIndicator(),
            if (model.error case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(error, style: TextStyle(color: context.caution)),
                    TextButton(
                      onPressed: model.busy
                          ? null
                          : () => _run(() => widget.store.processRecurring()),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            Text(
              '待处理 ${model.pending.length}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            if (model.pending.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('暂时没有到期事项'),
              ),
            for (final task in model.pending)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.rule.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        '${_date(task.occurrence.localDate)} · ${task.state.status == RecurringOccurrenceStatus.failed ? '自动入账失败' : '待确认'}',
                        style: context.small,
                      ),
                      if (task.state.error case final error?)
                        Text(error, style: TextStyle(color: context.caution)),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: model.busy ? null : () => _confirm(task),
                            child: const Text('确认入账'),
                          ),
                          ActionMenuButton(
                            tooltip: '更多处理',
                            actions: [
                              if (task.state.retryable)
                                MenuAction(
                                  label: '重试自动入账',
                                  icon: Icons.refresh_rounded,
                                  onPressed: model.busy
                                      ? null
                                      : () => _run(
                                          () => widget.store.retryRecurring(
                                            task.key,
                                          ),
                                        ),
                                ),
                              MenuAction(
                                label: '跳过本期',
                                icon: Icons.skip_next_rounded,
                                onPressed: model.busy
                                    ? null
                                    : () => _run(
                                        () => widget.store.skipRecurring(
                                          task.key,
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 24),
            const Text(
              '周期规则',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            if (model.data.recurringRules.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('为房租、会员订阅或工资创建第一条规则'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: model.data.accounts.isEmpty || model.busy
                          ? null
                          : () => _edit(),
                      icon: const Icon(Icons.add),
                      label: const Text('新建周期规则'),
                    ),
                  ],
                ),
              ),
            for (final rule in model.data.recurringRules)
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: Text(rule.name),
                      subtitle: Text(
                        '${recurringFrequencyLabel(rule.frequency)} · ${rule.mode.label}${rule.enabled ? '' : ' · 已暂停'}${rule.template.payments.any((p) => model.data.accounts[p.account]?.hidden != false) ? ' · 账户已停用，请编辑规则' : ''}',
                      ),
                      onTap: model.busy ? null : () => _edit(rule),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                    SwitchListTile(
                      title: const Text('启用规则'),
                      value: rule.enabled,
                      onChanged: model.busy
                          ? null
                          : (enabled) => _run(
                              () => widget.store.setRecurringEnabled(
                                rule,
                                enabled,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            if (model.history.isNotEmpty)
              ExpansionTile(
                title: const Text('最近处理记录'),
                children: [
                  for (final task in model.history)
                    ListTile(
                      title: Text(task.rule.name),
                      subtitle: Text(_date(task.occurrence.localDate)),
                      trailing: Text(
                        task.state.status == RecurringOccurrenceStatus.posted
                            ? '已入账'
                            : '已跳过',
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}

class RecurringRuleEditor extends StatefulWidget {
  const RecurringRuleEditor(this.store, {super.key, this.rule});
  final MoneyRepository store;
  final RecurringRule? rule;
  @override
  State<RecurringRuleEditor> createState() => _RecurringRuleEditorState();
}

class _RecurringRuleEditorState extends State<RecurringRuleEditor> {
  late final name = TextEditingController(text: widget.rule?.name ?? '');
  late final frequencyInput = TextEditingController(
    text: widget.rule == null
        ? '${DateTime.now().day}'
        : recurringFrequencyInput(widget.rule!.frequency).$2,
  );
  late int frequency = widget.rule == null
      ? 3
      : recurringFrequencyInput(widget.rule!.frequency).$1;
  late RecurringMode mode = widget.rule?.mode ?? RecurringMode.confirmation;
  late DateTime start = widget.rule?.startDate ?? DateTime.now();
  late DateTime? end = widget.rule?.endDate;
  late TimeOfDay time = widget.rule == null
      ? const TimeOfDay(hour: 9, minute: 0)
      : TimeOfDay(
          hour: widget.rule!.atMinutes ~/ 60,
          minute: widget.rule!.atMinutes % 60,
        );
  late EntryTemplate? template = widget.rule?.template;
  bool busy = false;
  bool _allowPop = false, _leaving = false;
  late final Object _initialValues;

  Object get _values => (
    name.text,
    frequencyInput.text,
    frequency,
    mode,
    DateUtils.dateOnly(start),
    end == null ? null : DateUtils.dateOnly(end!),
    time,
    template,
  );

  @override
  void initState() {
    super.initState();
    _initialValues = _values;
  }

  @override
  void dispose() {
    name.dispose();
    frequencyInput.dispose();
    super.dispose();
  }

  void _pop([bool? saved]) {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, saved);
    });
  }

  Future<void> _leave() async {
    if (busy || _leaving) return;
    _leaving = true;
    final discard =
        _values == _initialValues ||
        await showMoneyDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('放弃周期规则修改？'),
                content: const Text('尚未保存的规则名称、记账内容和计划设置将丢失。'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('继续编辑'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('放弃修改'),
                  ),
                ],
              ),
            ) ==
            true;
    if (mounted && discard) _pop();
    _leaving = false;
  }

  EntryTemplate _fixed(EntryTemplate source) => EntryTemplate(
    id: source.id,
    version: source.version,
    name: source.name,
    type: source.type,
    code: source.code,
    book: source.book ?? widget.store.data.visibleBooks.first,
    category: source.category,
    total: source.total,
    title: source.title,
    note: source.note,
    items: source.items,
    payments: source.payments.isEmpty
        ? [
            TemplatePayment(
              widget.store.data.defaultPaymentAccount(
                source.book ?? widget.store.data.visibleBooks.first,
              ),
            ),
          ]
        : source.payments,
  );

  Future<void> _content() async {
    final result = await Navigator.push<EntryTemplate>(
      context,
      MaterialPageRoute(
        builder: (_) => EntryEditor.editTemplate(
          widget.store,
          template: template,
          returnTemplate: true,
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() {
        template = _fixed(result);
        if (name.text.trim().isEmpty) {
          name.text = result.name;
        }
      });
    }
  }

  Future<void> _chooseTemplate() async {
    final available = widget.store.data.visibleTemplates;
    final id = await showChoices(
      context,
      title: '从交易模板复制',
      options: [for (final item in available) SheetOption(item.id, item.name)],
    );
    if (!mounted || id == null) return;
    final source = available.where((row) => row.id == id).firstOrNull;
    if (source != null) {
      setState(() {
        template = _fixed(source);
        if (name.text.trim().isEmpty) name.text = source.name;
      });
    }
  }

  Future<void> _pickDate(bool ending) async {
    final result = await showMoneyDatePicker(
      context: context,
      initialDate: ending ? end ?? start : start,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (mounted && result != null) {
      setState(() {
        if (ending) {
          end = result;
        } else {
          start = result;
        }
      });
    }
  }

  Future<void> _save() async {
    if (busy || template == null) return;
    setState(() => busy = true);
    final ok = await tryWrite(context, () async {
      final rule = RecurringRule(
        id: widget.rule?.id ?? newId(),
        version: widget.rule?.version ?? 0,
        name: name.text,
        template: template!,
        enabled: widget.rule?.enabled ?? true,
        mode: mode,
        startDate: start,
        endDate: end,
        atMinutes: time.hour * 60 + time.minute,
        utcOffsetMinutes:
            widget.rule?.utcOffsetMinutes ??
            DateTime.now().timeZoneOffset.inMinutes,
        frequency: parseRecurringFrequency(frequency, frequencyInput.text),
      );
      await widget.store.saveRecurringRule(rule);
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) _pop(true);
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: _allowPop,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(widget.rule == null ? '新建周期规则' : '编辑周期规则')),
      body: ReadingArea(
        child: ListView(
          padding: padding,
          children: [
            TextField(
              controller: name,
              enabled: !busy,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: '规则名称',
                hintText: '房租、会员订阅或工资',
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('记账内容'),
              subtitle: Text(
                template == null
                    ? '设置金额、分类、固定账本和账户'
                    : '${template!.name} · ${template!.total == null ? '金额待确认' : displayMoney(template!.total!, code: template!.code)}',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: busy ? null : _content,
            ),
            if (widget.store.data.visibleTemplates.isNotEmpty)
              TextButton(
                onPressed: busy ? null : _chooseTemplate,
                child: const Text('从交易模板复制'),
              ),
            Text('规则保存独立内容，后续修改手动模板不会改动规则。', style: context.small),
            const SizedBox(height: 20),
            DropdownButtonFormField<RecurringMode>(
              initialValue: mode,
              decoration: const InputDecoration(labelText: '入账方式'),
              items: [
                for (final value in RecurringMode.values)
                  DropdownMenuItem(value: value, child: Text(value.label)),
              ],
              onChanged: busy ? null : (value) => setState(() => mode = value!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: frequency,
              decoration: const InputDecoration(labelText: '重复周期'),
              items: [
                for (final (index, label) in const [
                  '每天',
                  '每隔 N 天',
                  '每周',
                  '每月',
                  '每年',
                ].indexed)
                  DropdownMenuItem(value: index, child: Text(label)),
              ],
              onChanged: busy
                  ? null
                  : (value) => setState(() {
                      frequency = value!;
                      frequencyInput.text = const [
                        '',
                        '1',
                        '1',
                        '1',
                        '1-1',
                      ][frequency];
                    }),
            ),
            if (frequency != 0)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: TextField(
                  key: const Key('recurring_frequency_input'),
                  controller: frequencyInput,
                  enabled: !busy,
                  decoration: InputDecoration(
                    labelText: const [
                      '',
                      '间隔天数',
                      '星期（周一为 1，周日为 7）',
                      '每月日期',
                      '每年日期（月-日）',
                    ][frequency],
                    helperText: const [
                      '',
                      '例如 10：从开始日期起每隔 10 天',
                      '例如 1,3,5：每周一、三、五',
                      '例如 1,15,末1：1 日、15 日和月末',
                      '例如 2-29,12-31；无该日期时跳过',
                    ][frequency],
                  ),
                ),
              ),
            if (frequency == 3)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '固定 31 日会跳过没有 31 日的月份；末1 为每月最后一天。',
                  style: context.small,
                ),
              ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('开始日期'),
              subtitle: Text(_date(start)),
              onTap: busy ? null : () => _pickDate(false),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('结束日期'),
              subtitle: Text(end == null ? '不设结束日期' : _date(end!)),
              onTap: busy ? null : () => _pickDate(true),
              trailing: end == null
                  ? null
                  : IconButton(
                      tooltip: '清除结束日期',
                      onPressed: busy ? null : () => setState(() => end = null),
                      icon: const Icon(Icons.clear),
                    ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('计划时刻'),
              subtitle: Text(time.format(context)),
              onTap: busy
                  ? null
                  : () async {
                      final result = await showMoneyTimePicker(
                        context: context,
                        initialTime: time,
                      );
                      if (mounted && result != null) {
                        setState(() => time = result);
                      }
                    },
            ),
            Text(
              '按规则保存时的固定时区计算。已生成的待处理事项保留当期内容；规则修改用于后续补齐。暂停期间停止补齐，恢复后会补齐遗漏事项。',
              style: context.small,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: busy || template == null ? null : _save,
              child: Text(busy ? '保存中…' : '保存规则'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}
