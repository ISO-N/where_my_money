import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/app_setting.dart';
import '../../../domain/entities/category.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/currency_field.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('设置')),
    body: asyncContent(ref.watch(settingsProvider), (rows) {
      final preferences = LocalPreferences(rows);
      return PageList(
        children: [
          ListTile(
            title: const Text('显示与账本偏好'),
            subtitle: Text('${preferences.currency} · ${preferences.timezone}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/preferences'),
          ),
          ListTile(
            key: const Key('settings-overview-layout'),
            title: const Text('总览布局'),
            subtitle: const Text('调整总览卡片顺序、显隐并支持恢复默认'),
            trailing: const Icon(Icons.dashboard_customize_outlined),
            onTap: () => context.push('/settings/overview-layout'),
          ),
          ListTile(
            key: const Key('settings-app-lock'),
            title: const Text('应用锁与隐私保护'),
            subtitle: const Text('PIN 码、生物识别、后台自动锁定与防截屏'),
            trailing: const Icon(Icons.lock_outline),
            onTap: () => context.push('/settings/app-lock'),
          ),
          ListTile(
            title: const Text('分类管理'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/categories'),
          ),
          ListTile(
            key: const Key('settings-tags'),
            title: const Text('标签管理'),
            subtitle: const Text('维护扁平标签、隐藏与同级排序，查看引用状态'),
            trailing: const Icon(Icons.sell_outlined),
            onTap: () => context.push('/settings/tags'),
          ),
          ListTile(
            key: const Key('settings-templates'),
            title: const Text('普通模板'),
            subtitle: const Text('维护常用记账模板，并一键加载为待确认草稿'),
            trailing: const Icon(Icons.bookmarks_outlined),
            onTap: () => context.push('/templates'),
          ),
          ListTile(
            key: const Key('settings-schedules'),
            title: const Text('计划交易'),
            subtitle: const Text('周期规则、未来预测、到期补记与失败/跳过处理'),
            trailing: const Icon(Icons.event_repeat),
            onTap: () => context.push('/schedules'),
          ),
          ListTile(
            key: const Key('settings-data'),
            title: const Text('数据管理'),
            subtitle: const Text('数据量、全量清空、CSV 导出、完整备份、空库恢复与完整性诊断'),
            trailing: const Icon(Icons.folder_copy_outlined),
            onTap: () => context.push('/settings/data'),
          ),
          ListTile(
            key: const Key('settings-exchange-rates'),
            title: const Text('手工报价管理'),
            subtitle: const Text('本地离线汇率；缺失报价时总览与统计会标明已折算部分'),
            trailing: const Icon(Icons.currency_exchange),
            onTap: () => context.push('/settings/exchange-rates'),
          ),
          ListTile(
            title: const Text('SQLite 引擎版本'),
            subtitle: SelectableText(
              ref.watch(appBootstrapProvider).asData?.value.sqliteVersion ??
                  '正在读取',
            ),
          ),
          ListTile(
            key: const Key('settings-edit-scope'),
            title: const Text('交易可编辑范围'),
            subtitle: Text('${preferences.editScope.label} · 对单笔、批量、迁移与清理统一生效'),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () => context.push('/settings/edit-scope'),
          ),
          ListTile(
            title: const Text('余额一致性检查'),
            trailing: const Icon(Icons.fact_check_outlined),
            onTap: () => context.push('/settings/balance-check'),
          ),
          const ListTile(
            title: Text('本地账本'),
            subtitle: Text('默认币种仅为显示偏好，不改变账户原币或自动折算余额。'),
          ),
        ],
      );
    }),
  );
}

class PreferencesPage extends ConsumerWidget {
  const PreferencesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      asyncContent(ref.watch(settingsProvider), (rows) {
        final preferences = LocalPreferences(rows);
        return asyncContent(ref.watch(accountsProvider), (accountRows) {
          return asyncContent(ref.watch(categoriesProvider), (categories) {
            return _PreferencesForm(
              preferences: preferences,
              accounts: accountRows.map((row) => row.account).toList(),
              categories: categories,
            );
          });
        });
      }, title: '本地偏好');
}

class _PreferencesForm extends ConsumerStatefulWidget {
  const _PreferencesForm({
    required this.preferences,
    required this.accounts,
    required this.categories,
  });
  final LocalPreferences preferences;
  final List<Account> accounts;
  final List<Category> categories;
  @override
  ConsumerState<_PreferencesForm> createState() => _PreferencesFormState();
}

class _PreferencesFormState extends ConsumerState<_PreferencesForm> {
  late final _timezone = TextEditingController(
    text: widget.preferences.timezone,
  );
  late AppSetting? _timezoneRevision =
      widget.preferences.settings['ledger.timezone'];
  bool _dirty = false;
  @override
  void didUpdateWidget(covariant _PreferencesForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty) {
      _timezone.text = widget.preferences.timezone;
      _timezoneRevision = widget.preferences.settings['ledger.timezone'];
    }
  }

  @override
  void dispose() {
    _timezone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = widget.preferences;
    final state = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    Future<void> saveUi(Map<String, Object?> change) async {
      await controller.save('ui.preferences', {
        ...preferences.ui,
        ...change,
      }, preferences.settings['ui.preferences']);
    }

    Future<void> saveFormat(Map<String, Object?> change) async {
      await controller.save('format.preferences', {
        ...preferences.format,
        ...change,
      }, preferences.settings['format.preferences']);
    }

    Future<void> saveDefaultScope({
      required Set<String>? accountIds,
      required Set<String> excludedCategoryIds,
    }) async {
      final sortedAccounts = accountIds == null
          ? null
          : (accountIds.toList()..sort());
      final sortedExcluded = excludedCategoryIds.toList()..sort();
      await controller.save('reports.default_scope', {
        'accountIds': sortedAccounts,
        'excludedCategoryIds': sortedExcluded,
      }, preferences.settings['reports.default_scope']);
    }

    final liveAccounts =
        widget.accounts.where((account) => account.kind == 'leaf').toList()
          ..sort((a, b) {
            final order = a.details.sortOrder.compareTo(b.details.sortOrder);
            return order != 0
                ? order
                : a.details.name.compareTo(b.details.name);
          });
    final savedAccountScope = preferences.defaultAccountIds;
    final selectedAccounts = {
      for (final account in liveAccounts)
        if (savedAccountScope == null
            ? account.details.includeInStatistics
            : savedAccountScope.contains(account.id))
          account.id,
    };
    final excludedCategories = preferences.defaultExcludedCategoryIds;
    final categoryRoots =
        widget.categories
            .where(
              (category) =>
                  category.details.parentId == null &&
                  category.details.kind != CategoryKind.transfer,
            )
            .toList()
          ..sort((a, b) {
            final kind = a.details.kind.index.compareTo(b.details.kind.index);
            if (kind != 0) return kind;
            final order = a.details.sortOrder.compareTo(b.details.sortOrder);
            return order != 0
                ? order
                : a.details.name.compareTo(b.details.name);
          });
    List<Category> childrenOf(String rootId) =>
        widget.categories
            .where((category) => category.details.parentId == rootId)
            .toList()
          ..sort((a, b) {
            final order = a.details.sortOrder.compareTo(b.details.sortOrder);
            return order != 0
                ? order
                : a.details.name.compareTo(b.details.name);
          });

    final dateFormats = {
      ...supportedDateFormats,
      preferences.dateFormat,
    }.toList();
    final sampleDate = LocalDate(2024, 2, 29);

    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('本地偏好')),
        body: PageList(
          children: [
            const Text('币种、主题、格式与默认统计范围选择后立即按 CAS 保存；时区编辑后单独保存。'),
            CurrencyField(
              key: ValueKey('display-${preferences.currency}'),
              value: preferences.currency,
              label: '默认显示币种',
              onChanged: state.busy
                  ? null
                  : (value) => controller.save(
                      'display.currency',
                      value,
                      preferences.settings['display.currency'],
                    ),
            ),
            TextField(
              key: const Key('preferences-timezone'),
              controller: _timezone,
              enabled: !state.busy,
              decoration: const InputDecoration(
                labelText: '账本 IANA 时区',
                helperText: '例如 Asia/Shanghai。仅改变当地日期解释，不改写交易发生时刻。',
                helperMaxLines: 4,
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            OutlinedButton(
              key: const Key('save-timezone'),
              onPressed: state.busy
                  ? null
                  : () async {
                      if (await controller.save(
                            'ledger.timezone',
                            _timezone.text.trim(),
                            _timezoneRevision,
                          ) &&
                          mounted) {
                        setState(() {
                          _dirty = false;
                          _timezoneRevision =
                              widget.preferences.settings['ledger.timezone'];
                        });
                      }
                    },
              child: const Text('保存账本时区'),
            ),
            SwitchListTile(
              key: const Key('hide-amounts'),
              contentPadding: EdgeInsets.zero,
              title: const Text('隐藏金额'),
              value: preferences.hideAmounts,
              onChanged: state.busy
                  ? null
                  : (value) => saveUi({'hideAmounts': value}),
            ),
            DropdownButtonFormField<String>(
              key: ValueKey('theme-${preferences.themeMode}'),
              initialValue: preferences.themeMode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '主题'),
              items: const [
                DropdownMenuItem(value: 'system', child: Text('跟随系统')),
                DropdownMenuItem(value: 'light', child: Text('浅色')),
                DropdownMenuItem(value: 'dark', child: Text('深色')),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => saveUi({'themeMode': value}),
            ),
            if (state.error != null) ErrorNotice(state.error!),
            const Divider(height: 36),
            Text('日期与数字格式', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('date-format-${preferences.dateFormat}'),
              initialValue: preferences.dateFormat,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '日期格式'),
              items: [
                for (final format in dateFormats)
                  DropdownMenuItem(
                    value: format,
                    child: Text(
                      formatDate(sampleDate, pattern: format),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => saveFormat({'dateFormat': value}),
            ),
            SwitchListTile(
              key: const Key('use-grouping'),
              contentPadding: EdgeInsets.zero,
              title: const Text('数字分组'),
              subtitle: const Text('开启时金额显示为 1,234.56；关闭时显示为 1234.56'),
              value: preferences.useGrouping,
              onChanged: state.busy
                  ? null
                  : (value) => saveFormat({'useGrouping': value}),
            ),
            DropdownButtonFormField<int>(
              key: ValueKey('week-starts-on-${preferences.weekStartsOn}'),
              initialValue: preferences.weekStartsOn,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '每周起始日'),
              items: [
                for (var day = 1; day <= 7; day++)
                  DropdownMenuItem(
                    value: day,
                    child: Text(
                      '${weekStartLabel(day)}（$day）',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => saveFormat({'weekStartsOn': value}),
            ),
            const SizedBox(height: 6),
            Text(
              '格式预览：${formatDate(sampleDate, pattern: preferences.dateFormat)} · ${preferences.useGrouping ? '1,234.56' : '1234.56'} · 周视图从${weekStartLabel(preferences.weekStartsOn)}开始',
              key: const Key('format-preview'),
            ),
            const Divider(height: 36),
            Text('默认统计范围', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            const Text(
              '该范围在总览与统计未手动覆盖时生效。账户是否隐藏（is_hidden）与是否计入统计（include_in_statistics）相互独立，不会互相推导。',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('pref-accounts-none'),
                  onPressed: state.busy
                      ? null
                      : () => saveDefaultScope(
                          accountIds: const {},
                          excludedCategoryIds: excludedCategories,
                        ),
                  child: const Text('明确空账户范围'),
                ),
                TextButton(
                  key: const Key('pref-accounts-restore'),
                  onPressed: state.busy || savedAccountScope == null
                      ? null
                      : () => saveDefaultScope(
                          accountIds: null,
                          excludedCategoryIds: excludedCategories,
                        ),
                  child: const Text('恢复默认账户规则'),
                ),
              ],
            ),
            Text(
              savedAccountScope == null
                  ? '当前：未自定义，默认包含所有“计入统计”的存活账户'
                  : savedAccountScope.isEmpty
                  ? '当前：明确空集合（0 个账户），不会回退全选'
                  : '当前：显式选择 ${savedAccountScope.length} 个账户 ID',
            ),
            for (final account in liveAccounts)
              CheckboxListTile(
                key: Key('pref-account-${account.id}'),
                contentPadding: EdgeInsets.zero,
                value: selectedAccounts.contains(account.id),
                title: Text(
                  '${account.details.name}${account.details.isHidden ? '（隐藏）' : ''}',
                ),
                subtitle: Text(
                  '${account.details.currencyCode} · ${account.details.includeInStatistics ? '计入统计' : '不默认计入统计'}',
                ),
                onChanged: state.busy
                    ? null
                    : (selected) {
                        final next = {...selectedAccounts};
                        if (selected == true) {
                          next.add(account.id);
                        } else {
                          next.remove(account.id);
                        }
                        saveDefaultScope(
                          accountIds: next,
                          excludedCategoryIds: excludedCategories,
                        );
                      },
              ),
            const SizedBox(height: 12),
            Text('默认排除分类', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text('排除一级分类时自动包含全部二级分类；分类是否隐藏不改变历史统计。'),
            for (final root in categoryRoots)
              ..._categoryExclusionRows(
                root,
                childrenOf(root.id),
                excludedCategories,
                state.busy,
                (next) => saveDefaultScope(
                  accountIds: savedAccountScope,
                  excludedCategoryIds: next,
                ),
              ),
            const SizedBox(height: 16),
            Text(
              '实际 SQLite 引擎：${ref.watch(appBootstrapProvider).asData?.value.sqliteVersion ?? '正在读取'}',
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _categoryExclusionRows(
    Category root,
    List<Category> children,
    Set<String> excluded,
    bool busy,
    ValueChanged<Set<String>> onChanged,
  ) {
    final rootExcluded = excluded.contains(root.id);
    final kindLabel = root.details.kind == CategoryKind.expense ? '支出' : '收入';
    return [
      CheckboxListTile(
        key: Key('pref-exclude-${root.id}'),
        contentPadding: EdgeInsets.zero,
        value: rootExcluded,
        title: Text(
          '$kindLabel · ${root.details.name}${root.details.isHidden ? '（隐藏）' : ''}',
        ),
        onChanged: busy
            ? null
            : (selected) {
                final next = {...excluded};
                if (selected == true) {
                  next.add(root.id);
                  for (final child in children) {
                    next.add(child.id);
                  }
                } else {
                  next.remove(root.id);
                  for (final child in children) {
                    next.remove(child.id);
                  }
                }
                onChanged(next);
              },
      ),
      for (final child in children)
        Padding(
          padding: const EdgeInsets.only(left: 20),
          child: CheckboxListTile(
            key: Key('pref-exclude-${child.id}'),
            contentPadding: EdgeInsets.zero,
            value: rootExcluded || excluded.contains(child.id),
            title: Text(
              '${child.details.name}${child.details.isHidden ? '（隐藏）' : ''}',
            ),
            onChanged: busy || rootExcluded
                ? null
                : (selected) {
                    final next = {...excluded};
                    if (selected == true) {
                      next.add(child.id);
                    } else {
                      next.remove(child.id);
                      next.remove(root.id);
                    }
                    onChanged(next);
                  },
          ),
        ),
    ];
  }
}
