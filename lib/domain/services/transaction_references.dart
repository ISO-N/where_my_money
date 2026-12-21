import '../../core/errors/app_failure.dart';
import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/logical_transaction.dart';
import 'account_visibility.dart';

/// Validation shared by ordinary commands and the full fact audit.
void validateTransactionReferences(
  TransactionDetails d,
  Map<String, Account> accounts,
  Map<String, Category> categories,
  Map<String, LogicalTransaction> openings, {
  Set<String> previousAccounts = const {},
  String? previousCategory,
  bool checkVisibility = true,
}) {
  for (final id in d.accountIds) {
    final account = accounts[id];
    if (account == null) {
      throw const ReferenceNotFound('Account is missing.', field: 'account');
    }
    if (account.metadata.isDeleted) {
      throw const ReferenceDeleted('Account is deleted.', field: 'account');
    }
    if (account.kind != 'leaf') {
      throw const ValidationFailure(
        'A live leaf account is required; group accounts cannot record transactions.',
        field: 'account',
      );
    }
    if (checkVisibility &&
        isAccountEffectivelyHidden(account, accounts) &&
        !previousAccounts.contains(id)) {
      throw const ValidationFailure(
        'A new reference cannot select a hidden account.',
        field: 'account',
      );
    }
    final currency = id == d.accountId ? d.currencyCode : d.counterCurrencyCode;
    if (currency != account.details.currencyCode) {
      throw const CurrencyMismatch(
        'Transaction leg currency differs from its account.',
      );
    }
    if (d.kind != TransactionKind.opening) {
      final opening = openings[id];
      if (opening == null) {
        throw const IntegrityFailure(
          'Account has no lifetime opening identity.',
        );
      }
      if (d.occurredAt <= opening.details.occurredAt) {
        throw const InvalidOpeningBoundary(
          'Transaction must be strictly later than both opening boundaries.',
        );
      }
    }
  }
  if (d.kind == TransactionKind.opening) return;
  validateTransactionCategoryReference(
    d.kind,
    categories,
    d.categoryId,
    previousCategory: previousCategory,
    checkVisibility: checkVisibility,
  );
}

Category validateTransactionCategoryReference(
  TransactionKind kind,
  Map<String, Category> categories,
  String? categoryId, {
  String? previousCategory,
  bool checkVisibility = true,
}) {
  final category = categories[categoryId];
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
      category.details.kind.name != kind.name) {
    throw const InvalidCategory(
      'A live second-level category with a matching root and kind is required.',
    );
  }
  if (checkVisibility &&
      (category.details.isHidden || parent.details.isHidden) &&
      previousCategory != category.id) {
    throw const ValidationFailure(
      'A new reference cannot select a hidden category.',
      field: 'category',
    );
  }
  return category;
}
