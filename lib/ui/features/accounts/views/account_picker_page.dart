import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../core/selectors.dart';
import '../../../core/widgets.dart';

/// The single account list picker.
///
/// Forms keep their dropdown; every flow that needs a full list of accounts
/// (batch source account and any future list selection) uses this page so the
/// option text and the candidate rules stay identical.
class AccountPickerPage extends StatefulWidget {
  const AccountPickerPage({
    super.key,
    required this.store,
    this.title = '选择账户',
    this.selectedId,
  });

  final LedgerStore store;
  final String title;
  final int? selectedId;

  @override
  State<AccountPickerPage> createState() => _AccountPickerPageState();
}

class _AccountPickerPageState extends State<AccountPickerPage> {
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
      appBar: AppBar(title: Text(widget.title)),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ErrorView(message: '账户加载失败', onRetry: _load);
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
            accountOptionLabel(account),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            accountOptionSubtitle(account),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: account.id == widget.selectedId
              ? const Icon(Icons.check)
              : const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).pop(account),
        );
      },
    );
  }
}
