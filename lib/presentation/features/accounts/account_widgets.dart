import 'package:material_ui/material_ui.dart';

import '../../../domain/entities/account.dart';
import '../../../domain/value_objects/credit_card.dart';
import '../../shared/formatting.dart';

String accountTypeLabel(AccountType type) => switch (type) {
  AccountType.cash => '现金',
  AccountType.bank => '银行',
  AccountType.creditCard => '信用卡',
  AccountType.investment => '投资',
  AccountType.receivable => '应收',
  AccountType.payable => '应付',
  AccountType.other => '其他',
};

String accountNatureLabel(AccountNature nature) => switch (nature) {
  AccountNature.asset => '资产',
  AccountNature.liability => '负债',
};

String accountTypeStorageName(AccountType type) =>
    type == AccountType.creditCard ? 'credit_card' : type.name;

String formatBasisPoints(BigInt basisPoints) {
  final whole = basisPoints ~/ BigInt.from(100);
  final fraction = (basisPoints % BigInt.from(100)).toString().padLeft(2, '0');
  return '$whole.$fraction%';
}

class CreditCardLimitView extends StatelessWidget {
  const CreditCardLimitView({
    super.key,
    required this.account,
    required this.balanceMinor,
    required this.hideAmounts,
    required this.grouping,
    required this.timezone,
    required this.nowMs,
    this.compact = false,
  });

  final Account account;
  final int balanceMinor;
  final bool hideAmounts;
  final bool grouping;
  final String timezone;
  final int nowMs;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final details = account.details;
    final currency = details.currencyCode;
    final snapshot = creditLimitSnapshot(
      creditLimitMinor: details.creditLimitMinor,
      balanceMinor: balanceMinor,
    );
    final basisPoints = snapshot.utilizationBasisPoints;
    final utilizationLabel = details.creditLimitMinor == null
        ? '未设置信用额度'
        : basisPoints == null
        ? '额度为 0（存在欠款）'
        : hideAmounts
        ? '••••'
        : formatBasisPoints(basisPoints);
    final progress =
        details.creditLimitMinor == null ||
            details.creditLimitMinor == 0 ||
            basisPoints == null
        ? (snapshot.usedCreditMinor > BigInt.zero ? 1.0 : 0.0)
        : basisPoints >= BigInt.from(10000)
        ? 1.0
        : basisPoints.toDouble() / 10000;
    final statementDay = details.statementDay;
    final cycle = statementDay == null
        ? null
        : currentCreditCardStatementCycleAt(
            nowMs: nowMs,
            timezone: timezone,
            statementDay: statementDay,
          );
    final theme = Theme.of(context);
    return Card(
      key: Key('credit-card-summary-${account.id}'),
      margin: compact ? const EdgeInsets.only(top: 6) : EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(compact ? 10 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('信用卡额度与账单周期', style: theme.textTheme.titleMedium),
              ),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  details.creditLimitMinor == null
                      ? '信用额度：未设置'
                      : '信用额度：$currency ${visibleMinor(snapshot.limitMinor, hidden: hideAmounts, grouping: grouping)}',
                ),
                Text(
                  '已用额度：$currency ${visibleMinor(snapshot.usedCreditMinor, hidden: hideAmounts, grouping: grouping)}',
                ),
                Text(
                  '剩余可用额度：$currency ${visibleMinor(snapshot.availableCreditMinor, hidden: hideAmounts, grouping: grouping)}',
                ),
                if (snapshot.status == CreditCardBalanceStatus.overpayment)
                  Text(
                    '溢缴款：$currency ${visibleMinor(snapshot.overpaymentMinor, hidden: hideAmounts, grouping: grouping)}',
                  )
                else if (snapshot.status == CreditCardBalanceStatus.overLimit)
                  Text(
                    '超额：$currency ${visibleMinor(snapshot.overLimitMinor, hidden: hideAmounts, grouping: grouping)}',
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '额度使用率：$utilizationLabel',
              key: Key('credit-utilization-label-${account.id}'),
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                key: Key('credit-utilization-bar-${account.id}'),
                minHeight: 8,
                value: hideAmounts ? 0 : progress,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              statementDay == null
                  ? '账单日：未设置'
                  : '账单日：每月 $statementDay 日（29～31 日在短月按月末处理）',
              key: Key('credit-statement-day-${account.id}'),
            ),
            if (cycle != null)
              Text(
                '当前账单周期：${cycle.startInclusive} 至 ${cycle.endExclusive.previous}'
                '（$timezone 当地日期，结束日次日为下期起点）',
                key: Key('credit-statement-cycle-${account.id}'),
              ),
          ],
        ),
      ),
    );
  }
}
