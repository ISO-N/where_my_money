import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../shared/feedback.dart';
import '../transactions/transaction_widgets.dart';

class BalanceCheckPage extends ConsumerWidget {
  const BalanceCheckPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('余额一致性检查')),
    body: asyncContent(
      ref.watch(balanceAuditProvider),
      (audit) => PageList(
        children: [
          Text(audit.isClean ? '检查通过：全部账户零差额' : '发现 ${audit.errorCount} 项问题'),
          const Text('从本地交易事实独立重算，按各账户原币核对。'),
          for (final row in audit.accounts)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText('账户：${row.accountId} · ${row.currencyCode}'),
                    Text('期望：${bigMoney(row.expected)}'),
                    Text(
                      '实际：${row.actual == null ? '缺失' : bigMoney(BigInt.from(row.actual!))}',
                    ),
                    Text(
                      '差额：${row.diff == null ? '无法计算' : bigMoney(row.diff!)}',
                    ),
                  ],
                ),
              ),
            ),
          for (final issue in audit.issues)
            SelectableText(
              '${issue.code}：${issue.message} ${issue.accountId ?? issue.transactionId ?? ''}',
            ),
          OutlinedButton(
            onPressed: () => ref.invalidate(balanceAuditProvider),
            child: const Text('重新检查'),
          ),
        ],
      ),
    ),
  );
}
