import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/services/category_name.dart';
import 'package:where_my_money/domain/services/ledger_name.dart';
import 'package:where_my_money/domain/services/tag_name.dart';

void main() {
  test('ledger names trim surrounding whitespace and normalize to NFC', () {
    expect(normalizeLedgerName('  出差 '), '出差');
    // U+0065 U+0301 (decomposed) and U+00E9 (composed) share one key.
    expect(normalizeLedgerName('Cafe\u0301'), normalizeLedgerName('Caf\u00e9'));
    expect(normalizeLedgerName('  '), '');
  });

  test('tag names keep their original casing', () {
    expect(normalizeTagName('Work'), 'Work');
    expect(normalizeTagName('work'), 'work');
    expect(normalizeTagName('Work'), isNot(normalizeTagName('work')));
  });

  test('category names keep the existing rule while sharing the helper', () {
    expect(normalizeCategoryName('  餐饮 '), '餐饮');
    expect(normalizeCategoryName('Cafe\u0301'), 'Caf\u00e9');
    expect(normalizeCategoryName('   '), '');
  });
}
