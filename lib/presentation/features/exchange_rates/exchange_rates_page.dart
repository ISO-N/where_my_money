import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/exchange_rate.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import '../../shared/quote_age.dart';
import 'exchange_rate_controller.dart';

class ExchangeRatesPage extends ConsumerWidget {
  const ExchangeRatesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nowMs = ref.watch(clockProvider).nowMs;
    final controllerState = ref.watch(exchangeRateControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('手工报价')),
      body: asyncContent(ref.watch(settingsProvider), (settings) {
        final preferences = LocalPreferences(settings);
        return asyncContent(ref.watch(exchangeRatesProvider), (rates) {
          return PageList(
            children: [
              Text('本地手工报价', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text(
                '报价仅用于总览与统计的估值展示，不联网、不修改任何交易或原币余额投影。无多跳/三角折算；缺少货币对时会保留未折算原币分组。',
              ),
              Text(
                '超过 $exchangeRateStaleDays 天未更新的报价会标记为过旧；旧报价仍按其日期生效，不会静默替换为 1:1。',
              ),
              const SizedBox(height: 12),
              if (controllerState.busy) const LinearProgressIndicator(),
              if (controllerState.error != null)
                ErrorNotice(controllerState.error!),
              FilledButton.icon(
                key: const Key('new-exchange-rate'),
                onPressed: controllerState.busy
                    ? null
                    : () => context.push('/settings/exchange-rates/new'),
                icon: const Icon(Icons.add),
                label: const Text('新增手工报价'),
              ),
              const SizedBox(height: 12),
              if (rates.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('暂无存活的手工报价。缺失货币对时，总览与统计会标记「已折算部分」。'),
                  ),
                )
              else
                for (final rate in rates)
                  _ExchangeRateCard(
                    rate: rate,
                    preferences: preferences,
                    nowMs: nowMs,
                    busy: controllerState.busy,
                    onEdit: () => context.push(
                      '/settings/exchange-rates/${rate.id}/edit',
                    ),
                    onDelete: () => _delete(context, ref, rate),
                  ),
            ],
          );
        });
      }),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ExchangeRate rate,
  ) async {
    final confirmed = await confirmAction(
      context,
      '删除这条报价？',
      '将软删除 ${rate.baseCurrency} → ${rate.quoteCurrency} 这条报价。总览与统计会按剩余报价重新估值，历史交易与原币余额不会改变。',
      confirm: '删除报价',
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(exchangeRateControllerProvider.notifier).delete(rate);
  }
}

class _ExchangeRateCard extends StatelessWidget {
  const _ExchangeRateCard({
    required this.rate,
    required this.preferences,
    required this.nowMs,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
  });
  final ExchangeRate rate;
  final LocalPreferences preferences;
  final int nowMs;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stale = isStaleRate(rate.quotedAt, nowMs);
    final future = isFutureRate(rate.quotedAt, nowMs);
    return Card(
      key: Key('exchange-rate-${rate.id}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${rate.baseCurrency} → ${rate.quoteCurrency}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '1 ${rate.baseCurrency} = ${formatPositiveRational(rate.ratio)} ${rate.quoteCurrency}',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '报价时间：${formatLocalDateTime(rate.quotedAt, preferences.timezone, dateFormat: preferences.dateFormat, includeSeconds: false)}（${preferences.timezone}）',
              style: theme.textTheme.bodySmall,
            ),
            if (rate.note.isNotEmpty)
              Text('备注：${rate.note}', style: theme.textTheme.bodySmall),
            if (stale || future) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (stale)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '过旧报价（超过 $exchangeRateStaleDays 天）',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  if (future)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('未来报价（估值时暂不生效）'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 4),
            Text(
              '来源：${rate.source} · 修订 ${rate.metadata.revision} · 精确有理数 ${rate.ratio.numerator}/${rate.ratio.denominator}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: Key('edit-exchange-rate-${rate.id}'),
                  onPressed: busy ? null : onEdit,
                  child: const Text('修改'),
                ),
                TextButton(
                  key: Key('delete-exchange-rate-${rate.id}'),
                  onPressed: busy ? null : onDelete,
                  child: const Text('软删除'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
