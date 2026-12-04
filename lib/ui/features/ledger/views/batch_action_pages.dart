import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/batch_item_issue.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../core/builtin_icons.dart';
import '../../../core/widgets.dart';

/// Picks one category for a batch "change category" action.
///
/// Every kind stays selectable so a mixed selection is reported row by row
/// instead of being silently filtered out.
class BatchCategoryPage extends StatefulWidget {
  const BatchCategoryPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<BatchCategoryPage> createState() => _BatchCategoryPageState();
}

class _BatchCategoryPageState extends State<BatchCategoryPage> {
  TransactionKind _kind = TransactionKind.expense;
  List<CategoryTree> _trees = const <CategoryTree>[];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trees = await widget.store.categories.loadTrees(
        _kind,
        selectableOnly: true,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _trees = trees;
        _loading = false;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _selectKind(TransactionKind kind) async {
    if (_kind == kind) {
      return;
    }
    _kind = kind;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('批量改分类')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<TransactionKind>(
              segments: <ButtonSegment<TransactionKind>>[
                for (final kind in <TransactionKind>[
                  TransactionKind.expense,
                  TransactionKind.income,
                  TransactionKind.transfer,
                ])
                  ButtonSegment<TransactionKind>(
                    value: kind,
                    label: Text(kind.label),
                  ),
              ],
              selected: <TransactionKind>{_kind},
              onSelectionChanged: (Set<TransactionKind> selection) =>
                  _selectKind(selection.first),
            ),
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '分类加载失败',
        onRetry: _load,
      );
    }
    if (_trees.isEmpty) {
      return const EmptyState(
        icon: Icons.category_outlined,
        title: '当前类型没有可用分类',
        message: '可在分类管理中新建或导入预设分类。',
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        for (final tree in _trees)
          ExpansionTile(
            key: Key('batchCategoryRoot-${tree.root.id}'),
            leading: CircleAvatar(
              backgroundColor: Color(
                0xFF000000 | tree.root.colorRgb,
              ).withValues(alpha: 0.15),
              child: Icon(
                iconForKey(tree.root.builtinIconKey),
                size: 18,
                color: Color(0xFF000000 | tree.root.colorRgb),
              ),
            ),
            title: Text(tree.root.name),
            children: <Widget>[
              ListTile(
                key: Key('batchCategoryPick-${tree.root.id}'),
                contentPadding: const EdgeInsets.only(left: 72, right: 16),
                title: Text('使用一级分类「${tree.root.name}」'),
                onTap: () => Navigator.of(context).pop(tree.root.id),
              ),
              for (final Category child in tree.selectableChildren)
                ListTile(
                  key: Key('batchCategoryPick-${child.id}'),
                  contentPadding: const EdgeInsets.only(left: 72, right: 16),
                  leading: Icon(
                    iconForKey(child.builtinIconKey),
                    size: 18,
                    color: Color(0xFF000000 | child.colorRgb),
                  ),
                  title: Text(child.name),
                  onTap: () => Navigator.of(context).pop(child.id),
                ),
            ],
          ),
      ],
    );
  }
}

/// Picks one destination account for a batch "change source account" action.
///
/// Accounts of every currency stay visible; a currency incompatible selection
/// is reported by the data layer instead of hiding candidates here.
class BatchSourceAccountPage extends StatefulWidget {
  const BatchSourceAccountPage({super.key, required this.store});

  final LedgerStore store;

  @override
  State<BatchSourceAccountPage> createState() => _BatchSourceAccountPageState();
}

class _BatchSourceAccountPageState extends State<BatchSourceAccountPage> {
  List<Account> _accounts = const <Account>[];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final accounts = await widget.store.accounts.selectableAccounts();
      if (!mounted) {
        return;
      }
      setState(() {
        _accounts = accounts;
        _loading = false;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('批量改来源账户')),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return ErrorView(
        message: error is LedgerFailure ? error.message : '账户加载失败',
        onRetry: _load,
      );
    }
    if (_accounts.isEmpty) {
      return const EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: '没有可用的资金账户',
        message: '请先创建一个可用的资金账户。',
      );
    }
    return ListView.separated(
      itemCount: _accounts.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final account = _accounts[index];
        return ListTile(
          key: Key('batchAccountPick-${account.id}'),
          title: Text(
            account.groupName == null
                ? account.name
                : '${account.groupName} / ${account.name}',
          ),
          subtitle: Text('${account.currency.code} · ${account.type.label}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).pop(account.id),
        );
      },
    );
  }
}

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
