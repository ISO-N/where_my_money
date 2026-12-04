import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';

/// Placeholder for templates and scheduled plans, delivered by a later change.
class PlansPage extends StatelessWidget {
  const PlansPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('模板与计划')),
      body: const EmptyState(
        icon: Icons.event_repeat_outlined,
        title: '暂无模板与计划',
        message: '普通模板和周期计划将在后续版本提供。当前版本请从流水页记一笔。',
      ),
    );
  }
}
