import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../core/widgets.dart';
import '../view_models/templates_view_model.dart';
import 'template_application_entry.dart';
import 'template_detail_page.dart';
import 'template_form_page.dart';
import 'template_management_page.dart';

/// The 「模板与计划」 partition.
///
/// The ordinary template section is delivered; the plan section stays an
/// explicit not-delivered placeholder and offers no schedulable input.
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  late final TemplatesViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = TemplatesViewModel(store: widget.store);
    _viewModel.addListener(_onChanged);
    _viewModel.load();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onChanged);
    _viewModel.dispose();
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
        onRefresh: _viewModel.load,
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
            _planSection(context),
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
            leading: Icon(
              view.template.kind == TransactionKind.transfer
                  ? Icons.swap_horiz
                  : (view.template.kind == TransactionKind.income
                        ? Icons.south_west
                        : Icons.north_east),
            ),
            title: Text(view.template.name),
            subtitle: Text(_subtitleOf(view)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openDetail(view),
          ),
        ),
    ];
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

  Widget _planSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.event_repeat_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                Text('计划交易', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '周期计划、月历与到期补记将在后续版本提供，当前不能创建计划。'
              '记账请从流水页或用普通模板开始。',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
