import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/value_objects/transaction_edit_scope.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/feedback.dart';
import '../../shared/local_preferences.dart';

class EditScopePage extends ConsumerWidget {
  const EditScopePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      asyncContent(ref.watch(settingsProvider), (rows) {
        final preferences = LocalPreferences(rows);
        final current = preferences.editScope;
        final state = ref.watch(settingsControllerProvider);
        return Scaffold(
          appBar: AppBar(title: const Text('交易可编辑范围')),
          body: PageList(
            children: [
              const Text(
                '本地防误改范围会统一约束单笔新增/修改/删除、批量整理、账户迁移与账户清理。超出范围时整笔操作不会写入，并返回明确错误。',
              ),
              const SizedBox(height: 8),
              for (final scope in TransactionEditScope.values)
                Card(
                  key: Key('edit-scope-option-${scope.wireName}'),
                  child: ListTile(
                    key: Key('edit-scope-${scope.wireName}'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    leading: Icon(
                      current == scope
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(scope.label),
                    subtitle: Text(scope.description),
                    selected: current == scope,
                    onTap: state.busy
                        ? null
                        : () async {
                            final ok = await ref
                                .read(settingsControllerProvider.notifier)
                                .save(
                                  'edit_scope',
                                  scope.wireName,
                                  preferences.editScopeSetting,
                                );
                            if (ok && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('已切换为“${scope.label}”')),
                              );
                            }
                          },
                  ),
                ),
              if (state.busy)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(),
                ),
              if (state.error != null) ErrorNotice(state.error!),
              const SizedBox(height: 8),
              const Text(
                '“最近对账时间之后”按账本时区判断，转账以双方账户中较晚的 reconciled_until_at 为边界，未对账账户按 0 处理；边界采用严格大于，与参考口径一致。',
              ),
            ],
          ),
        );
      });
}
