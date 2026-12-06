import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../../domain/services/scheduled_transaction_rules.dart';
import '../../../core/widgets.dart';
import '../view_models/plans_view_model.dart';
import '../view_models/templates_view_model.dart';
import 'scheduled_calendar_page.dart';
import 'scheduled_plan_detail_page.dart';
import 'scheduled_plan_form_page.dart';
import 'template_application_entry.dart';
import 'template_detail_page.dart';
import 'template_form_page.dart';
import 'template_management_page.dart';

/// The 「模板与计划」 partition: ordinary templates and recurring plans.
///
/// The two collections stay separate identities: ordinary template maintenance
/// never touches a plan template, and a plan is always opened through its own
/// detail page.
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  late final TemplatesViewModel _viewModel;
  late final PlansViewModel _plans;

  @override
  void initState() {
    super.initState();
    _viewModel = TemplatesViewModel(store: widget.store);
    _plans = PlansViewModel(store: widget.store);
    _viewModel.addListener(_onChanged);
    _plans.addListener(_onChanged);
    _viewModel.load();
    _plans.load();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onChanged);
    _plans.removeListener(_onChanged);
    _viewModel.dispose();
    _plans.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TemplateFormPage(store: widget.store),
      ),
    );
    if (saved == true && mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _openDetail(TransactionTemplateView view) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => TemplateDetailPage(
          store: widget.store,
          templateId: view.template.id,
          onApply: () => _apply(view.template.id),
        ),
      ),
    );
    if (mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _apply(int templateId) async {
    final saved = await pushTemplateApplication(
      context,
      store: widget.store,
      templateId: templateId,
    );
    if (saved == true && mounted) {
      showMessage(context, '流水已保存');
    }
  }

  Future<void> _manage() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TemplateManagementPage(store: widget.store),
      ),
    );
    if (mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _createPlan() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            ScheduledPlanFormPage(store: widget.store),
      ),
    );
    if (saved == true && mounted) {
      await _plans.load();
    }
  }

  Future<void> _openPlan(ScheduledPlanView view) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ScheduledPlanDetailPage(
          store: widget.store,
          planId: view.plan.id,
        ),
      ),
    );
    if (mounted) {
      await _plans.load();
    }
  }

  Future<void> _openCalendar() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ScheduledCalendarPage(store: widget.store),
      ),
    );
    if (mounted) {
      await _plans.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('模板与计划'),
        actions: <Widget>[
          IconButton(
            key: const Key('templateManageEntry'),
            onPressed: _manage,
            icon: const Icon(Icons.tune),
            tooltip: '模板管理',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _viewModel.load();
          await _plans.load();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '普通模板',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  key: const Key('templateCreate'),
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: const Text('新建模板'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ..._templateSection(context),
            const SizedBox(height: 24),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '计划交易',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const Key('plansCalendarEntry'),
                  tooltip: '计划月历',
                  onPressed: _openCalendar,
                  icon: const Icon(Icons.calendar_month_outlined),
                ),
                TextButton.icon(
                  key: const Key('plansCreate'),
                  onPressed: _createPlan,
                  icon: const Icon(Icons.add),
                  label: const Text('新建计划'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ..._planSection(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _templateSection(BuildContext context) {
    if (_viewModel.isLoading) {
      return const <Widget>[
        SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_viewModel.error != null) {
      return <Widget>[
        SizedBox(
          height: 200,
          child: ErrorView(
            message: _viewModel.error!,
            onRetry: _viewModel.load,
          ),
        ),
      ];
    }
    if (_viewModel.isEmpty) {
      return <Widget>[
        SizedBox(
          height: 260,
          child: EmptyState(
            icon: Icons.bookmarks_outlined,
            title: '还没有普通模板',
            message: '把常用的收入、支出或转账字段保存成模板，'
                '之后核对预填内容再单独保存流水。',
            action: FilledButton.icon(
              key: const Key('templateCreateEmpty'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('新建模板'),
            ),
          ),
        ),
      ];
    }
    if (_viewModel.visibleTemplates.isEmpty) {
      return <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '所有模板都已隐藏。管理页仍可查看、恢复或删除它们。',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ];
    }
    return <Widget>[
      for (final view in _viewModel.visibleTemplates)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            key: Key('templateTile_${view.template.id}'),
            leading: Icon(_kindIcon(view.template.kind)),
            title: Text(view.template.name),
            subtitle: Text(_subtitleOf(view)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openDetail(view),
          ),
        ),
    ];
  }

  List<Widget> _planSection(BuildContext context) {
    if (_plans.isLoading) {
      return const <Widget>[
        SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_plans.error != null) {
      return <Widget>[
        SizedBox(
          height: 200,
          child: ErrorView(message: _plans.error!, onRetry: _plans.load),
        ),
      ];
    }
    final widgets = <Widget>[];
    if (_plans.pendingCount > 0) {
      widgets.add(
        Card(
          key: const Key('plansPendingBanner'),
          color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text('${_plans.pendingCount} 个期次待处理'),
            subtitle: const Text('查看原因、修正不可用引用后重试；其他期次不受影响。'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              final planId = _plans.firstPendingPlanId;
              if (planId == null) {
                return;
              }
              final view = _plans.plans
                  .where((candidate) => candidate.plan.id == planId)
                  .firstOrNull;
              if (view != null) {
                _openPlan(view);
              }
            },
          ),
        ),
      );
      widgets.add(const SizedBox(height: 8));
    }
    if (!_plans.autoPostEnabled) {
      widgets.add(
        Card(
          key: const Key('plansAutoPostDisabled'),
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '自动入账已关闭：到期期次会记为已跳过，不会生成流水。'
              '可以随时在设置中重新开启。',
            ),
          ),
        ),
      );
      widgets.add(const SizedBox(height: 8));
    }
    if (_plans.isEmpty) {
      widgets.add(
        SizedBox(
          height: 240,
          child: EmptyState(
            icon: Icons.event_repeat_outlined,
            title: '还没有周期计划',
            message: '为房租、工资或订阅设置周期、开始日和当地入账时间，'
                '应用会在运行期间按原定时刻自动补记。',
            action: FilledButton.icon(
              key: const Key('plansCreateEmpty'),
              onPressed: _createPlan,
              icon: const Icon(Icons.add),
              label: const Text('新建计划'),
            ),
          ),
        ),
      );
      return widgets;
    }
    for (final view in _plans.plans) {
      widgets.add(
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            key: Key('planTile_${view.plan.id}'),
            leading: Icon(_kindIcon(view.template.template.kind)),
            title: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    view.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (view.isPaused) ...<Widget>[
                  const SizedBox(width: 8),
                  Chip(
                    label: const Text('已暂停'),
                    labelStyle: const TextStyle(fontSize: 11),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
            subtitle: Text(
              '${ScheduledTransactionRules.describeRule(view.plan.definition.rule)} · '
              '${ScheduledTransactionRules.timeLabel(view.plan.definition.minuteOfDay)} · '
              '${view.template.sourceAccountName}'
              '${_plans.pendingCountOf(view.plan.id) == 0 ? '' : ' · 待处理 ${_plans.pendingCountOf(view.plan.id)}'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openPlan(view),
          ),
        ),
      );
    }
    return widgets;
  }

  String _subtitleOf(TransactionTemplateView view) {
    final template = view.template;
    final parts = <String>[
      template.kind.label,
      view.sourceAccountName,
      if (template.kind == TransactionKind.transfer &&
          view.destinationAccountName != null)
        '→ ${view.destinationAccountName}',
      if (view.tags.isNotEmpty)
        view.tags.map((tag) => tag.name).join('、'),
    ];
    return parts.join(' · ');
  }

  static IconData _kindIcon(TransactionKind kind) {
    return switch (kind) {
      TransactionKind.transfer => Icons.swap_horiz,
      TransactionKind.income => Icons.south_west,
      TransactionKind.expense => Icons.north_east,
      TransactionKind.adjustment => Icons.tune,
    };
  }
}
