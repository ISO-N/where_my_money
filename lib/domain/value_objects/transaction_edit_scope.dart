import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/account.dart';
import '../entities/logical_transaction.dart';

/// Local anti-accidental-edit policy aligned with the reference edit scopes.
enum TransactionEditScope {
  all('all', '全部可编辑'),
  todayOrLater('today_or_later', '仅今日起'),
  last7DaysOrLater('last_7_days_or_later', '近 7 天'),
  thisMonthOrLater('this_month_or_later', '本月起'),
  lastReconciledOrLater('last_reconciled_time_or_later', '最近对账时间之后');

  const TransactionEditScope(this.wireName, this.label);

  final String wireName;
  final String label;

  static TransactionEditScope decode(Object? value) {
    if (value is! String) {
      throw const IntegrityFailure('Stored edit scope must be a string.');
    }
    for (final scope in values) {
      if (scope.wireName == value) return scope;
    }
    throw const IntegrityFailure('Stored transaction edit scope is invalid.');
  }

  String get description => switch (this) {
    TransactionEditScope.all => '全部本地交易均可维护，不设置历史保护边界。',
    TransactionEditScope.todayOrLater => '仅允许维护严格晚于账本时区今日 00:00 的交易。',
    TransactionEditScope.last7DaysOrLater => '仅允许维护严格晚于当前时刻前 7×24 小时的交易。',
    TransactionEditScope.thisMonthOrLater => '仅允许维护严格晚于账本时区本月 1 日 00:00 的交易。',
    TransactionEditScope.lastReconciledOrLater =>
      '仅允许维护严格晚于相关账户最近对账时间（reconciled_until_at，未对账按 0）的交易；转账取双方较晚水位。',
  };
}

/// Pure edit-scope evaluation shared by every transaction mutation entry point.
final class TransactionEditScopePolicy {
  const TransactionEditScopePolicy({
    required this.scope,
    required this.nowMs,
    required this.calendar,
  });

  final TransactionEditScope scope;
  final int nowMs;
  final LedgerCalendar calendar;

  bool allows(TransactionDetails details, Iterable<Account?> accounts) {
    if (scope == TransactionEditScope.all) return true;
    final occurredAt = details.occurredAt;
    switch (scope) {
      case TransactionEditScope.all:
        return true;
      case TransactionEditScope.todayOrLater:
        final today = calendar.localDateAt(nowMs);
        return occurredAt > calendar.startOfDate(today);
      case TransactionEditScope.last7DaysOrLater:
        const windowMs = 7 * 24 * 60 * 60 * 1000;
        final cutoff = BigInt.from(nowMs) - BigInt.from(windowMs);
        return BigInt.from(occurredAt) > cutoff;
      case TransactionEditScope.thisMonthOrLater:
        final today = calendar.localDateAt(nowMs);
        final monthStart = LocalDate(today.year, today.month, 1);
        return occurredAt > calendar.startOfDate(monthStart);
      case TransactionEditScope.lastReconciledOrLater:
        var cutoff = 0;
        for (final account in accounts) {
          final watermark = account?.reconciledUntilAt ?? 0;
          if (watermark > cutoff) cutoff = watermark;
        }
        return occurredAt > cutoff;
    }
  }

  void requireEditable({
    required TransactionDetails details,
    required Iterable<Account?> accounts,
    String? transactionId,
  }) {
    if (allows(details, accounts)) return;
    final target = transactionId == null ? '' : '（交易 $transactionId）';
    throw TransactionEditScopeRestricted(
      '交易超出本地可编辑范围“${scope.label}”$target，未执行任何修改。请先在设置中调整交易可编辑范围。',
      field: 'editScope',
    );
  }
}

TransactionEditScope decodeTransactionEditScope(Object? value) =>
    TransactionEditScope.decode(value);
