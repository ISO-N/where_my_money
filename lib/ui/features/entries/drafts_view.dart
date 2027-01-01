import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/transaction_draft.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'entry_editor.dart';
import 'entry_view_model.dart';
import 'receipt_notes.dart';
import 'refund_editor.dart';
import 'refund_view_model.dart';
import 'transaction_draft_model.dart';

Future<void> openDrafts(
  BuildContext context,
  MoneyRepository store, {
  ValueChanged<DateTime>? onSaved,
}) => Navigator.push<void>(
  context,
  MaterialPageRoute(builder: (_) => DraftsPage(store, onSaved: onSaved)),
);

class DraftsPage extends StatefulWidget {
  const DraftsPage(this.store, {super.key, this.onSaved});
  final MoneyRepository store;
  final ValueChanged<DateTime>? onSaved;

  @override
  State<DraftsPage> createState() => _DraftsPageState();
}

class _DraftsPageState extends State<DraftsPage> {
  MoneyRepository get store => widget.store;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await tryWrite(context, action);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settings() => _run(() async {
    final mode = await showChoices<DraftMode>(
      context,
      title: '草稿保存方式',
      selected: store.drafts.value.mode,
      options: const [
        SheetOption(DraftMode.automatic, '自动保存', detail: '输入停顿或切到后台时保存，返回时可放弃'),
        SheetOption(DraftMode.ask, '退出时询问', detail: '返回时选择「存为草稿」才会保存'),
        SheetOption(DraftMode.off, '关闭', detail: '停止新建草稿，已有草稿可继续编辑'),
      ],
    );
    if (mode != null && mode != store.drafts.value.mode) {
      await store.setDraftMode(mode);
    }
  });

  Future<void> _delete(DraftRecord record) => _run(() async {
    if (await confirmDelete(context, '这份草稿')) await store.discardDraft(record);
  });

  Future<void> _open(DraftRecord record) => _run(() async {
    final Widget editor;
    try {
      switch (readDraft(record)['kind']) {
        case 'entry':
          final model = EntryViewModel.resume(store, record);
          editor = EntryEditor(store, resumed: model, onSaved: widget.onSaved);
        case 'refund':
          final model = RefundViewModel.resume(store, record);
          editor = RefundEditor(
            store,
            model.originalId,
            editing: model.editing,
            resumed: model,
          );
        default:
          throw const FormatException('草稿类型无法识别，请升级应用后重试');
      }
    } on FormatException catch (error) {
      await _preview(record, error.message);
      return;
    } catch (_) {
      throw const FormatException('草稿内容不完整，无法打开，请核对后重试');
    }
    if (!mounted) return;
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => editor),
    );
    if (mounted && posted == true) Navigator.pop(context);
  });

  Future<void> _preview(DraftRecord record, String reason) {
    final preview = draftPreview(record, store.data);
    return showMoneyDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('无法继续编辑'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                reason,
                style: context.small.copyWith(color: context.caution),
              ),
              const SizedBox(height: 12),
              SelectableText(preview),
              if (record.photos.isNotEmpty)
                ReceiptNotes(note: '', photos: record.photos),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('返回'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('记账草稿')),
    body: ReadingArea(
      child: ValueListenableBuilder(
        valueListenable: store.drafts,
        builder: (context, library, _) => ListView(
          padding: padding,
          children: [
            Paper(
              children: [
                ListTile(
                  leading: Icon(Icons.tune_rounded, color: context.green),
                  title: const Text('保存方式'),
                  subtitle: Text(switch (library.mode) {
                    DraftMode.automatic => '自动保存',
                    DraftMode.ask => '退出时询问',
                    DraftMode.off => '关闭',
                  }),
                  trailing: const Icon(Icons.expand_more_rounded),
                  onTap: _busy ? null : _settings,
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 14),
              child: Text(
                '草稿和图片仅保存在本机。打开草稿并保存交易后，才会计入余额和统计。',
                style: context.small,
              ),
            ),
            if (library.records.isEmpty)
              Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(
                  child: Text('暂无记账草稿', style: context.captionStyle),
                ),
              )
            else
              Paper(
                children: [
                  for (final (index, record) in library.records.indexed) ...[
                    if (index > 0) const Divider(height: 1),
                    ListTile(
                      key: ValueKey(record.id),
                      title: Text(
                        record.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: strong,
                      ),
                      subtitle: Text(
                        dateTimeLabel(record.updated),
                        style: context.small,
                      ),
                      trailing: IconButton(
                        tooltip: '删除草稿',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: context.danger,
                        ),
                        onPressed: _busy ? null : () => _delete(record),
                      ),
                      onTap: _busy ? null : () => _open(record),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    ),
  );
}
