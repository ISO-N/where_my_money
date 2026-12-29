import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/presets.dart';
import '../../core/choice_sheet.dart';
import '../../core/currency_picker.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'rates_view_model.dart';

Future<void> editCustomRate(
  BuildContext context,
  MoneyRepository repository, {
  String? currency,
}) => showMoneySheet<void>(
  context: context,
  builder: (_) => _CustomRateForm(repository, currency),
);

class _CustomRateForm extends StatefulWidget {
  const _CustomRateForm(this.repository, this.currency);
  final MoneyRepository repository;
  final String? currency;
  @override
  State<_CustomRateForm> createState() => _CustomRateFormState();
}

class _CustomRateFormState extends State<_CustomRateForm> {
  late final model = CustomRateViewModel(
    widget.repository,
    currency: widget.currency,
  );
  late final baseAmount = TextEditingController(text: model.baseAmount);
  late final targetAmount = TextEditingController(text: model.targetAmount);
  String? error;
  bool allowPop = false, leaving = false;

  @override
  void dispose() {
    baseAmount.dispose();
    targetAmount.dispose();
    model.dispose();
    super.dispose();
  }

  void pop() {
    setState(() => allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> leave() async {
    if (leaving || model.busy) return;
    leaving = true;
    final discard =
        !model.dirty ||
        await showDialog<bool>(
              context: context,
              animationStyle: MoneyMotion.dialog(context),
              builder: (context) => AlertDialog(
                title: const Text('放弃汇率修改？'),
                content: const Text('尚未保存的金额和币种将丢失。'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('继续编辑'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('放弃修改'),
                  ),
                ],
              ),
            ) ==
            true;
    if (mounted && discard) {
      pop();
    }
    leaving = false;
  }

  Future<void> save() async {
    if (!model.canSave) return;
    setState(() => error = null);
    try {
      await model.save();
      if (mounted) {
        pop();
      }
    } on Exception catch (failure) {
      if (mounted) {
        setState(
          () =>
              error = failure is FormatException ? failure.message : '保存失败，请重试',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => PopScope(
      canPop: allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('自定义汇率', style: sheetTitle)),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: model.busy ? null : leave,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('用两边的实际金额建立换算关系。金额最多保留 4 位小数。', style: small),
              if (model.initialQuote case final quote?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '原换算关系：1 ${quote.from} = ${quote.rate} ${quote.to}',
                    style: small,
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('custom-rate-base-amount'),
                controller: baseAmount,
                enabled: !model.busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                onChanged: model.setBaseAmount,
                decoration: InputDecoration(
                  labelText: '本位币金额',
                  suffixText: model.base,
                ),
              ),
              const SizedBox(height: 8),
              Text(currencies[model.base]!.label, style: small),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.swap_vert_rounded, color: green),
              ),
              ChoiceField(
                label: '换算币种',
                value:
                    '${currencies[model.currency]!.label} · ${model.currency}',
                onTap: () async {
                  if (model.busy) return;
                  final selected = await pickCurrency(context, model.currency);
                  if (selected != null) model.setCurrency(selected);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('custom-rate-target-amount'),
                controller: targetAmount,
                enabled: !model.busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: model.setTargetAmount,
                decoration: InputDecoration(
                  labelText: '换算金额',
                  suffixText: model.currency,
                ),
              ),
              if (model.currency == model.base)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    '正在调整本位币基准：其他自定义汇率将按相同比例重新计算。',
                    style: TextStyle(color: caution),
                  ),
                ),
              if (model.validation != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    model.validation!,
                    style: const TextStyle(color: danger),
                  ),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error!, style: const TextStyle(color: danger)),
                ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: model.canSave ? save : null,
                icon: model.busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded),
                label: const Text('保存汇率'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
