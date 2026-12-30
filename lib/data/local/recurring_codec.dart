import 'dart:convert';

import '../../domain/category_catalog.dart';
import '../../domain/entry_template.dart';
import '../../domain/presets.dart';
import '../../domain/receipt.dart';
import '../../domain/recurring.dart';

String encodeRecurringRule(RecurringRule rule) => jsonEncode({
  'id': rule.id,
  'name': rule.name,
  'enabled': rule.enabled,
  'mode': rule.mode.name,
  'start': rule.startDate.toIso8601String(),
  'end': rule.endDate?.toIso8601String(),
  'minutes': rule.atMinutes,
  'offset': rule.utcOffsetMinutes,
  'frequency': switch (rule.frequency) {
    RecurringDaily() => {'type': 'daily'},
    RecurringEveryNDays(:final intervalDays) => {
      'type': 'interval',
      'days': intervalDays,
    },
    RecurringWeekly(:final weekdays) => {'type': 'weekly', 'days': weekdays},
    RecurringMonthly(:final days) => {
      'type': 'monthly',
      'days': [
        for (final day in days)
          switch (day) {
            MonthlyDayOfMonth(:final day) => day,
            MonthlyLastDayOfMonth(:final ordinal) => -ordinal,
          },
      ],
    },
    RecurringYearly(:final dates) => {
      'type': 'yearly',
      'dates': [
        for (final date in dates) [date.month, date.day],
      ],
    },
  },
  'template': {
    'id': rule.template.id,
    'name': rule.template.name,
    'type': rule.template.type.name,
    'code': rule.template.code,
    'book': rule.template.book?.id,
    'category': rule.template.category.id,
    'total': rule.template.total,
    'title': rule.template.title,
    'note': rule.template.note,
    'items': [
      for (final item in rule.template.items)
        {
          'name': item.name,
          'price': item.price,
          'quantity': item.quantity,
          'book': item.ledger.id,
          'category': item.category.id,
          'discount': item.fixedDiscount,
        },
    ],
    'payments': [
      for (final payment in rule.template.payments)
        {
          'account': payment.account,
          'settled': payment.settled,
          'actual': payment.actual,
        },
    ],
  },
});

RecurringRule decodeRecurringRule(
  String encoded,
  int version,
  List<Ledger> books,
  CategoryCatalog catalog,
) {
  final value = jsonDecode(encoded) as Map<String, dynamic>;
  final frequency = value['frequency'] as Map<String, dynamic>;
  final template = value['template'] as Map<String, dynamic>;
  Ledger book(Object? id) => books.firstWhere((book) => book.id == id);
  Category category(Object? id) =>
      catalog.category(id as String) ??
      (throw const FormatException('周期交易引用的分类已删除，请核对数据'));
  final rule = RecurringRule(
    id: value['id'] as String,
    version: version,
    name: value['name'] as String,
    enabled: value['enabled'] as bool,
    mode: RecurringMode.values.byName(value['mode'] as String),
    startDate: DateTime.parse(value['start'] as String),
    endDate: value['end'] == null
        ? null
        : DateTime.parse(value['end'] as String),
    atMinutes: value['minutes'] as int,
    utcOffsetMinutes: value['offset'] as int,
    frequency: switch (frequency['type']) {
      'daily' => const RecurringDaily(),
      'interval' => RecurringEveryNDays(frequency['days'] as int),
      'weekly' => RecurringWeekly((frequency['days'] as List).cast<int>()),
      'monthly' => RecurringMonthly([
        for (final day in (frequency['days'] as List).cast<int>())
          if (day < 0) MonthlyLastDayOfMonth(-day) else MonthlyDayOfMonth(day),
      ]),
      'yearly' => RecurringYearly([
        for (final date in frequency['dates'] as List)
          (month: (date as List)[0] as int, day: date[1] as int),
      ]),
      _ => throw const FormatException('周期交易的重复周期无效'),
    },
    template: EntryTemplate(
      id: template['id'] as String,
      name: template['name'] as String,
      type: CategoryType.values.byName(template['type'] as String),
      code: template['code'] as String,
      book: template['book'] == null ? null : book(template['book']),
      category: category(template['category']),
      total: template['total'] as int?,
      title: template['title'] as String,
      note: template['note'] as String,
      items: [
        for (final item in template['items'] as List)
          Item(
            item['name'] as String,
            item['price'] as int,
            item['quantity'] as int,
            book(item['book']),
            category(item['category']),
            fixedDiscount: item['discount'] as int?,
          ),
      ],
      payments: [
        for (final payment in template['payments'] as List)
          TemplatePayment(
            payment['account'] as String,
            settled: payment['settled'] as int?,
            actual: payment['actual'] as int?,
          ),
      ],
    ),
  );
  rule.validateSyntax();
  return rule;
}
