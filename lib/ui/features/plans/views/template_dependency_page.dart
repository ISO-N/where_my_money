import 'package:material_ui/material_ui.dart';

import '../plans_deps.dart';
import '../../../../domain/models/template_dependency.dart';
import '../../../core/widgets.dart';
import 'template_application_entry.dart';
import 'template_detail_page.dart';
import '../../../core/motion.dart';

/// Opens the templates blocking a delete, starting at the referenced identity.
///
/// A single reference goes straight to its detail; several open a list so each
/// template stays distinguishable by id even when names repeat. The caller
/// reloads its own dependencies after this returns.
Future<void> openTemplateDependency(
  BuildContext context, {
  required PlansDeps deps,
  required TemplateDependency dependency,
}) async {
  if (dependency.items.isEmpty) {
    return;
  }
  if (dependency.items.length == 1) {
    final item = dependency.items.single;
    if (item.planId != null) {
      await _openPlan(context, deps, item.planId!);
      return;
    }
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => TemplateDetailPage(
          deps: deps,
          templateId: item.templateId,
          onApply: () => _apply(context, deps, item.templateId),
        ),
      ),
    );
    return;
  }
  await Navigator.of(context).push<void>(
    ledgerPageRoute<void>(
      builder: (BuildContext context) =>
          TemplateDependencyPage(deps: deps, dependency: dependency),
    ),
  );
}

/// Opens the plan owning one referenced template.
///
/// Cancelling the plan detail keeps the reference exactly as it was; the caller
/// reloads its own dependency list after this returns either way.
Future<void> _openPlan(BuildContext context, PlansDeps deps, int planId) async {
  await deps.navigation.openScheduledPlanDetail(context, planId);
}

Future<void> _apply(
  BuildContext context,
  PlansDeps deps,
  int templateId,
) async {
  final saved = await pushTemplateApplication(
    context,
    navigation: deps.navigation,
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
    required this.deps,
    required this.dependency,
  });

  final PlansDeps deps;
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
                  child: Text(item.name, overflow: TextOverflow.ellipsis),
                ),
                if (item.hidden) ...<Widget>[
                  const SizedBox(width: 8),
                  const HiddenBadge(),
                ],
              ],
            ),
            subtitle: Text(
              item.isPlanTemplate ? '${item.roleLabel} · 计划模板' : item.roleLabel,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              if (item.planId != null) {
                await _openPlan(context, deps, item.planId!);
                return;
              }
              await Navigator.of(context).push<void>(
                ledgerPageRoute<void>(
                  builder: (BuildContext context) => TemplateDetailPage(
                    deps: deps,
                    templateId: item.templateId,
                    onApply: () => _apply(context, deps, item.templateId),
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
