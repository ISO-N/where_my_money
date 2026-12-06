import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/tag.dart';
import '../../../core/widgets.dart';

/// Shared grouped multi-select page for transaction tags.
///
/// Bookkeeping mode only offers available tags plus the transaction's own
/// hidden tags and enforces ten selections. History filtering mode shows every
/// tag, including hidden ones, and applies no selection limit.
///
/// [candidateIds] narrows the list to an explicit set, e.g. the tags already
/// referenced by a batch history selection.
class TagPickerPage extends StatefulWidget {
  const TagPickerPage({
    super.key,
    required this.store,
    required this.selectedIds,
    this.title = '选择标签',
    this.allowHiddenSelection = false,
    this.originalHiddenIds = const <int>{},
    this.candidateIds,
    this.maxSelection,
  });

  final LedgerStore store;
  final Set<int> selectedIds;
  final String title;
  final bool allowHiddenSelection;
  final Set<int> originalHiddenIds;

  /// When set, only these tag identities are offered (hidden ones included).
  final Set<int>? candidateIds;

  final int? maxSelection;

  /// Whether a tag passes the configured candidate range.
  bool _isCandidate(Tag tag) =>
      candidateIds == null || candidateIds!.contains(tag.id);

  @override
  State<TagPickerPage> createState() => _TagPickerPageState();
}

class _TagPickerPageState extends State<TagPickerPage> {
  late final Set<int> _selected = <int>{...widget.selectedIds};
  List<TagGroup> _groups = const <TagGroup>[];
  Map<int, List<Tag>> _tagsByGroup = const <int, List<Tag>>{};
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final summaries = await widget.store.tags.loadGroups();
      final tags = await widget.store.tags.loadTags();
      final visible = <Tag>[
        for (final tag in tags)
          if (widget._isCandidate(tag) &&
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
      setState(() {
        _groups = <TagGroup>[
          for (final summary in summaries)
            if (byGroup[summary.group.id] != null) summary.group,
        ];
        _tagsByGroup = byGroup;
        _loading = false;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  void _toggle(Tag tag) {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: <Widget>[
          TextButton(
            key: const Key('tagPickerConfirm'),
            onPressed: () => Navigator.of(context).pop(Set<int>.of(_selected)),
            child: const Text('确定'),
          ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '标签加载失败',
        onRetry: _load,
      );
    }
    if (_groups.isEmpty) {
      return const EmptyState(
        icon: Icons.sell_outlined,
        title: '还没有可用标签',
        message: '可在「设置 → 标签管理」中创建标签组和标签。',
      );
    }
    final max = widget.maxSelection;
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            max == null
                ? '已选 ${_selected.length} 个标签'
                : '已选 ${_selected.length} / $max',
            key: const Key('tagPickerCount'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        for (final group in _groups)
          ExpansionTile(
            key: Key('tagPickerGroup-${group.id}'),
            initiallyExpanded:
                widget.candidateIds != null ||
                _tagsByGroup[group.id]!.any(
                  (tag) => _selected.contains(tag.id),
                ),
            title: Text(group.name),
            subtitle: Text('${_tagsByGroup[group.id]!.length} 个标签'),
            children: <Widget>[
              for (final tag in _tagsByGroup[group.id]!)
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
                  subtitle: tag.hidden ? const Text('历史引用，可保留或移除') : null,
                ),
            ],
          ),
      ],
    );
  }
}
