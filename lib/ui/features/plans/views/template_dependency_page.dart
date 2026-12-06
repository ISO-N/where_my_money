import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/template_dependency.dart';
import '../../../core/widgets.dart';
import 'scheduled_plan_detail_page.dart';
import 'template_application_entry.dart';
import 'template_detail_page.dart';

/// Opens the templates blocking a delete, starting at the referenced identity.
///
/// A single reference goes straight to its detail; several open a list so each
/// template stays distinguishable by id even when names repeat. The caller
/// reloads its own dependencies after this returns.
Future<void> openTemplateDependency(
  BuildContext context, {
  required LedgerStore store,
  required TemplateDependency dependency,
}) async {
  if (dependency.items.isEmpty) {
    return;
  }
  if (dependency.items.length == 1) {
    final item = dependency.items.single;
    if (item.planId != null) {
      await _openPlan(context, store, item.planId!);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => TemplateDetailPage(
          store: store,
          templateId: item.templateId,
          onApply: () => _apply(context, store, item.templateId),
        ),
      ),
    );
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => TemplateDependencyPage(
        store: store,
        dependency: dependency,
      ),
    ),
  );
}

/// Opens the plan owning one referenced template.
///
/// Cancelling the plan detail keeps the reference exactly as it was; the caller
/// reloads its own dependency list after this returns either way.
Future<void> _openPlan(
  BuildContext context,
  LedgerStore store,
  int planId,
) async {
  await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (BuildContext context) => ScheduledPlanDetailPage(
        store: store,
        planId: planId,
      ),
    ),
  );
}

Future<void> _apply(
  BuildContext context,
  LedgerStore store,
  int templateId,
) async {
  final saved = await pushTemplateApplication(
    context,
    store: store,
    templateId: templateId,
  );
  if (saved == true && context.mounted) {
    showMessage(context, '流水已保存');
  }
}

/// Full list of the templates that still reference one object.
class TemplateDependencyPage extends StatelessWidget {
  const TemplateDependencyPage({
    super.key,
    required this.store,
    required this.dependency,
  });

  final LedgerStore store;
  final TemplateDependency dependency;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('引用模板')),
      body: ListView.separated(
        itemCount: dependency.items.length + 1,
        separatorBuilder: (BuildContext context, int index) =>
            const Divider(height: 1),
        itemBuilder: (BuildContext context, int index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '共 ${dependency.totalCount} 个模板引用该对象，'
                '可逐个打开处理；返回后重新读取依赖。',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }
          final item = dependency.items[index - 1];
          return ListTile(
            key: Key('templateDependency_${item.templateId}'),
            title: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    item.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (item.hidden) ...<Widget>[
                  const SizedBox(width: 8),
                  const HiddenBadge(),
                ],
              ],
            ),
            subtitle: Text(
              item.isPlanTemplate
                  ? '${item.roleLabel} · 计划模板'
                  : item.roleLabel,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              if (item.planId != null) {
                await _openPlan(context, store, item.planId!);
                return;
              }
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => TemplateDetailPage(
                    store: store,
                    templateId: item.templateId,
                    onApply: () => _apply(context, store, item.templateId),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
