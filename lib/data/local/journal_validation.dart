import '../../domain/journal.dart';
import '../../domain/presets.dart';
import '../../domain/refund.dart';

// Verify the stored result, not only the draft that preceded the transaction.
// Normal writes, cold starts and staged restores use this same check.
void validateStoredJournal(Journal journal, Map<String, int> actuals) {
  if (!currencies.containsKey(journal.base) ||
      journal.accounts.values.any(
        (account) =>
            account.name.trim().isEmpty ||
            account.position < 0 ||
            account.version <= 0 ||
            !accountTypes.containsKey(account.typeId) ||
            !currencies.containsKey(account.code),
      )) {
    throw const FormatException('本地账户或币种无效，请核对数据或从备份恢复');
  }
  if (journal.visibleBooks.isEmpty) {
    throw const FormatException('请至少保留一个可用账本');
  }
  if (journal.books.any(
        (book) =>
            book.label.trim().isEmpty || book.version <= 0 || book.position < 0,
      ) ||
      journal.fixedAccounts.entries.any(
        (row) =>
            !journal.books.contains(row.key) ||
            !journal.accounts.containsKey(row.value),
      )) {
    throw const FormatException('本地账本或默认账户无效，请核对数据或从备份恢复');
  }
  if (!journal.rateSettings.valid ||
      journal.quotes.any((quote) => !quote.valid)) {
    throw const FormatException('本地汇率或缓存设置无效');
  }
  if (!journal.categories.valid) {
    throw const FormatException('本地分类资料不正确，请核对数据或从备份恢复');
  }
  for (final entry in journal.entries) {
    if (entry.isRefund) {
      journal.validateEntrySave(entry);
    } else {
      // Cross-entry checks concern refunds. Ordinary readback must not scan
      // every other entry again just to validate one stored receipt.
      entry.validate(journal.accounts);
    }
    if (entry.version <= 0 ||
        entry.items.any((item) => !journal.books.contains(item.ledger)) ||
        entry.totals.lines.any(
          (line) => actuals[line.item.id] != line.amount,
        )) {
      throw const FormatException('本地交易明细或分摊金额不正确，请核对数据或从备份恢复');
    }
  }
  for (final template in journal.templates) {
    if (template.version <= 0 || template.position < 0) {
      throw const FormatException('本地模板版本或顺序无效，请核对数据或从备份恢复');
    }
    // Hidden or ledger-restricted categories remain valid in saved templates.
    template.validate(
      journal.accounts,
      journal.books,
      allowUnavailableCategories: true,
      allowUnavailableAccounts: true,
      allowHiddenBooks: true,
    );
  }
  for (final rule in journal.recurringRules) {
    if (rule.version <= 0 ||
        rule.template.book == null ||
        rule.template.payments.isEmpty) {
      throw const FormatException('本地周期规则的版本、账本或账户无效');
    }
    rule.validateSyntax();
    rule.template.validate(
      journal.accounts,
      journal.books,
      allowUnavailableCategories: true,
      allowUnavailableAccounts: true,
      allowHiddenBooks: true,
    );
  }
  for (final point in journal.valuations) {
    if (journal.accounts[point.accountId]?.supportsValuation != true ||
        point.value < 0 ||
        point.version <= 0) {
      throw const FormatException('本地估值记录无效，请核对数据或从备份恢复');
    }
  }
}
