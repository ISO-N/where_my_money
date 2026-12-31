import 'account.dart';
import 'presets.dart';
import 'receipt.dart';

class TemplatePayment {
  const TemplatePayment(this.account, {this.settled, this.actual});

  final String account;
  // Only splits need a settlement amount. Actual is in the account currency.
  final int? settled, actual;
}

class EntryTemplate {
  EntryTemplate({
    required this.id,
    this.version = 0,
    this.hidden = false,
    this.position = 0,
    required String name,
    required this.type,
    required this.code,
    required this.book,
    required this.category,
    this.total,
    this.title = '',
    this.note = '',
    List<Item> items = const [],
    List<TemplatePayment> payments = const [],
  }) : name = name.trim(),
       items = List.unmodifiable(items.map(Item.forNewEntry)),
       payments = List.unmodifiable(payments);

  final String id, name, code, title, note;
  final int version;
  // Only the manual template library uses these fields. Rules keep their own content.
  final bool hidden;
  final int position;
  final CategoryType type;
  final int? total;
  // A simple template can follow the current book and its default account.
  final Ledger? book;
  final Category category;
  final List<Item> items;
  final List<TemplatePayment> payments;

  bool referencesBook(Ledger ledger) =>
      book == ledger || items.any((item) => item.ledger == ledger);

  void validate(
    Map<String, Account> accounts,
    List<Ledger> books, {
    bool allowUnavailableCategories = false,
    bool allowUnavailableAccounts = false,
    bool allowHiddenBooks = false,
  }) {
    if (name.isEmpty) throw const FormatException('请填写模板名称');
    if (!currencies.containsKey(code) || (total != null && total! <= 0)) {
      throw const FormatException('请核对模板币种和金额');
    }
    final transfer = type == CategoryType.transfer;
    if (!allowHiddenBooks &&
        books.any((ledger) => ledger.hidden && referencesBook(ledger))) {
      throw const FormatException('模板引用的账本已隐藏，请重新选择账本');
    }
    if (items.isEmpty) {
      if (book != null && !books.contains(book)) {
        throw const FormatException('模板引用的账本已删除，请重新选择账本');
      }
      final visible = book == null
          ? books.where((b) => !b.hidden).every(category.visibleIn)
          : category.visibleIn(book!);
      if ((!allowUnavailableCategories && !visible) ||
          category.kind != type.primaryKind) {
        throw const FormatException('请核对模板的账本和分类');
      }
    } else {
      if (transfer || !books.contains(book)) {
        throw const FormatException('请核对模板明细的账本');
      }
      for (final item in items) {
        if (!books.contains(item.ledger) ||
            (!allowUnavailableCategories &&
                !item.category.visibleIn(item.ledger)) ||
            !item.validFor(type, allowBlanks: true)) {
          throw const FormatException('请核对模板明细的分类、单价和数量');
        }
      }
      if (total != null &&
          !items.any((item) => item.needsInput) &&
          !ReceiptTotals(items, total).valid) {
        throw const FormatException('明细合计有误，请核对总金额或留空');
      }
    }
    if (transfer &&
        (payments.isEmpty ||
            payments.length > 2 ||
            accounts[payments.first.account]?.code != code)) {
      throw const FormatException('请核对模板的转出账户和币种');
    }
    final split = !transfer && payments.length > 1;
    final seen = <String>{};
    var paid = 0;
    for (final payment in payments) {
      final account = accounts[payment.account];
      if (account == null || !seen.add(payment.account)) {
        throw const FormatException('请选择不同的有效账户');
      }
      if (!allowUnavailableAccounts && account.hidden) {
        throw const FormatException('模板引用的账户已停用，请重新选择账户');
      }
      if (payment.settled != null && (!split || payment.settled! <= 0) ||
          payment.actual != null &&
              (payment.actual! <= 0 || account.code == code)) {
        throw const FormatException('请核对模板的收付金额');
      }
      paid += payment.settled ?? 0;
    }
    if (split && total != null) {
      final missing = payments.where((row) => row.settled == null).length;
      if (missing == 0 ? paid != total : paid + missing > total!) {
        throw const FormatException('请核对各账户的收付合计或将总额留空');
      }
    }
  }
}
