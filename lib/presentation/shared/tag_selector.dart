import 'package:material_ui/material_ui.dart';

import '../../domain/entities/tag.dart';

class TagSelector extends StatelessWidget {
  const TagSelector({
    super.key,
    required this.keyPrefix,
    required this.tags,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    this.allowHiddenOptions = false,
    this.title = '标签',
    this.helpText = '隐藏标签不会出现在新选择中，但历史已绑定关系会保留。',
  });

  final String keyPrefix;
  final List<Tag> tags;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final bool enabled;
  final bool allowHiddenOptions;
  final String title;
  final String helpText;

  @override
  Widget build(BuildContext context) {
    final visible = tags
        .where(
          (tag) =>
              !tag.metadata.isDeleted &&
              (allowHiddenOptions ||
                  !tag.details.isHidden ||
                  selected.contains(tag.id)),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(helpText),
        const SizedBox(height: 6),
        if (visible.isEmpty)
          const Text('暂无可用标签。')
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final tag in visible)
                FilterChip(
                  key: Key('$keyPrefix-${tag.id}'),
                  label: Text(
                    tag.details.isHidden
                        ? '${tag.details.name}（已隐藏）'
                        : tag.details.name,
                  ),
                  selected: selected.contains(tag.id),
                  onSelected: enabled
                      ? (value) {
                          final next = {...selected};
                          if (value) {
                            next.add(tag.id);
                          } else {
                            next.remove(tag.id);
                          }
                          onChanged(Set.unmodifiable(next));
                        }
                      : null,
                ),
            ],
          ),
      ],
    );
  }
}
