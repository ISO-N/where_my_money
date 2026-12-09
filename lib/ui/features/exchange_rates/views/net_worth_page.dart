import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/exchange_rate_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/money/money.dart';
import '../../../../domain/services/exchange_rate_sources.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/pickers.dart';
import '../../../core/tokens.dart';
import '../../../core/widgets.dart';
import '../view_models/net_worth_view_model.dart';

/// Converts the current account balances into one currency, read only.
///
/// The view never writes: it does not change a balance, a rate or a statistics
/// figure. Currencies without a rate are listed separately and left out of the
/// total, so no amount is ever treated as if its rate were one.
class NetWorthPage extends StatefulWidget {
  const NetWorthPage({
    super.key,
    required this.accounts,
    required this.exchangeRates,
    required this.currencies,
  });

  final AccountRepository accounts;
  final ExchangeRateRepository exchangeRates;
  final CurrencyLookup currencies;

  @override
  State<NetWorthPage> createState() => _NetWorthPageState();
}

class _NetWorthPageState extends State<NetWorthPage> {
  late final NetWorthViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = NetWorthViewModel(
      accounts: widget.accounts,
      exchangeRates: widget.exchangeRates,
      currencies: widget.currencies,
    )..load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _pickBaseCurrency() async {
    final currencies = _viewModel.selectableBaseCurrencies;
    if (currencies.length < 2) {
      showMessage(context, '还没有可用的汇率，无法切换折算基准');
      return;
    }
    final picked = await Navigator.of(context).push<Currency>(
      ledgerPageRoute<Currency>(
        builder: (BuildContext context) => CurrencyPickerPage(
          title: '选择折算基准',
          currencies: currencies,
          selectedCode: _viewModel.baseCurrencyCode,
        ),
      ),
    );
    if (picked != null) {
      _viewModel.setBaseCurrency(picked.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: AppBar(title: const Text('净资产折算')),
          body: ContentWidth(
            maxWidth: kPageContentMaxWidth,
            child: AsyncSection<List<Account>>(
              part: _viewModel.state,
              isEmpty: _viewModel.accountCount == 0,
              empty: const EmptyState(
                icon: Icons.account_balance_wallet_outlined,
                title: '还没有账户',
                message: '创建资金账户并记账后，这里会按当前汇率折算各币种余额。',
              ),
              onRetry: _viewModel.load,
              fallbackMessage: '净资产加载失败',
              child: _buildBody(context),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final base = _viewModel.baseCurrency;
    final converted = _viewModel.convertedTotals;
    final unset = _viewModel.unsetTotals;
    final sourceId = _viewModel.sourceId;
    final fetchedAt = _viewModel.fetchedAt;
    return ListView(
      key: const Key('netWorthList'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: <Widget>[
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            key: const Key('netWorthBaseCurrency'),
            leading: const Icon(Icons.swap_horiz),
            title: const Text('折算基准'),
            subtitle: Text('${base.name} · ${base.code}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickBaseCurrency,
          ),
        ),
        const SizedBox(height: kSectionGap),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('折算合计', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Text(
                  Money.formatWithCode(_viewModel.totalMinor, base),
                  key: const Key('netWorthTotal'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '按当前汇率折算，仅供参考，非统计口径',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  sourceId == null
                      ? '还没有抓取过汇率，也可先为币种添加手工汇率。'
                      : '数据源：${ExchangeRateSources.displayNameOf(sourceId)}'
                            '${fetchedAt == null ? '' : ' · ${_formatTimestamp(fetchedAt)}'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: kSectionGap),
        if (converted.isNotEmpty)
          _totalsCard(
            context,
            title: '已折算币种',
            totals: converted,
            base: base,
            counted: true,
          ),
        if (unset.isNotEmpty) ...<Widget>[
          const SizedBox(height: kSectionGap),
          _totalsCard(
            context,
            title: '缺少汇率的币种',
            totals: unset,
            base: base,
            counted: false,
          ),
        ],
        const SizedBox(height: kSectionGap),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '折算只针对账户的当前余额，不改变任何流水、余额或统计口径；'
            '汇率变化后合计会随之变化。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _totalsCard(
    BuildContext context, {
    required String title,
    required List<NetWorthCurrencyTotal> totals,
    required Currency base,
    required bool counted,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(title, style: theme.textTheme.titleSmall),
          ),
          if (!counted)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                '这些币种没有有效汇率，单独列出且不计入合计。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final total in totals) ...<Widget>[
            const Divider(height: 1),
            ListTile(
              key: Key('netWorth${total.currency.code}'),
              title: Text('${total.currency.name} · ${total.currency.code}'),
              subtitle: Text(
                '余额 ${Money.formatWithCode(total.balanceMinor, total.currency)}',
              ),
              trailing: Text(
                counted
                    ? Money.formatWithCode(total.convertedMinor!, base)
                    : '未计入',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                  color: counted
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _formatTimestamp(DateTime utc) {
    final local = utc.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${formatLocalDate(local)} ${two(local.hour)}:${two(local.minute)}';
  }
}
