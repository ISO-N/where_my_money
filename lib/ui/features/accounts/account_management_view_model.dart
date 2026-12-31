import 'package:flutter/foundation.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/journal.dart';

class AccountManagementViewModel extends ChangeNotifier {
  AccountManagementViewModel(this.repository) {
    repository.addListener(_changed);
  }
  final MoneyRepository repository;
  Journal get data => repository.data;
  bool busy = false, _disposed = false;
  String? error;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    busy = true;
    error = null;
    _changed();
    try {
      await action();
    } on FormatException catch (failure) {
      error = failure.message;
    } catch (_) {
      error = '账户操作失败，请重试';
    } finally {
      busy = false;
      _changed();
    }
  }

  Future<void> setHidden(String id, bool hidden) =>
      _run(() => repository.setAccountHidden(id, hidden));
  Future<void> setIncluded(String id, bool included) =>
      _run(() => repository.setAccountIncluded(id, included));
  Future<void> delete(String id, Account account) =>
      _run(() => repository.deleteAccount(id, account));
  Future<void> move(String id, int offset) => _run(() async {
    final ids = data.accounts.keys.toList();
    final index = ids.indexOf(id), target = ids.indexOf(id) + offset;
    if (index < 0 || target < 0 || target >= ids.length) return;
    ids.insert(target, ids.removeAt(index));
    await repository.reorderAccounts(ids);
  });

  @override
  void dispose() {
    _disposed = true;
    repository.removeListener(_changed);
    super.dispose();
  }
}
