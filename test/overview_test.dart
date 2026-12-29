import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/core/preset_icons.g.dart';
import 'package:where_my_money/ui/features/accounts/accounts_view_model.dart';

import 'fixtures/receipts.dart';

Journal journal(Map<String, Account> accounts, List<Entry> entries) => Journal(
  base: 'CNY',
  accounts: accounts,
  books: Ledger.values,
  entries: entries,
  valuations: const [],
  quotes: const [],
);

void main() {
  test(
    'category keys and icon IDs are scoped to their respective preset sets',
    () {
      expect(accountIcons[1], isNot(categoryIcons[1]));
      expect(
        accountIcons.keys,
        containsAll(accountTypes.values.map((type) => type.iconId).toSet()),
      );
      final keys = <(CategoryType, String, String)>{};
      for (final entry in presetCategories.entries) {
        for (final parent in entry.value) {
          expect(categoryIcons, contains(parent.iconId));
          for (final child in parent.children) {
            expect(categoryIcons, contains(child.iconId));
            expect(keys.add((entry.key, parent.key, child.key)), isTrue);
          }
        }
      }
      expect(keys, hasLength(63));
      expect(
        Category.values.where((cat) => !categoryIcons.containsKey(cat.iconId)),
        isEmpty,
      );
    },
  );

  test(
    'mixed groups include each receipt once, separately for each currency',
    () {
      final data = journal(receiptAccounts, [
        purchase('bank'),
        payslip('bank'),
      ]);
      final cny = AccountSummary(data, 'CNY');
      expect(cny.groups['招商银行'], ['bank', 'credit']);
      expect(cny.positions['bank']!.value, 1338000);
      expect(cny.positions['credit']!.value, -180000);
      expect(cny.groupNet['招商银行'], 1158000);
      expect(cny.assets, 1640000);
      expect(cny.liabilities, 240000);
      expect(cny.assets - cny.liabilities, 1400000);
      final usd = AccountSummary(data, 'USD');
      expect(usd.groups['招商银行'], ['usd']);
      expect(usd.groupNet['招商银行'], 50000);
      expect(usd.assets - usd.liabilities, 50000);
      expect(displayMoney(31234, code: 'JPY'), '¥ 31,234');
      expect(displayMoney(31234, code: 'KWD'), 'KD 31.234');
      expect(displayMoney(31234, code: 'UZS'), 'UZS 312.34');
    },
  );

  test('both income views reconcile, including allocated discounts and deduction-only filters', () {
    final entries = [purchase('bank', paid: 10800), payslip('bank')];
    final net = Report(entries, 'CNY');
    final gross = Report(entries, 'CNY', gross: true);
    expect((net.income, net.expenses), (1250000, 10800));
    expect((gross.income, gross.expenses), (1350000, 110800));
    expect(net.surplus, gross.surplus);
    expect(Report(entries, 'CNY', ledger: Ledger.trip).expenses, 4320);
    final mixed = payslip(
      'bank',
      items: [
        payslipItems.first,
        const Item('代扣', 40000, 1000, Ledger.daily, Category.tax),
      ],
    );
    final deduction = Report([mixed], 'CNY', ledger: Ledger.daily);
    expect(deduction.income, -40000);
    expect(deduction.savingsRate, '—');
    expect(
      Report([mixed], 'CNY', ledger: Ledger.daily, gross: true).surplus,
      deduction.surplus,
    );
  });

  test('overpayment on a credit card reduces the liability total within a mixed group', () {
    final data = journal(const {
      'savings': Account('工资卡', 'ebk:8', 50000, group: '银行'),
      'card': Account('信用卡', 'ebk:3', 10000, group: '银行'),
      'loan': Account('分期', 'ebk:5', -30000, group: '银行'),
    }, []);
    final summary = AccountSummary(data, 'CNY');
    expect((summary.assets, summary.liabilities), (50000, 20000));
    expect(summary.groupNet['银行'], 30000);
  });
}
