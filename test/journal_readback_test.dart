import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late MoneyRepository repository;
  late String path, bank;

  Future<MoneyRepository> open() =>
      MoneyRepository.open(factory: databaseFactoryFfi, path: path);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm-readback-');
    path = '${directory.path}/journal.db';
    repository = await open();
    bank = await repository.addAccount(const Account('回读测试卡', 'ebk:8', 100000));
  });
  tearDown(() async {
    await repository.close();
    await directory.delete(recursive: true);
  });

  for (final (name, table, statement) in [
    (
      'total',
      'transactions',
      'UPDATE transactions SET total=total+1 WHERE id=NEW.id;',
    ),
    (
      'allocation',
      'line_item',
      'UPDATE line_item SET actual=actual+1 WHERE id=NEW.id;',
    ),
    (
      'settlement',
      'account_movement',
      'UPDATE account_movement SET amount=amount-1 WHERE id=NEW.id;',
    ),
  ]) {
    test(
      'stored $name mismatch rolls back entry, attachment and publication',
      () async {
        final photo = await File('${directory.path}/receipt.jpg')
            .writeAsBytes([1, 2, 3]);
        final draft = purchase(bank, paid: 10800);
        final entry = Entry(
          id: draft.id,
          type: draft.type,
          time: draft.time,
          code: draft.code,
          total: draft.total,
          title: draft.title,
          items: draft.items,
          movements: draft.movements,
          photos: [photo.path],
        );
        final db = await databaseFactoryFfi.openDatabase(path);
        await db.execute('''CREATE TRIGGER corrupt_stored AFTER INSERT ON $table
        BEGIN $statement END''');
        var publications = 0;
        void changed() => publications++;
        repository.addListener(changed);
        addTearDown(() => repository.removeListener(changed));
        await expectLater(repository.save(entry), throwsFormatException);
        expect(repository.data.entries, isEmpty);
        expect(repository.data.positions()[bank]!.balance, 100000);
        expect(publications, 0);
        for (final table in [
          'transactions',
          'line_item',
          'account_movement',
          'attachments',
        ]) {
          expect(await db.query(table), isEmpty);
        }
        expect(
          await db.query('pending_changes', where: "entity='transaction'"),
          isEmpty,
        );
        expect(Directory('$path.photos').listSync(), isEmpty);
        await db.execute('DROP TRIGGER corrupt_stored');
        await repository.save(entry);
        expect(repository.data.entries, hasLength(1));
        expect(repository.data.positions()[bank]!.balance, 89200);
        expect(publications, 1);
        repository.removeListener(changed);
        await repository.close();
        repository = await open();
        expect(repository.data.entries.single.total, 10800);
        expect(
          await File(repository.data.entries.single.photos.single)
              .readAsBytes(),
          [1, 2, 3],
        );
      },
    );
  }

  test(
    'cold start rejects a stored allocation mismatch without changing the data',
    () async {
      await repository.save(purchase(bank, paid: 10800));
      await repository.close();
      final db = await databaseFactoryFfi.openDatabase(path);
      await db.rawUpdate('UPDATE line_item SET actual=actual+1 WHERE rowid=1');
      await db.close();
      await expectLater(open(), throwsFormatException);
      final repair = await databaseFactoryFfi.openDatabase(path);
      final amounts = (await repair.query('line_item', orderBy: 'rowid'));
      expect(amounts.first['actual'], 2251);
      await repair.rawUpdate(
        'UPDATE line_item SET actual=actual-1 WHERE rowid=1',
      );
      await repair.close();
      repository = await open();
      expect(repository.data.entries.single.total, 10800);
    },
  );

  test('cold start reports malformed stored records as a user-facing format failure', () async {
    await repository.save(purchase(bank));
    await repository.close();
    final db = await databaseFactoryFfi.openDatabase(path);
    await db.update('transactions', {'type': 'unknown'});
    await db.close();
    await expectLater(open(), throwsFormatException);
    final repair = await databaseFactoryFfi.openDatabase(path);
    await repair.update('transactions', {'type': 'expense'});
    await repair.close();
    repository = await open();
    expect(repository.data.entries, hasLength(1));
  });
}
