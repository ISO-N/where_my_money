import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/template.dart';
import '../../../domain/value_objects/schedule_rule.dart';
import '../../shared/formatting.dart';
import '../transactions/transaction_widgets.dart';

List<Account> templateSelectableAccounts(
  List<Account> accounts, {
  Set<String> retainedIds = const {},
  bool counter = false,
}) {
  final byId = {for (final account in accounts) account.id: account};
  bool effectivelyHidden(Account account) {
    if (account.details.isHidden) return true;
    final parentId = account.parentId;
    if (parentId == null) return false;
    return byId[parentId]?.details.isHidden == true;
  }

  return accounts
      .where(
        (account) =>
            account.kind == 'leaf' &&
            !account.metadata.isDeleted &&
            (!effectivelyHidden(account) || retainedIds.contains(account.id)),
      )
      .toList();
}

List<Category> templateSelectableCategories(
  List<Category> categories,
  TransactionKind kind, {
  String? retainedId,
}) {
  final byId = {for (final category in categories) category.id: category};
  return categories.where((category) {
    final parent = byId[category.details.parentId];
    return !category.metadata.isDeleted &&
        category.details.level == 2 &&
        category.details.kind.name == kind.name &&
        parent != null &&
        !parent.metadata.isDeleted &&
        parent.details.level == 1 &&
        parent.details.kind == category.details.kind &&
        ((!category.details.isHidden && !parent.details.isHidden) ||
            category.id == retainedId);
  }).toList();
}

String templateCategoryLabel(List<Category> categories, String categoryId) {
  final category = categories.where((row) => row.id == categoryId).firstOrNull;
  if (category == null) return '分类已失效';
  final root = categories
      .where((row) => row.id == category.details.parentId)
      .firstOrNull;
  return root == null
      ? category.details.name
      : '${root.details.name} / ${category.details.name}';
}

String templateTransactionSummary(
  Template template, {
  required bool hidden,
  bool grouping = true,
}) {
  final details = template.details;
  final kind = transactionLabels[details.transactionKind]!;
  final amount =
      '${details.currencyCode} ${visibleMinor(BigInt.from(details.amountMinor), hidden: hidden, grouping: grouping)}';
  if (details.transactionKind == TransactionKind.transfer) {
    final counter =
        '${details.counterCurrencyCode} ${visibleMinor(BigInt.from(details.counterAmountMinor!), hidden: hidden, grouping: grouping)}';
    return '$kind · $amount → $counter';
  }
  return '$kind · $amount';
}

String scheduleRuleSummary(ScheduleRule rule, String timezone) {
  final time =
      '${rule.hour.toString().padLeft(2, '0')}:${rule.minute.toString().padLeft(2, '0')}';
  final shortMonth = rule.monthEndPolicy == ScheduleMonthEndPolicy.lastDay
      ? '短月取月末'
      : '短月跳过';
  final body = switch (rule.frequency) {
    ScheduleFrequency.daily => '每日 $time',
    ScheduleFrequency.weekly =>
      '每周 ${(rule.weekdays.toList()..sort()).map(_weekdayLabel).join('、')} $time',
    ScheduleFrequency.monthly =>
      '每月 ${(rule.monthDays.toList()..sort()).map(_monthDayLabel).join('、')} $time（$shortMonth）',
    ScheduleFrequency.yearly =>
      '每年 ${(rule.yearlyDates.toList()..sort((left, right) {
        final month = left.month.compareTo(right.month);
        return month != 0 ? month : left.day.compareTo(right.day);
      })).map((value) => '${value.month}月${value.day}日').join('、')} $time（$shortMonth）',
    ScheduleFrequency.everyNDays => '每 ${rule.intervalDays} 个当地日 $time',
  };
  final end = rule.endDate == null ? '' : '，至 ${rule.endDate}';
  return '$body · ${rule.startDate} 起$end · $timezone';
}

String occurrenceStatusLabel(OccurrenceStatus status) => switch (status) {
  OccurrenceStatus.pending => '待处理',
  OccurrenceStatus.applied => '已入账',
  OccurrenceStatus.skipped => '已跳过',
  OccurrenceStatus.failed => '失败',
  OccurrenceStatus.cancelled => '已取消',
};

String occurrenceErrorLabel(String? code) => switch (code) {
  null => '',
  'nonexistent_local_day' => '时区切换导致当地整日不存在',
  'rule_changed' => '计划规则变更后跳过',
  'template_deleted' => '模板已删除',
  'transaction_deleted' => '生成交易已删除',
  'manual_skip' => '用户手动跳过',
  'storage_failure' => '本地写入失败',
  'invalid_opening_boundary' => '发生时间不晚于账户期初',
  'reference_deleted' => '模板引用的账户或分类已删除',
  'reference_not_found' => '模板引用不存在',
  'validation' => '数据校验失败',
  'balance_overflow' => '余额超出整数范围',
  _ => code,
};

String _weekdayLabel(int value) => switch (value) {
  1 => '周一',
  2 => '周二',
  3 => '周三',
  4 => '周四',
  5 => '周五',
  6 => '周六',
  7 => '周日',
  _ => '未知',
};

String _monthDayLabel(int value) => value < 0
    ? switch (value) {
        -1 => '月末',
        _ => '倒数第 ${-value} 天',
      }
    : '$value 日';
