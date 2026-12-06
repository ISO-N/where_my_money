import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../../domain/money/money.dart';
import '../../../core/widgets.dart';
import '../../categories/views/category_picker_page.dart';
import '../../tags/views/tag_picker_page.dart';

/// One pending occurrence: its failure, a reference correction and a retry.
///
/// Amounts, their currencies and the original nominal instant never change
/// here; only references may be replaced, which is exactly what the repository
/// revalidates inside the retry transaction.
class ScheduledOccurrencePage extends StatefulWidget {
  const ScheduledOccurrencePage({
    super.key,
    required this.store,
    required this.occurrenceId,
  });

  final LedgerStore store;
  final int occurrenceId;

  @override
  State<ScheduledOccurrencePage> createState() =>
      _ScheduledOccurrencePageState();
}

class _ScheduledOccurrencePageState extends State<ScheduledOccurrencePage> {
  ScheduledOccurrence? _occurrence;
  int? _sourceAccountId;
  int? _destinationAccountId;
  int? _categoryId;
  Set<int> _tagIds = <int>{};
  bool _loading = true;
  bool _submitting = false;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  List<({int id, String label})> _accounts = const <({int id, String label})>[];
  String _categoryName = '选择分类';
  Map<int, String> _tagNames = const <int, String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final pending = await widget.store.scheduledOccurrences
        .loadPendingOccurrences();
    ScheduledOccurrence? found;
    for (final occurrence in pending) {
      if (occurrence.id == widget.occurrenceId) {
        found = occurrence;
      }
    }
    final accounts = await widget.store.accounts.loadAccounts();
    final tags = await widget.store.tags.loadTags();
    if (!mounted) {
      return;
    }
    setState(() {
      _occurrence = found;
      _accounts = <({int id, String label})>[
        for (final account in accounts)
          (
            id: account.id,
            label: '${account.name} (${account.currency.code})'
                '${account.effectivelyHidden ? ' · 已隐藏' : ''}',
          ),
      ];
      _tagNames = <int, String>{for (final tag in tags) tag.id: tag.name};
      if (found != null) {
        _sourceAccountId = found.snapshot.sourceAccountId;
        _destinationAccountId = found.snapshot.destinationAccountId;
        _categoryId = found.snapshot.categoryId;
        _tagIds = <int>{...found.snapshot.tagIds};
        _categoryName = '分类 #${found.snapshot.categoryId}';
      }
      _loading = false;
    });
    if (found != null && found.snapshot.categoryId != null) {
      final category = await widget.store.categories.findCategory(
        found.snapshot.categoryId!,
      );
      if (mounted && category != null) {
        setState(() => _categoryName = category.name);
      }
    }
  }

  Future<void> _pickCategory() async {
    final occurrence = _occurrence;
    if (occurrence == null) {
      return;
    }
    final category = await Navigator.of(context).push<Category>(
      MaterialPageRoute<Category>(
        builder: (BuildContext context) => CategoryPickerPage(
          store: widget.store,
          kind: occurrence.snapshot.kind,
          selectedId: _categoryId,
        ),
      ),
    );
    if (!mounted || category == null) {
      return;
    }
    setState(() {
      _categoryId = category.id;
      _categoryName = category.name;
    });
  }

  Future<void> _pickTags() async {
    final selected = await Navigator.of(context).push<Set<int>>(
      MaterialPageRoute<Set<int>>(
        builder: (BuildContext context) => TagPickerPage(
          store: widget.store,
          selectedIds: _tagIds,
          originalHiddenIds: <int>{
            for (final id in _tagIds)
              if (_tagNames[id] == null) id,
          },
          maxSelection: 10,
        ),
      ),
    );
    if (!mounted || selected == null) {
      return;
    }
    setState(() => _tagIds = selected);
  }

  Future<void> _saveCorrection() async {
    final occurrence = _occurrence;
    if (occurrence == null || _submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _fieldErrors = const <String, String>{};
    });
    try {
      await widget.store.scheduledOccurrences.correctOccurrence(
        ScheduledOccurrenceCorrection(
          occurrenceId: occurrence.id,
          sourceAccountId: _sourceAccountId ?? occurrence.snapshot.sourceAccountId,
          destinationAccountId: _destinationAccountId,
          categoryId: _categoryId,
          tagIds: _tagIds,
        ),
      );
      await _load();
      if (mounted) {
        showMessage(context, '已保存修正，可以重试入账');
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _formError = error is Exception
              ? error.toString().replaceFirst('Exception: ', '')
              : '保存修正失败，请重试';
          if (error is LedgerFailure) {
            _fieldErrors = error.fieldErrors;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _retry() async {
    final occurrence = _occurrence;
    if (occurrence == null || _submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
    });
    try {
      final outcome = await widget.store.scheduledOccurrences.retryOccurrence(
        occurrence.id,
        nowMs: widget.store.timeSource.nowUtc().millisecondsSinceEpoch,
      );
      if (!mounted) {
        return;
      }
      switch (outcome) {
        case ScheduledRetryOutcome.posted:
          Navigator.of(context).pop(true);
        case ScheduledRetryOutcome.storageFailed:
          showMessage(context, '本地存储暂不可写，期次仍待处理，可稍后重试');
        case ScheduledRetryOutcome.failed:
        case ScheduledRetryOutcome.deferred:
          await _load();
          if (mounted) {
            showMessage(context, '仍未能入账，请查看失败原因');
          }
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, '$error');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_submitting,
      child: Scaffold(
        appBar: AppBar(title: const Text('待处理期次')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _occurrence == null
            ? const ErrorView(message: '期次不存在或已处理')
            : _body(context, _occurrence!),
      ),
    );
  }

  Widget _body(BuildContext context, ScheduledOccurrence occurrence) {
    final scheme = Theme.of(context).colorScheme;
    final snapshot = occurrence.snapshot;
    final currency =
        widget.store.currencies.find(snapshot.currencyCode) ??
        widget.store.currencies.find('CNY')!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '计划「${snapshot.planName}」',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '原定 ${formatLocalDate(occurrence.nominalDate)} '
                  '· ${occurrence.timezoneId}',
                ),
                const SizedBox(height: 4),
                Text(
                  '实际时刻 ${occurrence.occurredAt.localDateTimeLabel}',
                ),
                const SizedBox(height: 12),
                InfoRow(
                  label: '金额',
                  value: Money.formatWithCode(
                    BigInt.from(snapshot.amountMinor),
                    currency,
                  ),
                ),
                InfoRow(
                  label: '状态',
                  value: occurrence.status.label,
                ),
              ],
            ),
          ),
        ),
        if (occurrence.hasFailure)
          Card(
            color: scheme.errorContainer,
            margin: const EdgeInsets.only(top: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '待处理原因',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: scheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    occurrence.failureMessage ??
                        occurrence.failureCode?.label ??
                        '引用不可用',
                    key: const Key('occurrenceFailure'),
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                  if (occurrence.failureField != null)
                    Text(
                      '字段：${occurrence.failureField!.label}',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text('修正引用', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          '金额、币种和原定时刻保持不变；替换账户需保持该侧原币种。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: const Key('occurrenceSource'),
          initialValue: _accounts.any((a) => a.id == _sourceAccountId)
              ? _sourceAccountId
              : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: '来源账户',
            errorText: _fieldErrors['sourceAccountId'],
          ),
          items: <DropdownMenuItem<int>>[
            for (final account in _accounts)
              DropdownMenuItem<int>(
                value: account.id,
                child: Text(
                  account.label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _submitting
              ? null
              : (int? id) => setState(() => _sourceAccountId = id),
        ),
        if (snapshot.kind == TransactionKind.transfer) ...<Widget>[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: const Key('occurrenceDestination'),
            initialValue:
                _accounts.any((a) => a.id == _destinationAccountId)
                ? _destinationAccountId
                : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: '转入账户',
              errorText: _fieldErrors['destinationAccountId'],
            ),
            items: <DropdownMenuItem<int>>[
              for (final account in _accounts)
                DropdownMenuItem<int>(
                  value: account.id,
                  child: Text(
                    account.label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _submitting
                ? null
                : (int? id) => setState(() => _destinationAccountId = id),
          ),
        ],
        const SizedBox(height: 12),
        InkWell(
          key: const Key('occurrenceCategory'),
          onTap: _submitting ? null : _pickCategory,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '分类',
              suffixIcon: const Icon(Icons.chevron_right),
              errorText: _fieldErrors['categoryId'],
            ),
            child: Text(_categoryName),
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          key: const Key('occurrenceTags'),
          onTap: _submitting ? null : _pickTags,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: '标签',
              suffixIcon: const Icon(Icons.chevron_right),
              errorText: _fieldErrors['tagIds'],
            ),
            child: Text(
              _tagIds.isEmpty
                  ? '选择标签'
                  : _tagIds
                        .map((id) => _tagNames[id] ?? '标签 #$id')
                        .join('、'),
            ),
          ),
        ),
        if (_formError != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _formError!,
            style: TextStyle(color: scheme.error),
          ),
        ],
        const SizedBox(height: 24),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                key: const Key('occurrenceSaveCorrection'),
                onPressed: _submitting ? null : _saveCorrection,
                child: const Text('保存修正'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                key: const Key('occurrenceRetry'),
                onPressed: _submitting ? null : _retry,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('重试入账'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
