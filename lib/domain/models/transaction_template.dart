import 'currency_review.dart';
import 'transaction_kind.dart';

/// One ordinary (non adjustment) transaction template.
///
/// A template is plain, editable ledger data: it stores the fields a new
/// transaction needs, never an occurrence time, an attachment or a schedule.
/// Amounts are interpreted by the referenced accounts, so no redundant currency
/// column is stored.
class TransactionTemplate {
  const TransactionTemplate({
    required this.id,
    required this.name,
    required this.kind,
    required this.sourceAccountId,
    required this.amountMinor,
    required this.destinationAccountId,
    required this.destinationAmountMinor,
    required this.categoryId,
    required this.note,
    required this.hidden,
    required this.sortOrder,
  });

  final int id;
  final String name;
  final TransactionKind kind;
  final int sourceAccountId;
  final int amountMinor;
  final int? destinationAccountId;
  final int? destinationAmountMinor;
  final int? categoryId;
  final String note;
  final bool hidden;
  final int sortOrder;

  bool get isTransfer => kind == TransactionKind.transfer;
}

/// Editable fields of one template save.
///
/// The reviewed currencies travel with the input so the repository can compare
/// them with the latest accounts inside its write transaction. [tagIds] is the
/// complete final set, exactly like a transaction write.
class TransactionTemplateDraft {
  const TransactionTemplateDraft({
    required this.name,
    required this.kind,
    required this.sourceAccountId,
    required this.sourceCurrency,
    required this.amountMinor,
    required this.destinationAccountId,
    required this.destinationCurrency,
    required this.destinationAmountMinor,
    required this.categoryId,
    required this.note,
    required this.tagIds,
  });

  final String name;
  final TransactionKind kind;
  final int sourceAccountId;
  final CurrencyReview sourceCurrency;
  final int amountMinor;
  final int? destinationAccountId;
  final CurrencyReview? destinationCurrency;
  final int? destinationAmountMinor;
  final int? categoryId;
  final String note;
  final Set<int> tagIds;

  /// Clears the destination side when switching to a non transfer type.
  TransactionTemplateDraft clearDestination() {
    return TransactionTemplateDraft(
      name: name,
      kind: kind,
      sourceAccountId: sourceAccountId,
      sourceCurrency: sourceCurrency,
      amountMinor: amountMinor,
      destinationAccountId: null,
      destinationCurrency: null,
      destinationAmountMinor: null,
      categoryId: categoryId,
      note: note,
      tagIds: tagIds,
    );
  }
}

/// Template together with the current display metadata of its references.
///
/// Names and hidden states are read from the latest referenced rows, so a
/// rename or a newly hidden reference is visible without copying anything into
/// the template.
class TransactionTemplateView {
  const TransactionTemplateView({
    required this.template,
    required this.sourceAccountName,
    this.planId,
    required this.sourceAccountHidden,
    required this.destinationAccountName,
    required this.destinationAccountHidden,
    required this.categoryName,
    required this.categoryColorRgb,
    required this.categoryIconKey,
    required this.categoryHidden,
    required this.tags,
  });

  final TransactionTemplate template;

  /// Plan owning this template, null for an ordinary template.
  ///
  /// Ownership is what separates the two collections: the ordinary template
  /// list, reordering and deletion only ever touch [planId] null rows, while a
  /// plan template is maintained through its plan.
  final int? planId;

  bool get isPlanTemplate => planId != null;

  final String sourceAccountName;
  final bool sourceAccountHidden;
  final String? destinationAccountName;
  final bool destinationAccountHidden;
  final String? categoryName;
  final int? categoryColorRgb;
  final String? categoryIconKey;
  final bool categoryHidden;

  /// Current tags in management order, hidden ones included.
  final List<TemplateTag> tags;

  bool get hasUnavailableReference =>
      sourceAccountHidden ||
      destinationAccountHidden ||
      categoryHidden ||
      tags.any((tag) => tag.hidden);
}

/// One tag of a template with the identity of its current group.
class TemplateTag {
  const TemplateTag({
    required this.id,
    required this.groupId,
    required this.groupName,
    required this.name,
    required this.sortOrder,
    required this.hidden,
  });

  final int id;
  final int groupId;
  final String groupName;
  final String name;
  final int sortOrder;
  final bool hidden;
}

/// Kind of reference a template keeps.
enum TemplateReferenceRole {
  sourceAccount('来源账户'),
  destinationAccount('转入账户'),
  category('分类'),
  tag('标签');

  const TemplateReferenceRole(this.label);

  final String label;
}

/// One reference of a template that can no longer be used for a new entry.
class TemplateReferenceIssue {
  const TemplateReferenceIssue({
    required this.role,
    required this.id,
    required this.name,
    required this.message,
  });

  final TemplateReferenceRole role;
  final int id;
  final String name;
  final String message;
}

/// Immutable copy of one template, ready to prefill a new transaction form.
///
/// The seed carries the reviewed currencies of both amount sides. It never
/// points back at the template: editing or deleting the template afterwards
/// leaves this copy untouched, and unavailable references stay listed in
/// [issues] instead of being silently dropped.
class TemplateApplicationSeed {
  const TemplateApplicationSeed({
    required this.templateId,
    required this.templateName,
    required this.kind,
    required this.sourceAccountId,
    required this.sourceCurrency,
    required this.amountMinor,
    required this.destinationAccountId,
    required this.destinationCurrency,
    required this.destinationAmountMinor,
    required this.categoryId,
    required this.tagIds,
    required this.note,
    required this.issues,
  });

  final int templateId;
  final String templateName;
  final TransactionKind kind;
  final int sourceAccountId;
  final CurrencyReview sourceCurrency;
  final int amountMinor;
  final int? destinationAccountId;
  final CurrencyReview? destinationCurrency;
  final int? destinationAmountMinor;
  final int? categoryId;
  final Set<int> tagIds;
  final String note;
  final List<TemplateReferenceIssue> issues;

  bool get hasIssues => issues.isNotEmpty;

  List<TemplateReferenceIssue> issuesFor(TemplateReferenceRole role) =>
      <TemplateReferenceIssue>[
        for (final issue in issues)
          if (issue.role == role) issue,
      ];
}
