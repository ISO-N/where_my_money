import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../core/async_part.dart';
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
  required AccountRepository accounts,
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
            accounts: accounts,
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
    required this.accounts,
    this.selectedId,
    this.scrollController,
  });

  final AccountRepository accounts;
  final int? selectedId;
  final ScrollController? scrollController;

  @override
  State<AccountPickerContent> createState() => _AccountPickerContentState();
}

class _AccountPickerContentState extends State<AccountPickerContent> {
  AsyncPart<List<Account>> _part = const AsyncPart<List<Account>>.loading();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final accounts = await widget.accounts.selectableAccounts();
      if (!mounted) {
        return;
      }
      setState(() => _part = AsyncPart<List<Account>>.ready(accounts));
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _part.value ?? const <Account>[];
    return AsyncSection<List<Account>>(
      part: _part,
      layout: StateLayout.compact,
      fallbackMessage: '账户加载失败',
      onRetry: _load,
      isEmpty: accounts.isEmpty,
      empty: const EmptyState(
        layout: StateLayout.compact,
        icon: Icons.account_balance_wallet_outlined,
        title: '没有可用的资金账户',
        message: '请先创建一个可用的资金账户。',
      ),
      child: ListView.separated(
        key: const Key('accountPickerContent'),
        controller: widget.scrollController,
        itemCount: accounts.length,
        separatorBuilder: (BuildContext context, int index) =>
            const Divider(height: 1),
        itemBuilder: (BuildContext context, int index) {
          final account = accounts[index];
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
      ),
    );
  }
}
