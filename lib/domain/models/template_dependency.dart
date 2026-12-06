import 'transaction_template.dart';

/// One template that references a deleted or changed object.
class TemplateDependencyItem {
  const TemplateDependencyItem({
    required this.templateId,
    required this.name,
    required this.roles,
    required this.hidden,
    this.planId,
  });

  final int templateId;
  final String name;

  /// Plan owning the template, null for an ordinary template.
  ///
  /// The dependency entry opens the plan when it is set, so handling a plan
  /// reference never goes through the ordinary template editor.
  final int? planId;

  bool get isPlanTemplate => planId != null;

  /// Which sides or fields of the template reference the object.
  final Set<TemplateReferenceRole> roles;
  final bool hidden;

  /// Stable, readable label of the reference sides.
  String get roleLabel {
    final ordered = <TemplateReferenceRole>[
      for (final role in TemplateReferenceRole.values)
        if (roles.contains(role)) role,
    ];
    return ordered.map((role) => role.label).join('、');
  }
}

/// Why one or more templates currently block a change or a deletion.
///
/// [items] is a bounded sample for direct navigation; [totalCount] is the real
/// number of referencing templates, so a page never mistakes the sample for the
/// whole set. The items are identities, not display strings: two templates with
/// the same name stay distinguishable and every entry opens its own detail.
class TemplateDependency {
  const TemplateDependency({
    this.items = const <TemplateDependencyItem>[],
    this.totalCount = 0,
  });

  final List<TemplateDependencyItem> items;
  final int totalCount;

  bool get isEmpty => totalCount == 0;

  int get hiddenCount => items.where((item) => item.hidden).length;

  /// Human readable blockers for a delete confirmation.
  List<String> get blockers => <String>[
    for (final item in items)
      '${item.isPlanTemplate ? '计划' : '模板'}「${item.name}」'
          '${item.hidden ? '（已隐藏）' : ''}：${item.roleLabel}',
    if (totalCount > items.length) '另有 ${totalCount - items.length} 个引用项',
  ];
}
