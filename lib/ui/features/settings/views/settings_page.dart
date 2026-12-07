import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_management_page.dart';
import '../../tags/views/tag_management_page.dart';
import '../view_models/settings_view_model.dart';
import 'app_update_page.dart';
import 'debug_mock_data_page.dart';

/// Ledger settings grouped into data dictionary, recording preferences and
/// system entries.
///
/// A compact window stacks the three cards; an expanded window puts the data
/// dictionary and the system card in the left column and the recording
/// preferences in the right one, so neither column is a stretched single card.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store, this.debugTools});

  final LedgerStore store;

  /// Whether the debug only entries are shown.
  ///
  /// Defaults to [kDebugMode]. The parameter exists so a widget test can assert
  /// both states: a test always runs in debug mode, so reading [kDebugMode]
  /// directly would make the release behaviour untestable.
  final bool? debugTools;

  bool get showsDebugTools => debugTools ?? kDebugMode;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final SettingsViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = SettingsViewModel(store: widget.store)..load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _openTags() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            TagManagementPage(store: widget.store),
      ),
    );
  }

  Future<void> _openAppUpdate() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => AppUpdatePage(store: widget.store),
      ),
    );
  }

  Future<void> _openMockData() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            DebugMockDataPage(store: widget.store),
      ),
    );
  }

  Future<void> _openCategories() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            CategoryManagementPage(store: widget.store),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        if (_viewModel.message != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            final message = _viewModel.message;
            _viewModel.clearMessage();
            if (message != null) {
              showMessage(context, message);
            }
          });
        }
        final expanded = Breakpoints.isExpanded(context);
        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: expanded
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _dictionaryCard(context),
                            const SizedBox(height: kSectionGap),
                            _systemCard(context),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: _preferencesCard(context)),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: <Widget>[
                    _dictionaryCard(context),
                    const SizedBox(height: kSectionGap),
                    _preferencesCard(context),
                    const SizedBox(height: kSectionGap),
                    _systemCard(context),
                  ],
                ),
        );
      },
    );
  }

  /// Card heading with the icon of the group.
  Widget _cardHeader(BuildContext context, String title, IconData icon) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
  }

  /// Category and tag management.
  Widget _dictionaryCard(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _cardHeader(context, '数据字典', Icons.menu_book_outlined),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('分类管理'),
            subtitle: const Text('两级收入、支出和转账分类'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openCategories,
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('settingsTags'),
            leading: const Icon(Icons.sell_outlined),
            title: const Text('标签管理'),
            subtitle: const Text('标签组、标签排序、隐藏与批量创建'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openTags,
          ),
        ],
      ),
    );
  }

  /// Draft saving, scheduled posting and the credit card amount choice.
  Widget _preferencesCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _cardHeader(context, '记账与显示偏好', Icons.tune),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '信用卡列表显示',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SegmentedButton<CreditCardDisplay>(
                    key: const Key('settingsCreditCardDisplay'),
                    showSelectedIcon: false,
                    segments: <ButtonSegment<CreditCardDisplay>>[
                      for (final display in CreditCardDisplay.values)
                        ButtonSegment<CreditCardDisplay>(
                          value: display,
                          label: Text(display.label),
                        ),
                    ],
                    selected: <CreditCardDisplay>{_viewModel.display},
                    onSelectionChanged: _viewModel.isLoading
                        ? null
                        : (Set<CreditCardDisplay> selection) =>
                              _viewModel.setDisplay(selection.single),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          SwitchListTile(
            key: const Key('settingsAutoSaveDraft'),
            secondary: const Icon(Icons.drafts_outlined),
            title: const Text('自动保存草稿'),
            subtitle: const Text('编辑中的流水、编辑表单和待提交列表自动保存，可继续或丢弃'),
            value: _viewModel.autoSaveDraft,
            onChanged: _viewModel.isLoading
                ? null
                : (bool value) => _viewModel.setAutoSaveDraft(value),
          ),
          const Divider(height: 1),
          SwitchListTile(
            key: const Key('settingsAutoPostScheduled'),
            secondary: const Icon(Icons.event_available_outlined),
            title: const Text('计划自动入账'),
            subtitle: const Text(
              '到期期次自动生成流水。关闭后到期期次记为已跳过，'
              '暂停单个计划仍会保留；打开后从开启时刻继续。',
            ),
            value: _viewModel.autoPostScheduled,
            onChanged: _viewModel.isLoading
                ? null
                : (bool value) => _viewModel.setAutoPostScheduled(value),
          ),
        ],
      ),
    );
  }

  /// Update entry plus the local storage facts of this install.
  Widget _systemCard(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _cardHeader(context, '系统与更新', Icons.system_update_outlined),
          const Divider(height: 1),
          ListTile(
            key: const Key('settingsAppUpdate'),
            leading: const Icon(Icons.system_update_outlined),
            title: const Text('版本与更新'),
            subtitle: Text(
              _viewModel.appVersion == null
                  ? '检查最新正式发布'
                  : '当前版本 ${_viewModel.appVersion}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openAppUpdate,
          ),
          const Divider(height: 1),
          const ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('本地账本'),
            subtitle: Text('账本保存在应用私有存储中，不参与系统自动备份，账本数据不会上传。'),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('数据版本'),
            subtitle: Text('版本 ${widget.store.database.schemaVersion}'),
          ),
          if (widget.showsDebugTools) ...<Widget>[
            const Divider(height: 1),
            ListTile(
              key: const Key('settingsMockData'),
              leading: const Icon(Icons.science_outlined),
              title: const Text('模拟数据'),
              subtitle: const Text('调试构建专用：批量生成流水以验证列表、账户与统计'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openMockData,
            ),
          ],
        ],
      ),
    );
  }
}
