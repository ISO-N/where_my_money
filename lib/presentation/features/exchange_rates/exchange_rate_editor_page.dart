import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/exchange_rate.dart';
import '../../../domain/value_objects/manual_rate.dart';
import '../../../domain/value_objects/revision.dart';
import '../../shared/currency_field.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';
import '../../shared/local_preferences.dart';
import 'exchange_rate_controller.dart';

class ExchangeRateEditorPage extends ConsumerWidget {
  const ExchangeRateEditorPage({super.key, this.id});
  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (id == null) {
      return asyncContent(
        ref.watch(settingsProvider),
        (rows) => _ExchangeRateForm(
          old: null,
          preferences: LocalPreferences(rows),
          nowMs: ref.watch(clockProvider).nowMs,
        ),
        title: '新增手工报价',
      );
    }
    return asyncContent(ref.watch(exchangeRateProvider(id!)), (rate) {
      if (rate == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('修改手工报价')),
          body: const PageList(children: [Text('报价不存在或已删除。')]),
        );
      }
      return asyncContent(ref.watch(settingsProvider), (rows) {
        return _ExchangeRateForm(
          key: ValueKey(rate.id),
          old: rate,
          preferences: LocalPreferences(rows),
          nowMs: ref.watch(clockProvider).nowMs,
        );
      }, title: '修改手工报价');
    }, title: '修改手工报价');
  }
}

class _ExchangeRateForm extends ConsumerStatefulWidget {
  const _ExchangeRateForm({
    super.key,
    required this.old,
    required this.preferences,
    required this.nowMs,
  });
  final ExchangeRate? old;
  final LocalPreferences preferences;
  final int nowMs;

  @override
  ConsumerState<_ExchangeRateForm> createState() => _ExchangeRateFormState();
}

class _ExchangeRateFormState extends ConsumerState<_ExchangeRateForm> {
  late String _base;
  late String _quote;
  late final TextEditingController _decimal;
  late final TextEditingController _date;
  late final TextEditingController _time;
  late final TextEditingController _note;
  bool _dirty = false;
  bool _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final old = widget.old;
    if (old != null) {
      _base = old.baseCurrency;
      _quote = old.quoteCurrency;
      _decimal = TextEditingController(text: formatPositiveRational(old.ratio));
      final local = tz.TZDateTime.fromMillisecondsSinceEpoch(
        LedgerCalendar(widget.preferences.timezone).location,
        old.quotedAt,
      );
      _date = TextEditingController(
        text: LocalDate(local.year, local.month, local.day).toString(),
      );
      _time = TextEditingController(
        text:
            '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}',
      );
      _note = TextEditingController(text: old.note);
    } else {
      _quote = widget.preferences.currency;
      _base = _quote == 'USD' ? 'CNY' : 'USD';
      _decimal = TextEditingController();
      _date = TextEditingController();
      _time = TextEditingController();
      _note = TextEditingController();
      _setNow(initial: true);
    }
  }

  void _setNow({bool initial = false}) {
    final local = tz.TZDateTime.fromMillisecondsSinceEpoch(
      LedgerCalendar(widget.preferences.timezone).location,
      widget.nowMs,
    );
    _date.text = LocalDate(local.year, local.month, local.day).toString();
    _time.text =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    if (!initial) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _decimal.dispose();
    _date.dispose();
    _time.dispose();
    _note.dispose();
    super.dispose();
  }

  int _quotedAt() {
    final dateParts = _date.text.trim().split('-').map(int.tryParse).toList();
    if (dateParts.length != 3 || dateParts.any((part) => part == null)) {
      throw const ValidationFailure('报价日期请使用 yyyy-MM-dd。', field: 'date');
    }
    final date = LocalDate(dateParts[0]!, dateParts[1]!, dateParts[2]!);
    final timeMatch = RegExp(r'^([01][0-9]|2[0-3]):([0-5][0-9])$')
        .firstMatch(_time.text.trim());
    if (timeMatch == null) {
      throw const ValidationFailure('报价时间请使用 24 小时制 HH:mm。', field: 'time');
    }
    final hour = int.parse(timeMatch.group(1)!);
    final minute = int.parse(timeMatch.group(2)!);
    final local = tz.TZDateTime(
      LedgerCalendar(widget.preferences.timezone).location,
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
    final quotedAt = local.millisecondsSinceEpoch;
    if (quotedAt < 0) {
      throw const ValidationFailure('报价时间不能早于 Unix 纪元。', field: 'date');
    }
    return quotedAt;
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_base == _quote) {
        throw const ValidationFailure(
          '同币种不能录入手工报价，请选择不同币种。',
          field: 'currencyPair',
        );
      }
      if (_note.text.runes.length > 1000) {
        throw const ValidationFailure('备注最多 1000 个字符。', field: 'note');
      }
      final command = ManualRate(
        id: widget.old?.id,
        expectedRevision: widget.old == null
            ? null
            : Revision(widget.old!.metadata.revision),
        baseCurrency: _base,
        quoteCurrency: _quote,
        decimalRate: _decimal.text,
        quotedAt: _quotedAt(),
        note: _note.text,
      );
      final id = await ref
          .read(exchangeRateControllerProvider.notifier)
          .save(command);
      if (!mounted) return;
      if (id == null) {
        setState(() {
          _busy = false;
          _error =
              ref.read(exchangeRateControllerProvider).error ??
              const ValidationFailure('保存手工报价失败。', field: 'rate');
        });
        return;
      }
      setState(() {
        _busy = false;
        _dirty = false;
      });
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/settings/exchange-rates');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final old = widget.old;
    return DraftGuard(
      dirty: _dirty,
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(title: Text(old == null ? '新增手工报价' : '修改手工报价')),
        body: PageList(
          children: [
            Text(
              '报价以纯十进制字符串保存并约分，不经过 double。只支持手工报价，不进行隐含三角折算。',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            CurrencyField(
              key: const Key('exchange-rate-base'),
              value: _base,
              label: '基准币种',
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      _base = value;
                      _dirty = true;
                    }),
            ),
            const SizedBox(height: 8),
            CurrencyField(
              key: const Key('exchange-rate-quote'),
              value: _quote,
              label: '计价币种',
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      _quote = value;
                      _dirty = true;
                    }),
            ),
            if (_base == _quote)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '基准币种与计价币种不能相同。',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('exchange-rate-value'),
              controller: _decimal,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: '报价（纯十进制，最多 12 位小数）',
                helperText: '例如 7.25 表示 1 基准币 = 7.25 计价币；不接受 0、负数或科学计数法。',
                helperMaxLines: 4,
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('exchange-rate-date'),
              controller: _date,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: '报价日期 yyyy-MM-dd',
                helperText: '按账本时区解释。',
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('exchange-rate-time'),
              controller: _time,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: '报价时间 HH:mm（24 小时制）',
                helperText:
                    '账本时区：${widget.preferences.timezone} · 每周起始日：${weekStartLabel(widget.preferences.weekStartsOn)}',
                helperMaxLines: 3,
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('exchange-rate-now'),
                onPressed: _busy ? null : _setNow,
                child: const Text('使用当前时间'),
              ),
            ),
            TextField(
              key: const Key('exchange-rate-note'),
              controller: _note,
              enabled: !_busy,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: '备注（可选）',
                helperText: '仅本地保存；不会修改交易或余额。',
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            if (old != null)
              Text(
                '当前修订 ${old.metadata.revision}。修改使用 CAS；如果报价已被其他页面更新或删除，将提示冲突且不会覆盖。',
                style: theme.textTheme.bodySmall,
              ),
            if (_error != null) ...[
              if (_error is RevisionConflict)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'CAS 冲突：该报价已被更新或删除，本次修改未保存。请返回列表刷新后再试。',
                    key: const Key('exchange-rate-conflict'),
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ErrorNotice(_error!),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('exchange-rate-save'),
              onPressed: _busy ? null : _save,
              child: Text(old == null ? '保存报价' : '保存修改'),
            ),
          ],
        ),
      ),
    );
  }
}
