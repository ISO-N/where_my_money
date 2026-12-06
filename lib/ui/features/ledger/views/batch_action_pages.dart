import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/batch_item_issue.dart';
import '../../../core/modals.dart';

/// Shows every located problem of a rejected batch action.
///
/// Up to [kBlockerListThreshold] problems fit a compact confirmation dialog;
/// more of them open the scrollable list layer, which builds its rows on demand
/// and lets each row drop a vanished transaction or open the row that still
/// conflicts.
///
/// Returns true when the whole selection should be retried.
Future<bool> showBatchIssuesDialog(
  BuildContext context, {
  required List<BatchItemIssue> issues,
  required void Function(int transactionId) onDeselect,
  String title = '整批未保存',
  void Function(int transactionId)? onOpenTransaction,
}) async {
  if (issues.length > kBlockerListThreshold) {
    final result = await showBlockerListModal<bool>(
      context,
      title: title,
      dialogKey: const Key('batchIssuesList'),
      message: '下列 ${issues.length} 项没能一起处理，可逐项取消选择或打开对应流水处理。',
      items: <BlockerListItem>[
        for (final issue in issues)
          BlockerListItem(
            title: issue.transactionId == null
                ? null
                : '流水 #${issue.transactionId}',
            message: issue.message,
            openLabel: issue.kind == BatchIssueKind.notFound ? '取消选择' : '去处理',
            onOpen: _openHandler(
              issue,
              onDeselect: onDeselect,
              onOpenTransaction: onOpenTransaction,
            ),
          ),
      ],
      actions: <Widget>[
        TextButton(
          key: const Key('batchIssuesKeep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('保留选择'),
        ),
        FilledButton(
          key: const Key('batchIssuesRetry'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('重新尝试'),
        ),
      ],
    );
    return result ?? false;
  }
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        key: const Key('batchIssuesDialog'),
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              for (final issue in issues)
                ListTile(
                  key: Key(
                    issue.transactionId == null
                        ? 'batchIssueRow-${issue.itemKey}'
                        : 'batchIssueRow-${issue.transactionId}',
                  ),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    issue.transactionId == null
                        ? issue.message
                        : '流水 #${issue.transactionId}：${issue.message}',
                  ),
                  trailing:
                      issue.kind == BatchIssueKind.notFound &&
                          issue.transactionId != null
                      ? TextButton(
                          onPressed: () {
                            onDeselect(issue.transactionId!);
                            Navigator.of(context).pop(false);
                          },
                          child: const Text('取消选择'),
                        )
                      : null,
                ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('保留选择'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('重新尝试'),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Follow-up of one row of the scrollable issue list.
VoidCallback? _openHandler(
  BatchItemIssue issue, {
  required void Function(int transactionId) onDeselect,
  void Function(int transactionId)? onOpenTransaction,
}) {
  final id = issue.transactionId;
  if (id == null) {
    return null;
  }
  if (issue.kind == BatchIssueKind.notFound) {
    return () => onDeselect(id);
  }
  final open = onOpenTransaction;
  return open == null ? null : () => open(id);
}
