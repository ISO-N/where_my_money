import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/media/media_file_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/repositories/app_update_repository.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../../domain/repositories/custom_icon_repository.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/use_cases/generate_mock_data_use_case.dart';
import '../../../../domain/use_cases/scheduled_transaction_scheduler.dart';
import '../../../core/ledger_navigation.dart';
import '../../../../domain/models/exchange_rate_settings.dart';
import '../../../../domain/models/exchange_rate_source.dart';
import '../../../../domain/services/account_rules.dart';
import '../../../../domain/services/exchange_rate_sources.dart';
import '../../../core/layout.dart';
import '../../../core/selectors.dart';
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
  const SettingsPage({
    super.key,
    required this.settingsRepository,
    required this.updates,
    required this.scheduler,
    required this.mockData,
    required this.timeService,
    required this.schemaVersion,
    required this.tags,
    required this.categories,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    required this.navigation,
    this.debugTools,
  });

  final SettingsRepository settingsRepository;
  final AppUpdateRepository updates;
  final ScheduledTransactionScheduler scheduler;
  final GenerateMockDataUseCase mockData;
  final LedgerTimeService timeService;
  final int schemaVersion;
  final TagRepository tags;
  final CategoryRepository categories;
  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;
  final LedgerNavigation navigation;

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
    _viewModel = SettingsViewModel(
      settingsRepository: widget.settingsRepository,
      updates: widget.updates,
      scheduler: widget.scheduler,
    )..load();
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
            TagManagementPage(tags: widget.tags, navigation: widget.navigation),
      ),
    );
  }

  Future<void> _openAppUpdate() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) =>
            AppUpdatePage(updates: widget.updates),
      ),
    );
  }

  Future<void> _openMockData() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => DebugMockDataPage(
          mockData: widget.mockData,
          timeService: widget.timeService,
        ),
      ),
    );
  }

  Future<void> _openCategories() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => CategoryManagementPage(
          categories: widget.categories,
          icons: widget.icons,
          mediaFiles: widget.mediaFiles,
          picker: widget.picker,
          navigation: widget.navigation,
        ),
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
                            _exchangeRateCard(context),
                            const SizedBox(height: kSectionGap),
                            _systemCard(context),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _preferencesCard(context),
                            const SizedBox(height: kSectionGap),
                            _exchangeRateCard(context),
                          ],
                        ),
                      ),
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
                    _exchangeRateCard(context),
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

  /// Exchange rate source, refresh and network preferences.
  Widget _exchangeRateCard(BuildContext context) {
    final theme = Theme.of(context);
    final settings = _viewModel.rateSettings;
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _cardHeader(context, '汇率', Icons.currency_exchange),
          const Divider(height: 1),
          ListTile(
            key: const Key('settingsExchangeRateSource'),
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('汇率数据源'),
            subtitle: Text(
              ExchangeRateSources.displayNameOf(settings.sourceId),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickRateSource,
          ),
          const Divider(height: 1),
          SwitchListTile(
            key: const Key('settingsExchangeRateAutoUpdate'),
            secondary: const Icon(Icons.sync),
            title: const Text('打开汇率页时自动刷新'),
            subtitle: const Text('默认关闭。开启后只在打开汇率页时请求一次，失败不打断页面。'),
            value: settings.autoUpdate,
            onChanged: _viewModel.isLoading
                ? null
                : (bool value) => _viewModel.setRateSettings(
                    settings.copyWith(autoUpdate: value),
                  ),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('settingsExchangeRateCache'),
            leading: const Icon(Icons.hourglass_empty),
            title: const Text('汇率缓存'),
            subtitle: Text(_cacheLabel(settings.cacheExpirationSeconds)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickRateCache,
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('settingsExchangeRateProxy'),
            leading: const Icon(Icons.route_outlined),
            title: const Text('请求代理'),
            subtitle: Text(_proxyLabel(settings.proxy)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickRateProxy,
          ),
          const Divider(height: 1),
          SwitchListTile(
            key: const Key('settingsExchangeRateSkipTls'),
            secondary: const Icon(Icons.verified_user_outlined),
            title: const Text('跳过证书校验'),
            subtitle: const Text('默认关闭。开启后接受任何服务器证书，只在上游证书出问题时临时使用。'),
            value: settings.skipTlsVerify,
            onChanged: _viewModel.isLoading
                ? null
                : (bool value) => _viewModel.setRateSettings(
                    settings.copyWith(skipTlsVerify: value),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              '基准币固定为 CNY，不提供更改入口。刷新只请求数据源的固定地址，'
              '不携带任何账本数据。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _cacheLabel(int seconds) {
    if (seconds == 0) {
      return '缓存不过期（默认）';
    }
    if (seconds < 0) {
      return '禁用缓存，每次进入汇率页都刷新';
    }
    if (seconds % 86400 == 0) {
      return '${seconds ~/ 86400} 天后过期';
    }
    if (seconds % 3600 == 0) {
      return '${seconds ~/ 3600} 小时后过期';
    }
    return '$seconds 秒后过期';
  }

  String _proxyLabel(String proxy) {
    if (proxy == ExchangeRateProxy.none) {
      return '直连，不使用代理';
    }
    if (proxy == ExchangeRateProxy.system) {
      return '跟随系统代理（默认）';
    }
    return proxy;
  }

  Future<void> _pickRateSource() async {
    final settings = _viewModel.rateSettings;
    final picked = await Navigator.of(context)
        .push<ExchangeRateSourceDefinition>(
          ledgerPageRoute<ExchangeRateSourceDefinition>(
            builder: (BuildContext context) =>
                SearchablePickerScaffold<ExchangeRateSourceDefinition>(
                  title: '选择汇率数据源',
                  items: ExchangeRateSources.all,
                  searchKey: const Key('exchangeRateSourceSearch'),
                  hintText: '搜索数据源名称',
                  emptyTitle: '没有匹配的数据源',
                  emptyMessage: '换一个关键词，或清除搜索后查看全部数据源。',
                  matches:
                      (ExchangeRateSourceDefinition source, String query) =>
                          source.id.toLowerCase().contains(query) ||
                          source.displayName.toLowerCase().contains(query),
                  itemBuilder:
                      (
                        BuildContext context,
                        ExchangeRateSourceDefinition source,
                      ) {
                        return ListTile(
                          key: Key('exchangeRateSource_${source.id}'),
                          title: Text(source.displayName),
                          subtitle: Text(
                            source.isManual
                                ? '不发请求，只使用手工汇率'
                                : '${source.baseCurrency} 基准 · 官方公布',
                          ),
                          trailing: source.id == settings.sourceId
                              ? const Icon(Icons.check)
                              : null,
                          onTap: () => Navigator.of(context).pop(source),
                        );
                      },
                ),
          ),
        );
    if (picked == null || picked.id == settings.sourceId) {
      return;
    }
    await _viewModel.setRateSettings(settings.copyWith(sourceId: picked.id));
  }

  Future<void> _pickRateCache() async {
    final settings = _viewModel.rateSettings;
    const options = <(int, String)>[
      (0, '缓存不过期（默认）'),
      (3600, '1 小时后过期'),
      (86400, '1 天后过期'),
      (-1, '禁用缓存，每次进入汇率页都刷新'),
    ];
    final picked = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('汇率缓存'),
        children: <Widget>[
          for (final option in options)
            SimpleDialogOption(
              key: Key('exchangeRateCache_${option.$1}'),
              onPressed: () => Navigator.of(context).pop(option.$1),
              child: Row(
                children: <Widget>[
                  Icon(
                    option.$1 == settings.cacheExpirationSeconds
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(option.$2)),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || picked == settings.cacheExpirationSeconds) {
      return;
    }
    await _viewModel.setRateSettings(
      settings.copyWith(cacheExpirationSeconds: picked),
    );
  }

  Future<void> _pickRateProxy() async {
    final settings = _viewModel.rateSettings;
    final picked = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('请求代理'),
        children: <Widget>[
          SimpleDialogOption(
            key: const Key('exchangeRateProxySystem'),
            onPressed: () =>
                Navigator.of(context).pop(ExchangeRateProxy.system),
            child: const Text('跟随系统代理（默认）'),
          ),
          SimpleDialogOption(
            key: const Key('exchangeRateProxyNone'),
            onPressed: () => Navigator.of(context).pop(ExchangeRateProxy.none),
            child: const Text('直连，不使用代理'),
          ),
          SimpleDialogOption(
            key: const Key('exchangeRateProxyCustom'),
            onPressed: () => Navigator.of(context).pop('custom'),
            child: const Text('自定义代理地址'),
          ),
        ],
      ),
    );
    if (picked == null) {
      return;
    }
    if (picked != 'custom') {
      await _viewModel.setRateSettings(settings.copyWith(proxy: picked));
      return;
    }
    if (!mounted) {
      return;
    }
    final controller = TextEditingController(
      text: settings.proxy.startsWith('http') ? settings.proxy : 'http://',
    );
    final url = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('自定义代理地址'),
        content: TextField(
          key: const Key('exchangeRateProxyUrl'),
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '代理地址',
            hintText: 'http://127.0.0.1:8080',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('exchangeRateProxySave'),
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (url == null || url.isEmpty) {
      return;
    }
    await _viewModel.setRateSettings(settings.copyWith(proxy: url));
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
            subtitle: Text('版本 ${widget.schemaVersion}'),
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
