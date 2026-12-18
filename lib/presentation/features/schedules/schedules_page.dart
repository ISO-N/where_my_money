import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account_snapshot.dart';
import '../../../domain/entities/template.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../templates/template_controller.dart';
import '../templates/template_formatting.dart';
import 'schedule_controller.dart';

enum _OccurrenceFilter { all, pending, applied, skipped, failed, cancelled }

extension on _OccurrenceFilter {
  OccurrenceStatus? get status => switch (this) {
    _OccurrenceFilter.all => null,
    _OccurrenceFilter.pending => OccurrenceStatus.pending,
    _OccurrenceFilter.applied => OccurrenceStatus.applied,
    _OccurrenceFilter.skipped => OccurrenceStatus.skipped,
    _OccurrenceFilter.failed => OccurrenceStatus.failed,
    _OccurrenceFilter.cancelled => OccurrenceStatus.cancelled,
  };

  String get label => switch (this) {
    _OccurrenceFilter.all => '全部状态',
    _OccurrenceFilter.pending => '待处理',
    _OccurrenceFilter.applied => '已入账',
    _OccurrenceFilter.skipped => '已跳过',
    _OccurrenceFilter.failed => '失败',
    _OccurrenceFilter.cancelled => '已取消',
  };
}

class SchedulesPage extends ConsumerStatefulWidget {
  const SchedulesPage({super.key});

  @override
  ConsumerState<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends ConsumerState<SchedulesPage> {
  bool _showHidden = false;
  bool _reordering = false;
  Object? _moveError;
  _OccurrenceFilter _filter = _OccurrenceFilter.all;

  Future<void> _move({
    required List<Template> all,
    required List<Template> visible,
    required Template row,
    required int offset,
  }) async {
    if (_reordering) return;
    final fromVisible = visible.indexWhere((item) => item.id == row.id);
    final toVisible = fromVisible + offset;
    if (fromVisible < 0 || toVisible < 0 || toVisible >= visible.length) return;
    final targetId = visible[toVisible].id;
    final ordered = [...all];
    final from = ordered.indexWhere((item) => item.id == row.id);
    final to = ordered.indexWhere((item) => item.id == targetId);
    if (from < 0 || to < 0) return;
    final moved = ordered.removeAt(from);
    ordered.insert(to, moved);
    setState(() {
      _reordering = true;
      _moveError = null;
    });
    final ok = await ref
        .read(templateControllerProvider.notifier)
        .reorder(ordered);
    if (!mounted) return;
    setState(() {
      _reordering = false;
      _moveError = ok ? null : ref.read(templateControllerProvider).error;
    });
  }

  Future<void> _delete(Template template) async {
    if (!await confirmAction(
          context,
          '删除计划模板？',
          '将取消“${template.details.name}”所有未执行的待处理/失败发生记录；已生成交易会继续作为独立账务事实保留。',
          confirm: '删除计划',
        ) ||
        !mounted) {
      return;
    }
    await ref.read(templateControllerProvider.notifier).delete(template);
  }

  @override
  Widget build(BuildContext context) {
    final nowMs = ref.watch(clockProvider).nowMs;
    return Scaffold(
      appBar: AppBar(title: const Text('计划交易')),
      body: asyncContent(ref.watch(settingsProvider), (settings) {
        final preferences = LocalPreferences(settings);
        return asyncContent(ref.watch(scheduledTemplatesProvider), (all) {
          return asyncContent(
            ref.watch(scheduleOccurrencesProvider(_filter.status)),
            (occurrences) {
              final visible = all
                  .where((row) => _showHidden || !row.details.isHidden)
                  .toList();
              final templateState = ref.watch(templateControllerProvider);
              final actionState = ref.watch(scheduleActionControllerProvider);
              final scanState = ref.watch(scheduleScanControllerProvider);
              final forecast =
                  ref.watch(scheduleForecastProvider).asData?.value ?? const [];
              final accounts =
                  ref.watch(accountsProvider).asData?.value ??
                  const <AccountWithBalance>[];
              final busy =
                  _reordering || templateState.busy || actionState.busy;
              final names = {
                for (final template in all) template.id: template.details.name,
              };
              return PageList(
                children: [
                  const Text('到期扫描在应用启动与回到前台时自动运行；枚举与入账分属独立事务，重复触发按发生键只入账一次。'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const Key('new-schedule'),
                        onPressed: busy
                            ? null
                            : () => context.push('/schedules/new'),
                        icon: const Icon(Icons.add),
                        label: const Text('新建计划'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('scan-schedules'),
                        onPressed: scanState.isLoading
                            ? null
                            : () => ref
                                  .read(scheduleScanControllerProvider.notifier)
                                  .scan(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('立即检查到期'),
                      ),
                    ],
                  ),
                  scanState.when(
                    data: (report) => Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '最近扫描：新增 ${report.occurrencesCreated} 条（待处理 ${report.pendingCreated}、跳过 ${report.skippedCreated}），本次入账 ${report.applied}、失败 ${report.failed}'
                        '${report.hasMore ? '；待枚举范围较大，下一次检查会继续推进水位' : ''}',
                        key: const Key('schedule-scan-report'),
                      ),
                    ),
                    loading: () => const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(),
                    ),
                    error: (error, _) => ErrorNotice(error),
                  ),
                  SwitchListTile(
                    key: const Key('show-hidden-schedules'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('显示隐藏计划'),
                    value: _showHidden,
                    onChanged: (value) => setState(() => _showHidden = value),
                  ),
                  if (templateState.error != null)
                    ErrorNotice(templateState.error!),
                  if (actionState.error != null)
                    ErrorNotice(actionState.error!),
                  if (_moveError != null) ErrorNotice(_moveError!),
                  const SizedBox(height: 8),
                  Text('计划列表', style: Theme.of(context).textTheme.titleLarge),
                  if (visible.isEmpty) const Text('暂无可见的计划模板。'),
                  for (var index = 0; index < visible.length; index++)
                    _scheduleCard(
                      template: visible[index],
                      all: all,
                      visible: visible,
                      index: index,
                      preferences: preferences,
                      accounts: accounts,
                      forecast: forecast,
                      nowMs: nowMs,
                      busy: busy,
                    ),
                  const SizedBox(height: 18),
                  Text('未来预测', style: Theme.of(context).textTheme.titleLarge),
                  const Text('未来预测仅按当前规则计算，不代表已经生成交易；实际执行见发生记录。'),
                  if (forecast.isEmpty) const Text('暂无可预测的未来发生。'),
                  for (final entry in forecast.take(20))
                    ListTile(
                      key: Key(
                        'forecast-${entry.template.id}-${entry.localDate}',
                      ),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_repeat),
                      title: Text(_forecastTime(entry, preferences)),
                      subtitle: Text(
                        '${entry.template.details.name}${entry.skipped ? ' · 预计整日无有效时刻' : ''}',
                      ),
                    ),
                  const SizedBox(height: 18),
                  Text('发生记录', style: Theme.of(context).textTheme.titleLarge),
                  const Text('可查看 failed / skipped 状态，并对失败项手动重试或跳过。'),
                  DropdownButtonFormField<_OccurrenceFilter>(
                    key: const Key('occurrence-status-filter'),
                    initialValue: _filter,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '状态筛选'),
                    items: [
                      for (final filter in _OccurrenceFilter.values)
                        DropdownMenuItem(
                          value: filter,
                          child: Text(filter.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _filter = value);
                    },
                  ),
                  if (occurrences.isEmpty) const Text('暂无符合条件发生记录。'),
                  for (final occurrence in occurrences)
                    _occurrenceCard(
                      occurrence,
                      names[occurrence.details.templateId] ?? '已删除模板',
                      preferences,
                      busy,
                    ),
                ],
              );
            },
          );
        });
      }),
    );
  }

  Widget _scheduleCard({
    required Template template,
    required List<Template> all,
    required List<Template> visible,
    required int index,
    required LocalPreferences preferences,
    required List<AccountWithBalance> accounts,
    required List<ScheduledForecastEntry> forecast,
    required int nowMs,
    required bool busy,
  }) {
    final details = template.details;
    final timezone = details.scheduleTimezone!;
    final rule = details.scheduleRule!;
    final today = LedgerCalendar(timezone).localDateAt(nowMs);
    final ended = rule.endDate != null && rule.endDate!.compareTo(today) < 0;
    final next = forecast
        .where((entry) => entry.template.id == template.id)
        .firstOrNull;
    final accountName = _accountName(accounts, details.accountId);
    return Card(
      key: Key('schedule-template-${template.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${details.name}${details.isHidden ? '（已隐藏）' : ''}'),
              subtitle: Text(
                '${scheduleRuleSummary(rule, timezone)}\n'
                '${templateTransactionSummary(template, hidden: preferences.hideAmounts, grouping: preferences.useGrouping)} · $accountName\n'
                '状态：${ended ? '已结束' : '进行中'} · 下次：${next == null ? '无未来发生' : _forecastTime(next, preferences)}',
              ),
              isThreeLine: true,
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  key: Key('edit-schedule-${template.id}'),
                  onPressed: busy
                      ? null
                      : () => context.push('/schedules/${template.id}/edit'),
                  child: const Text('编辑'),
                ),
                TextButton(
                  key: Key('toggle-schedule-hidden-${template.id}'),
                  onPressed: busy
                      ? null
                      : () => ref
                            .read(templateControllerProvider.notifier)
                            .setHidden(template, !details.isHidden),
                  child: Text(details.isHidden ? '显示' : '隐藏'),
                ),
                TextButton(
                  key: Key('delete-schedule-${template.id}'),
                  onPressed: busy ? null : () => _delete(template),
                  child: const Text('删除'),
                ),
                TextButton.icon(
                  key: Key('schedule-move-up-${template.id}'),
                  onPressed: busy || index == 0
                      ? null
                      : () => _move(
                          all: all,
                          visible: visible,
                          row: template,
                          offset: -1,
                        ),
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  label: const Text('上移'),
                ),
                TextButton.icon(
                  key: Key('schedule-move-down-${template.id}'),
                  onPressed: busy || index == visible.length - 1
                      ? null
                      : () => _move(
                          all: all,
                          visible: visible,
                          row: template,
                          offset: 1,
                        ),
                  icon: const Icon(Icons.arrow_downward, size: 18),
                  label: const Text('下移'),
                ),
              ],
            ),
            if (details.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '备注：${details.note}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _occurrenceCard(
    Occurrence occurrence,
    String templateName,
    LocalPreferences preferences,
    bool busy,
  ) {
    final details = occurrence.details;
    final status = details.status;
    final reason = occurrenceErrorLabel(details.lastErrorCode);
    final localTime = formatLocalDateTime(
      details.scheduledAt,
      details.timezoneName,
      dateFormat: preferences.dateFormat,
      includeSeconds: false,
    );
    return Card(
      key: Key('occurrence-${occurrence.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('$templateName · ${occurrenceStatusLabel(status)}'),
              subtitle: Text(
                '计划当地日期 ${details.scheduledLocalDate} · $localTime（${details.timezoneName}）\n'
                '槽位 ${details.slotKey} · 规则版本 ${details.ruleVersion} · 尝试 ${details.attemptCount} 次'
                '${reason.isEmpty ? '' : '\n原因：$reason'}',
              ),
              isThreeLine: true,
            ),
            if (status == OccurrenceStatus.failed ||
                status == OccurrenceStatus.pending)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (status == OccurrenceStatus.failed)
                    FilledButton.tonal(
                      key: Key('retry-occurrence-${occurrence.id}'),
                      onPressed: busy
                          ? null
                          : () => ref
                                .read(scheduleActionControllerProvider.notifier)
                                .retry(occurrence),
                      child: const Text('重试'),
                    ),
                  TextButton(
                    key: Key('skip-occurrence-${occurrence.id}'),
                    onPressed: busy
                        ? null
                        : () => ref
                              .read(scheduleActionControllerProvider.notifier)
                              .skip(occurrence),
                    child: const Text('跳过'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

String _forecastTime(
  ScheduledForecastEntry entry,
  LocalPreferences preferences,
) {
  final timezone = entry.template.details.scheduleTimezone!;
  if (entry.skipped) {
    return '${entry.localDate} · 整日无有效时刻（将跳过）';
  }
  return formatLocalDateTime(
    entry.scheduledAt,
    timezone,
    dateFormat: preferences.dateFormat,
    includeSeconds: false,
  );
}

String _accountName(List<AccountWithBalance> rows, String id) {
  for (final row in rows) {
    if (row.account.id == id) {
      return '${row.account.details.name} · ${row.account.details.currencyCode}';
    }
  }
  return '账户不可用';
}
