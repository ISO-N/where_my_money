import 'package:material_ui/material_ui.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/account.dart';
import '../../../core/modals.dart';
import '../../../core/selectors.dart';
import '../../../core/widgets.dart';

/// Opens the account list picker in the modal layer.
///
/// Forms keep their dropdown; every flow that needs a full list of accounts
/// (batch source account and any future list selection) goes through this
/// modal so the option text and the candidate rules stay identical.
Future<Account?> showAccountPicker(
  BuildContext context, {
  required LedgerStore store,
  String title = '选择账户',
  int? selectedId,
}) {
  return showAdaptivePickerModal<Account>(
    context: context,
    title: title,
    dialogKey: const Key('accountPickerDialog'),
    builder:
        (
          BuildContext context,
          VoidCallback close,
          ScrollController? scrollController,
        ) {
          return AccountPickerContent(
            store: store,
            selectedId: selectedId,
            scrollController: scrollController,
          );
        },
  );
}

/// Content shared by the picker page and the picker modal.
class AccountPickerContent extends StatefulWidget {
  const AccountPickerContent({
    super.key,
    required this.store,
    this.selectedId,
    this.scrollController,
  });

  final LedgerStore store;
  final int? selectedId;
  final ScrollController? scrollController;

  @override
  State<AccountPickerContent> createState() => _AccountPickerContentState();
}

class _AccountPickerContentState extends State<AccountPickerContent> {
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
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: ErrorView(
          layout: StateLayout.compact,
          message: '账户加载失败',
          onRetry: _load,
        ),
      );
    }
    if (_accounts.isEmpty) {
      return const EmptyState(
        layout: StateLayout.compact,
        icon: Icons.account_balance_wallet_outlined,
        title: '没有可用的资金账户',
        message: '请先创建一个可用的资金账户。',
      );
    }
    return ListView.separated(
      key: const Key('accountPickerContent'),
      controller: widget.scrollController,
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
