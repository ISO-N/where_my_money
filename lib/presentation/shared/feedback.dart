import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_failure.dart';
import '../../data/backup/platform_file_adapter.dart';
import '../../domain/ports/platform_media_adapter.dart';

String failureMessage(Object error) => switch (error) {
  ImportEncodingSelectionRequired(:final message) => message,
  ImportEncodingFailure(:final message) => message,
  ImportLimitExceeded(:final message) => message,
  ImportFormatFailure(:final message) => message,
  ImportPreviewStale(:final message) => message,
  ImportRevertBlocked(:final message) => message,
  PlatformMediaFailure(:final kind) => switch (kind) {
    PlatformMediaFailureKind.permissionDenied => '没有读取图片的权限，请重新选择并允许访问。',
    PlatformMediaFailureKind.unavailable => '当前设备不支持相册选图或拍照。',
    PlatformMediaFailureKind.storageIo => '复制图片到应用私有目录失败，请检查存储空间后重试。',
    PlatformMediaFailureKind.tooLarge => '单张图片不能超过 15 MiB，未添加该图片。',
    PlatformMediaFailureKind.tooMany => '所选图片数量超过单笔交易上限 10 张。',
    PlatformMediaFailureKind.unsupportedFormat => '仅支持完整的 PNG、JPEG 或 WebP 图片。',
  },
  PlatformFileFailure(:final kind) => switch (kind) {
    PlatformFileFailureKind.permissionDenied => '没有读取所选文件的权限，请重新选择并允许系统文件访问。',
    PlatformFileFailureKind.unavailable => '当前设备不支持所需的系统文件操作。',
    PlatformFileFailureKind.storageIo => '读取或复制所选文件失败，请检查存储空间后重试。',
    PlatformFileFailureKind.tooLarge => '所选文件超过允许的大小上限，未复制或读取。',
  },
  AppLockFailure(:final kind, :final failedAttempts, :final waitSeconds) =>
    switch (kind) {
      AppLockFailureKind.invalidPinFormat => '请输入 6 位纯数字 PIN 码。',
      AppLockFailureKind.pinConfirmationMismatch => '两次输入的 PIN 码不一致，请重新设置。',
      AppLockFailureKind.wrongPin => 'PIN 码错误（连续错误 ${failedAttempts ?? 1} 次）。',
      AppLockFailureKind.pinLocked =>
        'PIN 码错误次数过多（连续错误 ${failedAttempts ?? 0} 次），请在 ${waitSeconds ?? 0} 秒后重试。',
      AppLockFailureKind.alreadyEnabled => '应用锁已经开启。',
      AppLockFailureKind.notEnabled => '应用锁尚未开启。',
      AppLockFailureKind.biometricUnavailable => '当前设备不支持可用的生物识别。',
      AppLockFailureKind.biometricNotEnrolled => '当前设备未录入生物识别，请先在系统设置中录入指纹或面容。',
      AppLockFailureKind.biometricDisabled => '生物识别解锁尚未开启。',
      AppLockFailureKind.biometricCancelled => '已取消生物识别，可使用 PIN 码解锁。',
      AppLockFailureKind.biometricFailed => '生物识别未通过，请重试或使用 PIN 码解锁。',
      AppLockFailureKind.biometricLocked => '生物识别暂时不可用，请使用 PIN 码解锁。',
      AppLockFailureKind.storageUnavailable => '应用锁安全存储不可用，为保护账本已保持锁定。',
      AppLockFailureKind.storageCorrupt => '应用锁安全配置已损坏，为保护账本已保持锁定。',
      AppLockFailureKind.keyInvalidated => '应用锁安全密钥已失效，为保护账本已保持锁定。',
      AppLockFailureKind.screenPrivacyFailed => '无法同步系统防截屏设置，请稍后重试。',
      AppLockFailureKind.busy => '正在处理上一项应用锁操作，请稍候。',
    },
  TransactionEditScopeRestricted(:final message) => message,
  RevisionConflict(:final message) when message.contains('撤销') => message,
  RevisionConflict(:final message) when message.contains('aborted') =>
    '操作已取消，未写入任何修改。请刷新后重试：$message',
  RevisionConflict() => '数据已更新，请返回列表重新打开后再试。',
  CurrencyMismatch(:final message) =>
    message.contains('Same-currency')
        ? '同币种转账的转出与转入金额必须相等。'
        : '账户币种不匹配或已被历史引用锁定，请核对双方原币。',
  SameAccountTransfer() => '转出与转入必须选择不同账户。',
  InvalidOpeningBoundary(:final message) =>
    message.contains('target account')
        ? '迁移交易必须严格晚于目标账户期初时刻；系统不会修改期初时刻。'
        : '交易发生时间必须严格晚于双方账户期初时刻；期初时刻不可修改。',
  IdempotencyConflict(:final message) when message.contains('批次') => message,
  IdempotencyConflict() => '该交易 ID 已用于另一笔提交，请返回核对交易详情。',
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
    'date' => '日期无效：请使用 yyyy-MM-dd，并确保开始日期不晚于结束日期。',
    'dateRange' => '开始日期不能晚于结束日期。',
    'dateSelection' => '请选择开始日期和结束日期。',
    'time' => '时间无效：请使用 24 小时制 HH:mm。',
    'rate' =>
      message.contains('distinct currencies')
          ? '同币种不能录入手工报价，请选择不同币种。'
          : '报价须为大于 0 的纯十进制数，最多 12 位小数；不支持负号、分组符或科学计数法。',
    'currencyPair' => message,
    'note' => '备注最多 1000 个字符，且不能包含空字符。',
    'setting' => '偏好内容无效：$message',
    'tag' when message.toLowerCase().contains('hidden') =>
      '隐藏标签不能新增到交易；历史绑定仍会保留。',
    'transaction' => '批量操作只能选择存活普通交易，不能包含期初、已删除或不存在的交易。',
    'account' when message.toLowerCase().contains('hidden') =>
      '目标账户已隐藏，不能接收迁移交易。',
    'name' =>
      message.contains('exist') || message.contains('used')
          ? '名称已被使用，请更换名称。'
          : '名称须为 1～64 个字符，不能全为空白。',
    'currency' => '请选择支持的三位大写币种代码。',
    'attachment' =>
      _containsChinese(message)
          ? message
          : '图片附件无效，请确认文件是完整的 PNG、JPEG 或 WebP 图片。',
    _ => '输入未通过校验：$message',
  },
  IntegrityFailure(:final message) => '账本完整性检查未通过：$message',
  StorageFailure(:final message) when message.contains('导入文件') => message,
  StorageFailure(:final message) => '本地数据库操作失败：$message',
  _ => '无法完成本地操作：$error',
};

bool _containsChinese(String value) =>
    value.runes.any((rune) => rune >= 0x4e00 && rune <= 0x9fff);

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
