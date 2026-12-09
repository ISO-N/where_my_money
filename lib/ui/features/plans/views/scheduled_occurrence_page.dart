import 'package:material_ui/material_ui.dart';

import '../plans_deps.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../../domain/money/money.dart';
import '../../../core/async_part.dart';
import '../../../core/layout.dart';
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
    required this.deps,
    required this.occurrenceId,
  });

  final PlansDeps deps;
  final int occurrenceId;

  @override
  State<ScheduledOccurrencePage> createState() =>
      _ScheduledOccurrencePageState();
}

/// Loaded occurrence plus the references its correction form offers.
typedef _ScheduledOccurrenceData = ({
  ScheduledOccurrence occurrence,
  List<({int id, String label})> accounts,
  Map<int, String> tagNames,
});

class _ScheduledOccurrencePageState extends State<ScheduledOccurrencePage> {
  AsyncPart<_ScheduledOccurrenceData> _part =
      const AsyncPart<_ScheduledOccurrenceData>.loading();
  int? _sourceAccountId;
  int? _destinationAccountId;
  int? _categoryId;
  Set<int> _tagIds = <int>{};
  bool _submitting = false;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  String _categoryName = '选择分类';

  ScheduledOccurrence? get _occurrence => _part.value?.occurrence;

  List<({int id, String label})> get _accounts =>
      _part.value?.accounts ?? const <({int id, String label})>[];

  Map<int, String> get _tagNames =>
      _part.value?.tagNames ?? const <int, String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final pending = await widget.deps.scheduledOccurrences
          .loadPendingOccurrences();
      ScheduledOccurrence? found;
      for (final occurrence in pending) {
        if (occurrence.id == widget.occurrenceId) {
          found = occurrence;
        }
      }
      if (found == null) {
        if (!mounted) {
          return;
        }
        setState(
          () => _part = _part.withFailure(
            LedgerFailure.notFound('期次不存在或已处理'),
            keepValue: false,
          ),
        );
        return;
      }
      final occurrence = found;
      final accounts = await widget.deps.accounts.loadAccounts();
      final tags = await widget.deps.tags.loadTags();
      String categoryName = '分类 #${occurrence.snapshot.categoryId}';
      final categoryId = occurrence.snapshot.categoryId;
      if (categoryId != null) {
        final category = await widget.deps.categories.findCategory(categoryId);
        if (category != null) {
          categoryName = category.name;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _part = AsyncPart<_ScheduledOccurrenceData>.ready((
          occurrence: occurrence,
          accounts: <({int id, String label})>[
            for (final account in accounts)
              (
                id: account.id,
                label:
                    '${account.name} (${account.currency.code})'
                    '${account.effectivelyHidden ? ' · 已隐藏' : ''}',
              ),
          ],
          tagNames: <int, String>{for (final tag in tags) tag.id: tag.name},
        ));
        _sourceAccountId = occurrence.snapshot.sourceAccountId;
        _destinationAccountId = occurrence.snapshot.destinationAccountId;
        _categoryId = occurrence.snapshot.categoryId;
        _tagIds = <int>{...occurrence.snapshot.tagIds};
        _categoryName = categoryName;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  Future<void> _pickCategory() async {
    final occurrence = _occurrence;
    if (occurrence == null) {
      return;
    }
    final category = await showCategoryPicker(
      context,
      categories: widget.deps.categories,
      icons: widget.deps.icons,
      mediaFiles: widget.deps.mediaFiles,
      picker: widget.deps.picker,
      kind: occurrence.snapshot.kind,
      selectedId: _categoryId,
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
    final selected = await showTagPicker(
      context,
      tags: widget.deps.tags,
      selectedIds: _tagIds,
      originalHiddenIds: <int>{
        for (final id in _tagIds)
          if (_tagNames[id] == null) id,
      },
      maxSelection: 10,
    );
    if (!mounted || selected == null) {
      return;
    }
    setState(() => _tagIds = selected);
  }

  /// Whether the correction form differs from the stored occurrence snapshot.
  bool get _hasChanges {
    final occurrence = _occurrence;
    if (occurrence == null) {
      return false;
    }
    final snapshot = occurrence.snapshot;
    if (_sourceAccountId != snapshot.sourceAccountId) {
      return true;
    }
    if (snapshot.isTransfer &&
        _destinationAccountId != snapshot.destinationAccountId) {
      return true;
    }
    if (_categoryId != snapshot.categoryId) {
      return true;
    }
    return !_sameIds(_tagIds, snapshot.tagIds);
  }

  static bool _sameIds(Set<int> left, Set<int> right) {
    return left.length == right.length && left.containsAll(right);
  }

  /// Writes the corrected references and reloads the occurrence.
  ///
  /// Returns false when the write was rejected, so the caller can stop before
  /// retrying the posting with references that were never stored.
  Future<bool> _applyCorrection() async {
    final occurrence = _occurrence;
    if (occurrence == null) {
      return false;
    }
    try {
      await widget.deps.scheduledOccurrences.correctOccurrence(
        ScheduledOccurrenceCorrection(
          occurrenceId: occurrence.id,
          sourceAccountId:
              _sourceAccountId ?? occurrence.snapshot.sourceAccountId,
          destinationAccountId: _destinationAccountId,
          categoryId: _categoryId,
          tagIds: _tagIds,
        ),
      );
      await _load();
      return true;
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _formError = error is LedgerFailure
              ? error.message
              : error is Exception
              ? error.toString().replaceFirst('Exception: ', '')
              : '保存修正失败，请重试';
          if (error is LedgerFailure) {
            _fieldErrors = error.fieldErrors;
          }
        });
      }
      return false;
    }
  }

  /// Saves a correction only; the occurrence stays pending.
  Future<void> _saveCorrection() async {
    if (_occurrence == null || _submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _fieldErrors = const <String, String>{};
    });
    try {
      if (await _applyCorrection() && mounted) {
        showMessage(context, '已保存修正，可以重试入账');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  /// Saves the correction when the form changed, then retries the posting.
  ///
  /// A rejected correction stops the flow: retrying would post the old
  /// references again and hide the reason the user has to fix.
  Future<void> _saveAndRetry() async {
    if (_occurrence == null || _submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _fieldErrors = const <String, String>{};
    });
    try {
      if (_hasChanges && !await _applyCorrection()) {
        return;
      }
      await _retryPosting();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _retryPosting() async {
    final occurrence = _occurrence;
    if (occurrence == null) {
      return;
    }
    try {
      final outcome = await widget.deps.scheduledOccurrences.retryOccurrence(
        occurrence.id,
        nowMs: widget.deps.timeSource.nowUtc().millisecondsSinceEpoch,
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
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_submitting,
      child: Scaffold(
        appBar: AppBar(title: const Text('待处理期次')),
        body: AsyncSection<_ScheduledOccurrenceData>(
          part: _part,
          isEmpty: false,
          onRetry: _load,
          fallbackMessage: '期次加载失败',
          child: Builder(
            builder: (BuildContext context) => _body(context, _occurrence!),
          ),
        ),
        bottomNavigationBar: _part.hasValue ? _buildActions() : null,
      ),
    );
  }

  Widget _body(BuildContext context, ScheduledOccurrence occurrence) {
    final scheme = Theme.of(context).colorScheme;
    final snapshot = occurrence.snapshot;
    final currency =
        widget.deps.currencies.find(snapshot.currencyCode) ??
        widget.deps.currencies.find('CNY')!;
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                Text('实际时刻 ${occurrence.occurredAt.localDateTimeLabel}'),
                const SizedBox(height: 12),
                InfoRow(
                  label: '金额',
                  value: Money.formatWithCode(
                    BigInt.from(snapshot.amountMinor),
                    currency,
                  ),
                ),
                InfoRow(label: '状态', value: occurrence.status.label),
              ],
            ),
          ),
        ),
        if (occurrence.hasFailure) ...<Widget>[
          const SizedBox(height: 12),
          Card(
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.error_outline,
                        size: 20,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '待处理原因',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: scheme.onErrorContainer),
                      ),
                    ],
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
        ],
      ],
    );
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('修正引用', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          '金额、币种和原定时刻保持不变；替换账户需保持该侧原币种。'
          '只保存修正不会入账，重试才会写入流水。',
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
                child: Text(account.label, overflow: TextOverflow.ellipsis),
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
            initialValue: _accounts.any((a) => a.id == _destinationAccountId)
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
                  child: Text(account.label, overflow: TextOverflow.ellipsis),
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
                  : _tagIds.map((id) => _tagNames[id] ?? '标签 #$id').join('、'),
            ),
          ),
        ),
      ],
    );
    // Wide windows keep the failure reason next to the form, so the field the
    // reason points at is never scrolled away.
    if (Breakpoints.isExpanded(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 2,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 24),
              children: <Widget>[summary],
            ),
          ),
          Expanded(
            flex: 3,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 24),
              children: <Widget>[form],
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[summary, const SizedBox(height: 16), form],
    );
  }

  /// Both paths stay distinct: the primary saves a correction first when the
  /// form changed and then retries the posting, the secondary only saves.
  Widget _buildActions() {
    final changed = _hasChanges;
    return StickyActionBar(
      hint: _formError,
      secondary: OutlinedButton(
        key: const Key('occurrenceSaveCorrection'),
        onPressed: _submitting ? null : _saveCorrection,
        child: const Text('仅保存修正'),
      ),
      primary: FilledButton(
        key: const Key('occurrenceRetry'),
        onPressed: _submitting ? null : _saveAndRetry,
        child: _submitting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(changed ? '保存并重试入账' : '重试入账'),
      ),
    );
  }
}
