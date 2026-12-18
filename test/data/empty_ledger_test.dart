import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/local/mutation_writer.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/ledger_harness.dart';

final class _RollbackFixture implements Exception {}

void main() {
  late LedgerHarness h;
  setUp(() => h = LedgerHarness());
  tearDown(() => h.close());

  // Isolate every table, including tables whose parents would otherwise make
  // isEmpty return early. Foreign keys stay ON: defer checks only in this
  // transaction and always roll it back without committing orphan fixtures.
  for (final table in BusinessTable.values) {
    test(
      '${table.sqlName} alone, live or tombstoned, makes the ledger nonempty',
      () async {
        expect(await h.bootstrap.isEmpty(), isTrue);
        await expectLater(
          h.uow.run((tx) async {
            await h.db.customStatement('PRAGMA defer_foreign_keys = ON');
            final writer = (tx as DriftLedgerTx).writer;
            final id = h.ids.generate().value;
            final reference = h.ids.generate().value;
            final fields = switch (table) {
              BusinessTable.accounts => <String, Object?>{
                'name': '账户',
                'name_key': 'account',
                'account_type': 'cash',
                'nature': 'asset',
                'currency_code': 'CNY',
              },
              BusinessTable.categories => <String, Object?>{
                'name': '分类',
                'name_key': 'category',
                'kind': 'expense',
                'level': 1,
              },
              BusinessTable.rates => <String, Object?>{
                'base_currency': 'CNY',
                'quote_currency': 'USD',
                'numerator': 14,
                'denominator': 100,
                'quoted_at': 0,
                'source': 'manual',
              },
              BusinessTable.settings => <String, Object?>{
                'setting_key': 'locale',
                'value_json': '"zh-CN"',
              },
              BusinessTable.tags => <String, Object?>{
                'name': '标签',
                'name_key': 'tag',
              },
              BusinessTable.templates => <String, Object?>{
                'name': '模板',
                'template_kind': 'normal',
                'transaction_kind': 'expense',
                'account_id': reference,
                'currency_code': 'CNY',
                'amount_minor': 100,
                'category_id': reference,
              },
              BusinessTable.occurrences => <String, Object?>{
                'template_id': reference,
                'scheduled_local_date': '2026-12-16',
                'scheduled_at': 0,
                'timezone_name': 'Asia/Shanghai',
                'rule_version': 1,
              },
              BusinessTable.transactions => <String, Object?>{
                'kind': 'opening',
                'account_id': reference,
                'currency_code': 'CNY',
                'amount_minor': 0,
                'occurred_at': 0,
                'utc_offset_minutes': 0,
                'creation_hash': 'a' * 64,
              },
              BusinessTable.transactionTags => <String, Object?>{
                'transaction_id': reference,
                'tag_id': reference,
              },
              BusinessTable.templateTags => <String, Object?>{
                'template_id': reference,
                'tag_id': reference,
              },
            };
            await writer.insert(table, id, fields, tx.prepareMutation([]));
            expect(await tx.isEmpty(), isFalse);
            final old = (await writer.metadata(table, id))!;
            await writer.update(
              table,
              id,
              Revision(1),
              {},
              tx.prepareMutation([old]),
              deleted: true,
            );
            expect(await tx.isEmpty(), isFalse);
            expect(await h.count(table.sqlName), 1);
            throw _RollbackFixture();
          }),
          throwsA(isA<_RollbackFixture>()),
        );
        expect(await h.bootstrap.isEmpty(), isTrue);
        expect(
          await h.db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
      },
    );
  }

  test('a projection alone makes the ledger nonempty', () async {
    await expectLater(
      h.uow.run((tx) async {
        await h.db.customStatement('PRAGMA defer_foreign_keys = ON');
        await tx.writeProjection(
          h.ids.generate().value,
          0,
          tx.prepareMutation([]),
        );
        expect(await tx.isEmpty(), isFalse);
        expect(await h.count('account_balance_projections'), 1);
        throw _RollbackFixture();
      }),
      throwsA(isA<_RollbackFixture>()),
    );
    expect(await h.bootstrap.isEmpty(), isTrue);
  });
}
