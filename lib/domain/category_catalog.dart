import 'presets.dart';
import 'entry_template.dart';
import 'journal.dart';
import 'receipt.dart';

class CategoryReferenceCounts {
  const CategoryReferenceCounts({
    this.transactions = 0,
    this.templates = 0,
    this.recurring = 0,
  });

  final int transactions;
  final int templates;
  final int recurring;
  int get total => transactions + templates + recurring;
  bool get referenced => total > 0;
}

/// Stable top-level category group. Its ID never changes when renamed or moved.
class CategoryGroup {
  const CategoryGroup({
    required this.id,
    required this.kind,
    required this.label,
    required this.iconId,
    required this.color,
    required this.position,
    this.hidden = false,
  });

  final String id;
  final LineKind kind;
  final String label;
  final int iconId;
  final int color;
  final int position;
  final bool hidden;

  CategoryType get type => kind.categoryType;

  CategoryGroup copyWith({
    String? label,
    int? iconId,
    int? color,
    int? position,
    bool? hidden,
  }) => CategoryGroup(
    id: id,
    kind: kind,
    label: label ?? this.label,
    iconId: iconId ?? this.iconId,
    color: color ?? this.color,
    position: position ?? this.position,
    hidden: hidden ?? this.hidden,
  );
}

extension LineKindCategoryType on LineKind {
  CategoryType get categoryType => switch (this) {
    LineKind.product => CategoryType.expense,
    LineKind.addition || LineKind.deduction => CategoryType.income,
    LineKind.transfer => CategoryType.transfer,
  };
}

/// Complete, immutable category catalog for a personal data set.
class CategoryCatalog {
  CategoryCatalog({
    Iterable<CategoryGroup> groups = const [],
    Iterable<Category> categories = const [],
    Map<String, Set<String>> ledgerVisibility = const {},
    Map<String, Set<String>> groupLedgerVisibility = const {},
  }) : groups = List.unmodifiable(
         [...groups]..sort((a, b) {
           final kind = _kindOrder(a.kind).compareTo(_kindOrder(b.kind));
           if (kind != 0) return kind;
           final left = a.position.compareTo(b.position);
           return left == 0 ? a.id.compareTo(b.id) : left;
         }),
       ),
       categories = List.unmodifiable(
         [...categories]..sort((a, b) {
           final kind = _kindOrder(a.kind).compareTo(_kindOrder(b.kind));
           if (kind != 0) return kind;
           final left = a.position.compareTo(b.position);
           return left == 0 ? a.id.compareTo(b.id) : left;
         }),
       ),
       ledgerVisibility = Map.unmodifiable({
         for (final entry in ledgerVisibility.entries)
           entry.key: Set.unmodifiable(entry.value),
       }),
       groupLedgerVisibility = Map.unmodifiable({
         for (final entry in groupLedgerVisibility.entries)
           entry.key: Set.unmodifiable(entry.value),
       });

  final List<CategoryGroup> groups;
  final List<Category> categories;
  final Map<String, Set<String>> ledgerVisibility;
  final Map<String, Set<String>> groupLedgerVisibility;

  static final empty = CategoryCatalog();

  static int _kindOrder(LineKind kind) => switch (kind) {
    LineKind.product => 0,
    LineKind.addition || LineKind.deduction => 1,
    LineKind.transfer => 2,
  };

  late final Map<String, CategoryGroup> groupsById = Map.unmodifiable({
    for (final group in groups) group.id: group,
  });
  late final Map<String, Category> byId = Map.unmodifiable({
    for (final category in categories) category.id: category,
  });

  CategoryCatalog withGroups(Iterable<CategoryGroup> values) => CategoryCatalog(
    groups: values,
    categories: categories,
    ledgerVisibility: ledgerVisibility,
    groupLedgerVisibility: groupLedgerVisibility,
  );

  CategoryGroup? group(String id) => groupsById[id];
  Category? category(String id) => byId[id];

  Iterable<CategoryGroup> groupsFor(CategoryType type) =>
      groups.where((group) => group.type == type);

  Iterable<Category> categoriesFor(CategoryType type) =>
      categories.where((category) => category.type == type);

  Iterable<Category> categoriesInGroup(String groupId) =>
      categories.where((category) => category.groupId == groupId);

  /// All groups in display order, including hidden groups. Hidden groups keep
  /// their history and can be restored from management.
  List<CategoryGroup> get allGroups => groups;

  /// Groups that can receive a new or moved category of [type].
  Iterable<CategoryGroup> selectableGroups(CategoryType type) =>
      groupsFor(type).where((group) => !group.hidden);

  bool groupVisibleIn(String groupId, String ledgerId) =>
      !(groupLedgerVisibility[ledgerId]?.contains(groupId) ?? false);

  bool visible(String categoryId, String ledgerId) {
    final item = category(categoryId);
    if (item == null) return false;
    final parent = item.groupId == null ? null : group(item.groupId!);
    if (item.hidden ||
        parent?.hidden == true ||
        parent != null && !groupVisibleIn(parent.id, ledgerId)) {
      return false;
    }
    return !(ledgerVisibility[ledgerId]?.contains(categoryId) ?? false);
  }

  Iterable<Category> selectable(CategoryType type, Ledger ledger) =>
      categoriesFor(type).where((c) => visible(c.id, ledger.id));

  Iterable<Category> selectableEverywhere(
    CategoryType type,
    Iterable<Ledger> ledgers,
  ) {
    final books = ledgers.toList(growable: false);
    return categoriesFor(
      type,
    ).where((c) => books.isNotEmpty && books.every((b) => visible(c.id, b.id)));
  }

  Iterable<Category> newEntryOptions(CategoryType type, Ledger ledger) =>
      selectable(type, ledger);

  bool selectableForNewEntry(Category value, Ledger ledger) =>
      category(value.id) != null && visible(value.id, ledger.id);

  CategoryGroup? parentOf(Category value) =>
      value.groupId == null ? null : group(value.groupId!);

  String? parentOfId(String categoryId) => category(categoryId)?.parent;

  CategoryGroup? parentByLabel(Category value) => groups
      .where((group) => group.kind == value.kind && group.label == value.parent)
      .firstOrNull;

  Iterable<Category> childrenOf(String groupId) =>
      categories.where((category) => category.groupId == groupId);

  Category? resolved(Category value) {
    final current = category(value.id);
    if (current == null) return null;
    final parent = parentOf(current);
    return current.copyWith(
      hidden: current.hidden || parent?.hidden == true,
      ledgerVisibility: {
        for (final book in {
          ...ledgerVisibility.keys,
          ...groupLedgerVisibility.keys,
        })
          book: {
            ...?ledgerVisibility[book],
            if (parent != null && !groupVisibleIn(parent.id, book)) current.id,
          },
      },
    );
  }

  Category resolve(Category value) => resolved(value) ?? value;

  Item resolvedItem(Item item) {
    final current = resolve(item.category);
    if (identical(current, item.category)) return item;
    return Item(
      item.name,
      item.price,
      item.quantity,
      item.ledger,
      current,
      fixedDiscount: item.fixedDiscount,
      id: item.id,
      originalItemId: item.originalItemId,
      returnedQuantity: item.returnedQuantity,
    );
  }

  Entry resolvedEntry(Entry entry) {
    final changed = entry.items.any((item) {
      final current = category(item.category.id);
      return current != null &&
          (current.label != item.category.label ||
              current.parent != item.category.parent ||
              current.iconId != item.category.iconId ||
              current.color != item.category.color);
    });
    if (!changed) return entry;
    return Entry(
      id: entry.id,
      type: entry.type,
      time: entry.time,
      offset: entry.offset,
      code: entry.code,
      total: entry.total,
      movements: entry.movements,
      items: [for (final item in entry.items) resolvedItem(item)],
      title: entry.title,
      note: entry.note,
      photos: entry.photos,
      fx: entry.fx,
      version: entry.version,
      refundOf: entry.refundOf,
    );
  }

  EntryTemplate resolvedTemplate(EntryTemplate template) => EntryTemplate(
    id: template.id,
    version: template.version,
    hidden: template.hidden,
    position: template.position,
    name: template.name,
    type: template.type,
    code: template.code,
    book: template.book,
    category: resolve(template.category),
    total: template.total,
    title: template.title,
    note: template.note,
    items: [for (final item in template.items) resolvedItem(item)],
    payments: template.payments,
  );

  /// Resolves a template while keeping a hidden or ledger-restricted category
  /// valid for editing and display. Only creating a new posted transaction
  /// checks [selectableForNewEntry].
  EntryTemplate resolvedTemplateForEdit(EntryTemplate template) =>
      resolvedTemplate(template);

  Category resolvesCategory(String id, {Category? fallback}) =>
      category(id) ??
      (fallback == null
          ? (throw FormatException('分类不存在或已删除'))
          : fallback.copyWith(ledgerVisibility: ledgerVisibility));

  Category? categoryForExisting(String id) => category(id);

  Category withLedgerVisibilityFor(
    String categoryId,
    Map<String, Set<String>> visibility,
  ) {
    final current = category(categoryId);
    if (current == null) throw const FormatException('分类不存在或已删除');
    return current.copyWith(ledgerVisibility: visibility);
  }

  CategoryCatalog withCategories(Iterable<Category> values) => CategoryCatalog(
    groups: groups,
    categories: values,
    ledgerVisibility: ledgerVisibility,
    groupLedgerVisibility: groupLedgerVisibility,
  );

  CategoryCatalog withLedgerVisibility(Map<String, Set<String>> visibility) =>
      CategoryCatalog(
        groups: groups,
        categories: categories,
        ledgerVisibility: visibility,
        groupLedgerVisibility: groupLedgerVisibility,
      );

  CategoryCatalog withGroupLedgerVisibility(
    Map<String, Set<String>> visibility,
  ) => CategoryCatalog(
    groups: groups,
    categories: categories,
    ledgerVisibility: ledgerVisibility,
    groupLedgerVisibility: visibility,
  );

  bool get valid {
    final ids = <String>{};
    final groupIds = <String>{};
    if (groups.any(
      (g) => g.id.isEmpty || g.label.trim().isEmpty || !groupIds.add(g.id),
    )) {
      return false;
    }
    for (final group in groups) {
      if (!_lineKinds.contains(group.kind)) return false;
      if (group.position < 0) return false;
    }
    for (final category in categories) {
      if (category.id.isEmpty ||
          category.label.trim().isEmpty ||
          !ids.add(category.id) ||
          category.position < 0 ||
          category.groupId != null &&
              (!groupIds.contains(category.groupId) ||
                  group(category.groupId!)?.type != category.type)) {
        return false;
      }
    }
    for (final entry in ledgerVisibility.entries) {
      if (entry.key.isEmpty || entry.value.any((id) => !ids.contains(id))) {
        return false;
      }
    }
    for (final entry in groupLedgerVisibility.entries) {
      if (entry.key.isEmpty ||
          entry.value.any((id) => !groupIds.contains(id))) {
        return false;
      }
    }
    return true;
  }
}

const _lineKinds = {
  LineKind.product,
  LineKind.addition,
  LineKind.deduction,
  LineKind.transfer,
};
