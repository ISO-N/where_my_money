import 'dart:math';

import '../../domain/account.dart';
import '../../domain/journal.dart';
import '../../domain/presets.dart';
import '../../domain/rates.dart';
import '../../domain/receipt.dart';

const _bank = 'sample:bank';
const _card = 'sample:credit';
const _dollars = 'sample:usd';
const _wechat = 'sample:wechat';
const _alipay = 'sample:alipay';
const _fund = 'sample:fund';
const _cash = 'sample:cash';

const _accounts = {
  _bank: Account('工资卡', 'ebk:8', 2450000, group: '招商银行', color: 0xd14d41),
  _card: Account('信用卡', 'ebk:3', -128000, group: '招商银行', color: 0x673ab7),
  _dollars: Account(
    '美元储蓄',
    'ebk:8',
    96000,
    group: '招商银行',
    code: 'USD',
    customIcon: 1000,
  ),
  _wechat: Account(
    '微信零钱',
    'ebk:4',
    280000,
    group: '移动支付',
    customIcon: 8302,
    color: 0x16a366,
  ),
  _alipay: Account(
    '支付宝余额',
    'ebk:4',
    168000,
    group: '移动支付',
    customIcon: 8300,
    color: 0x2196f3,
  ),
  _fund: Account('指数基金', 'ebk:7', 2000000, color: 0xe18221),
  _cash: Account('现金', 'ebk:1', 68500),
};

// Keep manually created accounts separate, even when all three unique fields match.
Account _availableName(Account account, Iterable<Account> existing) {
  final names = {
    for (final other in existing)
      if (other.group == account.group && other.code == account.code)
        other.name,
  };
  if (!names.contains(account.name)) return account;
  var name = '${account.name}（模拟）';
  for (var i = 2; names.contains(name); i++) {
    name = '${account.name}（模拟 $i）';
  }
  return Account(
    name,
    account.typeId,
    account.opening,
    group: account.group,
    code: account.code,
    customIcon: account.customIcon,
    color: account.color,
  );
}

typedef SampleData = ({
  Map<String, Account> accounts,
  List<Entry> entries,
  List<Valuation> valuations,
  Quote? quote,
});

SampleData buildSampleData(Journal existing, DateTime now) {
  Ledger available(Ledger preset) =>
      existing.visibleBooks.where((book) => book == preset).firstOrNull ??
      existing.visibleBooks.first;
  final daily = available(Ledger.daily);
  final trip = available(Ledger.trip);
  final work = available(Ledger.work);
  final accounts = {
    for (final pair in _accounts.entries)
      if (!existing.accounts.containsKey(pair.key))
        pair.key: _availableName(pair.value, existing.accounts.values),
  };
  final entries = <Entry>[];
  final valuations = <Valuation>[];
  final knownEntries = existing.entries.map((e) => e.id).toSet();
  final knownValues = existing.valuations.map((v) => v.id).toSet();
  Category resolve(Category fallback) =>
      existing.categories.category(fallback.id) ?? fallback;
  final categories = {
    for (final c in existing.categories.categories)
      if (c.presetKey != null) c.label: c,
  };
  Category sampleCategory(String label) =>
      categories[label] ??
      resolve(Category.values.firstWhere((c) => c.label == label));

  // IDs use the scheduled date and event, so retries preserve edited amounts and dates.
  for (var monthsAgo = 5; monthsAgo >= 0; monthsAgo--) {
    final month = DateTime(now.year, now.month - monthsAgo);
    final last = monthsAgo == 0
        ? now.day
        : DateTime(month.year, month.month + 1, 0).day;
    final period = dayKey(month).substring(0, 7);
    final random = Random(month.year * 100 + month.month);

    DateTime at(int day, int hour, int minute) {
      final date = DateTime(month.year, month.month, day, hour, minute);
      return date.isAfter(now) ? now : date;
    }

    void add(
      String event,
      DateTime time,
      String title,
      List<Item> items,
      List<Movement> payments, {
      CategoryType type = CategoryType.expense,
      String code = 'CNY',
      String note = '',
    }) {
      final id = 'sample:$period:$event';
      if (knownEntries.contains(id)) return;
      final quote = code == 'USD'
          ? Quote('USD', 'CNY', dayKey(time), '7.20')
          : null;
      entries.add(
        Entry(
          id: id,
          time: time,
          title: title,
          type: type,
          code: code,
          total: type == CategoryType.transfer
              ? payments.first.settled
              : payments.fold(0, (sum, p) => sum + p.settled),
          movements: payments,
          items: items,
          note: note,
          fx: {'CNY': ?quote},
        ),
      );
    }

    void expense(
      int day,
      int hour,
      String title,
      String category,
      String account,
      int amount, {
      Ledger? book,
    }) {
      final minute = random.nextInt(60);
      if (day > last) return;
      final current = sampleCategory(category);
      final item = Item(category, amount, 1000, book ?? daily, current);
      add(
        '$day-${item.category.id}',
        at(day, hour, minute),
        title,
        [item],
        [Movement(account, -amount, amount)],
        code: _accounts[account]!.code,
      );
    }

    void transfer(
      int day,
      String title,
      String category,
      String target,
      int amount,
    ) {
      if (day > last) return;
      final current = sampleCategory(category);
      add(
        '$day-transfer',
        at(day, 9, 30),
        title,
        [Item(category, amount, 1000, daily, current)],
        [Movement(_bank, -amount, amount), Movement(target, amount, amount)],
        type: CategoryType.transfer,
      );
    }

    final bonus = (5 + random.nextInt(16)) * 10000;
    final payroll = [
      Item('基本工资', 1200000, 1000, work, resolve(Category.salary)),
      Item('绩效奖金', bonus, 1000, work, resolve(Category.bonus)),
      Item('个人所得税', 40000, 1000, work, resolve(Category.tax)),
      Item('社保公积金', 60000, 1000, work, resolve(Category.insurance)),
    ];
    final net = sumOf(payroll);
    add('payroll', at(1, 9, 10), '${month.month} 月工资', payroll, [
      Movement(_bank, net, net),
    ], type: CategoryType.income);
    transfer(2, '零钱充值', '银行转账', _wechat, 90000);
    expense(3, 10, '房租', '租金贷款', _bank, 320000);
    transfer(5, '信用卡还款', '信用卡还款', _card, 60000);
    expense(8, 19, '水电燃气', '水电煤气', _card, 9500 + random.nextInt(12000));
    expense(12, 11, '高铁往返', '火车票', _card, 32600, book: trip);
    expense(16, 15, '云端开发工具', '会员订阅', _dollars, 1999, book: work);
    expense(20, 18, '话费充值', '电话费', _alipay, 5000);

    for (var day = 1; day <= last; day++) {
      final weekday = DateTime(month.year, month.month, day).weekday;
      if (weekday <= DateTime.friday) {
        expense(day, 8, '地铁通勤', '公共交通', _alipay, 300 + random.nextInt(4) * 100);
        expense(day, 12, '午餐', '食品', _wechat, 1600 + random.nextInt(220) * 10);
        if (random.nextBool()) {
          expense(day, 14, '咖啡', '饮料', _wechat, 990 + random.nextInt(13) * 100);
        }
      } else if (weekday == DateTime.saturday) {
        expense(day, 10, '菜市场', '食品', _bank, 6500 + random.nextInt(7800));
        expense(day, 19, '朋友聚餐', '聚会支出', _card, 8000 + random.nextInt(12000));
      } else {
        expense(day, 9, '早餐', '食品', _cash, 800 + random.nextInt(12) * 100);
        expense(day, 16, '水果店', '水果零食', _wechat, 1800 + random.nextInt(3300));
      }
      if (weekday == DateTime.friday) {
        final id = 'sample:$period:fund-$day';
        final value = 2050000 + random.nextInt(150000);
        if (!knownValues.contains(id)) {
          valuations.add(Valuation(id, _fund, at(day, 15, 30), value));
        }
      }
    }

    add(
      'shopping',
      at(last, 20, 18),
      '超市采购',
      [
        Item('牛奶', 2000, 2000, daily, resolve(Category.dairy)),
        Item('洗漱包', 4800, 1000, trip, resolve(Category.travel)),
        Item('笔记本', 1600, 2000, work, resolve(Category.stationery)),
      ],
      const [Movement(_wechat, -2000, 2000), Movement(_bank, -8800, 8800)],
      note: '满 120 减 12，微信零钱和工资卡共同付款',
    );
  }

  return (
    accounts: accounts,
    entries: entries,
    valuations: valuations,
    quote:
        accounts.containsKey(_dollars) &&
            existing.base == 'CNY' &&
            existing.quote('USD') == null
        ? Quote('USD', 'CNY', dayKey(now), '7.08')
        : null,
  );
}
