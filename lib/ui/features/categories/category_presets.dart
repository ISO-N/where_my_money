import 'package:material_ui/material_ui.dart';

import '../../../domain/presets.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/widgets.dart';

class CategoryPresets extends StatelessWidget {
  const CategoryPresets({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: CategoryType.values.length,
    animationDuration: MoneyMotion.of(context, MoneyMotion.expand),
    child: Scaffold(
      appBar: AppBar(title: const Text('预设分类')),
      body: ReadingArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: TabBar(
                labelStyle: strong,
                unselectedLabelStyle: strong.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                tabs: [
                  for (final type in CategoryType.values) Tab(text: type.label),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final type in CategoryType.values)
                    ListView.separated(
                      key: PageStorageKey(type),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemCount: presetCategories[type]!.length,
                      itemBuilder: (context, index) =>
                          _CategoryGroup(presetCategories[type]![index]),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CategoryGroup extends StatelessWidget {
  const _CategoryGroup(this.group);
  final CategoryPreset group;

  @override
  Widget build(BuildContext context) => Paper(
    inset: const EdgeInsets.all(16),
    children: [
      Row(
        spacing: 12,
        children: [
          IconTile(categoryIcons[group.iconId], presetColor(group.color)),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(group.label, style: strong.copyWith(fontSize: 17)),
            ),
          ),
          Text('${group.children.length} 项', style: small),
        ],
      ),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, bounds) {
          final step = MediaQuery.textScalerOf(context).scale(122);
          final columns = (bounds.maxWidth / step).floor().clamp(1, 4);
          return Wrap(
            runSpacing: 14,
            children: [
              for (final child in group.children)
                SizedBox(
                  width: bounds.maxWidth / columns,
                  child: Row(
                    spacing: 9,
                    children: [
                      Icon(
                        categoryIcons[child.iconId],
                        color: presetColor(child.color),
                        size: 24,
                      ),
                      Expanded(
                        child: Text(
                          child.label,
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}
