import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/presets.dart';
import '../../../domain/rates.dart';
import '../../core/currency_picker.dart';
import '../../core/motion.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'rates_view_model.dart';

Future<Quote?> editRate(
  BuildContext context,
  MoneyRepository store,
  String from,
  DateTime time, {
  Quote? existing,
  bool transaction = true,
}) => showMoneySheet<Quote>(
  context: context,
  builder: (_) => _RateForm(
    store: store,
    from: from,
    time: time,
    existing: existing,
    transaction: transaction,
  ),
);

class _RateForm extends StatefulWidget {
  const _RateForm({
    required this.store,
    required this.from,
    required this.time,
    required this.existing,
    required this.transaction,
  });
  final MoneyRepository store;
  final String from;
  final DateTime time;
  final Quote? existing;
  final bool transaction;
  @override
  State<_RateForm> createState() => _RateFormState();
}

class _RateFormState extends State<_RateForm> {
  late final model = RateEditorViewModel(
    widget.store,
    widget.from,
    widget.time,
    existing: widget.existing,
    transaction: widget.transaction,
  );
  late final input = TextEditingController(text: model.chosen.rate);

  @override
  void dispose() {
    input.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> fetch() async {
    final result = await model.fetch();
    if (mounted && result != null) input.text = result.rate;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final chosen = model.chosen;
      final quote = model.quote;
      final day = model.day;
      final base = model.base;
      final loading = model.loading;
      return SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            22,
            0,
            22,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 15,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.transaction ? '本笔折算汇率' : '记录汇率',
                      style: sheetTitle,
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Text('1 ${widget.from} 折合 $base', style: strong),
                  if (widget.transaction)
                    Text(dayKey(day), style: captionStyle)
                  else
                    TextButton.icon(
                      onPressed: loading
                          ? null
                          : () async {
                              final result = await pickDate(context, day);
                              if (result != null && mounted) {
                                model.changeDay(result);
                              }
                            },
                      icon: const Icon(Icons.calendar_today_outlined, size: 17),
                      label: Text(dayKey(day)),
                    ),
                ],
              ),
              TextField(
                controller: input,
                enabled: !loading,
                selectAllOnFocus: true,
                keyboardType: numberKeyboard,
                style: amountStyle.copyWith(color: pine, fontSize: 23),
                decoration: InputDecoration(
                  labelText: '汇率',
                  suffixText: base,
                  errorText: input.text.isNotEmpty && !chosen.valid
                      ? '请输入正数，最多 18 位小数'
                      : null,
                ),
                onChanged: model.enterRate,
              ),
              if (quote != null)
                Text('${quote.source} · ${quote.day}', style: small),
              if (model.usingOriginalDay)
                const Text('当前使用原记录的汇率，可按交易日期重新获取。', style: small),
              if (model.failed)
                Text(
                  '暂时无法获取报价，可手动填写。',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (widget.transaction && quote == null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: model.alsoSave,
                  title: const Text('同时保存为当日手工报价'),
                  onChanged: loading ? null : (v) => model.setAlsoSave(v!),
                ),
              OverflowBar(
                spacing: 8,
                alignment: MainAxisAlignment.spaceBetween,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: loading ? null : fetch,
                    icon: const Icon(Icons.refresh),
                    label: Text(loading ? '获取中…' : '联网获取'),
                  ),
                  FilledButton(
                    onPressed: loading || !chosen.valid
                        ? null
                        : () async {
                            final ok = await tryWrite(context, model.save);
                            if (context.mounted && ok) {
                              Navigator.pop(context, chosen);
                            }
                          },
                    child: Text(widget.transaction ? '应用汇率' : '保存报价'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class RatesView extends StatefulWidget {
  const RatesView(this.store, {super.key});
  final MoneyRepository store;
  @override
  State<RatesView> createState() => _RatesViewState();
}

class _RatesViewState extends State<RatesView> {
  late final model = RatesViewModel(widget.store);
  bool refreshing = false;

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    setState(() => refreshing = true);
    try {
      final count = await model.refresh();
      if (mounted) {
        message(context, count == 0 ? '暂无新报价，可使用缓存或手动填写' : '已更新 $count 个币种');
      }
    } on Exception {
      if (mounted) message(context, '更新失败，请稍后重试');
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final store = widget.store;
      final base = model.base;
      final pairs = model.current;
      final history = model.history.toList();
      return Scaffold(
        appBar: AppBar(
          title: const Text('汇率与本位币'),
          actions: [
            IconButton(
              tooltip: '更新报价',
              onPressed: refreshing || !model.canRefresh ? null : refresh,
              icon: refreshing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: '添加报价',
              icon: const Icon(Icons.add),
              onPressed: () async {
                final from = await pickCurrency(
                  context,
                  base == 'USD' ? 'EUR' : 'USD',
                );
                if (from == null || !context.mounted) return;
                if (from == base) {
                  message(context, '请选择其他币种');
                  return;
                }
                await editRate(
                  context,
                  store,
                  from,
                  DateTime.now(),
                  transaction: false,
                );
              },
            ),
          ],
        ),
        body: ReadingArea(
          child: ListView(
            padding: padding,
            children: [
              Paper(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),
                    leading: const IconTile(
                      Icons.currency_exchange_rounded,
                      green,
                    ),
                    title: const Text('报表本位币', style: small),
                    subtitle: Text(
                      '$base · ${currencies[base]!.label}',
                      style: strong.copyWith(color: pine, fontSize: 18),
                    ),
                    trailing: const Icon(Icons.expand_more_rounded),
                    onTap: () async {
                      final code = await pickCurrency(context, base);
                      if (context.mounted && code != null && code != base) {
                        await tryWrite(context, () => model.changeBase(code));
                      }
                    },
                  ),
                ],
              ),
              const Heading('当前资产折算'),
              Paper(
                children: [
                  if (pairs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '点右上角加号添加外币报价',
                        style: captionStyle,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final MapEntry(key: code, value: quote) in pairs.entries)
                    LedgerRow(
                      title: '1 $code',
                      subtitle: quote == null
                          ? '待补汇率'
                          : '${quote.day} · ${quote.source}',
                      value: quote == null ? '添加' : '${quote.rate} $base',
                      valueColor: quote == null ? caution : green,
                      onTap: () => editRate(
                        context,
                        store,
                        code,
                        DateTime.now(),
                        transaction: false,
                      ),
                    ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
                child: Text(
                  '联网时从 Frankfurter 获取报价。历史收支沿用每笔账保存的汇率。',
                  style: small,
                ),
              ),
              if (history.isNotEmpty) ...[
                Heading(
                  '历史报价',
                  action: Text('${history.length} 条', style: small),
                ),
                for (final (index, q) in history.indexed)
                  Material(
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.vertical(
                      top: index == 0 ? const Radius.circular(18) : Radius.zero,
                      bottom: index == history.length - 1
                          ? const Radius.circular(18)
                          : Radius.zero,
                    ),
                    child: LedgerRow(
                      title: '${q.from} / $base',
                      subtitle: '${q.day} · ${q.source}',
                      value: q.rate,
                      onTap: () => editRate(
                        context,
                        store,
                        q.from,
                        DateTime.parse(q.day),
                        existing: q,
                        transaction: false,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
