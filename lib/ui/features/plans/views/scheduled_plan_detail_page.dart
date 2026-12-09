import 'package:material_ui/material_ui.dart';

import '../plans_deps.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/services/scheduled_date_calculator.dart';
import '../../../../domain/services/scheduled_transaction_rules.dart';
import '../../../core/async_part.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import 'scheduled_occurrence_page.dart';
import 'scheduled_plan_form_page.dart';
import 'template_application_entry.dart';
import '../../../core/motion.dart';

/// Detail of one recurring plan with its lifecycle actions and pending rows.
class ScheduledPlanDetailPage extends StatefulWidget {
  const ScheduledPlanDetailPage({
    super.key,
    required this.deps,
    required this.planId,
  });

  final PlansDeps deps;
  final int planId;

  @override
  State<ScheduledPlanDetailPage> createState() =>
      _ScheduledPlanDetailPageState();
}

/// Loaded plan, its pending rows and the currency of its source account.
typedef _ScheduledPlanDetailData = ({
  ScheduledPlanView plan,
  String currencyCode,
  List<ScheduledOccurrence> pending,
});

class _ScheduledPlanDetailPageState extends State<ScheduledPlanDetailPage> {
  AsyncPart<_ScheduledPlanDetailData> _part =
      const AsyncPart<_ScheduledPlanDetailData>.loading();
  bool _changed = false;

  ScheduledPlanView? get _plan => _part.value?.plan;

  String get _currencyCode => _part.value?.currencyCode ?? 'CNY';

  List<ScheduledOccurrence> get _pending =>
      _part.value?.pending ?? const <ScheduledOccurrence>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final plan = await widget.deps.scheduledPlans.findPlan(widget.planId);
      if (plan == null) {
        if (!mounted) {
          return;
        }
        setState(
          () => _part = _part.withFailure(
            LedgerFailure.notFound('计划不存在'),
            keepValue: false,
          ),
        );
        return;
      }
      final pending = await widget.deps.scheduledOccurrences
          .loadPendingOccurrences(planId: widget.planId);
      final account = await widget.deps.accounts.findAccount(
        plan.template.template.sourceAccountId,
      );
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<_ScheduledPlanDetailData>.ready((
          plan: plan,
          currencyCode: account?.currency.code ?? 'CNY',
          pending: pending,
        )),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) =>
            ScheduledPlanFormPage(deps: widget.deps, planId: widget.planId),
      ),
    );
    if (saved == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _togglePause() async {
    final plan = _plan;
    if (plan == null) {
      return;
    }
    try {
      if (plan.isPaused) {
        await widget.deps.scheduledPlans.setPlanPaused(widget.planId, false);
      } else {
        final confirmed = await confirmDestructive(
          context,
          title: '暂停计划',
          message:
              '暂停后到期的期次记为已跳过，不自动入账。'
              '已有待处理期次会保留，恢复后可继续处理。',
          confirmLabel: '暂停',
        );
        if (!confirmed) {
          return;
        }
        await widget.deps.scheduledPlans.setPlanPaused(widget.planId, true);
      }
      await widget.deps.scheduler.refreshTimer();
      _changed = true;
      await _load();
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, _messageOf(error));
      }
    }
  }

  Future<void> _toggleHidden() async {
    final plan = _plan;
    if (plan == null) {
      return;
    }
    final hidden = plan.template.template.hidden;
    try {
      if (!hidden) {
        final confirmed = await confirmDestructive(
          context,
          title: '隐藏计划模板',
          message:
              '隐藏后该模板只从手动套用选择器移除，计划仍会自动入账，'
              '月历和调度不受影响。',
          confirmLabel: '隐藏',
        );
        if (!confirmed) {
          return;
        }
      }
      await widget.deps.scheduledPlans.setPlanTemplateHidden(
        widget.planId,
        !hidden,
      );
      _changed = true;
      await _load();
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, _messageOf(error));
      }
    }
  }

  Future<void> _applyManually() async {
    final plan = _plan;
    if (plan == null) {
      return;
    }
    final saved = await pushTemplateApplication(
      context,
      navigation: widget.deps.navigation,
      templateId: plan.template.template.id,
    );
    if (saved == true && mounted) {
      showMessage(context, '流水已保存');
      _changed = true;
      await _load();
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirmDestructive(
      context,
      title: '删除计划',
      message:
          '删除后将停止后续安排，尚未处理的期次变为已取消，'
          '已入账和已跳过的历史保留，计划模板会被移除。已入账流水不受影响。',
      confirmLabel: '删除',
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await widget.deps.scheduler.runOnce();
      await widget.deps.scheduledPlans.deletePlan(widget.planId);
      await widget.deps.scheduler.refreshTimer();
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, _messageOf(error));
      }
    }
  }

  Future<void> _openOccurrence(ScheduledOccurrence occurrence) async {
    final changed = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => ScheduledOccurrencePage(
          deps: widget.deps,
          occurrenceId: occurrence.id,
        ),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('计划详情'),
          actions: <Widget>[
            if (_plan != null) ...<Widget>[
              IconButton(
                key: const Key('planEdit'),
                tooltip: '编辑',
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined),
              ),
              // Pausing, hiding and deleting are secondary: they live in the
              // overflow menu so the bottom area keeps one primary action.
              _overflowMenu(context),
            ],
          ],
        ),
        body: _body(context),
        bottomNavigationBar: _plan == null
            ? null
            : StickyActionBar(
                primary: FilledButton.icon(
                  key: const Key('planApplyManually'),
                  onPressed: _applyManually,
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('手动记账'),
                ),
              ),
      ),
    );
  }

  Widget _overflowMenu(BuildContext context) {
    final plan = _plan;
    if (plan == null) {
      return const SizedBox.shrink();
    }
    final template = plan.template.template;
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<String>(
      key: const Key('planOverflowMenu'),
      tooltip: '更多操作',
      onSelected: (String value) async {
        switch (value) {
          case 'pause':
            await _togglePause();
          case 'hidden':
            await _toggleHidden();
          case 'delete':
            await _delete();
        }
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          key: const Key('planTogglePause'),
          value: 'pause',
          child: Text(plan.isPaused ? '恢复计划' : '暂停计划'),
        ),
        PopupMenuItem<String>(
          key: const Key('planToggleHidden'),
          value: 'hidden',
          child: Text(template.hidden ? '恢复模板' : '隐藏模板'),
        ),
        PopupMenuItem<String>(
          key: const Key('planDelete'),
          value: 'delete',
          child: Row(
            children: <Widget>[
              Icon(Icons.delete_outline, color: scheme.error),
              const SizedBox(width: 8),
              Text('删除计划', style: TextStyle(color: scheme.error)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    return AsyncSection<_ScheduledPlanDetailData>(
      part: _part,
      isEmpty: false,
      onRetry: _load,
      fallbackMessage: '计划加载失败',
      child: Builder(builder: _buildLoadedBody),
    );
  }

  Widget _buildLoadedBody(BuildContext context) {
    final plan = _plan!;
    final template = plan.template.template;
    final currency =
        widget.deps.currencies.find(_currencyCode) ??
        widget.deps.currencies.find('CNY')!;
    final hero = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                plan.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            _StatusChip(plan: plan),
          ],
        ),
        const SizedBox(height: 12),
        AmountHeroCard(
          currency: currency,
          amount: BigInt.from(template.amountMinor),
          label: '计划金额',
        ),
      ],
    );
    final pending = _pendingSection(context, plan);
    final rules = _ruleCard(context, plan);
    final upcoming = _upcomingCard(context, plan);
    // Wide windows pair the rule details with the pending occurrences and the
    // next nominal dates, so both stay visible without scrolling past the other.
    if (Breakpoints.isExpanded(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 3,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 24),
              children: <Widget>[hero, const SizedBox(height: 16), rules],
            ),
          ),
          Expanded(
            flex: 2,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 24),
              children: <Widget>[pending, const SizedBox(height: 16), upcoming],
            ),
          ),
        ],
      );
    }
    // The pending occurrences sit right below the main card: they are the only
    // part of the page that asks for an action.
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        hero,
        const SizedBox(height: 16),
        pending,
        const SizedBox(height: 16),
        rules,
      ],
    );
  }

  /// Pending occurrences, built on demand so a long failure list stays cheap.
  Widget _pendingSection(BuildContext context, ScheduledPlanView plan) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('待处理期次（${_pending.length}）', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_pending.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '没有待处理期次。到期而尚未入账的期次会出现在这里，'
                '可以查看原因、修正引用后重试。',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else
          for (final occurrence in _pending)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                key: Key('planPending_${occurrence.id}'),
                leading: Icon(
                  occurrence.hasFailure ? Icons.error_outline : Icons.schedule,
                  color: occurrence.hasFailure ? scheme.error : null,
                ),
                title: Text('原定 ${formatLocalDate(occurrence.nominalDate)}'),
                subtitle: Text(
                  occurrence.hasFailure
                      ? occurrence.failureMessage ?? '等待入账'
                      : '等待入账',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openOccurrence(occurrence),
              ),
            ),
      ],
    );
  }

  /// Rule, schedule and template content in one elastic key and value card.
  Widget _ruleCard(BuildContext context, ScheduledPlanView plan) {
    final template = plan.template.template;
    final definition = plan.plan.definition;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            InfoRow(label: '类型', value: template.kind.label),
            InfoRow(
              label: '重复规则',
              value: ScheduledTransactionRules.describeRule(definition.rule),
            ),
            InfoRow(
              label: '入账时间',
              value: ScheduledTransactionRules.timeLabel(
                definition.minuteOfDay,
              ),
            ),
            InfoRow(
              label: '开始日期',
              value: formatLocalDate(definition.startDate),
            ),
            InfoRow(
              label: '结束日期',
              value: definition.endDate == null
                  ? '不设结束日期'
                  : formatLocalDate(definition.endDate!),
            ),
            InfoRow(label: '时区', value: definition.timezoneId),
            InfoRow(
              label: template.kind == TransactionKind.transfer ? '转出' : '账户',
              value: plan.template.sourceAccountName,
            ),
            if (template.kind == TransactionKind.transfer)
              InfoRow(
                label: '转入',
                value: plan.template.destinationAccountName ?? '',
              ),
            if (template.destinationAmountMinor != null)
              InfoRow(label: '实收', value: '${template.destinationAmountMinor}'),
            if (plan.template.categoryName != null)
              InfoRow(label: '分类', value: plan.template.categoryName!),
            if (plan.tags.isNotEmpty)
              InfoRow(
                label: '标签',
                value: plan.tags.map((tag) => tag.name).join('、'),
              ),
            if (template.note.isNotEmpty)
              InfoRow(label: '备注', value: template.note),
            if (template.hidden)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '模板已隐藏：只从手动套用选择器移除，计划仍会自动入账。',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The next nominal dates the rule matches, as a preview of what comes next.
  Widget _upcomingCard(BuildContext context, ScheduledPlanView plan) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final definition = plan.plan.definition;
    final now = widget.deps.timeService.deviceNow();
    final today = parseLocalDate(now.localDate);
    final dates = ScheduledDateCalculator.nominalDates(
      definition: definition,
      from: today,
      to: DateTime.utc(today.year + 1, today.month, today.day),
    ).take(5).toList();
    final time = ScheduledTransactionRules.timeLabel(definition.minuteOfDay);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('近期排期', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (dates.isEmpty)
                  Text(
                    '结束后不再产生新的期次。',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  )
                else
                  for (final date in dates)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.event_outlined,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              formatLocalDate(date),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            time,
                            style: withTabularFigures(
                              theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                if (plan.isPaused)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '计划已暂停：这些日期不会自动入账，恢复后从下一个到期日继续。',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _messageOf(Object error) {
    if (error is LedgerFailure) {
      return error.message;
    }
    if (error is Exception) {
      return error.toString().replaceFirst('Exception: ', '');
    }
    return '操作失败，请重试';
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.plan});

  final ScheduledPlanView plan;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = plan.isPaused ? '已暂停' : '启用中';
    final color = plan.isPaused ? scheme.outline : scheme.primary;
    return Chip(
      label: Text(label),
      labelStyle: TextStyle(color: color, fontSize: 12),
      side: BorderSide(color: color),
      visualDensity: VisualDensity.compact,
    );
  }
}
