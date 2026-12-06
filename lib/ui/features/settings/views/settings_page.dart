import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_management_page.dart';
import '../../tags/views/tag_management_page.dart';
import '../view_models/settings_view_model.dart';
import 'app_update_page.dart';

/// Ledger settings: category management and credit card display.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store});

  final LedgerStore store;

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
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            TagManagementPage(store: widget.store),
      ),
    );
  }

  Future<void> _openAppUpdate() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AppUpdatePage(store: widget.store),
      ),
    );
  }

  Future<void> _openCategories() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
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
        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: <Widget>[
              Card(
                child: Column(
                  children: <Widget>[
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
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: Text(
                        '信用卡列表显示',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    RadioGroup<CreditCardDisplay>(
                      groupValue: _viewModel.display,
                      onChanged: (CreditCardDisplay? value) {
                        if (value != null && !_viewModel.isLoading) {
                          _viewModel.setDisplay(value);
                        }
                      },
                      child: Column(
                        children: <Widget>[
                          for (final display in CreditCardDisplay.values)
                            RadioListTile<CreditCardDisplay>(
                              value: display,
                              title: Text(display.label),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: <Widget>[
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
                          : (bool value) =>
                                _viewModel.setAutoPostScheduled(value),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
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
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: <Widget>[
                    const ListTile(
                      leading: Icon(Icons.lock_outline),
                      title: Text('本地账本'),
                      subtitle: Text('账本保存在应用私有存储中，不参与系统自动备份，账本数据不会上传。'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('数据版本'),
                      subtitle: Text(
                        '版本 ${widget.store.database.schemaVersion}',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
