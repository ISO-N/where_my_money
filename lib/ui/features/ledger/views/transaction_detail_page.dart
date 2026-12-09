import 'package:material_ui/material_ui.dart';

import '../ledger_deps.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/money/money.dart';
import '../../../core/async_part.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/layout.dart';
import '../../../core/list_rows.dart';
import '../../../core/media_widgets.dart';
import '../../../core/widgets.dart';
import 'attachment_manager_page.dart';
import 'transaction_form_page.dart';
import '../../../core/motion.dart';

/// Read only transaction detail with edit and delete entry points.
class TransactionDetailPage extends StatefulWidget {
  const TransactionDetailPage({
    super.key,
    required this.deps,
    required this.transactionId,
    this.embedded = false,
    this.onDeleted,
  });

  final LedgerDeps deps;
  final int transactionId;

  /// Whether the page is the detail pane of a master-detail layout instead of
  /// its own route. An embedded page never pops the shell route.
  final bool embedded;

  /// Called after a successful delete while [embedded].
  final VoidCallback? onDeleted;

  @override
  State<TransactionDetailPage> createState() => _TransactionDetailPageState();
}

/// Loaded detail of one transaction.
typedef _TransactionDetailData = ({
  TransactionListItem item,

  /// Origin of an automatic transaction, null for a manual entry.
  ScheduledTransactionSource? scheduleSource,
});

class _TransactionDetailPageState extends State<TransactionDetailPage> {
  AsyncPart<_TransactionDetailData> _part =
      const AsyncPart<_TransactionDetailData>.loading();
  bool _changed = false;

  TransactionListItem? get _item => _part.value?.item;

  ScheduledTransactionSource? get _scheduleSource =>
      _part.value?.scheduleSource;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading());
    try {
      final item = await widget.deps.transactions.findTransaction(
        widget.transactionId,
      );
      if (item == null) {
        if (!mounted) {
          return;
        }
        setState(
          () => _part = _part.withFailure(
            LedgerFailure.notFound('流水不存在'),
            keepValue: false,
          ),
        );
        return;
      }
      ScheduledTransactionSource? source;
      if (item.record.scheduleOccurrenceId != null) {
        source = await widget.deps.scheduledOccurrences.loadTransactionSource(
          widget.transactionId,
        );
      }
      if (!mounted) {
        return;
      }
      setState(
        () => _part = AsyncPart<_TransactionDetailData>.ready((
          item: item,
          scheduleSource: source,
        )),
      );
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      ledgerPageRoute<bool>(
        builder: (BuildContext context) => TransactionFormPage(
          deps: widget.deps,
          transactionId: widget.transactionId,
        ),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirmDestructive(
      context,
      title: '删除流水',
      message: '删除后将同时撤销该笔流水对账户余额的影响，此操作不可撤销。',
    );
    if (!confirmed) {
      return;
    }
    try {
      await widget.deps.transactions.deleteTransaction(widget.transactionId);
      if (!mounted) {
        return;
      }
      if (widget.embedded) {
        widget.onDeleted?.call();
      } else {
        Navigator.of(context).pop(true);
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(
          context,
          error is Exception
              ? error.toString().replaceFirst('Exception: ', '')
              : '删除失败，请重试',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Scaffold(
      appBar: AppBar(
        title: const Text('流水详情'),
        actions: <Widget>[
          if (_item != null) ...<Widget>[
            IconButton(
              key: const Key('transactionEdit'),
              tooltip: '编辑',
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
            PopupMenuButton<String>(
              key: const Key('transactionOverflowMenu'),
              tooltip: '更多操作',
              onSelected: (String value) async {
                if (value == 'delete') {
                  await _delete();
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  key: const Key('transactionDelete'),
                  value: 'delete',
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '删除流水',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: AsyncSection<_TransactionDetailData>(
        part: _part,
        isEmpty: false,
        onRetry: _load,
        fallbackMessage: '流水加载失败',
        child: Builder(builder: _buildBody),
      ),
    );
    if (widget.embedded) {
      return content;
    }
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        Navigator.of(context).pop(_changed);
      },
      child: content,
    );
  }

  Widget _buildBody(BuildContext context) {
    final item = _item!;
    final record = item.record;
    final scheme = Theme.of(context).colorScheme;
    final currency = widget.deps.currencies.find(record.currencyCode);
    final categoryColor = item.categoryColorRgb == null
        ? scheme.primary
        : Color(0xFF000000 | item.categoryColorRgb!);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    CircleAvatar(
                      backgroundColor: categoryColor.withValues(alpha: 0.15),
                      foregroundColor: categoryColor,
                      child: Icon(
                        item.categoryIconKey == null
                            ? _kindIcon(record.kind)
                            : iconForKey(item.categoryIconKey),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.categoryName ??
                                (record.kind == TransactionKind.transfer
                                    ? '转账'
                                    : record.kind.label),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            record.kind.label,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (item.referencesHiddenObject) const HiddenBadge(),
                  ],
                ),
                const SizedBox(height: 20),
                if (record.kind == TransactionKind.transfer)
                  _transferAmounts(record)
                else
                  _headlineAmount(record, currency),
                if (record.isOpeningBalance) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    '起始余额调整',
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_scheduleSource != null) ...<Widget>[
          const SizedBox(height: 12),
          Card(
            key: const Key('transactionScheduleSource'),
            color: scheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.event_repeat,
                    size: 20,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '周期计划自动入账',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: scheme.onSecondaryContainer),
                        ),
                        Text(
                          '计划「${_scheduleSource!.planName}」· '
                          '原定 ${_scheduleSource!.nominalDateLabel}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSecondaryContainer),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                InfoRow(
                  label: record.kind == TransactionKind.transfer
                      ? '转出账户'
                      : '账户',
                  value: item.sourceAccountName,
                  trailing: item.sourceAccountHidden
                      ? const HiddenBadge()
                      : null,
                ),
                if (record.kind == TransactionKind.transfer)
                  InfoRow(
                    label: '转入账户',
                    value: item.destinationAccountName ?? '',
                    trailing: item.destinationAccountHidden
                        ? const HiddenBadge()
                        : null,
                  ),
                if (record.categoryId != null)
                  InfoRow(
                    label: '分类',
                    value: item.categoryName ?? '',
                    trailing: item.categoryHidden ? const HiddenBadge() : null,
                  ),
                if (item.tags.isNotEmpty)
                  InfoRow(
                    label: '标签',
                    value: item.tags
                        .map(
                          (tag) => tag.hidden ? '${tag.name}（已隐藏）' : tag.name,
                        )
                        .join('、'),
                  ),
                InfoRow(
                  label: '发生时间',
                  value:
                      '${record.occurredAt.localDate} '
                      '${record.occurredAt.localTimeLabel}',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Time zone, conversion rate and the note are secondary; they stay one
        // tap away and report their content in the section header.
        FormSection(
          sectionKey: const Key('transactionSecondarySection'),
          title: '记录时区、换算与备注',
          summary: _secondarySummary(record),
          icon: Icons.more_horiz,
          collapsible: true,
          initiallyExpanded: false,
          children: <Widget>[
            InfoRow(
              label: '记录时区',
              value:
                  '${record.occurredAt.timezoneId} '
                  '(UTC${record.occurredAt.offsetLabel})',
            ),
            if (record.kind == TransactionKind.transfer &&
                record.destinationCurrencyCode != null &&
                record.destinationAmountMinor != null)
              InfoRow(label: '换算比例', value: _rateText(record) ?? '—'),
            InfoRow(
              label: '备注',
              value: record.note.isEmpty ? '（无）' : record.note,
            ),
          ],
        ),
        if (item.attachments.isNotEmpty) ...<Widget>[
          const SizedBox(height: 16),
          Card(
            key: const Key('transactionDetailAttachments'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '图片 ${item.attachments.length}/$kMaxTransactionAttachments',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (
                        var index = 0;
                        index < item.attachments.length;
                        index++
                      )
                        MediaThumbnailTile(
                          key: Key('detailAttachment_$index'),
                          store: widget.deps.mediaFiles,
                          relativePath: item.attachments[index].relativePath,
                          mimeType: item.attachments[index].mimeType,
                          size: 88,
                          onTap: () => Navigator.of(context).push<void>(
                            ledgerPageRoute<void>(
                              builder: (BuildContext context) =>
                                  AttachmentPreviewPage(
                                    deps: widget.deps,
                                    relativePath:
                                        item.attachments[index].relativePath,
                                    mimeType: item.attachments[index].mimeType,
                                  ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// One primary amount that scales down instead of overflowing the card.
  Widget _headlineAmount(TransactionRecord record, Currency? currency) {
    final amount = BigInt.from(record.amountMinor);
    final Widget text = currency == null
        ? Text(amount.toString())
        : MoneyText(
            amount,
            currency: currency,
            tone: switch (record.kind) {
              TransactionKind.income => MoneyTone.income,
              TransactionKind.expense ||
              TransactionKind.transfer => MoneyTone.expense,
              TransactionKind.adjustment => MoneyTone.neutral,
            },
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.left,
          );
    return SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: text,
      ),
    );
  }

  /// One line summary of the collapsed secondary information.
  String _secondarySummary(TransactionRecord record) {
    final rate = _rateText(record);
    return <String>[
      record.occurredAt.timezoneId,
      if (rate != null) '汇率 $rate',
      '备注：${record.note.isEmpty ? '无' : record.note}',
    ].join(' · ');
  }

  Widget _transferAmounts(TransactionRecord record) {
    final sourceCurrency = widget.deps.currencies.find(record.currencyCode);
    final destinationCurrency = record.destinationCurrencyCode == null
        ? null
        : widget.deps.currencies.find(record.destinationCurrencyCode!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (sourceCurrency != null)
          MoneyText(
            BigInt.from(record.amountMinor),
            currency: sourceCurrency,
            tone: MoneyTone.expense,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.left,
          ),
        if (destinationCurrency != null &&
            record.destinationAmountMinor != null)
          MoneyText(
            BigInt.from(record.destinationAmountMinor!),
            currency: destinationCurrency,
            tone: MoneyTone.income,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.left,
          ),
      ],
    );
  }

  String? _rateText(TransactionRecord record) {
    final source = widget.deps.currencies.find(record.currencyCode);
    final destinationCode = record.destinationCurrencyCode;
    final destinationAmount = record.destinationAmountMinor;
    if (source == null ||
        destinationCode == null ||
        destinationAmount == null) {
      return null;
    }
    final destination = widget.deps.currencies.find(destinationCode);
    if (destination == null) {
      return null;
    }
    return Money.formatConversionRate(
      sourceMinor: record.amountMinor,
      source: source,
      destinationMinor: destinationAmount,
      destination: destination,
    );
  }

  IconData _kindIcon(TransactionKind kind) => switch (kind) {
    TransactionKind.income => Icons.south_west,
    TransactionKind.expense => Icons.north_east,
    TransactionKind.transfer => Icons.swap_horiz,
    TransactionKind.adjustment => Icons.tune,
  };
}
