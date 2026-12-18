import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../../domain/value_objects/currency.dart';
import '../../shared/feedback.dart';
import 'transaction_widgets.dart';

class TransactionQueryResult {
  const TransactionQueryResult(this.query);
  final TransactionQuery query;
}

class TransactionFilterDialog extends ConsumerStatefulWidget {
  const TransactionFilterDialog({
    super.key,
    required this.query,
    this.accountId,
  });
  final TransactionQuery query;
  final String? accountId;
  @override
  ConsumerState<TransactionFilterDialog> createState() =>
      _TransactionFilterDialogState();
}

class _TransactionFilterDialogState
    extends ConsumerState<TransactionFilterDialog> {
  late final _start = TextEditingController(
    text: widget.query.startDate?.toString() ?? '',
  );
  late final _end = TextEditingController(
    text: widget.query.endDateExclusive?.toString() ?? '',
  );
  late final _min = TextEditingController(
    text: widget.query.amount?.minMinor == null
        ? ''
        : const MoneyParser().format(widget.query.amount!.minMinor!),
  );
  late final _max = TextEditingController(
    text: widget.query.amount?.maxMinor == null
        ? ''
        : const MoneyParser().format(widget.query.amount!.maxMinor!),
  );
  late final _keyword = TextEditingController(
    text: widget.query.noteKeyword ?? '',
  );
  late final _kinds = {...widget.query.kinds};
  late final _accounts = {...widget.query.accountIds};
  late final _categories = {...widget.query.categoryIds};
  late final _excluded = {...widget.query.excludedCategoryIds};
  late bool _matchNone = widget.query.matchNone;
  late String? _currency = widget.query.amount?.currencyCode;
  late TransferAmountSide _side =
      widget.query.amount?.transferSide ?? TransferAmountSide.either;
  Object? _error;
  @override
  void dispose() {
    for (final c in [_start, _end, _min, _max, _keyword]) {
      c.dispose();
    }
    super.dispose();
  }

  LocalDate? date(String value) {
    if (value.isEmpty) return null;
    final parts = value.split('-').map(int.tryParse).toList();
    if (parts.length != 3 || parts.any((n) => n == null)) {
      throw const ValidationFailure('日期请使用 yyyy-MM-dd。', field: 'date');
    }
    return LocalDate(parts[0]!, parts[1]!, parts[2]!);
  }

  void apply() {
    try {
      int? amount(String text) => text.isEmpty
          ? null
          : const MoneyParser()
                .parse(text)
                .fold(success: (v) => v, failure: (e) => throw e);
      if ((_min.text.isNotEmpty || _max.text.isNotEmpty) && _currency == null) {
        throw const ValidationFailure(
          '金额范围必须同时选择原币币种。',
          field: 'filterCurrency',
        );
      }
      final query = TransactionQuery(
        timezone: widget.query.timezone,
        matchNone: _matchNone && _accounts.isEmpty,
        startDate: date(_start.text),
        endDateExclusive: date(_end.text),
        kinds: _kinds,
        accountIds: _accounts,
        categoryIds: _categories,
        excludedCategoryIds: _excluded,
        amount: _currency == null
            ? null
            : OriginalAmountRange(
                currencyCode: _currency!,
                minMinor: amount(_min.text),
                maxMinor: amount(_max.text),
                transferSide: _side,
              ),
        noteKeyword: _keyword.text,
      );
      Navigator.pop(context, TransactionQueryResult(query));
    } catch (e) {
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final categories = ref.watch(categoriesProvider).asData?.value ?? [];
    void toggle<T>(Set<T> set, T value, bool selected) => setState(() {
      if (selected) {
        set.add(value);
      } else {
        set.remove(value);
      }
    });
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('筛选账单'),
          leading: CloseButton(onPressed: () => Navigator.pop(context)),
        ),
        body: PageList(
          children: [
            TextField(
              key: const Key('filter-start'),
              controller: _start,
              decoration: const InputDecoration(
                labelText: '开始日期 yyyy-MM-dd（含）',
              ),
            ),
            TextField(
              key: const Key('filter-end'),
              controller: _end,
              decoration: const InputDecoration(
                labelText: '结束日期 yyyy-MM-dd（不含）',
              ),
            ),
            const Text('类型（不选表示全部）'),
            Wrap(
              spacing: 8,
              children: [
                for (final k in TransactionKind.values)
                  FilterChip(
                    key: Key('filter-kind-${k.name}'),
                    label: Text(transactionLabels[k]!),
                    selected: _kinds.contains(k),
                    onSelected: (v) => toggle(_kinds, k, v),
                  ),
              ],
            ),
            const Text('账户（匹配转账任一侧，一笔只返回一次）'),
            SwitchListTile(
              key: const Key('filter-match-none'),
              contentPadding: EdgeInsets.zero,
              title: const Text('明确无账户范围'),
              subtitle: const Text('开启后即使不勾选账户也保持空集合，不回退为全部账户。'),
              value: _matchNone,
              onChanged: (value) => setState(() => _matchNone = value),
            ),
            if (widget.accountId != null)
              const Text('当前账户流水范围固定。')
            else
              for (final row in accounts)
                CheckboxListTile(
                  key: Key('filter-account-${row.account.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    row.account.details.name +
                        (row.account.details.isHidden ? '（隐藏）' : ''),
                  ),
                  value: _accounts.contains(row.account.id),
                  onChanged: (v) {
                    toggle(_accounts, row.account.id, v!);
                    if (v == true && _matchNone) {
                      setState(() => _matchNone = false);
                    }
                  },
                ),
            const Text('分类（一级自动包含二级）'),
            for (final c in categories)
              CheckboxListTile(
                key: Key('filter-category-${c.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text((c.details.level == 2 ? '　' : '') + c.details.name),
                value: _categories.contains(c.id),
                onChanged: (v) => toggle(_categories, c.id, v!),
              ),
            if (_excluded.isNotEmpty)
              Text('保留当前排除分类 ${_excluded.length} 项；如需调整请到统计范围筛选。'),
            DropdownButtonFormField<String>(
              key: ValueKey('filter-currency-$_currency'),
              initialValue: _currency ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: '原币币种'),
              items: [
                const DropdownMenuItem(value: '', child: Text('不限制币种')),
                for (final code in Currency.supportedCodes)
                  DropdownMenuItem(value: code, child: Text(code)),
              ],
              onChanged: (v) =>
                  setState(() => _currency = v!.isEmpty ? null : v),
            ),
            TextField(
              key: const Key('filter-min'),
              controller: _min,
              decoration: const InputDecoration(labelText: '原币最小金额（含）'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            TextField(
              key: const Key('filter-max'),
              controller: _max,
              decoration: const InputDecoration(labelText: '原币最大金额（含）'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            DropdownButtonFormField<TransferAmountSide>(
              key: const Key('filter-transfer-side'),
              initialValue: _side,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '转账金额匹配侧'),
              items: const [
                DropdownMenuItem(
                  value: TransferAmountSide.source,
                  child: Text('来源侧'),
                ),
                DropdownMenuItem(
                  value: TransferAmountSide.target,
                  child: Text('目标侧'),
                ),
                DropdownMenuItem(
                  value: TransferAmountSide.either,
                  child: Text('任一匹配侧'),
                ),
              ],
              onChanged: (v) => setState(() => _side = v!),
            ),
            TextField(
              key: const Key('filter-keyword'),
              controller: _keyword,
              minLines: 2,
              maxLines: null,
              decoration: const InputDecoration(labelText: '备注关键词（按字面搜索，可换行）'),
            ),
            if (_error != null) ErrorNotice(_error!),
            FilledButton(
              key: const Key('apply-transaction-filter'),
              onPressed: apply,
              child: const Text('应用筛选'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                TransactionQueryResult(TransactionQuery()),
              ),
              child: const Text('清除筛选'),
            ),
          ],
        ),
      ),
    );
  }
}
