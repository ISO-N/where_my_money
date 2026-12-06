import 'package:where_my_money/data/repositories/drift_scheduled_transaction_repository.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

import 'test_ledger.dart';

/// One ledger with the account, category and tag a plan needs.
class ScheduledFixture {
  ScheduledFixture({
    required this.ledger,
    required this.sourceAccountId,
    required this.destinationAccountId,
    required this.categoryId,
    required this.transferCategoryId,
    required this.tagId,
    required this.savingsAccountId,
  });

  final TestLedger ledger;
  final int sourceAccountId;
  final int destinationAccountId;
  final int categoryId;
  final int transferCategoryId;
  final int tagId;
  final int savingsAccountId;

  DriftScheduledTransactionRepository get repository =>
      ledger.store.scheduledOccurrences
          as DriftScheduledTransactionRepository;

  /// Creates one CNY cash account, one USD checking account, one other CNY
  /// account, an expense category and one tag.
  static Future<ScheduledFixture> create(
    TestLedger ledger, {
    bool withTag = true,
  }) async {
    final source = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final destination = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '美元卡',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: 'bank',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final savings = await ledger.store.accounts.createAccount(
      const AccountDraft(
        name: '储蓄',
        type: AccountType.savings,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'savings',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final category = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    final transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x445566,
        builtinIconKey: 'label',
      ),
    );
    var tagId = 0;
    if (withTag) {
      final group = await ledger.store.tags.createGroup(
        const TagGroupDraft(name: '场景'),
      );
      tagId = await ledger.store.tags.createTag(
        TagDraft(groupId: group, name: '房租'),
      );
    }
    return ScheduledFixture(
      ledger: ledger,
      sourceAccountId: source,
      destinationAccountId: destination,
      categoryId: category,
      transferCategoryId: transferCategory,
      tagId: tagId,
      savingsAccountId: savings,
    );
  }

  /// Expense plan input over the fixture accounts.
  ScheduledPlanInput expensePlan({
    String name = '每月房租',
    int? sourceAccountId,
    int? categoryId,
    int amountMinor = 120000,
    Set<int> tagIds = const <int>{},
    String startDate = '2026-01-01',
    String? endDate,
    DateTime? start,
    DateTime? end,
    ScheduledFrequency frequency = ScheduledFrequency.monthly,
    Set<MonthDayOption>? monthDays,
    Set<int> weekdays = const <int>{},
    YearlyDate? yearlyDate,
    int? intervalDays,
    int minuteOfDay = 9 * 60,
    String timezoneId = 'Asia/Shanghai',
    bool paused = false,
  }) {
    return ScheduledPlanInput(
      template: TransactionTemplateDraft(
        name: name,
        kind: TransactionKind.expense,
        sourceAccountId: sourceAccountId ?? this.sourceAccountId,
        sourceCurrency: const CurrencyReview(code: 'CNY', minorDigits: 2),
        amountMinor: amountMinor,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: categoryId ?? this.categoryId,
        note: '房租',
        tagIds: tagIds.isEmpty
            ? const <int>{}
            : tagIds,
      ),
      timezoneId: timezoneId,
      startDate: start ?? _parseDate(startDate),
      endDate: end ?? (endDate == null ? null : _parseDate(endDate)),
      minuteOfDay: minuteOfDay,
      frequency: frequency,
      weekdays: weekdays,
      monthDays: monthDays ??
          <MonthDayOption>{const MonthDayOption.fixedDay(1)},
      yearlyDate: yearlyDate,
      intervalDays: intervalDays,
      paused: paused,
    );
  }

  /// Transfer plan input over the fixture accounts.
  ScheduledPlanInput transferPlan({
    String name = '每月转账',
    int amountMinor = 70000,
    int destinationAmountMinor = 10000,
    String startDate = '2026-01-01',
    ScheduledFrequency frequency = ScheduledFrequency.monthly,
    Set<MonthDayOption>? monthDays,
    int minuteOfDay = 9 * 60,
    String timezoneId = 'Asia/Shanghai',
  }) {
    return ScheduledPlanInput(
      template: TransactionTemplateDraft(
        name: name,
        kind: TransactionKind.transfer,
        sourceAccountId: sourceAccountId,
        sourceCurrency: const CurrencyReview(code: 'CNY', minorDigits: 2),
        amountMinor: amountMinor,
        destinationAccountId: destinationAccountId,
        destinationCurrency: const CurrencyReview(code: 'USD', minorDigits: 2),
        destinationAmountMinor: destinationAmountMinor,
        categoryId: transferCategoryId,
        note: '',
        tagIds: const <int>{},
      ),
      timezoneId: timezoneId,
      startDate: _parseDate(startDate),
      endDate: null,
      minuteOfDay: minuteOfDay,
      frequency: frequency,
      monthDays: monthDays ??
          <MonthDayOption>{const MonthDayOption.fixedDay(1)},
    );
  }

  DateTime _parseDate(String value) {
    final parts = value.split('-');
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }
}
