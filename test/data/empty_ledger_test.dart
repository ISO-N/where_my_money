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
              BusinessTable.importPresets => <String, Object?>{
                'name': '导入预设',
                'name_key': 'preset',
                'source_format': 'wmm_csv_v1',
                'config_version': 1,
                'config_json': '{}',
              },
              BusinessTable.importBatches => <String, Object?>{
                'source_format': 'wmm_csv_v1',
                'parser_version': 1,
                'normalization_version': 1,
                'source_file_sha256': 'a' * 64,
                'source_file_bytes': 1,
                'source_encoding': 'utf-8',
                'source_timezone': 'Asia/Shanghai',
                'configuration_json': '{}',
                'status': 'committed',
                'source_row_count': 1,
                'created_transaction_count': 1,
                'linked_existing_transaction_count': 0,
                'emitted_transaction_count': 1,
                'skipped_source_row_count': 0,
                'excluded_source_row_count': 0,
              },
              BusinessTable.transactionImportLinks => <String, Object?>{
                'batch_id': reference,
                'transaction_id': reference,
                'source_identity_hash': 'b' * 64,
                'effect_key': 'main',
                'content_fingerprint_hash': 'c' * 64,
                'created_transaction': 1,
              },
              BusinessTable.transactionAttachments => <String, Object?>{
                'transaction_id': reference,
                'original_name': 'receipt.png',
                'media_type': 'image/png',
                'byte_length': 1,
                'sha256': 'd' * 64,
                'width_px': 1,
                'height_px': 1,
              },
            };
            await writer.insert(table, id, fields, tx.prepareMutation([]));
            expect(await tx.isEmpty(), isFalse);
            final old = (await writer.metadata(table, id))!;
            if (table == BusinessTable.importBatches) {
              await writer.update(table, id, Revision(1), {
                'status': 'reverted',
              }, tx.prepareMutation([old]));
            } else {
              await writer.update(
                table,
                id,
                Revision(1),
                {},
                tx.prepareMutation([old]),
                deleted: true,
              );
            }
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
