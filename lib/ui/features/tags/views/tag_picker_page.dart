import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/tag_repository.dart';
import '../../../../domain/models/tag.dart';
import '../../../core/async_part.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/modals.dart';
import '../../../core/widgets.dart';

/// Opens the grouped tag multi-select in the modal layer.
///
/// A phone gets a draggable sheet, a wider window a centred dialog; the same
/// content serves the history filter, the forms and the batch actions.
Future<Set<int>?> showTagPicker(
  BuildContext context, {
  required TagRepository tags,
  required Set<int> selectedIds,
  String title = '选择标签',
  bool allowHiddenSelection = false,
  Set<int> originalHiddenIds = const <int>{},
  Set<int>? candidateIds,
  int? maxSelection,
}) {
  return showAdaptivePickerModal<Set<int>>(
    context: context,
    title: title,
    dialogKey: const Key('tagPickerDialog'),
    builder:
        (
          BuildContext context,
          VoidCallback close,
          ScrollController? scrollController,
        ) {
          return TagPickerContent(
            tags: tags,
            selectedIds: selectedIds,
            allowHiddenSelection: allowHiddenSelection,
            originalHiddenIds: originalHiddenIds,
            candidateIds: candidateIds,
            maxSelection: maxSelection,
            scrollController: scrollController,
          );
        },
  );
}

/// Content shared by the picker page and the picker modal.
class TagPickerContent extends StatefulWidget {
  const TagPickerContent({
    super.key,
    required this.tags,
    required this.selectedIds,
    this.allowHiddenSelection = false,
    this.originalHiddenIds = const <int>{},
    this.candidateIds,
    this.maxSelection,
    this.scrollController,
  });

  final TagRepository tags;
  final Set<int> selectedIds;
  final bool allowHiddenSelection;
  final Set<int> originalHiddenIds;
  final Set<int>? candidateIds;
  final int? maxSelection;
  final ScrollController? scrollController;

  @override
  State<TagPickerContent> createState() => _TagPickerContentState();
}

class _TagPickerContentState extends State<TagPickerContent> {
  final TextEditingController _searchController = TextEditingController();
  late final Set<int> _selected = <int>{...widget.selectedIds};
  AsyncPart<({List<TagGroup> groups, Map<int, List<Tag>> tagsByGroup})> _part =
      const AsyncPart<
        ({List<TagGroup> groups, Map<int, List<Tag>> tagsByGroup})
      >.loading();

  List<TagGroup> get _groups => _part.value?.groups ?? const <TagGroup>[];

  Map<int, List<Tag>> get _tagsByGroup =>
      _part.value?.tagsByGroup ?? const <int, List<Tag>>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isCandidate(Tag tag) =>
      widget.candidateIds == null || widget.candidateIds!.contains(tag.id);

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final summaries = await widget.tags.loadGroups();
      final tags = await widget.tags.loadTags();
      final visible = <Tag>[
        for (final tag in tags)
          if (_isCandidate(tag) &&
              (widget.allowHiddenSelection ||
                  !tag.hidden ||
                  widget.originalHiddenIds.contains(tag.id)))
            tag,
      ];
      final byGroup = <int, List<Tag>>{};
      for (final tag in visible) {
        byGroup.putIfAbsent(tag.groupId, () => <Tag>[]).add(tag);
      }
      if (!mounted) {
        return;
      }
      setState(
        () => _part =
            AsyncPart<
              ({List<TagGroup> groups, Map<int, List<Tag>> tagsByGroup})
            >.ready((
              groups: <TagGroup>[
                for (final summary in summaries)
                  if (byGroup[summary.group.id] != null) summary.group,
              ],
              tagsByGroup: byGroup,
            )),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  void _toggle(Tag tag) {
    selectionHaptic();
    setState(() {
      if (_selected.contains(tag.id)) {
        _selected.remove(tag.id);
        return;
      }
      final max = widget.maxSelection;
      if (max != null && _selected.length >= max) {
        showMessage(context, '最多选择 $max 个标签');
        return;
      }
      _selected.add(tag.id);
    });
  }

  String get _countLabel {
    final max = widget.maxSelection;
    return max == null
        ? '已选 ${_selected.length} 个标签'
        : '已选 ${_selected.length} / $max';
  }

  List<String> get _selectedLabels {
    final labels = <String>[];
    for (final group in _groups) {
      for (final tag in _tagsByGroup[group.id] ?? const <Tag>[]) {
        if (_selected.contains(tag.id)) {
          labels.add(tag.name);
        }
      }
    }
    return labels;
  }

  void _removeAt(int index) {
    final ids = <int>[];
    for (final group in _groups) {
      for (final tag in _tagsByGroup[group.id] ?? const <Tag>[]) {
        if (_selected.contains(tag.id)) {
          ids.add(tag.id);
        }
      }
    }
    if (index < ids.length) {
      setState(() => _selected.remove(ids[index]));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _searchController.text.trim().toLowerCase();
    final groups = <TagGroup>[
      for (final group in _groups)
        if (query.isEmpty ||
            (_tagsByGroup[group.id] ?? const <Tag>[]).any(
              (Tag tag) => tag.name.toLowerCase().contains(query),
            ))
          group,
    ];
    return AsyncSection<
      ({List<TagGroup> groups, Map<int, List<Tag>> tagsByGroup})
    >(
      part: _part,
      layout: StateLayout.compact,
      fallbackMessage: '标签加载失败',
      onRetry: _load,
      isEmpty: _groups.isEmpty,
      empty: const EmptyState(
        layout: StateLayout.compact,
        icon: Icons.sell_outlined,
        title: '还没有可用标签',
        message: '可在「设置 → 标签管理」中创建标签组和标签。',
      ),
      child: Column(
        key: const Key('tagPickerContent'),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              key: const Key('tagPickerSearch'),
              controller: _searchController,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜索标签',
                isDense: true,
              ),
              onChanged: (String value) => setState(() {}),
            ),
          ),
          SelectedChipsBar(labels: _selectedLabels, onRemove: _removeAt),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _countLabel,
                    key: const Key('tagPickerCount'),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: groups.isEmpty
                ? EmptyState(
                    layout: StateLayout.compact,
                    icon: Icons.search_off,
                    title: '没有匹配的标签',
                    message: '换一个关键词，或清除搜索后查看全部标签。',
                    action: TextButton.icon(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.clear),
                      label: const Text('清除搜索'),
                    ),
                  )
                : ListView(
                    controller: widget.scrollController,
                    padding: const EdgeInsets.only(bottom: 8),
                    children: <Widget>[
                      for (final group in groups)
                        ExpansionTile(
                          key: Key('tagPickerGroup-${group.id}'),
                          initiallyExpanded:
                              widget.candidateIds != null ||
                              (_tagsByGroup[group.id] ?? const <Tag>[]).any(
                                (Tag tag) => _selected.contains(tag.id),
                              ),
                          title: Text(group.name),
                          subtitle: Text(
                            '${_tagsByGroup[group.id]!.length} 个标签',
                          ),
                          children: <Widget>[
                            for (final tag in _tagsByGroup[group.id]!)
                              if (query.isEmpty ||
                                  tag.name.toLowerCase().contains(query))
                                CheckboxListTile(
                                  key: Key('tagPickerTag-${tag.id}'),
                                  value: _selected.contains(tag.id),
                                  onChanged: (_) => _toggle(tag),
                                  title: Row(
                                    children: <Widget>[
                                      Flexible(child: Text(tag.name)),
                                      if (tag.hidden) ...<Widget>[
                                        const SizedBox(width: 6),
                                        const HiddenBadge(),
                                      ],
                                    ],
                                  ),
                                  subtitle: tag.hidden
                                      ? const Text('历史引用，可保留或移除')
                                      : null,
                                ),
                          ],
                        ),
                    ],
                  ),
          ),
          StickyActionBar(
            primary: FilledButton(
              key: const Key('tagPickerConfirm'),
              onPressed: () =>
                  Navigator.of(context).pop(Set<int>.of(_selected)),
              child: const Text('确定'),
            ),
          ),
        ],
      ),
    );
  }
}
