import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_failure.dart';

String failureMessage(Object error) => switch (error) {
  RevisionConflict() => '数据已更新，请返回列表重新打开后再试。',
  CurrencyMismatch() => '账户已被交易或模板引用，币种已锁定（包括期初和历史墓碑）。',
  ReferenceInUse(:final message) => '仍有交易、模板或未完成计划引用，不能执行此操作。$message',
  ReferenceNotFound() => '引用的账户或分类不存在，请重新选择。',
  ReferenceDeleted() => '该账户或分类已删除，请返回列表。',
  InvalidCategory(:final message) => '分类必须保持同类型的两级结构。$message',
  AmountOverflow() => '单笔金额不能超过 ±9999999999999.99。',
  BalanceOverflow() => '修改后的余额超过整数范围，本次操作未保存。',
  RestoreTargetNotEmpty() => '账本已有数据（包括已删除记录），不能再次初始化。',
  ValidationFailure(:final field, :final message) => switch (field) {
    'amount' => '金额请使用纯十进制数字，最多两位小数；不支持分组符或指数。',
    'timezone' => '请输入有效的 IANA 时区，例如 Asia/Shanghai 或 Etc/UTC。',
    'name' =>
      message.contains('exist') || message.contains('used')
          ? '名称已被使用，请更换名称。'
          : '名称须为 1～64 个字符，不能全为空白。',
    'currency' => '请选择支持的三位大写币种代码。',
    _ => '输入未通过校验：$message',
  },
  IntegrityFailure(:final message) => '账本完整性检查未通过：$message',
  StorageFailure(:final message) => '本地数据库操作失败：$message',
  _ => '无法完成本地操作：$error',
};

class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.error, {super.key});
  final Object error;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        failureMessage(error),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}

Widget asyncContent<T>(
  AsyncValue<T> value,
  Widget Function(T) data, {
  String? title,
}) {
  Widget pending(Widget body) => title == null
      ? body
      : Scaffold(
          appBar: AppBar(title: Text(title)),
          body: body,
        );
  return value.when(
    data: data,
    error: (error, _) => pending(
      SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ErrorNotice(error),
      ),
    ),
    loading: () => pending(const Center(child: CircularProgressIndicator())),
  );
}

class PageList extends StatelessWidget {
  const PageList({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(padding: const EdgeInsets.all(20), children: children),
      ),
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String message, {
  String confirm = '确认',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirm),
          ),
        ],
      ),
    ) ??
    false;
