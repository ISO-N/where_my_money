import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/batch_item_issue.dart';

/// Shows every located problem of a rejected batch action.
///
/// Missing transactions can be removed from the selection right here so the
/// user can retry without dropping the whole selection.
Future<bool> showBatchIssuesDialog(
  BuildContext context, {
  required List<BatchItemIssue> issues,
  required void Function(int transactionId) onDeselect,
  String title = '整批未保存',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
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
                  trailing: issue.kind == BatchIssueKind.notFound &&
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
