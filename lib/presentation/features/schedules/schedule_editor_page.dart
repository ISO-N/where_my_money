import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/entities/template.dart';
import '../../../domain/value_objects/ledger_validation.dart';
import '../../../domain/value_objects/revision.dart';
import '../../../domain/value_objects/schedule_rule.dart';
import '../../../domain/value_objects/template_commands.dart';
import '../../shared/date_picker_field.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/tag_selector.dart';
import '../templates/template_controller.dart';
import '../templates/template_formatting.dart';
import '../transactions/transaction_widgets.dart';

class ScheduleEditorPage extends ConsumerWidget {
  const ScheduleEditorPage({super.key, this.id});

  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => asyncContent(
    ref.watch(settingsProvider),
    (settings) {
      final preferences = LocalPreferences(settings);
      return asyncContent(ref.watch(accountsProvider), (accountRows) {
        return asyncContent(ref.watch(categoriesProvider), (categories) {
          return asyncContent(ref.watch(tagsProvider), (tags) {
            final templates =
                ref.watch(scheduledTemplatesProvider).asData?.value ?? const [];
            final old = id == null
                ? null
                : templates.where((row) => row.id == id).firstOrNull;
            if (id != null && old == null) {
              return Scaffold(
                appBar: AppBar(title: const Text('计划交易')),
                body: PageList(
                  children: [
                    const Text('计划模板不存在或已删除。'),
                    TextButton(
                      onPressed: () => context.go('/schedules'),
                      child: const Text('返回计划列表'),
                    ),
                  ],
                ),
              );
            }
            Widget form(Set<String> tagIds) => _ScheduleForm(
              key: ValueKey(
                old == null
                    ? 'new-schedule-editor'
                    : '${old.id}-${old.metadata.revision}',
              ),
              preferences: preferences,
              old: old,
              templates: templates,
              accounts: accountRows.map((row) => row.account).toList(),
              categories: categories,
              tags: tags,
              initialTagIds: tagIds,
            );
            if (old == null) return form(const {});
            return asyncContent(
              ref.watch(templateTagIdsProvider(old.id)),
              form,
              title: '计划交易',
            );
          });
        });
      }, title: '计划交易');
    },
    title: '计划交易',
  );
}

class _ScheduleForm extends ConsumerStatefulWidget {
  const _ScheduleForm({
    super.key,
    required this.preferences,
    required this.accounts,
    required this.categories,
    required this.templates,
    required this.tags,
    required this.initialTagIds,
    this.old,
  });

  final LocalPreferences preferences;
  final List<Account> accounts;
  final List<Category> categories;
  final List<Template> templates;
  final List<Tag> tags;
  final Set<String> initialTagIds;
  final Template? old;

  @override
  ConsumerState<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends ConsumerState<_ScheduleForm> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _counterAmount;
  late final TextEditingController _note;
  late final TextEditingController _timezone;
  late final TextEditingController _interval;
  late TransactionKind _kind;
  String? _accountId;
  String? _counterAccountId;
  String? _categoryId;
  late bool _hidden;
  late final Set<String> _tagIds = {...widget.initialTagIds};
  late LocalDate _startDate;
  LocalDate? _endDate;
  late TimeOfDay _time;
  late ScheduleFrequency _frequency;
  late Set<int> _weekdays;
  late Set<int> _monthDays;
  late int _yearMonth;
  late int _yearDay;
  late ScheduleMonthEndPolicy _monthEndPolicy;
  late ScheduleBackfillPolicy _backfillPolicy;
  PendingOccurrenceAction _pendingAction = PendingOccurrenceAction.keep;
  bool _dirty = false;
  Object? _localError;

  Template? get old => widget.old;

  List<Account> _accounts() => templateSelectableAccounts(
    widget.accounts,
    retainedIds: old?.details.accountIds ?? const {},
  );

  List<Category> _categories() => templateSelectableCategories(
    widget.categories,
    _kind,
    retainedId: old?.details.categoryId,
  );

  @override
  void initState() {
    super.initState();
    final details = old?.details;
    final rule = details?.scheduleRule;
    _kind = details?.transactionKind ?? TransactionKind.expense;
    _name = TextEditingController(text: details?.name ?? '');
    _note = TextEditingController(text: details?.note ?? '');
    final parser = const MoneyParser();
    _amount = TextEditingController(
      text: details == null ? '' : parser.format(details.amountMinor),
    );
    _counterAmount = TextEditingController(
      text: details?.counterAmountMinor == null
          ? ''
          : parser.format(details!.counterAmountMinor!),
    );
    _timezone = TextEditingController(
      text: details?.scheduleTimezone ?? widget.preferences.timezone,
    );
    final calendar = LedgerCalendar(
      details?.scheduleTimezone ?? widget.preferences.timezone,
    );
    final today = calendar.localDateAt(ref.read(clockProvider).nowMs);
    _startDate = rule?.startDate ?? today;
    _endDate = rule?.endDate;
    _time = TimeOfDay(hour: rule?.hour ?? 9, minute: rule?.minute ?? 0);
    _frequency = rule?.frequency ?? ScheduleFrequency.daily;
    _weekdays = rule?.weekdays.isNotEmpty == true
        ? {...rule!.weekdays}
        : {_startDate.weekday};
    _monthDays = rule?.monthDays.isNotEmpty == true
        ? {...rule!.monthDays}
        : {_startDate.day};
    _yearMonth = rule?.yearlyDates.firstOrNull?.month ?? _startDate.month;
    _yearDay = rule?.yearlyDates.firstOrNull?.day ?? _startDate.day;
    _monthEndPolicy = rule?.monthEndPolicy ?? ScheduleMonthEndPolicy.lastDay;
    _backfillPolicy = rule?.backfillPolicy ?? ScheduleBackfillPolicy.allDue;
    _interval = TextEditingController(
      text: rule?.intervalDays?.toString() ?? '1',
    );
    _hidden = details?.isHidden ?? false;
    _accountId =
        details?.accountId ??
        _accounts().where((row) => !row.details.isHidden).firstOrNull?.id;
    _counterAccountId = details?.counterAccountId;
    _categoryId =
        details?.categoryId ??
        _categories().where((row) => !row.details.isHidden).firstOrNull?.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _counterAmount.dispose();
    _note.dispose();
    _timezone.dispose();
    _interval.dispose();
    super.dispose();
  }

  void change(VoidCallback action) => setState(() {
    action();
    _dirty = true;
    _localError = null;
  });

  int _parse(String text) => const MoneyParser()
      .parse(text)
      .fold(success: (value) => value, failure: (error) => throw error);

  int _nextSortOrder() {
    var maximum = -1;
    for (final template in widget.templates) {
      if (template.details.sortOrder > maximum) {
        maximum = template.details.sortOrder;
      }
    }
    return maximum == maxInt64 ? maximum : maximum + 1;
  }

  ScheduleRule _buildRule() {
    int? intervalDays;
    if (_frequency == ScheduleFrequency.everyNDays) {
      intervalDays = int.tryParse(_interval.text.trim());
      if (intervalDays == null) {
        throw const ValidationFailure('请输入正整数间隔天数。', field: 'scheduleRule');
      }
    }
    return ScheduleRule(
      frequency: _frequency,
      hour: _time.hour,
      minute: _time.minute,
      weekdays: _frequency == ScheduleFrequency.weekly ? _weekdays : const {},
      monthDays: _frequency == ScheduleFrequency.monthly
          ? _monthDays
          : const {},
      yearlyDates: _frequency == ScheduleFrequency.yearly
          ? {YearMonthDay(_yearMonth, _yearDay)}
          : const {},
      intervalDays: intervalDays,
      monthEndPolicy: _monthEndPolicy,
      backfillPolicy:
          old?.details.scheduleRule?.backfillPolicy ?? _backfillPolicy,
      startDate: _startDate,
      endDate: _endDate,
    );
  }

  TemplateDetails _details() {
    final account = _accounts()
        .where((row) => row.id == _accountId)
        .firstOrNull;
    if (account == null) {
      throw const ValidationFailure('请选择有效账户。', field: 'account');
    }
    final counter = _kind == TransactionKind.transfer
        ? _accounts().where((row) => row.id == _counterAccountId).firstOrNull
        : null;
    final category = _categoryId;
    if (category == null) {
      throw const ValidationFailure('请选择二级分类。', field: 'category');
    }
    final rule = _buildRule();
    final timezone = _timezone.text.trim();
    final calendar = LedgerCalendar(timezone);
    return TemplateDetails(
      name: _name.text,
      templateKind: TemplateKind.scheduled,
      transactionKind: _kind,
      accountId: account.id,
      currencyCode: account.details.currencyCode,
      amountMinor: _parse(_amount.text),
      counterAccountId: _kind == TransactionKind.transfer ? counter?.id : null,
      counterCurrencyCode: _kind == TransactionKind.transfer
          ? counter?.details.currencyCode
          : null,
      counterAmountMinor: _kind == TransactionKind.transfer
          ? _parse(_counterAmount.text)
          : null,
      categoryId: category,
      note: _note.text,
      sortOrder: old?.details.sortOrder ?? _nextSortOrder(),
      isHidden: _hidden,
      scheduleEnabled: true,
      scheduleRule: rule,
      scheduleTimezone: timezone,
      startsAt: calendar.startOfDate(rule.startDate),
      endsAt: rule.endDate == null
          ? null
          : calendar.startOfDate(rule.endDate!.next) - 1,
      ruleVersion: old?.details.ruleVersion ?? 1,
      scannedThroughLocalDate: old?.details.scannedThroughLocalDate,
    );
  }

  Future<void> save() async {
    setState(() => _localError = null);
    final TemplateDetails details;
    try {
      details = _details();
    } on AppFailure catch (error) {
      setState(() => _localError = error);
      return;
    }
    final controller = ref.read(templateControllerProvider.notifier);
    final ok = old == null
        ? (await controller.create(details, tagIds: _tagIds)) != null
        : await controller.update(
            UpdateTemplate(
              id: old!.id,
              expectedRevision: Revision(old!.metadata.revision),
              details: details,
              pendingOccurrenceAction: _pendingAction,
              tagIds: _tagIds,
            ),
          );
    if (ok && mounted) {
      setState(() => _dirty = false);
      context.go('/schedules');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(templateControllerProvider);
    final accounts = _accounts();
    final categories = _categories();
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: Scaffold(
        appBar: AppBar(title: Text(old == null ? '新建计划' : '编辑计划')),
        body: PageList(
          children: [
            const Text(
              '按 IANA 时区与当地日历计算；夏令时不存在的时刻顺延，重复时刻取较早实例，整日不存在则记为 skipped。',
            ),
            TextField(
              key: const Key('schedule-name'),
              controller: _name,
              enabled: !state.busy,
              decoration: const InputDecoration(labelText: '计划名称'),
              onChanged: (_) => change(() {}),
            ),
            DropdownButtonFormField<TransactionKind>(
              key: ValueKey('schedule-kind-${_kind.name}'),
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '交易类型'),
              items: [
                for (final kind in const [
                  TransactionKind.income,
                  TransactionKind.expense,
                  TransactionKind.transfer,
                ])
                  DropdownMenuItem(
                    value: kind,
                    child: Text(transactionLabels[kind]!),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => change(() {
                      _kind = value!;
                      _categoryId = templateSelectableCategories(
                        widget.categories,
                        _kind,
                      ).firstOrNull?.id;
                      if (_kind != TransactionKind.transfer) {
                        _counterAccountId = null;
                      }
                    }),
            ),
            DropdownButtonFormField<String>(
              key: ValueKey('schedule-account-${_accountId ?? ''}'),
              initialValue: accounts.any((row) => row.id == _accountId)
                  ? _accountId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '账户 / 转出账户'),
              items: [
                for (final account in accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text(
                      '${account.details.name} · ${account.details.currencyCode}${account.details.isHidden ? '（已隐藏）' : ''}',
                    ),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => change(() => _accountId = value),
            ),
            if (_kind == TransactionKind.transfer)
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'schedule-counter-account-${_counterAccountId ?? ''}',
                ),
                initialValue: accounts.any((row) => row.id == _counterAccountId)
                    ? _counterAccountId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '转入账户'),
                items: [
                  for (final account in accounts)
                    DropdownMenuItem(
                      value: account.id,
                      child: Text(
                        '${account.details.name} · ${account.details.currencyCode}${account.details.isHidden ? '（已隐藏）' : ''}',
                      ),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _counterAccountId = value),
              ),
            TextField(
              key: const Key('schedule-amount'),
              controller: _amount,
              enabled: !state.busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: '原币金额 / 转出金额',
                helperText: '最多两位小数；转账必须非负。',
              ),
              onChanged: (_) => change(() {}),
            ),
            if (_kind == TransactionKind.transfer)
              TextField(
                key: const Key('schedule-counter-amount'),
                controller: _counterAmount,
                enabled: !state.busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: '转入原币金额'),
                onChanged: (_) => change(() {}),
              ),
            DropdownButtonFormField<String>(
              key: ValueKey(
                'schedule-category-${_kind.name}-${_categoryId ?? ''}',
              ),
              initialValue: categories.any((row) => row.id == _categoryId)
                  ? _categoryId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '二级分类'),
              items: [
                for (final category in categories)
                  DropdownMenuItem(
                    value: category.id,
                    child: Text(
                      templateCategoryLabel(widget.categories, category.id),
                    ),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => change(() => _categoryId = value),
            ),
            TagSelector(
              keyPrefix: 'schedule-tag',
              tags: widget.tags,
              selected: _tagIds,
              enabled: !state.busy,
              onChanged: (next) => change(() {
                _tagIds
                  ..clear()
                  ..addAll(next);
              }),
            ),
            TextField(
              key: const Key('schedule-note'),
              controller: _note,
              enabled: !state.busy,
              maxLength: 1000,
              minLines: 2,
              maxLines: null,
              decoration: const InputDecoration(labelText: '备注'),
              onChanged: (_) => change(() {}),
            ),
            const Divider(),
            Text('周期与时区', style: Theme.of(context).textTheme.titleMedium),
            TextField(
              key: const Key('schedule-timezone'),
              controller: _timezone,
              enabled: !state.busy,
              decoration: const InputDecoration(
                labelText: 'IANA 时区',
                helperText: '例如 Asia/Shanghai、America/New_York、Pacific/Apia。',
              ),
              onChanged: (_) => change(() {}),
            ),
            ListTile(
              key: const Key('schedule-start-date'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                '开始日期：${formatDate(_startDate, pattern: widget.preferences.dateFormat)}',
              ),
              subtitle: const Text('从该当地日期开始枚举；默认补记全部已到期日期。'),
              trailing: const Icon(Icons.calendar_month_outlined),
              onTap: state.busy
                  ? null
                  : () async {
                      final picked = await showLedgerDatePicker(
                        context,
                        initialDate: _startDate,
                        helpText: '选择计划开始日期',
                      );
                      if (picked != null && mounted) {
                        change(() => _startDate = picked);
                      }
                    },
            ),
            ListTile(
              key: const Key('schedule-end-date'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                '结束日期：${_endDate == null ? '不设结束' : formatDate(_endDate!, pattern: widget.preferences.dateFormat)}',
              ),
              subtitle: const Text('包含结束日期当天。'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_endDate != null)
                    TextButton(
                      key: const Key('clear-schedule-end-date'),
                      onPressed: state.busy
                          ? null
                          : () => change(() => _endDate = null),
                      child: const Text('清空'),
                    ),
                  const Icon(Icons.event_outlined),
                ],
              ),
              onTap: state.busy
                  ? null
                  : () async {
                      final picked = await showLedgerDatePicker(
                        context,
                        initialDate: _endDate ?? _startDate,
                        helpText: '选择计划结束日期',
                      );
                      if (picked != null && mounted) {
                        change(() => _endDate = picked);
                      }
                    },
            ),
            ListTile(
              key: const Key('schedule-time'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                '当地时间：${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
              ),
              subtitle: const Text('按计划时区解释，不按固定 24 小时累加。'),
              trailing: const Icon(Icons.schedule),
              onTap: state.busy
                  ? null
                  : () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _time,
                      );
                      if (picked != null && mounted) {
                        change(() => _time = picked);
                      }
                    },
            ),
            DropdownButtonFormField<ScheduleFrequency>(
              key: ValueKey('schedule-frequency-${_frequency.name}'),
              initialValue: _frequency,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '频率'),
              items: [
                for (final (value, label) in const [
                  (ScheduleFrequency.daily, '每日'),
                  (ScheduleFrequency.weekly, '每周'),
                  (ScheduleFrequency.monthly, '每月'),
                  (ScheduleFrequency.yearly, '每年'),
                  (ScheduleFrequency.everyNDays, '每 N 当地日'),
                ])
                  DropdownMenuItem(value: value, child: Text(label)),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => change(() => _frequency = value!),
            ),
            if (_frequency == ScheduleFrequency.weekly) ...[
              const Text('选择每周日期（可多选）'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var day = 1; day <= 7; day++)
                    FilterChip(
                      key: Key('schedule-weekday-$day'),
                      label: Text(weekStartLabel(day)),
                      selected: _weekdays.contains(day),
                      onSelected: state.busy
                          ? null
                          : (selected) => change(() {
                              if (selected) {
                                _weekdays.add(day);
                              } else {
                                _weekdays.remove(day);
                              }
                            }),
                    ),
                ],
              ),
            ],
            if (_frequency == ScheduleFrequency.monthly)
              DropdownButtonFormField<int>(
                key: ValueKey(
                  'schedule-month-day-${(_monthDays.toList()..sort()).join(',')}',
                ),
                initialValue: (_monthDays.toList()..sort()).first,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '每月日期'),
                items: [
                  for (final day in (<int>{
                    -1,
                    for (var value = 1; value <= 31; value++) value,
                    ..._monthDays,
                  }.toList()..sort()))
                    DropdownMenuItem(
                      value: day,
                      child: Text(_monthDayOptionLabel(day)),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _monthDays = {value!}),
              ),
            if (_frequency == ScheduleFrequency.yearly) ...[
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      key: ValueKey('schedule-year-month-$_yearMonth'),
                      initialValue: _yearMonth,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '月份'),
                      items: [
                        for (var month = 1; month <= 12; month++)
                          DropdownMenuItem(
                            value: month,
                            child: Text('$month 月'),
                          ),
                      ],
                      onChanged: state.busy
                          ? null
                          : (value) => change(() => _yearMonth = value!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      key: ValueKey('schedule-year-day-$_yearDay'),
                      initialValue: _yearDay,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '日期'),
                      items: [
                        for (var day = 1; day <= 31; day++)
                          DropdownMenuItem(value: day, child: Text('$day 日')),
                      ],
                      onChanged: state.busy
                          ? null
                          : (value) => change(() => _yearDay = value!),
                    ),
                  ),
                ],
              ),
            ],
            if (_frequency == ScheduleFrequency.everyNDays)
              TextField(
                key: const Key('schedule-interval-days'),
                controller: _interval,
                enabled: !state.busy,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '间隔当地日数 N',
                  helperText: '按计划时区的当地日历差取模，不按固定 N×24 小时计算。',
                ),
                onChanged: (_) => change(() {}),
              ),
            if (_frequency == ScheduleFrequency.monthly ||
                _frequency == ScheduleFrequency.yearly)
              DropdownButtonFormField<ScheduleMonthEndPolicy>(
                key: ValueKey('schedule-month-end-$_monthEndPolicy'),
                initialValue: _monthEndPolicy,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '月底规则'),
                items: const [
                  DropdownMenuItem(
                    value: ScheduleMonthEndPolicy.skip,
                    child: Text('短月跳过不存在日期'),
                  ),
                  DropdownMenuItem(
                    value: ScheduleMonthEndPolicy.lastDay,
                    child: Text('短月取当月最后一天'),
                  ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _monthEndPolicy = value!),
              ),
            if (old == null)
              DropdownButtonFormField<ScheduleBackfillPolicy>(
                key: ValueKey('schedule-backfill-$_backfillPolicy'),
                initialValue: _backfillPolicy,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '补记策略'),
                items: const [
                  DropdownMenuItem(
                    value: ScheduleBackfillPolicy.allDue,
                    child: Text('从开始日期补记全部到期项'),
                  ),
                  DropdownMenuItem(
                    value: ScheduleBackfillPolicy.fromCreation,
                    child: Text('仅从创建当天起补记'),
                  ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _backfillPolicy = value!),
              )
            else
              SwitchListTile(
                key: const Key('schedule-keep-pending'),
                contentPadding: EdgeInsets.zero,
                title: const Text('保留尚未执行的发生记录'),
                subtitle: const Text(
                  '关闭后，修改规则会把原有 pending / failed 发生标记为 skipped；已入账交易不受影响。',
                ),
                value: _pendingAction == PendingOccurrenceAction.keep,
                onChanged: state.busy
                    ? null
                    : (value) => change(
                        () => _pendingAction = value
                            ? PendingOccurrenceAction.keep
                            : PendingOccurrenceAction.skip,
                      ),
              ),
            SwitchListTile(
              key: const Key('schedule-hidden'),
              contentPadding: EdgeInsets.zero,
              title: const Text('隐藏计划'),
              subtitle: const Text('仅影响列表可见性；隐藏计划仍按规则运行。'),
              value: _hidden,
              onChanged: state.busy
                  ? null
                  : (value) => change(() => _hidden = value),
            ),
            if (state.busy) const LinearProgressIndicator(),
            if (_localError != null) ErrorNotice(_localError!),
            if (state.error != null) ErrorNotice(state.error!),
            FilledButton(
              key: const Key('save-schedule'),
              onPressed: state.busy ? null : save,
              child: Text(state.busy ? '正在保存…' : '保存计划'),
            ),
          ],
        ),
      ),
    );
  }
}

String _monthDayOptionLabel(int day) => switch (day) {
  -1 => '月末（当月最后一天）',
  < 0 => '倒数第 ${-day} 天',
  _ => '$day 日',
};
