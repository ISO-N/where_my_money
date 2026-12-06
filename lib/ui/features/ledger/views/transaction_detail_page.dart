import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../domain/money/money.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/media_widgets.dart';
import '../../../core/widgets.dart';
import 'attachment_manager_page.dart';
import 'transaction_form_page.dart';

/// Read only transaction detail with edit and delete entry points.
class TransactionDetailPage extends StatefulWidget {
  const TransactionDetailPage({
    super.key,
    required this.store,
    required this.transactionId,
  });

  final LedgerStore store;
  final int transactionId;

  @override
  State<TransactionDetailPage> createState() => _TransactionDetailPageState();
}

class _TransactionDetailPageState extends State<TransactionDetailPage> {
  TransactionListItem? _item;

  /// Origin of an automatic transaction, null for a manual entry.
  ScheduledTransactionSource? _scheduleSource;
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final item = await widget.store.transactions.findTransaction(
      widget.transactionId,
    );
    ScheduledTransactionSource? source;
    if (item != null && item.record.scheduleOccurrenceId != null) {
      source = await widget.store.scheduledOccurrences.loadTransactionSource(
        widget.transactionId,
      );
    }
    if (mounted) {
      setState(() {
        _item = item;
        _scheduleSource = source;
        _loading = false;
      });
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => TransactionFormPage(
          store: widget.store,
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
      await widget.store.transactions.deleteTransaction(widget.transactionId);
      if (mounted) {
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
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('流水详情'),
          actions: <Widget>[
            if (_item != null) ...<Widget>[
              IconButton(
                tooltip: '编辑',
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: '删除',
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _item == null
            ? const ErrorView(message: '流水不存在')
            : _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final item = _item!;
    final record = item.record;
    final scheme = Theme.of(context).colorScheme;
    final currency = widget.store.currencies.find(record.currencyCode);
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
                  Text(
                    _signedAmount(record, currency),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: switch (record.kind) {
                        TransactionKind.income => const Color(0xFF2E7D32),
                        TransactionKind.expense => scheme.error,
                        _ => scheme.onSurface,
                      },
                    ),
                  ),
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
          ),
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
                      for (var index = 0; index < item.attachments.length; index++)
                        MediaThumbnailTile(
                          key: Key('detailAttachment_$index'),
                          store: widget.store.mediaFiles,
                          relativePath: item.attachments[index].relativePath,
                          mimeType: item.attachments[index].mimeType,
                          size: 88,
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (BuildContext context) =>
                                  AttachmentPreviewPage(
                                    store: widget.store,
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

  Widget _transferAmounts(TransactionRecord record) {
    final sourceCurrency = widget.store.currencies.find(record.currencyCode);
    final destinationCurrency = record.destinationCurrencyCode == null
        ? null
        : widget.store.currencies.find(record.destinationCurrencyCode!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (sourceCurrency != null)
          Text(
            '-${Money.formatWithSymbol(BigInt.from(record.amountMinor), sourceCurrency)}',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: Theme.of(context).colorScheme.error),
          ),
        if (destinationCurrency != null &&
            record.destinationAmountMinor != null)
          Text(
            '+${Money.formatWithSymbol(BigInt.from(record.destinationAmountMinor!), destinationCurrency)}',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: const Color(0xFF2E7D32)),
          ),
      ],
    );
  }

  String? _rateText(TransactionRecord record) {
    final source = widget.store.currencies.find(record.currencyCode);
    final destinationCode = record.destinationCurrencyCode;
    final destinationAmount = record.destinationAmountMinor;
    if (source == null ||
        destinationCode == null ||
        destinationAmount == null) {
      return null;
    }
    final destination = widget.store.currencies.find(destinationCode);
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

  String _signedAmount(TransactionRecord record, Currency? currency) {
    final amount = BigInt.from(record.amountMinor);
    if (currency == null) {
      return amount.toString();
    }
    return switch (record.kind) {
      TransactionKind.income => '+${Money.formatWithSymbol(amount, currency)}',
      TransactionKind.expense => '-${Money.formatWithSymbol(amount, currency)}',
      TransactionKind.adjustment => Money.formatWithSymbol(amount, currency),
      TransactionKind.transfer =>
        '-${Money.formatWithSymbol(amount, currency)}',
    };
  }

  IconData _kindIcon(TransactionKind kind) => switch (kind) {
    TransactionKind.income => Icons.south_west,
    TransactionKind.expense => Icons.north_east,
    TransactionKind.transfer => Icons.swap_horiz,
    TransactionKind.adjustment => Icons.tune,
  };
}
