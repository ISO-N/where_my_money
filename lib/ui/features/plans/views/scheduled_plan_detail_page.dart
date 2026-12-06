import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/scheduled_transaction_rules.dart';
import '../../../core/widgets.dart';
import 'scheduled_occurrence_page.dart';
import 'scheduled_plan_form_page.dart';
import 'template_application_entry.dart';

/// Detail of one recurring plan with its lifecycle actions and pending rows.
class ScheduledPlanDetailPage extends StatefulWidget {
  const ScheduledPlanDetailPage({
    super.key,
    required this.store,
    required this.planId,
  });

  final LedgerStore store;
  final int planId;

  @override
  State<ScheduledPlanDetailPage> createState() =>
      _ScheduledPlanDetailPageState();
}

class _ScheduledPlanDetailPageState extends State<ScheduledPlanDetailPage> {
  ScheduledPlanView? _plan;
  String _currencyCode = 'CNY';
  List<ScheduledOccurrence> _pending = const <ScheduledOccurrence>[];
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final plan = await widget.store.scheduledPlans.findPlan(widget.planId);
    final pending = await widget.store.scheduledOccurrences
        .loadPendingOccurrences(planId: widget.planId);
    var currencyCode = 'CNY';
    if (plan != null) {
      final account = await widget.store.accounts.findAccount(
        plan.template.template.sourceAccountId,
      );
      currencyCode = account?.currency.code ?? 'CNY';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _plan = plan;
      _pending = pending;
      _currencyCode = currencyCode;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ScheduledPlanFormPage(
          store: widget.store,
          planId: widget.planId,
        ),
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
        await widget.store.scheduledPlans.setPlanPaused(widget.planId, false);
      } else {
        final confirmed = await confirmDestructive(
          context,
          title: '暂停计划',
          message: '暂停后到期的期次记为已跳过，不自动入账。'
              '已有待处理期次会保留，恢复后可继续处理。',
          confirmLabel: '暂停',
        );
        if (!confirmed) {
          return;
        }
        await widget.store.scheduledPlans.setPlanPaused(widget.planId, true);
      }
      await widget.store.scheduler.refreshTimer();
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
          message: '隐藏后该模板只从手动套用选择器移除，计划仍会自动入账，'
              '月历和调度不受影响。',
          confirmLabel: '隐藏',
        );
        if (!confirmed) {
          return;
        }
      }
      await widget.store.scheduledPlans.setPlanTemplateHidden(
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
      store: widget.store,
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
      message: '删除后将停止后续安排，尚未处理的期次变为已取消，'
          '已入账和已跳过的历史保留，计划模板会被移除。已入账流水不受影响。',
      confirmLabel: '删除',
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await widget.store.scheduler.runOnce();
      await widget.store.scheduledPlans.deletePlan(widget.planId);
      await widget.store.scheduler.refreshTimer();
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
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ScheduledOccurrencePage(
          store: widget.store,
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
            if (_plan != null)
              IconButton(
                key: const Key('planEdit'),
                tooltip: '编辑',
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined),
              ),
          ],
        ),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final plan = _plan;
    if (plan == null) {
      return const ErrorView(message: '计划不存在');
    }
    final template = plan.template.template;
    final currency =
        widget.store.currencies.find(_currencyCode) ??
        widget.store.currencies.find('CNY')!;
    final scheme = Theme.of(context).colorScheme;
    final header = <Widget>[
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(height: 8),
              Text(
                '${template.kind.label} · '
                '${ScheduledTransactionRules.describeRule(plan.plan.definition.rule)} · '
                '${ScheduledTransactionRules.timeLabel(plan.plan.definition.minuteOfDay)}',
              ),
              const SizedBox(height: 4),
              Text(
                '${formatLocalDate(plan.plan.definition.startDate)} 起'
                '${plan.plan.definition.endDate == null ? '，无结束日' : '，至 ${formatLocalDate(plan.plan.definition.endDate!)}'}'
                ' · ${plan.plan.definition.timezoneId}',
              ),
              const SizedBox(height: 12),
              InfoRow(
                label: template.kind == TransactionKind.transfer ? '转出' : '账户',
                value: plan.template.sourceAccountName,
              ),
              if (template.kind == TransactionKind.transfer)
                InfoRow(
                  label: '转入',
                  value: plan.template.destinationAccountName ?? '',
                ),
              InfoRow(
                label: '金额',
                value: Money.formatWithCode(
                  BigInt.from(template.amountMinor),
                  currency,
                ),
              ),
              if (template.destinationAmountMinor != null)
                InfoRow(
                  label: '实收',
                  value: '${template.destinationAmountMinor}',
                ),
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
      ),
      const SizedBox(height: 16),
      // Manual posting is the only primary action; pausing, hiding and
      // deleting live in the overflow menu and stay reachable.
      Row(
        children: <Widget>[
          Expanded(
            child: FilledButton.icon(
              key: const Key('planApplyManually'),
              onPressed: _applyManually,
              icon: const Icon(Icons.playlist_add),
              label: const Text('手动记账'),
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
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
            itemBuilder: (BuildContext context) =>
                <PopupMenuEntry<String>>[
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
          ),
        ],
      ),
      const SizedBox(height: 24),
      Text(
        '待处理期次（${_pending.length}）',
        style: Theme.of(context).textTheme.titleMedium,
      ),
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
        ),
    ];
    // Header rows stay materialised; pending rows are built on demand so a
    // long failure list costs nothing until it is scrolled into view.
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: header.length + _pending.length,
      itemBuilder: (BuildContext context, int index) {
        if (index < header.length) {
          return header[index];
        }
        final occurrence = _pending[index - header.length];
        return Card(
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
        );
      },
    );
  }

  String _messageOf(Object error) {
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
