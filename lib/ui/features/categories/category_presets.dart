import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/category_catalog.dart';
import '../../../domain/journal.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'category_management_view.dart';

class CategoryPresets extends StatelessWidget {
  const CategoryPresets({super.key, this.store, this.data});
  final MoneyRepository? store;
  final Journal? data;

  @override
  Widget build(BuildContext context) {
    final source = data ?? store?.data;
    final catalog = source?.categories;
    final tabs = <(CategoryType, List<CategoryGroup>, List<Category>)>[
      for (final type in CategoryType.values)
        (
          type,
          catalog?.groupsFor(type).toList() ??
              [
                for (final preset in presetCategories[type]!)
                  CategoryGroup(
                    id: 'preset/${type.name}/${preset.key}',
                    kind: switch (type) {
                      CategoryType.expense => LineKind.product,
                      CategoryType.income => LineKind.addition,
                      CategoryType.transfer => LineKind.transfer,
                    },
                    label: preset.label,
                    iconId: preset.iconId,
                    color: preset.color,
                    position: 0,
                  ),
              ],
          catalog?.categoriesFor(type).toList() ??
              [
                for (final preset in presetCategories[type]!)
                  for (final child in preset.children)
                    Category.seeded(
                      preset.label,
                      child.label,
                      child.iconId,
                      id: '${type.name}/${preset.key}/${child.key}',
                      groupId: 'preset/${type.name}/${preset.key}',
                      kind: switch (type) {
                        CategoryType.expense => LineKind.product,
                        CategoryType.income => LineKind.addition,
                        CategoryType.transfer => LineKind.transfer,
                      },
                      color: child.color,
                      parentIconId: preset.iconId,
                    ),
              ],
        ),
    ];
    return DefaultTabController(
      length: CategoryType.values.length,
      animationDuration: MoneyMotion.of(context, MoneyMotion.expand),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('分类管理'),
          actions: [
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => store == null
                      ? const Scaffold(body: Center(child: Text('请从首页进入分类管理')))
                      : CategoryManagementPage(store!),
                ),
              ),
              child: const Text('管理'),
            ),
          ],
        ),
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
                    for (final type in CategoryType.values)
                      Tab(text: type.label),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    for (final (type, groups, categories) in tabs)
                      ListView.separated(
                        key: PageStorageKey(type),
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemCount: groups.length,
                        itemBuilder: (context, index) {
                          final group = groups[index];
                          return _CategoryGroup(
                            group,
                            categories
                                .where((c) => c.groupId == group.id)
                                .toList(growable: false),
                          );
                        },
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
}

class _CategoryGroup extends StatelessWidget {
  const _CategoryGroup(this.group, this.children);
  final CategoryGroup group;
  final List<Category> children;

  @override
  Widget build(BuildContext context) => Paper(
    inset: const EdgeInsets.all(16),
    children: [
      Row(
        spacing: 12,
        children: [
          IconTile(
            categoryIcons[group.iconId],
            context.presetColor(group.color),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(group.label, style: strong.copyWith(fontSize: 17)),
            ),
          ),
          Text('${children.length} 项', style: context.small),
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
              for (final child in children)
                SizedBox(
                  width: bounds.maxWidth / columns,
                  child: Row(
                    spacing: 9,
                    children: [
                      Icon(
                        categoryIcons[child.iconId],
                        color: context.presetColor(child.color),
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
