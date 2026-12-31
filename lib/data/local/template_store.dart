import 'package:sqflite/sqflite.dart';

import '../../domain/category_catalog.dart';
import '../../domain/entry_template.dart';
import '../../domain/presets.dart';
import '../../domain/receipt.dart';

Future<List<EntryTemplate>> readTemplates(
  Transaction db,
  Map<String, Ledger> books,
  Map<String, Category> categories, [
  CategoryCatalog? catalog,
]) async {
  final rows = await db.query(
    'entry_template',
    orderBy: 'position DESC, rowid DESC',
  );
  if (rows.isEmpty) return const [];
  final items = <String, List<Item>>{};
  for (final row in await db.query(
    'template_item',
    orderBy: 'template,position',
  )) {
    (items[row['template'] as String] ??= []).add(
      Item(
        row['name'] as String,
        row['price'] as int? ?? 0,
        row['quantity'] as int? ?? 0,
        books[row['ledger']]!,
        categories[row['category']]!,
        fixedDiscount: row['fixed_discount'] as int?,
      ),
    );
  }
  final payments = <String, List<TemplatePayment>>{};
  for (final row in await db.query(
    'template_payment',
    orderBy: 'template,position',
  )) {
    (payments[row['template'] as String] ??= []).add(
      TemplatePayment(
        row['account'] as String,
        settled: row['settled'] as int?,
        actual: row['actual'] as int?,
      ),
    );
  }
  return [
    for (final row in rows)
      EntryTemplate(
        id: row['id'] as String,
        version: row['version'] as int,
        hidden: row['hidden'] == 1,
        position: row['position'] as int,
        name: row['name'] as String,
        type: CategoryType.values.byName(row['type'] as String),
        code: row['currency'] as String,
        total: row['total'] as int?,
        title: row['title'] as String,
        note: row['note'] as String,
        book: books[row['ledger']],
        category: categories[row['category']]!,
        items: items[row['id']] ?? const [],
        payments: payments[row['id']] ?? const [],
      ),
  ];
}

Future<void> updateTemplateRow(
  Transaction db,
  EntryTemplate template,
  Map<String, Object?> changes,
) async {
  final count = await db.update(
    'entry_template',
    {...changes, 'version': template.version + 1},
    where: 'id=? AND version=?',
    whereArgs: [template.id, template.version],
  );
  if (count != 1) throw const FormatException('模板已更改，请重新打开后再试');
}

Future<void> writeTemplate(Transaction db, EntryTemplate template) async {
  final row = {
    'name': template.name,
    'type': template.type.name,
    'currency': template.code,
    'total': template.total,
    'title': template.title,
    'note': template.note,
    'ledger': template.book?.id,
    'category': template.category.id,
  };
  final batch = db.batch();
  if (template.version == 0) {
    final next = await db.rawQuery(
      'SELECT COALESCE(MAX(position),-1)+1 AS position FROM entry_template',
    );
    batch.insert('entry_template', {
      'id': template.id,
      'version': 1,
      'position': next.single['position'],
      'hidden': template.hidden ? 1 : 0,
      ...row,
    });
  } else {
    await updateTemplateRow(db, template, row);
    for (final table in ['template_payment', 'template_item']) {
      batch.delete(table, where: 'template=?', whereArgs: [template.id]);
    }
  }
  for (final (position, item) in template.items.indexed) {
    batch.insert('template_item', {
      'template': template.id,
      'position': position,
      'ledger': item.ledger.id,
      'category': item.category.id,
      'name': item.name,
      'price': item.price == 0 ? null : item.price,
      'quantity': item.quantity == 0 ? null : item.quantity,
      'fixed_discount': item.fixedDiscount,
    });
  }
  for (final (position, payment) in template.payments.indexed) {
    batch.insert('template_payment', {
      'template': template.id,
      'position': position,
      'account': payment.account,
      'settled': payment.settled,
      'actual': payment.actual,
    });
  }
  await batch.commit(noResult: true);
}
