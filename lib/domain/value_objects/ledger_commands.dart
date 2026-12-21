import '../entities/account.dart';
import '../entities/category.dart';
import 'revision.dart';

final class CreateAccountWithOpening {
  const CreateAccountWithOpening({
    required this.details,
    required this.occurredAt,
    this.openingAmountMinor = 0,
    this.utcOffsetMinutes = 0,
  });
  final AccountDetails details;
  final int occurredAt;
  final int openingAmountMinor;
  final int utcOffsetMinutes;
}

final class CreateSubAccount {
  const CreateSubAccount({required this.parentId, required this.child});
  final AccountId parentId;
  final CreateAccountWithOpening child;
}

final class CreateAccountGroup {
  CreateAccountGroup({
    required this.details,
    required Iterable<CreateAccountWithOpening> subAccounts,
  }) : subAccounts = List.unmodifiable(subAccounts);
  final AccountDetails details;
  final List<CreateAccountWithOpening> subAccounts;
}

final class UpdateAccount {
  const UpdateAccount({
    required this.id,
    required this.expectedRevision,
    required this.details,
  });
  final AccountId id;
  final Revision expectedRevision;
  final AccountDetails details;
}

final class ReorderAccounts {
  const ReorderAccounts(this.ordered);
  final List<Account> ordered;
}

final class UpdateOpening {
  const UpdateOpening({
    required this.accountId,
    required this.expectedRevision,
    required this.amountMinor,
    this.tagIds,
  });
  final AccountId accountId;
  final Revision expectedRevision;
  final int amountMinor;
  final Set<String>? tagIds;
}

final class CreateCategory {
  const CreateCategory(this.details);
  final CategoryDetails details;
}

final class UpdateCategory {
  const UpdateCategory({
    required this.id,
    required this.expectedRevision,
    required this.details,
  });
  final CategoryId id;
  final Revision expectedRevision;
  final CategoryDetails details;
}

final class ReorderCategories {
  const ReorderCategories(this.ordered);
  final List<Category> ordered;
}

final class CreateLedger {
  const CreateLedger({
    required this.timezone,
    this.displayCurrency = 'CNY',
    this.firstAccount,
  });

  /// The app passes the device IANA timezone once; persisted thereafter.
  final String timezone;
  final String displayCurrency;
  final CreateAccountWithOpening? firstAccount;
}
