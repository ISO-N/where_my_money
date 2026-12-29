import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/receipt.dart';

const purchaseItems = [
  Item('鲜牛奶', 1250, 2000, Ledger.daily, Category.dairy),
  Item('全麦吐司', 1500, 1000, Ledger.daily, Category.bakery),
  Item('旅行洗漱包', 4800, 1000, Ledger.trip, Category.travel),
  Item('A5 笔记本', 1600, 2000, Ledger.work, Category.stationery),
];

const payslipItems = [
  Item('基本工资', 1000000, 1000, Ledger.work, Category.salary),
  Item('绩效奖金', 300000, 1000, Ledger.work, Category.bonus),
  Item('餐饮补贴', 50000, 1000, Ledger.work, Category.allowance),
  Item('个人所得税', 40000, 1000, Ledger.work, Category.tax),
  Item('社保公积金', 60000, 1000, Ledger.work, Category.insurance),
];

const receiptAccounts = {
  'bank': Account('储蓄卡 6286', 'ebk:8', 100000, group: '招商银行'),
  'credit': Account('信用卡 8866', 'ebk:3', -180000, group: '招商银行'),
  'usd': Account('美元储蓄', 'ebk:8', 50000, group: '招商银行', code: 'USD'),
  'balance': Account('余额', 'ebk:4', 36000, group: '支付宝'),
  'fund': Account('余额宝', 'ebk:7', 240000, group: '支付宝'),
  'debt': Account('花呗', 'ebk:5', -60000, group: '支付宝'),
  'cash': Account('现金', 'ebk:1', 26000),
};

Entry purchase(String account, {int paid = 12000}) => Entry(
  id: 'purchase',
  title: '超市采购',
  type: CategoryType.expense,
  time: DateTime.now(),
  code: 'CNY',
  total: paid,
  movements: [Movement(account, -paid, paid)],
  items: purchaseItems,
);

Entry payslip(String account, {List<Item> items = payslipItems}) {
  final total = sumOf(items);
  return Entry(
    id: 'payroll',
    title: '本月工资',
    type: CategoryType.income,
    time: DateTime.now(),
    code: 'CNY',
    total: total,
    movements: [Movement(account, total, total)],
    items: items,
  );
}
