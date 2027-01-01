import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/presets.dart';
import '../../../domain/rates.dart';
import '../../../domain/receipt.dart';
import '../../core/choice_sheet.dart';
import '../../core/currency_picker.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'custom_rate_editor.dart';
import 'rate_settings_view.dart';
import 'rates_view_model.dart';

class RatesView extends StatefulWidget {
  const RatesView(this.repository, {super.key});
  final MoneyRepository repository;
  @override
  State<RatesView> createState() => _RatesViewState();
}

class _RatesViewState extends State<RatesView> {
  late final model = RatesViewModel(widget.repository);
  final amount = TextEditingController(text: '1');
  final search = TextEditingController();
  bool changingBase = false;

  @override
  void initState() {
    super.initState();
    unawaited(model.load());
  }

  @override
  void dispose() {
    amount.dispose();
    search.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> changeBase() async {
    if (changingBase) return;
    final selected = await pickCurrency(context, model.base);
    if (selected == null || selected == model.base || !mounted) return;
    setState(() => changingBase = true);
    try {
      await model.changeBase(selected);
    } on Exception catch (error) {
      if (mounted) {
        message(
          context,
          error is FormatException ? error.message : '切换本位币失败，请重试',
        );
      }
    } finally {
      if (mounted) setState(() => changingBase = false);
    }
  }

  Future<void> rowActions(String code) async {
    final convertible = model.converted(code) != null;
    final action = await showChoices<String>(
      context,
      title: '${currencies[code]!.label} · $code',
      options: [
        if (convertible)
          const SheetOption(
            'baseline',
            '设为换算基准',
            icon: Icons.swap_vert_rounded,
          ),
        if (convertible)
          const SheetOption('copy', '复制换算金额', icon: Icons.copy_rounded),
        const SheetOption('edit', '自定义汇率', icon: Icons.edit_outlined),
        if (model.settings.provider == RateProvider.custom &&
            code != model.base &&
            model.history.any((q) => q.from == code || q.to == code))
          SheetOption(
            'delete',
            '删除该币种的自定义汇率',
            icon: Icons.delete_outline_rounded,
            color: context.danger,
          ),
      ],
    );
    if (!mounted) return;
    switch (action) {
      case 'baseline':
        model.setAsBaseline(code);
      case 'copy':
        final value = model.converted(code);
        if (value != null) {
          await Clipboard.setData(
            ClipboardData(text: formatAmount(value, code)),
          );
          if (mounted) message(context, '换算金额已复制');
        }
      case 'edit':
        await editCustomRate(context, widget.repository, currency: code);
      case 'delete':
        final confirmed = await showMoneyDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('删除 $code 自定义汇率？'),
            content: const Text('该币种的手工报价将被删除，已保存交易仍保留原汇率。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('删除'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          try {
            await model.deleteCurrency(code);
          } on Exception catch (error) {
            if (mounted) {
              message(
                context,
                error is FormatException ? error.message : '删除失败，请重试',
              );
            }
          }
        }
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      if (amount.text != model.amount) {
        amount.value = TextEditingValue(
          text: model.amount,
          selection: TextSelection.collapsed(offset: model.amount.length),
        );
      }
      final codes = model.currenciesShown;
      return Scaffold(
        appBar: AppBar(
          title: const Text('汇率与本位币'),
          actions: [
            IconButton(
              tooltip: '添加汇率',
              icon: const Icon(Icons.add_rounded),
              onPressed: () => editCustomRate(context, widget.repository),
            ),
            IconButton(
              tooltip: '汇率设置',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => RateSettingsView(model: model),
                ),
              ),
            ),
            IconButton(
              tooltip: '刷新报价',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: model.loading || !model.canRefresh
                  ? null
                  : model.refresh,
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: model.refresh,
          child: ListView.builder(
            key: const PageStorageKey('exchange-rates'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: codes.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ChoiceField(
                      label: '报表本位币',
                      value: '${currencies[model.base]!.label} · ${model.base}',
                      icon: Icons.currency_exchange_rounded,
                      onTap: changeBase,
                    ),
                    if (changingBase) const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    Text('本位币用于资产与报表折算。已保存交易保留当时的汇率快照。', style: context.small),
                    const SizedBox(height: 20),
                    const Text('金额换算', style: sheetTitle),
                    const SizedBox(height: 12),
                    ChoiceField(
                      label: '换算基准',
                      value:
                          '${currencies[model.currency]!.label} · ${model.currency}',
                      onTap: () async {
                        final code = await pickCurrency(
                          context,
                          model.currency,
                        );
                        if (code != null) model.selectCurrency(code);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('rate-conversion-amount'),
                      controller: amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      onChanged: model.setAmount,
                      decoration: InputDecoration(
                        labelText: '换算金额',
                        suffixText: model.currency,
                        errorText: model.amountError,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('rate-currency-search'),
                      controller: search,
                      onChanged: model.setSearch,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: '搜索币种或代码',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: '清除搜索',
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  search.clear();
                                  model.setSearch('');
                                },
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (model.loading) ...[
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Text('正在获取报价，本地换算仍可使用', style: context.small),
                      const SizedBox(height: 12),
                    ],
                    if (model.error != null)
                      Paper(
                        inset: const EdgeInsets.all(14),
                        children: [
                          Text(
                            model.error!,
                            style: TextStyle(color: context.caution),
                          ),
                          TextButton.icon(
                            onPressed: model.loading ? null : model.refresh,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('重试'),
                          ),
                        ],
                      ),
                    if (model.notice != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(model.notice!, style: context.small),
                        ),
                      ),
                    Text(
                      '数据来源：${model.settings.provider.label}',
                      style: context.small,
                    ),
                    if (model.publishedDay != null)
                      Text('报价日期：${model.publishedDay!}', style: context.small),
                    if (model.lastChecked case final checked?)
                      Text(
                        '最近检查：${dayKey(checked)} ${checked.hour.toString().padLeft(2, '0')}:${checked.minute.toString().padLeft(2, '0')}',
                        style: context.small,
                      ),
                    if (model.available.length <= 1)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          '暂无可用汇率，可添加自定义汇率或联网刷新。',
                          style: context.small,
                        ),
                      ),
                    if (codes.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('未找到匹配币种', style: context.small),
                      ),
                    const SizedBox(height: 12),
                  ],
                );
              }
              if (index == codes.length + 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () =>
                          editCustomRate(context, widget.repository),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('自定义汇率'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => editRate(
                        context,
                        widget.repository,
                        widget.repository.data.foreignCodes.firstOrNull ??
                            (model.base == 'USD' ? 'EUR' : 'USD'),
                        DateTime.now(),
                        transaction: false,
                      ),
                      icon: const Icon(Icons.history_rounded),
                      label: const Text('补录报价'),
                    ),
                    if (model.history.isNotEmpty)
                      ExpansionTile(
                        key: const PageStorageKey('manual-rate-history'),
                        tilePadding: EdgeInsets.zero,
                        title: const Text('手工报价历史', style: strong),
                        children: [
                          for (final q in model.history)
                            LedgerRow(
                              title: '${q.from} → ${q.to}',
                              subtitle: q.day,
                              value: q.rate,
                              detail: '手动',
                              onTap: () => editRate(
                                context,
                                widget.repository,
                                q.from,
                                DateTime.parse(q.day),
                                existing: q,
                                transaction: false,
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    Text(
                      '点按币种可设为换算基准或复制金额。手工报价在同日优先；找不到报价时显示缺失。',
                      style: context.small,
                    ),
                  ],
                );
              }
              final code = codes[index - 1], q = model.quote(code);
              final value = model.converted(code),
                  error = model.conversionError(code);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Paper(
                  children: [
                    LedgerRow(
                      key: ValueKey('rate-row-$code'),
                      title: currencies[code]!.label,
                      subtitle: code + (code == model.base ? ' · 报表本位币' : ''),
                      value: value == null ? '—' : formatAmount(value, code),
                      detail:
                          error ??
                          (code == model.currency
                              ? '换算基准'
                              : value == 0
                              ? '零金额'
                              : ('${q!.source} · ${q.day}')),
                      valueColor: error == null ? context.ink : context.caution,
                      onTap: () => rowActions(code),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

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
                  if (!widget.transaction && widget.existing?.manual == true)
                    IconButton(
                      tooltip: '删除手工报价',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: loading
                          ? null
                          : () async {
                              if (!await confirmDelete(context, '这条手工报价') ||
                                  !context.mounted) {
                                return;
                              }
                              final ok = await tryWrite(
                                context,
                                () =>
                                    widget.store.deleteQuote(widget.existing!),
                              );
                              if (context.mounted && ok) Navigator.pop(context);
                            },
                    ),
                ],
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Text('1 ${widget.from} 折合 $base', style: strong),
                  if (widget.transaction)
                    Text(dayKey(day), style: context.captionStyle)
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
                style: amountStyle.copyWith(color: context.pine, fontSize: 23),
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
                Text('${quote.source} · ${quote.day}', style: context.small),
              if (model.usingOriginalDay)
                Text('当前使用原记录的汇率，可按交易日期重新获取。', style: context.small),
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
                    onPressed: loading || !model.canFetch ? null : fetch,
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      loading
                          ? '获取中…'
                          : model.canFetch
                          ? '联网获取'
                          : '使用自定义报价',
                    ),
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
