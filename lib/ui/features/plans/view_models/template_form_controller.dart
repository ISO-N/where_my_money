import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../../domain/repositories/transaction_template_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/currency_review.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../core/async_part.dart';
import '../../../../domain/models/tag.dart';
import '../../../../domain/models/transaction_kind.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../../domain/money/money.dart';

/// Which fields the template form shows for [kind].
///
/// Keeping the decision here means the view never derives a rule that the
/// repository does not also enforce.
bool templateRequiresDestination(TransactionKind kind) =>
    kind == TransactionKind.transfer;

/// Form state and submission of one ordinary template.
///
/// The controller holds the editable text as typed, loads the same accounts,
/// categories and tags the transaction form uses, and never touches a draft slot
/// or an attachment. Saving only writes the template; no transaction, balance,
/// revision or reconciliation state changes.
class TemplateFormController extends ChangeNotifier {
  TemplateFormController({
    required this.accountRepository,
    required this.categories,
    required this.tags,
    required this.templates,
    this.templateId,
  });

  final AccountRepository accountRepository;
  final CategoryRepository categories;
  final TagRepository tags;
  final TransactionTemplateRepository templates;

  /// The template being edited, null when creating.
  final int? templateId;

  final TextEditingController nameController = TextEditingController();
  final TextEditingController amountController = TextEditingController();
  final TextEditingController destinationAmountController =
      TextEditingController();
  final TextEditingController noteController = TextEditingController();

  bool get isEditing => templateId != null;

  List<Account> _accounts = const <Account>[];
  List<CategoryTree> _categoryTrees = const <CategoryTree>[];
  List<Tag> _tags = const <Tag>[];
  TransactionTemplateView? _existing;

  TransactionKind _kind = TransactionKind.expense;
  int? _sourceId;
  CurrencyReview? _sourceReview;
  int? _destinationId;
  CurrencyReview? _destinationReview;
  Category? _category;
  Set<int> _tagIds = <int>{};

  AsyncPart<bool> _part = const AsyncPart<bool>.loading();
  bool _submitting = false;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  bool _saved = false;
  String _initialSnapshot = '';

  // ---------------------------------------------------------------------------
  // Read access
  // ---------------------------------------------------------------------------

  bool get isLoading => _part.isLoading;
  bool get isSubmitting => _submitting;
  String? get loadError =>
      _part.hasError ? ledgerFailureMessage(_part.error, '无法读取模板') : null;

  /// Loading gate of the form's reference data.
  AsyncPart<bool> get part => _part;
  String? get formError => _formError;
  Map<String, String> get fieldErrors => _fieldErrors;
  bool get saved => _saved;

  TransactionKind get kind => _kind;
  int? get sourceId => _sourceId;
  int? get destinationId => _destinationId;
  Category? get category => _category;
  Set<int> get tagIds => <int>{..._tagIds};

  List<Account> get accounts => _accounts;

  List<CategoryTree> get categoryTrees => _categoryTrees;

  List<Tag> get selectedTags => <Tag>[
    for (final tag in _tags)
      if (_tagIds.contains(tag.id)) tag,
  ];

  Account? get source =>
      _accounts.where((account) => account.id == _sourceId).firstOrNull;

  Account? get destination =>
      _accounts.where((account) => account.id == _destinationId).firstOrNull;

  bool get requiresDestination => templateRequiresDestination(_kind);

  bool get isTransfer => _kind == TransactionKind.transfer;

  bool get isCrossCurrency {
    final src = source;
    final dst = destination;
    return isTransfer &&
        src != null &&
        dst != null &&
        src.currency.code != dst.currency.code;
  }

  /// Original hidden references of the edited template, if any.
  TransactionTemplateView? get existing => _existing;

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  Future<void> load() async {
    _part = _part.withLoading(keepValue: false);
    _notify();
    try {
      _accounts = await accountRepository.loadAccounts();
      _tags = await tags.loadTags();
      if (templateId != null) {
        final existing = await templates.findTemplate(templateId!);
        if (existing == null) {
          throw LedgerFailure.notFound('模板不存在');
        }
        _existing = existing;
        final template = existing.template;
        _kind = template.kind;
        nameController.text = template.name;
        noteController.text = template.note;
        _sourceId = template.sourceAccountId;
        _sourceReview = CurrencyReview.of(
          _accounts
              .firstWhere((account) => account.id == template.sourceAccountId)
              .currency,
        );
        _destinationId = template.destinationAccountId;
        if (template.destinationAccountId != null) {
          _destinationReview = CurrencyReview.of(
            _accounts
                .firstWhere(
                  (account) => account.id == template.destinationAccountId,
                )
                .currency,
          );
        }
        _category = template.categoryId == null
            ? null
            : await categories.findCategory(template.categoryId!);
        _tagIds = <int>{for (final tag in existing.tags) tag.id};
        final Account? savedSource = source;
        if (savedSource != null) {
          amountController.text = Money.format(
            BigInt.from(template.amountMinor),
            savedSource.currency,
          );
        }
        final Account? savedDestination = destination;
        if (savedDestination != null &&
            template.destinationAmountMinor != null) {
          destinationAmountController.text = Money.format(
            BigInt.from(template.destinationAmountMinor!),
            savedDestination.currency,
          );
        }
      } else {
        _sourceId = _accounts
            .where((a) => !a.effectivelyHidden)
            .firstOrNull
            ?.id;
        _bindSourceReview();
      }
      await _loadCategoryTrees();
      _part = const AsyncPart<bool>.ready(true);
    } on Object catch (error) {
      _part = _part.withFailure(error, keepValue: false);
    } finally {
      _initialSnapshot = _snapshot();
      _notify();
    }
  }

  Future<void> _loadCategoryTrees() async {
    _categoryTrees = await categories.loadTrees(_kind);
    // Keep an already saved hidden category visible while editing other fields.
    final current = _category;
    _tags = await tags.loadTags();
    if (current != null &&
        !_treeContains(_categoryTrees, current.id) &&
        current.kind == _kind) {
      final loaded = await categories.findCategory(current.id);
      if (loaded != null) {
        _category = loaded;
      }
    }
  }

  bool _treeContains(List<CategoryTree> trees, int id) => trees.any(
    (tree) =>
        tree.root.id == id || tree.children.any((child) => child.id == id),
  );

  // ---------------------------------------------------------------------------
  // Edits
  // ---------------------------------------------------------------------------

  Future<void> setKind(TransactionKind kind) async {
    if (kind == TransactionKind.adjustment || kind == _kind) {
      return;
    }
    _kind = kind;
    if (kind != TransactionKind.transfer) {
      _destinationId = null;
      _destinationReview = null;
      destinationAmountController.clear();
    }
    if (_category != null && _category!.kind != kind) {
      _category = null;
    }
    await _loadCategoryTrees();
    _notify();
  }

  void setSource(int? id) {
    _sourceId = id;
    _bindSourceReview();
    _notify();
  }

  void _bindSourceReview() {
    final account = source;
    _sourceReview = account == null
        ? null
        : CurrencyReview.of(account.currency);
  }

  void setDestination(int? id) {
    _destinationId = id;
    final account = destination;
    _destinationReview = account == null
        ? null
        : CurrencyReview.of(account.currency);
    _notify();
  }

  void setCategory(Category? category) {
    _category = category;
    _notify();
  }

  void setTags(Set<int> ids) {
    _tagIds = <int>{...ids};
    _notify();
  }

  /// Whether leaving now would lose unsaved changes.
  bool get isDirty => _snapshot() != _initialSnapshot;

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  /// Saves the template; returns true only after the full write committed.
  Future<bool> save() async {
    if (_submitting) {
      return false;
    }
    _submitting = true;
    _formError = null;
    _fieldErrors = const <String, String>{};
    _notify();
    try {
      final draft = buildDraft();
      if (draft == null) {
        _submitting = false;
        _notify();
        return false;
      }
      if (templateId == null) {
        await templates.createTemplate(draft);
      } else {
        // Hidden state stays whatever it was: editing a template never changes
        // its visibility and never touches a reference.
        await templates.updateTemplate(templateId!, draft);
      }
      _saved = true;
      _initialSnapshot = _snapshot();
      return true;
    } on LedgerFailure catch (failure) {
      _formError = failure.message;
      _fieldErrors = failure.fieldErrors;
      return false;
    } on Object {
      _formError = '保存模板失败，请重试';
      return false;
    } finally {
      _submitting = false;
      _notify();
    }
  }

  /// Builds the draft, collecting located input errors first.
  ///
  /// Public so the scheduled plan form can validate and read exactly the same
  /// transaction fields instead of duplicating the amount, currency review and
  /// category decisions.
  TransactionTemplateDraft? buildDraft() {
    final errors = <String, String>{};
    final name = nameController.text.trim();
    if (name.isEmpty) {
      errors['name'] = '请填写模板名称';
    }
    final source = this.source;
    if (source == null) {
      errors['sourceAccountId'] = '请选择账户';
    }
    final destination = this.destination;
    if (_kind == TransactionKind.transfer && destination == null) {
      errors['destinationAccountId'] = '请选择转入账户';
    }
    final category = _category;
    if (category == null) {
      errors['categoryId'] = '请选择分类';
    }
    MoneyParseResult? amount;
    int? destinationAmount;
    if (source != null) {
      amount = Money.parse(amountController.text, source.currency);
      if (!amount.isValid) {
        errors['amount'] = amount.message;
      } else if (_kind == TransactionKind.transfer && destination != null) {
        if (destination.currency.code == source.currency.code) {
          destinationAmount = amount.minorAmount;
        } else {
          final parsed = Money.parse(
            destinationAmountController.text,
            destination.currency,
          );
          if (!parsed.isValid) {
            errors['destinationAmount'] = parsed.message;
          } else {
            destinationAmount = parsed.minorAmount;
          }
        }
      }
    }
    if (errors.isNotEmpty || source == null || amount == null) {
      _fieldErrors = errors;
      _formError = '请检查模板';
      return null;
    }
    return TransactionTemplateDraft(
      name: name,
      kind: _kind,
      sourceAccountId: source.id,
      sourceCurrency: _sourceReview ?? CurrencyReview.of(source.currency),
      amountMinor: amount.minorAmount!,
      destinationAccountId: _kind == TransactionKind.transfer
          ? destination?.id
          : null,
      destinationCurrency: _kind == TransactionKind.transfer
          ? (_destinationReview ??
                (destination == null
                    ? null
                    : CurrencyReview.of(destination.currency)))
          : null,
      destinationAmountMinor: _kind == TransactionKind.transfer
          ? destinationAmount
          : null,
      categoryId: category?.id,
      note: noteController.text,
      tagIds: _tagIds,
    );
  }

  // ---------------------------------------------------------------------------
  // Snapshot
  // ---------------------------------------------------------------------------

  String _snapshot() => <String>[
    _kind.code,
    nameController.text,
    amountController.text,
    destinationAmountController.text,
    noteController.text,
    (_sourceId ?? '').toString(),
    (_destinationId ?? '').toString(),
    (_category?.id ?? '').toString(),
    (_tagIds.toList()..sort()).join(','),
  ].join('|');

  void _notify() => notifyListeners();

  @override
  void dispose() {
    nameController.dispose();
    amountController.dispose();
    destinationAmountController.dispose();
    noteController.dispose();
    super.dispose();
  }
}
