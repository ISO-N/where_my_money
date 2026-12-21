import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/app_setting.dart';
import '../../../domain/entities/overview_layout.dart';
import '../../../domain/value_objects/overview_layout_policy.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/feedback.dart';
import '../../shared/local_preferences.dart';

class OverviewLayoutPage extends ConsumerWidget {
  const OverviewLayoutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('总览布局')),
    body: asyncContent(ref.watch(settingsProvider), (rows) {
      final preferences = LocalPreferences(rows);
      return _OverviewLayoutEditor(
        layout: preferences.overviewLayout,
        setting: preferences.overviewLayoutSetting,
      );
    }),
  );
}

class _OverviewLayoutEditor extends ConsumerStatefulWidget {
  const _OverviewLayoutEditor({required this.layout, required this.setting});

  final OverviewLayout layout;
  final AppSetting? setting;

  @override
  ConsumerState<_OverviewLayoutEditor> createState() =>
      _OverviewLayoutEditorState();
}

class _OverviewLayoutEditorState extends ConsumerState<_OverviewLayoutEditor> {
  late List<OverviewCardConfig> _cards;
  AppSetting? _setting;
  bool _dirty = false;
  String? _message;
  String? _validationMessage;

  @override
  void initState() {
    super.initState();
    _cards = widget.layout.completeForEditing().cards;
    _setting = widget.setting;
  }

  @override
  void didUpdateWidget(covariant _OverviewLayoutEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty &&
        (oldWidget.layout != widget.layout ||
            oldWidget.setting?.metadata.revision !=
                widget.setting?.metadata.revision)) {
      _cards = widget.layout.completeForEditing().cards;
      _setting = widget.setting;
    }
  }

  void _update(List<OverviewCardConfig> cards) {
    setState(() {
      _cards = cards;
      _dirty = true;
      _message = null;
      _validationMessage = null;
    });
  }

  void _toggle(int index, bool visible) {
    if (!visible) {
      final remaining = _cards.where(
        (card) => card.visible && card.id != _cards[index].id,
      );
      if (remaining.isEmpty) {
        setState(() {
          _validationMessage = '至少保留 1 张可见卡片，无法关闭最后一张。';
          _message = null;
        });
        return;
      }
    }
    final next = [..._cards];
    next[index] = next[index].copyWith(visible: visible);
    _update(next);
  }

  void _move(int index, int offset) {
    final target = index + offset;
    if (target < 0 || target >= _cards.length) return;
    final next = [..._cards];
    final moving = next.removeAt(index);
    next.insert(target, moving);
    _update(next);
  }

  void _restoreDefaults() {
    _update(const OverviewLayoutPolicy().defaults().cards);
  }

  Future<void> _save() async {
    final controller = ref.read(settingsControllerProvider.notifier);
    final layout = OverviewLayout(cards: _cards);
    final ok = await controller.save(
      'overview.layout',
      layout.toJson(),
      _setting,
    );
    if (!mounted) return;
    if (ok) {
      final latest = await ref
          .read(appSettingsRepositoryProvider)
          .get('overview.layout');
      if (!mounted) return;
      setState(() {
        _setting = latest;
        _dirty = false;
        _message = '已保存总览布局，总览页将按新顺序与显隐即时刷新。';
        _validationMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(settingsControllerProvider);
    return PageList(
      children: [
        const Text('总览布局保存在本地 app_settings 中，只影响展示顺序与显隐，不会修改账户、账单、余额或统计事实。'),
        const SizedBox(height: 8),
        for (var index = 0; index < _cards.length; index++)
          _card(context, index, _cards[index], state.busy),
        if (_validationMessage != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              _validationMessage!,
              key: const Key('overview-layout-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(_message!, key: const Key('overview-layout-message')),
          ),
        ],
        if (state.error != null) ErrorNotice(state.error!),
        if (state.busy) ...[
          const SizedBox(height: 9),
          const LinearProgressIndicator(key: Key('overview-layout-busy')),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('overview-layout-save'),
              onPressed: state.busy ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('保存总览布局'),
            ),
            OutlinedButton.icon(
              key: const Key('overview-layout-restore-defaults'),
              onPressed: state.busy ? null : _restoreDefaults,
              icon: const Icon(Icons.restore),
              label: const Text('恢复默认布局'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _card(
    BuildContext context,
    int index,
    OverviewCardConfig card,
    bool busy,
  ) => Card(
    key: Key('overview-layout-card-${card.id.wireName}'),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.id.label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      card.id.description,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                key: Key('overview-layout-toggle-${card.id.wireName}'),
                value: card.visible,
                onChanged: busy ? null : (value) => _toggle(index, value),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('overview-layout-up-${card.id.wireName}'),
                onPressed: busy || index == 0 ? null : () => _move(index, -1),
                icon: const Icon(Icons.arrow_upward),
                label: const Text('上移'),
              ),
              OutlinedButton.icon(
                key: Key('overview-layout-down-${card.id.wireName}'),
                onPressed: busy || index == _cards.length - 1
                    ? null
                    : () => _move(index, 1),
                icon: const Icon(Icons.arrow_downward),
                label: const Text('下移'),
              ),
              Text(
                '顺序 ${index + 1}/${_cards.length}',
                key: Key('overview-layout-order-${card.id.wireName}'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
