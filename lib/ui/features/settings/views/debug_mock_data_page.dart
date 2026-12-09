import 'package:material_ui/material_ui.dart';

import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/use_cases/generate_mock_data_use_case.dart';
import '../../../../domain/models/mock_data_config.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/widgets.dart';
import '../view_models/debug_mock_data_view_model.dart';

/// Debug only: fills this install's ledger with generated entries.
///
/// The page only collects the four parameters; the generator reuses or creates
/// the accounts, imports preset categories when a kind has none, and commits the
/// whole batch in one transaction. It is reachable only from the debug entry of
/// the settings page.
class DebugMockDataPage extends StatefulWidget {
  const DebugMockDataPage({
    super.key,
    required this.mockData,
    required this.timeService,
  });

  final GenerateMockDataUseCase mockData;
  final LedgerTimeService timeService;

  @override
  State<DebugMockDataPage> createState() => _DebugMockDataPageState();
}

class _DebugMockDataPageState extends State<DebugMockDataPage> {
  late final DebugMockDataViewModel _viewModel;
  late final TextEditingController _countController;
  late final TextEditingController _startController;
  late final TextEditingController _endController;

  @override
  void initState() {
    super.initState();
    _viewModel = DebugMockDataViewModel(
      mockData: widget.mockData,
      timeService: widget.timeService,
    );
    _countController = TextEditingController(text: _viewModel.countText)
      ..addListener(() => _viewModel.setCountText(_countController.text));
    _startController = TextEditingController(text: _viewModel.startText)
      ..addListener(() => _viewModel.setStartText(_startController.text));
    _endController = TextEditingController(text: _viewModel.endText)
      ..addListener(() => _viewModel.setEndText(_endController.text));
  }

  @override
  void dispose() {
    _countController.dispose();
    _startController.dispose();
    _endController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    await _viewModel.generate();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        final message = _viewModel.message;
        if (message != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            _viewModel.clearMessage();
            showMessage(context, message);
          });
        }
        return FormScaffold(
          title: '模拟数据',
          submitKey: const Key('mockDataGenerate'),
          submitLabel: '生成',
          submitting: _viewModel.submitting,
          formError: _viewModel.formError,
          onSubmit: _submit,
          hint: '只写入本机调试账本，可重复生成',
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: <Widget>[
              Text(
                '按笔数、时间范围与账户组合生成流水。生成只追加，不删除已有'
                '数据；分类字典归你所有，只有缺少可用分类时才会导入内置预设。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              _countSection(context),
              _rangeSection(context),
              _accountsSection(context),
              _kindsSection(context),
            ],
          ),
        );
      },
    );
  }

  /// How many entries the run generates.
  Widget _countSection(BuildContext context) {
    return FormSection(
      title: '笔数',
      icon: Icons.tag,
      children: <Widget>[
        TextField(
          key: const Key('mockDataCount'),
          controller: _countController,
          enabled: !_viewModel.submitting,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: '总笔数',
            helperText:
                '${MockDataLimits.minCount} 至 ${MockDataLimits.maxCount} 笔',
            errorText: _viewModel.fieldErrors['count'],
          ),
        ),
      ],
    );
  }

  /// Preset ranges plus an explicit start and end day.
  Widget _rangeSection(BuildContext context) {
    final fieldErrors = _viewModel.fieldErrors;
    return FormSection(
      title: '时间范围',
      icon: Icons.date_range_outlined,
      children: <Widget>[
        // Chips rather than a segmented button: four labels do not fit one
        // compact phone row, and a chip row wraps instead of scrolling sideways.
        Wrap(
          key: const Key('mockDataRange'),
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final range in MockTimeRange.values)
              ChoiceChip(
                key: Key('mockRange-${range.name}'),
                label: Text(range.label),
                selected: _viewModel.range == range,
                onSelected: _viewModel.submitting
                    ? null
                    : (bool selected) {
                        selectionHaptic();
                        _viewModel.setRange(range);
                      },
              ),
          ],
        ),
        if (_viewModel.isCustomRange)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const Key('mockDataStart'),
                  controller: _startController,
                  enabled: !_viewModel.submitting,
                  decoration: InputDecoration(
                    labelText: '起始日',
                    hintText: '2026-01-01',
                    errorText: fieldErrors['startDate'],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('mockDataEnd'),
                  controller: _endController,
                  enabled: !_viewModel.submitting,
                  decoration: InputDecoration(
                    labelText: '结束日',
                    hintText: '2026-12-31',
                    errorText: fieldErrors['endDate'],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// Which account combinations receive the entries.
  Widget _accountsSection(BuildContext context) {
    return FormSection(
      title: '账户组合',
      icon: Icons.account_balance_wallet_outlined,
      summary: '已选 ${_viewModel.accounts.length} 个',
      children: <Widget>[
        for (final choice in MockAccountChoice.values)
          CheckboxListTile(
            key: Key('mockAccount-${choice.name}'),
            value: _viewModel.accounts.contains(choice),
            onChanged: _viewModel.submitting
                ? null
                : (bool? selected) {
                    selectionHaptic();
                    _viewModel.setAccountSelected(choice, selected ?? false);
                  },
            title: Text(choice.label),
            subtitle: Text(choice.detailLabel),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
          ),
        if (_viewModel.fieldErrors['accounts'] != null)
          _inlineError(context, _viewModel.fieldErrors['accounts']!),
        const Divider(height: 8),
        SwitchListTile(
          key: const Key('mockDataGroup'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('模拟账户组'),
          subtitle: Text(
            '只把本次新建的账户放入「${MockDataLimits.accountGroupName}」组，'
            '复用账户的组归属保持不变',
          ),
          value: _viewModel.createAccountGroup,
          onChanged: _viewModel.submitting
              ? null
              : _viewModel.setCreateAccountGroup,
        ),
      ],
    );
  }

  /// Which kinds of entries are generated.
  Widget _kindsSection(BuildContext context) {
    return FormSection(
      title: '流水类型',
      icon: Icons.swap_vert,
      summary: '已选 ${_viewModel.kinds.length} 种',
      children: <Widget>[
        for (final kind in TransactionKind.values)
          CheckboxListTile(
            key: Key('mockKind-${kind.code}'),
            value: _viewModel.kinds.contains(kind),
            onChanged: _viewModel.submitting || _viewModel.isKindBlocked(kind)
                ? null
                : (bool? selected) {
                    selectionHaptic();
                    _viewModel.setKindSelected(kind, selected ?? false);
                  },
            title: Text(kind.label),
            subtitle: _viewModel.isKindBlocked(kind)
                ? const Text('转账需要至少两个账户')
                : null,
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
          ),
        if (_viewModel.fieldErrors['kinds'] != null)
          _inlineError(context, _viewModel.fieldErrors['kinds']!),
      ],
    );
  }

  /// Field error of a whole group rather than of one control.
  Widget _inlineError(BuildContext context, String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}
