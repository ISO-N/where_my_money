import '../entities/account.dart';

bool isAccountEffectivelyHidden(
  Account account,
  Map<String, Account> accounts,
) {
  if (account.details.isHidden) return true;
  final parentId = account.parentId;
  return parentId != null && accounts[parentId]?.details.isHidden == true;
}
