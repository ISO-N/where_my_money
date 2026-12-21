import '../../core/errors/app_failure.dart';
import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/template.dart';
import 'account_visibility.dart';

void validateTemplateReferences(
  TemplateDetails details,
  Map<String, Account> accounts,
  Map<String, Category> categories, {
  Set<String> previousAccounts = const {},
  String? previousCategory,
  bool checkVisibility = true,
}) {
  for (final id in details.accountIds) {
    final account = accounts[id];
    if (account == null) {
      throw const ReferenceNotFound('Account is missing.', field: 'account');
    }
    if (account.metadata.isDeleted) {
      throw const ReferenceDeleted('Account is deleted.', field: 'account');
    }
    if (account.kind != 'leaf') {
      throw const ValidationFailure(
        'A live leaf account is required; group accounts cannot be template targets.',
        field: 'account',
      );
    }
    final currency = id == details.accountId
        ? details.currencyCode
        : details.counterCurrencyCode;
    if (currency != account.details.currencyCode) {
      throw const CurrencyMismatch(
        'Template leg currency differs from its account.',
      );
    }
    if (checkVisibility &&
        isAccountEffectivelyHidden(account, accounts) &&
        !previousAccounts.contains(id)) {
      throw const ValidationFailure(
        'A new template reference cannot select a hidden account.',
        field: 'account',
      );
    }
  }

  final category = categories[details.categoryId];
  if (category == null) {
    throw const ReferenceNotFound('Category is missing.', field: 'category');
  }
  if (category.metadata.isDeleted) {
    throw const ReferenceDeleted('Category is deleted.', field: 'category');
  }
  final parent = categories[category.details.parentId];
  if (category.details.level != 2 ||
      parent == null ||
      parent.metadata.isDeleted ||
      parent.details.level != 1 ||
      parent.details.kind != category.details.kind ||
      category.details.kind.name != details.transactionKind.name) {
    throw const InvalidCategory(
      'A live second-level category with a matching root and kind is required.',
    );
  }
  if (checkVisibility &&
      (category.details.isHidden || parent.details.isHidden) &&
      previousCategory != category.id) {
    throw const ValidationFailure(
      'A new template reference cannot select a hidden category.',
      field: 'category',
    );
  }
}
