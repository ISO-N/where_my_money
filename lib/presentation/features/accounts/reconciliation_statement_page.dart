import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/reconciliation.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../controllers/ledger_controllers.dart';
import '../../shared/date_picker_field.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';

class ReconciliationStatementPage extends ConsumerStatefulWidget {
  const ReconciliationStatementPage({super.key, required this.accountId});

  final String accountId;

  @override
  ConsumerState<ReconciliationStatementPage> createState() =>
      _ReconciliationStatementPageState();
}

class _ReconciliationStatementPageState
    extends ConsumerState<ReconciliationStatementPage> {
  LocalDate? _startDate;
  LocalDate? _endDateInclusive;

  Future<void> _pickDate({required bool start}) async {
    final preferences = LocalPreferences(
      ref.read(settingsProvider).asData?.value ?? const [],
    );
    final today = LedgerCalendar(preferences.timezone)
        .localDateAt(ref.read(clockProvider).nowMs);
    final selected = start ? _startDate : _endDateInclusive;
    final other = start ? _endDateInclusive : _startDate;
    final picked = await showLedgerDatePicker(
      context,
      initialDate: selected ?? other ?? today,
      helpText: start ? '选择对账开始日期' : '选择对账结束日期',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _startDate = picked;
      } else {
        _endDateInclusive = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('对账单与对账进度')),
    body: asyncContent(ref.watch(settingsProvider), (settings) {
      final preferences = LocalPreferences(settings);
      return asyncContent(ref.watch(accountsProvider), (rows) {
        final row = rows
            .where((candidate) => candidate.account.id == widget.accountId)
            .firstOrNull;
        if (row == null) {
          return const PageList(children: [Text('该账户已删除或不可用。')]);
        }
        final account = row.account;
        final categories =
            ref.watch(categoriesProvider).asData?.value ?? const <Category>[];
        final unreconciled = ref
            .watch(unreconciledCountProvider(widget.accountId))
            .asData
            ?.value;
        final reversed =
            _startDate != null &&
            _endDateInclusive != null &&
            _startDate!.compareTo(_endDateInclusive!) > 0;
        return PageList(
          children: [
            Text(
              account.details.name,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              '${account.details.currencyCode} · ${account.details.accountType.name} · ${account.details.nature == AccountNature.liability ? '负债' : '资产'}',
            ),
            Text(
              '当前未对账：${unreconciled ?? '…'} 笔 · '
              '${account.reconciledUntilAt == null ? '尚未对账' : '最近对账 ${formatLocalDateTime(account.reconciledUntilAt!, preferences.timezone, dateFormat: preferences.dateFormat)}'}',
            ),
            const SizedBox(height: 8),
            const Text(
              '日期区间为账本时区的当地日期，开始日含入、结束日含入；计算从 0 正向累计全部存活流水，区间前流水计入期初余额。',
            ),
            const SizedBox(height: 8),
            LedgerDatePickerField(
              key: const Key('reconciliation-start'),
              label: '开始日期',
              date: _startDate,
              dateFormat: preferences.dateFormat,
              emptyLabel: '不限',
              onPick: () => _pickDate(start: true),
              onClear: () => setState(() => _startDate = null),
              clearKey: const Key('reconciliation-start-clear'),
            ),
            const SizedBox(height: 8),
            LedgerDatePickerField(
              key: const Key('reconciliation-end'),
              label: '结束日期',
              date: _endDateInclusive,
              dateFormat: preferences.dateFormat,
              emptyLabel: '不限',
              onPick: () => _pickDate(start: false),
              onClear: () => setState(() => _endDateInclusive = null),
              clearKey: const Key('reconciliation-end-clear'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('reconciliation-clear-dates'),
                onPressed: _startDate == null && _endDateInclusive == null
                    ? null
                    : () => setState(() {
                        _startDate = null;
                        _endDateInclusive = null;
                      }),
                child: const Text('清空日期范围'),
              ),
            ),
            if (reversed)
              const Text(
                '开始日期不能晚于结束日期，请调整后再查看对账单。',
                style: TextStyle(color: Colors.red),
              )
            else
              _StatementSection(
                query: AccountStatementQuery(
                  accountId: account.id,
                  startDate: _startDate,
                  endDateExclusive: _endDateInclusive?.next,
                  timezone: preferences.timezone,
                ),
                account: account,
                preferences: preferences,
                categories: categories,
              ),
          ],
        );
      });
    }),
  );
}

class _StatementSection extends ConsumerWidget {
  const _StatementSection({
    required this.query,
    required this.account,
    required this.preferences,
    required this.categories,
  });

  final AccountStatementQuery query;
  final Account account;
  final LocalPreferences preferences;
  final List<Category> categories;

  @override
  Widget build(
    BuildContext context,
    WidgetRef ref,
  ) => asyncContent(ref.watch(accountStatementProvider(query)), (statement) {
    final state = ref.watch(accountControllerProvider);
    final liability = account.details.nature == AccountNature.liability;
    BigInt displayedBalance(BigInt value) => liability ? -value : value;
    String money(BigInt value) =>
        '${account.details.currencyCode} ${visibleMinor(value, hidden: preferences.hideAmounts, grouping: preferences.useGrouping)}';
    final now = ref.read(clockProvider).nowMs;
    final boundary = query.endDateExclusive == null
        ? null
        : LedgerCalendar(preferences.timezone)
                  .startOfDate(query.endDateExclusive!) -
              1;
    final latest =
        statement.entries.lastOrNull?.posting.transaction.details.occurredAt;
    var candidate = boundary ?? latest ?? now;
    if (candidate > now) candidate = now;
    if (candidate < 0) candidate = 0;
    final current = account.reconciledUntilAt;
    final canAdvance = current == null ? candidate >= 0 : candidate > current;
    final categoryNames = {
      for (final category in categories) category.id: category.details.name,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          key: const Key('statement-summary'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '期初余额：${money(displayedBalance(statement.openingBalance))}',
                ),
                Text('期间流入：${money(statement.totalInflows)}'),
                Text('期间流出：${money(statement.totalOutflows)}'),
                Text('期间净变动：${money(statement.netChange)}'),
                Text(
                  '期末余额：${money(displayedBalance(statement.closingBalance))}',
                ),
                Text('区间交易：${statement.entries.length} 笔'),
                Text('未对账交易：${statement.unreconciledCount} 笔'),
                if (liability) const Text('负债账户按未还余额展示，底层账面余额为相反符号。'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('mark-reconciled'),
          onPressed: canAdvance && !state.busy
              ? () async {
                  await ref
                      .read(accountControllerProvider.notifier)
                      .advanceReconciled(account, candidate);
                }
              : null,
          icon: const Icon(Icons.fact_check_outlined),
          label: Text(
            canAdvance
                ? '标记本区间已对账（推进至 ${formatLocalDateTime(candidate, preferences.timezone, dateFormat: preferences.dateFormat)}）'
                : '当前没有可推进的对账时间',
          ),
        ),
        if (state.error != null) ErrorNotice(state.error!),
        const SizedBox(height: 12),
        if (statement.entries.isEmpty)
          const Text('该区间没有交易记录。')
        else
          for (final entry in statement.entries)
            Card(
              key: Key('statement-entry-${entry.posting.transactionId}'),
              child: InkWell(
                onTap: () => context.push(
                  '/transactions/${entry.posting.transactionId}',
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${formatLocalDateTime(entry.posting.transaction.details.occurredAt, preferences.timezone, dateFormat: preferences.dateFormat)} · ${_directionLabel(entry.posting.direction)}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (entry.posting.transaction.details.categoryId != null)
                        Text(
                          '分类：${categoryNames[entry.posting.transaction.details.categoryId] ?? entry.posting.transaction.details.categoryId}',
                        ),
                      if (entry.posting.transaction.details.note.isNotEmpty)
                        Text('备注：${entry.posting.transaction.details.note}'),
                      Text('本笔变动：${money(entry.delta)}'),
                      Text(
                        '逐笔余额：${money(displayedBalance(entry.closingBalance))}',
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  });
}

String _directionLabel(PostingDirection direction) => switch (direction) {
  PostingDirection.opening => '期初',
  PostingDirection.income => '收入',
  PostingDirection.expense => '支出',
  PostingDirection.transferOut => '转出',
  PostingDirection.transferIn => '转入',
};
