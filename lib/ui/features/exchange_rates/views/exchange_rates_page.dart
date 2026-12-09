import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/exchange_rate_repository.dart';
import '../../../../domain/repositories/settings_repository.dart';
import '../../../../domain/use_cases/refresh_exchange_rates_use_case.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/exchange_rate.dart';
import '../../../../domain/models/exchange_rate_settings.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/services/exchange_rate_rules.dart';
import '../../../../domain/services/exchange_rate_sources.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/pickers.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import 'net_worth_page.dart';
import '../view_models/exchange_rates_view_model.dart';

/// Lists every bundled currency with its effective rate and manual override.
///
/// The display base and its amount are purely a viewing choice: switching them
/// recomputes every row from the stored rates and never writes a rate. Only the
/// rate itself, its manual override and the chosen sort order are persisted.
class ExchangeRatesPage extends StatefulWidget {
  const ExchangeRatesPage({
    super.key,
    required this.accounts,
    required this.currencies,
    required this.exchangeRates,
    required this.refreshExchangeRates,
    required this.settings,
  });

  final AccountRepository accounts;
  final CurrencyLookup currencies;
  final ExchangeRateRepository exchangeRates;
  final RefreshExchangeRatesUseCase refreshExchangeRates;
  final SettingsRepository settings;

  @override
  State<ExchangeRatesPage> createState() => _ExchangeRatesPageState();
}

class _ExchangeRatesPageState extends State<ExchangeRatesPage> {
  late final ExchangeRatesViewModel _viewModel;
  late final TextEditingController _searchController;
  late final TextEditingController _baseAmountController;

  @override
  void initState() {
    super.initState();
    _viewModel = ExchangeRatesViewModel(
      currencies: widget.currencies,
      exchangeRates: widget.exchangeRates,
      refreshExchangeRates: widget.refreshExchangeRates,
      settingsRepository: widget.settings,
    );
    _searchController = TextEditingController()
      ..addListener(() => _viewModel.setQuery(_searchController.text));
    _baseAmountController = TextEditingController(text: '100')
      ..addListener(
        () => _viewModel.setBaseAmountText(_baseAmountController.text),
      );
    _viewModel.load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _searchController.dispose();
    _baseAmountController.dispose();
    super.dispose();
  }

  Future<void> _pickBaseCurrency() async {
    final currencies = _viewModel.selectableBaseCurrencies;
    if (currencies.length < 2) {
      showMessage(context, '还没有可用的汇率，刷新或添加手工汇率后才能切换展示基准');
      return;
    }
    final picked = await Navigator.of(context).push<Currency>(
      ledgerPageRoute<Currency>(
        builder: (BuildContext context) => CurrencyPickerPage(
          title: '选择展示基准',
          currencies: currencies,
          selectedCode: _viewModel.baseCurrencyCode,
        ),
      ),
    );
    if (picked != null) {
      _viewModel.setBaseCurrency(picked.code);
    }
  }

  Future<void> _confirmClearFetched() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('清除抓取到的汇率'),
        content: const Text(
          '只清除从数据源抓取到的汇率与抓取时间，手工覆盖与基准币保持不变。'
          '清除后相关币种回到未设或手工覆盖值。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('clearFetchedRatesConfirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _viewModel.clearFetchedRates();
    }
  }

  Future<void> _openNetWorth() async {
    await Navigator.of(context).push<void>(
      ledgerPageRoute<void>(
        builder: (BuildContext context) => NetWorthPage(
          accounts: widget.accounts,
          exchangeRates: widget.exchangeRates,
          currencies: widget.currencies,
        ),
      ),
    );
  }

  Future<void> _editRate(ExchangeRateRowView row) async {
    if (row.currency.code == kBaseCurrencyCode) {
      showMessage(context, 'CNY 是基准币，汇率恒为 1，不能覆盖');
      return;
    }
    final result = await showDialog<_RateEditResult>(
      context: context,
      builder: (BuildContext context) => _ExchangeRateEditDialog(
        currency: row.currency,
        initialText: _viewModel.ratioTextFor(row.currency.code),
        canDelete: _viewModel.hasOverride(row.currency.code),
      ),
    );
    if (result == null) {
      return;
    }
    if (result.delete) {
      await _viewModel.deleteOverride(row.currency.code);
      return;
    }
    final rate = result.rateScaled;
    if (rate != null) {
      await _viewModel.saveOverride(row.currency.code, rate);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        _showPendingMessage();
        return Scaffold(
          appBar: AppBar(
            title: const Text('汇率'),
            actions: <Widget>[
              IconButton(
                key: const Key('exchangeRatesRefresh'),
                tooltip: '刷新汇率',
                onPressed: _viewModel.isRefreshing ? null : _viewModel.refresh,
                icon: _viewModel.isRefreshing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
              ),
              PopupMenuButton<String>(
                key: const Key('exchangeRatesMenu'),
                tooltip: '更多',
                onSelected: (String value) {
                  switch (value) {
                    case 'netWorth':
                      _openNetWorth();
                    case 'clear':
                      _confirmClearFetched();
                  }
                },
                itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    value: 'netWorth',
                    child: Text('净资产折算'),
                  ),
                  PopupMenuItem<String>(
                    key: const Key('clearFetchedRates'),
                    value: 'clear',
                    enabled: _viewModel.hasFetchedRates,
                    child: const Text('清除抓取到的汇率'),
                  ),
                ],
              ),
            ],
          ),
          body: ContentWidth(
            maxWidth: kPageContentMaxWidth,
            child: AsyncSection<ExchangeRatesData>(
              part: _viewModel.part,
              isEmpty: false,
              onRetry: _viewModel.load,
              fallbackMessage: '汇率加载失败',
              child: _buildList(context),
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _viewModel.rows;
    return ListView(
      key: const Key('exchangeRatesList'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: <Widget>[
        _headerCard(context),
        const SizedBox(height: kSectionGap),
        if (!_viewModel.hasRates)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InlineBannerCard(
              tone: BannerTone.info,
              icon: Icons.info_outline,
              message: '还没有任何汇率。刷新所选数据源，或为常用币种添加手工汇率。',
            ),
          ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        key: const Key('exchangeRateSearch'),
                        controller: _searchController,
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          hintText: '搜索币种代码或名称',
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : IconButton(
                                  key: const Key('exchangeRateSearchClear'),
                                  tooltip: '清除搜索',
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () => _searchController.clear(),
                                ),
                        ),
                      ),
                    ),
                    PopupMenuButton<ExchangeRateSort>(
                      key: const Key('exchangeRateSort'),
                      tooltip: '排序',
                      icon: const Icon(Icons.sort),
                      initialValue: _viewModel.settings.sort,
                      onSelected: _viewModel.setSort,
                      itemBuilder: (BuildContext context) =>
                          <PopupMenuEntry<ExchangeRateSort>>[
                            for (final sort in ExchangeRateSort.values)
                              PopupMenuItem<ExchangeRateSort>(
                                key: Key(
                                  'exchangeRateSort_${sort.storageCode}',
                                ),
                                value: sort,
                                child: Text('按${sort.label}排序'),
                              ),
                          ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (rows.isEmpty)
                EmptyState(
                  icon: Icons.search_off,
                  title: '没有匹配的币种',
                  message: '换一个关键词，或清除搜索后查看全部币种。',
                  action: TextButton(
                    key: const Key('exchangeRateEmptyClear'),
                    onPressed: () => _searchController.clear(),
                    child: const Text('清除搜索'),
                  ),
                )
              else
                for (final row in rows) ...<Widget>[
                  _rowTile(context, row),
                  if (row != rows.last) const Divider(height: 1),
                ],
            ],
          ),
        ),
        const SizedBox(height: kSectionGap),
        _sourceCard(context),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '基准币固定为 CNY，不提供更改入口；任意两种货币之间的汇率都由两行相除得出。'
            '手工覆盖优先于数据源抓取值，删除覆盖即回落到抓取值。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _headerCard(BuildContext context) {
    final base = _viewModel.baseCurrency;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ListTile(
            key: const Key('exchangeRateBaseCurrency'),
            leading: const Icon(Icons.swap_horiz),
            title: const Text('展示基准'),
            subtitle: Text('${base.name} · ${base.code}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickBaseCurrency,
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              key: const Key('exchangeRateBaseAmount'),
              controller: _baseAmountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '基准金额',
                suffixText: base.code,
                helperText: '每行显示该金额按汇率换算到对应币种的结果',
                errorText: _viewModel.baseAmountMinor == null
                    ? '请输入大于零的金额'
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rowTile(BuildContext context, ExchangeRateRowView row) {
    final theme = Theme.of(context);
    final entry = row.entry;
    final isFixedBase = row.currency.code == kBaseCurrencyCode;
    final isDisplayBase = row.currency.code == _viewModel.baseCurrencyCode;
    final subtitle = StringBuffer();
    if (isDisplayBase) {
      subtitle.write(isFixedBase ? '基准币，汇率恒为 1' : '展示基准，汇率恒为 1');
    } else if (row.rateText == null) {
      subtitle.write('未设汇率');
    } else {
      subtitle.write(row.rateText);
      subtitle.write(
        entry.origin == ExchangeRateOrigin.manualOverride
            ? ' · 手工覆盖'
            : ' · 数据源',
      );
    }
    final updatedAt = row.updatedAt;
    if (updatedAt != null && !isDisplayBase) {
      subtitle.write(' · ${_formatTimestamp(updatedAt)}');
    }
    return ListTile(
      key: Key('exchangeRateRow${row.currency.code}'),
      title: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              row.currency.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            row.currency.code,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (entry.origin == ExchangeRateOrigin.manualOverride) ...<Widget>[
            const SizedBox(width: 8),
            _ManualRateBadge(),
          ],
        ],
      ),
      subtitle: Text(
        subtitle.toString(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 132),
        child: Text(
          row.convertedValue == null
              ? '未设'
              : '${row.convertedValue} ${row.currency.code}',
          textAlign: TextAlign.right,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            color: row.convertedValue == null
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurface,
          ),
        ),
      ),
      onTap: () => _editRate(row),
    );
  }

  Widget _sourceCard(BuildContext context) {
    final theme = Theme.of(context);
    final source = _viewModel.sourceName;
    final fetchedAt = _viewModel.snapshot?.fetchedAtMs;
    final sourceId = _viewModel.sourceId;
    final definition = ExchangeRateSources.find(sourceId);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ListTile(
            key: const Key('exchangeRateSourceInfo'),
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('数据源'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(source),
                if (definition != null && definition.referenceUrl.isNotEmpty)
                  Text(
                    definition.referenceUrl,
                    key: const Key('exchangeRateReferenceUrl'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('最近抓取'),
            subtitle: Text(
              fetchedAt == null
                  ? '还没有抓取过汇率'
                  : _formatTimestamp(
                      DateTime.fromMillisecondsSinceEpoch(
                        fetchedAt,
                        isUtc: true,
                      ),
                    ),
            ),
          ),
          const Divider(height: 1),
          const ListTile(
            leading: Icon(Icons.tune),
            title: Text('刷新设置'),
            subtitle: Text('在「设置 · 汇率」调整数据源、自动刷新、缓存、代理与证书校验'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              sourceId == kManualExchangeRateSourceId
                  ? '纯手工数据源不发起任何网络请求。'
                  : '刷新只会请求该数据源的固定地址，不携带任何账本数据；失败时保留原有汇率。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPendingMessage() {
    final message = _viewModel.message;
    if (message == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _viewModel.clearMessage();
      showMessage(context, message);
    });
  }

  static String _formatTimestamp(DateTime utc) {
    final local = utc.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${formatLocalDate(local)} ${two(local.hour)}:${two(local.minute)}';
  }
}

/// Marker of a manually maintained rate.
class _ManualRateBadge extends StatelessWidget {
  const _ManualRateBadge();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '手工',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: scheme.onPrimaryContainer),
      ),
    );
  }
}

/// What the edit dialog decided.
class _RateEditResult {
  const _RateEditResult.save(this.rateScaled) : delete = false;

  const _RateEditResult.delete() : rateScaled = null, delete = true;

  final int? rateScaled;
  final bool delete;
}

/// Ratio based editor, matching the reference product.
class _ExchangeRateEditDialog extends StatefulWidget {
  const _ExchangeRateEditDialog({
    required this.currency,
    required this.initialText,
    required this.canDelete,
  });

  final Currency currency;
  final String initialText;
  final bool canDelete;

  @override
  State<_ExchangeRateEditDialog> createState() =>
      _ExchangeRateEditDialogState();
}

class _ExchangeRateEditDialogState extends State<_ExchangeRateEditDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final parsed = ExchangeRateRules.parseRatioInput(_controller.text);
    if (!parsed.isValid) {
      setState(() => _error = parsed.message);
      return;
    }
    Navigator.of(context).pop(_RateEditResult.save(parsed.rateScaled!));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('设置 ${widget.currency.code} 汇率'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '按「基准金额 : 目标金额」录入，例如 1 CNY = 7.24 ${widget.currency.code} 时输入 1 : 7.24。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('exchangeRateRatioInput'),
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'CNY : ${widget.currency.code}',
              errorText: _error,
            ),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actions: <Widget>[
        if (widget.canDelete)
          TextButton(
            key: const Key('exchangeRateDelete'),
            onPressed: () =>
                Navigator.of(context).pop(const _RateEditResult.delete()),
            child: const Text('删除覆盖'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('exchangeRateSave'),
          onPressed: _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
