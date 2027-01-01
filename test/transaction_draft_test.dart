import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/local/schema.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/backup.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';
import 'package:where_my_money/domain/refund.dart';
import 'package:where_my_money/domain/transaction_draft.dart';
import 'package:where_my_money/ui/features/entries/entry_view_model.dart';
import 'package:where_my_money/ui/features/entries/refund_view_model.dart';

import 'fixtures/receipts.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late String path, bank;
  late MoneyRepository repo;
  Future<MoneyRepository> open() =>
      MoneyRepository.open(factory: databaseFactoryFfi, path: path);
  Future<void> restart() async {
    await repo.close();
    repo = await open();
  }

  EntryViewModel entry({Entry? original}) {
    final model = EntryViewModel(repo, original: original);
    addTearDown(model.dispose);
    return model;
  }

  EntryViewModel resume([DraftRecord? record]) {
    final model = EntryViewModel.resume(
      repo,
      record ?? repo.drafts.value.records.single,
    );
    addTearDown(model.dispose);
    return model;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wmm-checkpoint-');
    path = '${dir.path}/journal.db';
    repo = await open();
    bank = await repo.addAccount(const Account('测试卡', 'ebk:8', 100000));
  });
  tearDown(() async {
    await repo.close();
    await dir.delete(recursive: true);
  });

  test(
    'v8 upgrades to an empty local draft library without moving accounts',
    () async {
      await repo.close();
      path = '${dir.path}/v8.db';
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 8, onCreate: createSchema),
      );
      await db.insert('accounts', {
        'id': 'old',
        'name': '旧卡',
        'type': 'ebk:8',
        'group_name': '',
        'currency': 'CNY',
        'opening': 12345,
        'color': 0,
        'include_in_assets': 0,
      });
      await db.close();
      repo = await open();
      expect(repo.data.positions()['old']!.balance, 12345);
      expect(repo.data.accounts['old']!.includeInAssets, isFalse);
      expect(repo.drafts.value.mode, DraftMode.automatic);
      expect(repo.drafts.value.records, isEmpty);
      await (entry()..setAmount('2.')).keepDraft();
      await restart();
      expect(resume().amount, '2.');
    },
  );

  test(
    'blank, reverted and template-only inputs leave no stored drafts',
    () async {
      final model = entry();
      await model.flushDraft();
      expect(repo.drafts.value.records, isEmpty);
      model.setAmount('1');
      await model.flushDraft();
      model.setAmount('');
      await model.flushDraft();
      final template = EntryViewModel(repo, editingTemplate: true)
        ..setAmount('12');
      addTearDown(template.dispose);
      await template.flushDraft();
      expect(repo.drafts.value.records, isEmpty);
      await repo.setDraftMode(DraftMode.ask);
      model.setAmount('20');
      await model.flushDraft();
      expect(repo.drafts.value.records, isEmpty);
      await model.keepDraft();
      await repo.setDraftMode(DraftMode.off);
      await restart();
      expect(repo.drafts.value.mode, DraftMode.off);
      final disabled = entry()..setAmount('2');
      expect(disabled.canKeepDraft, isFalse);
      await expectLater(disabled.keepDraft(), throwsFormatException);
      final restored = resume();
      expect(restored.canKeepDraft, isTrue);
      await restored.discardDraft();
      expect(repo.drafts.value.records, isEmpty);
    },
  );

  test('multiple drafts preserve unfinished math and raw input across restart without posting', () async {
    final db = await databaseFactoryFfi.openDatabase(path);
    final pending = await db.query('pending_changes');
    final quick = entry()
      ..appendAmount('3')
      ..appendAmount('÷')
      ..appendAmount('0');
    await quick.flushDraft();
    final full = entry()
      ..setExpanded(true)
      ..setAmount('1.234')
      ..title = ' 标题 '
      ..note = ' 备注 ';
    await full.keepDraft();
    expect(await db.query('pending_changes'), pending);
    await restart();
    expect(repo.data.entries, isEmpty);
    expect(repo.data.positions()[bank]!.balance, 100000);
    final rows = repo.drafts.value.records;
    expect(rows, hasLength(2));
    final last = resume(rows.first);
    expect((last.dirty, last.expanded, last.canSave), (true, true, false));
    expect((last.amount, last.title, last.note), ('1.234', ' 标题 ', ' 备注 '));
    final first = resume(rows.last);
    expect((first.expression, first.calculationError), ('3÷0', '除数不能为 0'));
    first.backspace();
    first.appendAmount('2');
    first.finishCalculation();
    await first.save();
    expect(repo.data.entries.single.total, 150);
    expect(repo.drafts.value.records.single.id, rows.first.id);
    await last.discardDraft();
    await restart();
    expect(repo.drafts.value.records, isEmpty);
  });

  test('item discount review, split strings, original offset and exact FX survive a cold start', () async {
    final usd = await repo.addAccount(
      const Account('外币', 'ebk:8', 4000, code: 'USD'),
    );
    final when = DateTime.utc(2025, 12, 31, 21, 30, 4, 3);
    final rate = Quote.ratio(
      'USD',
      'CNY',
      '2026-01-01',
      RateRatio(BigInt.from(22), BigInt.from(3)),
      fetched: 67890,
    );
    final model = entry()
      ..changeCurrency('USD')
      ..changeTime(when, offset: 480)
      ..setRate(rate)
      ..setAmount('10.00')
      ..setItem(
        const Item(
          '牛奶',
          400,
          1500,
          Ledger.daily,
          Category.dairy,
          fixedDiscount: 0,
        ),
      )
      ..setItem(const Item('旅行包', 600, 1000, Ledger.trip, Category.travel))
      ..selectPayment(1, usd)
      ..updatePayment(0, settled: '6.00', actual: '44.')
      ..updatePayment(1, settled: 'bad');
    await model.keepDraft();
    await restart();
    final result = resume();
    expect(result.totals!.needsReview, isTrue);
    expect(result.items.last.ledger, Ledger.trip);
    expect(
      (result.items.first.quantity, result.items.first.fixedDiscount),
      (1500, 0),
    );
    expect(
      (result.payments.first.actual, result.payments.last.settled),
      ('44.', 'bad'),
    );
    expect(
      (result.rate!.numerator, result.rate!.denominator, result.rate!.fetched),
      ('22', '3', 67890),
    );
    expect(result.local, when.add(const Duration(hours: 8)));
    expect(result.canSave, isFalse);
    result.confirmDiscount();
    result.updatePayment(0, actual: '44');
    result.updatePayment(1, settled: '4');
    await result.save();
    final posted = repo.data.entries.single;
    expect((posted.time.toUtc(), posted.offset), (when, 480));
    expect(posted.fx['CNY']!.convert(300), 2200);
    expect(posted.totals.lines.map((line) => line.amount), [600, 400]);
    expect(repo.data.positions()[bank]!.balance, 95600);
    expect(repo.data.positions()[usd]!.balance, 3600);
  });

  test(
    'restored references retain unavailable selections and require correction',
    () async {
      final other = await repo.addAccount(const Account('备用卡', 'ebk:8', 0));
      final category = repo.data.categories.category(Category.dairy.id)!;
      final model = entry()
        ..setAmount('5')
        ..setCategory(category);
      await model.keepDraft();
      await repo.setAccountHidden(bank, true);
      await repo.setCategoryHidden(category, true);
      await restart();
      final disabled = resume();
      expect(disabled.payments.single.account, bank);
      expect(disabled.accountError, contains('停用'));
      expect(disabled.categoryNotice, isNotNull);
      await expectLater(disabled.save(), throwsFormatException);
      await repo.deleteAccount(bank, repo.data.accounts[bank]!);
      final deleted = resume();
      expect(deleted.accountError, contains('删除'));
      deleted.selectPayment(0, other);
      deleted.setCategory(deleted.options.first);
      await deleted.save();
      expect(repo.data.entries.single.movements.single.accountId, other);
    },
  );

  test(
    'edits preserve line IDs and cannot overwrite a newer or deleted original',
    () async {
      await repo.save(purchase(bank));
      final original = repo.data.entries.single;
      final a = entry(original: original)..note = '第一份';
      final b = entry(original: original)..note = '第二份';
      await a.keepDraft();
      await b.keepDraft();
      await restart();
      final rows = repo.drafts.value.records;
      final stale = resume(rows.first);
      await resume(rows.last).save();
      expect(repo.data.entries.single.items.first.id, original.items.first.id);
      expect(repo.data.entries.single.note, '第一份');
      await expectLater(stale.save(), throwsFormatException);
      expect(() => resume(), throwsFormatException);
      await repo.delete(repo.data.entries.single);
      expect(() => resume(), throwsFormatException);
      expect(repo.drafts.value.records, hasLength(1));
    },
  );

  test(
    'a stale editor cannot discard, overwrite or post a second copy',
    () async {
      final model = entry()..setAmount('3');
      await model.keepDraft();
      final stale = resume();
      final current = resume()..setAmount('4');
      await current.keepDraft();
      stale.setAmount('5');
      await expectLater(stale.keepDraft(), throwsFormatException);
      await expectLater(stale.discardDraft(), throwsFormatException);
      await current.save();
      await expectLater(stale.save(), throwsFormatException);
      expect(repo.data.entries.single.total, 400);
      expect(repo.drafts.value.records, isEmpty);
    },
  );

  test('simultaneous autosave and posting consume the last photo once, including rollback', () async {
    final photo = await File('${dir.path}/outside.jpg').writeAsBytes([1, 2, 3]);
    final model = entry()
      ..setAmount('5')
      ..setPhotos([photo.path]);
    await model.flushDraft();
    final managed = model.savedDraft!.photos.single;
    final db = await databaseFactoryFfi.openDatabase(path);
    expect(
      (await db.query('draft_photo')).single['file'],
      File(managed).uri.pathSegments.last,
    );
    expect(
      (await db.query('entry_draft')).single['payload'],
      isNot(contains(dir.path)),
    );
    await photo.delete();
    model.setNote('更新');
    await model.flushDraft();
    expect(model.savedDraft!.photos.single, managed);
    await db.execute(
      "CREATE TRIGGER reject_post BEFORE INSERT ON transactions BEGIN SELECT RAISE(ABORT, 'fixture'); END",
    );
    await expectLater(model.save(), throwsA(isA<DatabaseException>()));
    expect(repo.data.entries, isEmpty);
    expect(repo.drafts.value.records.single.photos.single, managed);
    expect(await File(managed).exists(), isTrue);
    await db.execute('DROP TRIGGER reject_post');
    await restart();
    final restored = resume()..title = '最后的修改';
    final saving = restored.flushDraft();
    await restored.save();
    await saving;
    await restart();
    expect(repo.drafts.value.records, isEmpty);
    expect(repo.data.entries.single.title, '最后的修改');
    expect(await File(managed).exists(), isFalse);
    expect(await File(repo.data.entries.single.photos.single).readAsBytes(), [
      1,
      2,
      3,
    ]);
  });

  test('failed checkpoint preserves previous files and discard protects original receipt', () async {
    final image = await File('${dir.path}/input.jpg').writeAsBytes([7]);
    final model = entry()
      ..setAmount('1')
      ..setPhotos([image.path]);
    await model.save();
    final original = repo.data.entries.single;
    final edit = entry(original: original)..note = '已修改';
    await edit.keepDraft();
    final copy = edit.savedDraft!.photos.single;
    edit.setPhotos([image.path, '${dir.path}/missing']);
    await edit.flushDraft();
    expect(edit.draftError, isNotNull);
    expect(await File(copy).exists(), isTrue);
    expect(await File(copy).parent.list().length, 1);
    edit.setPhotos([]);
    await edit.flushDraft();
    expect(edit.draftError, isNull);
    expect(await File(copy).exists(), isFalse);
    await edit.discardDraft();
    expect(await File(original.photos.single).exists(), isTrue);
  });

  test('refund inputs survive, source revisions are checked, and successful posting consumes the draft', () async {
    await repo.save(purchase(bank));
    final original = repo.data.entries.single;
    final id = original.items.first.id!;
    final source = RefundViewModel(repo, original.id)
      ..select(id, true)
      ..setQuantity(id, '0.')
      ..setAmount(id, 'x');
    addTearDown(source.dispose);
    await source.keepDraft();
    await restart();
    final refund = RefundViewModel.resume(
      repo,
      repo.drafts.value.records.single,
    );
    addTearDown(refund.dispose);
    expect((refund.line(id)!.quantity, refund.line(id)!.amount), ('0.', 'x'));
    refund.setQuantity(id, '1');
    expect(refund.line(id)!.amount, 'x');
    refund.setAmount(id, '10');
    await refund.save();
    expect(repo.drafts.value.records, isEmpty);
    expect(
      repo.data.refundsFor(repo.data.entryById(original.id)!).amount,
      1000,
    );
    final next = RefundViewModel(repo, original.id)..select(id, true);
    addTearDown(next.dispose);
    await next.keepDraft();
    await (entry(
      original: repo.data.entryById(original.id),
    )..note = '更新').save();
    expect(
      () => RefundViewModel.resume(repo, repo.drafts.value.records.single),
      throwsFormatException,
    );
  });

  test(
    'a resumed recurring confirmation stays bound to its unique occurrence',
    () async {
      final start = DateTime.utc(2025, 1, 1);
      await repo.saveRecurringRule(
        RecurringRule(
          id: 'rule',
          name: '日租',
          mode: RecurringMode.confirmation,
          startDate: start,
          atMinutes: 540,
          utcOffsetMinutes: 480,
          frequency: const RecurringDaily(),
          template: EntryTemplate(
            id: 'daily',
            name: '日租',
            type: CategoryType.expense,
            code: 'CNY',
            book: Ledger.daily,
            category: Category.dairy,
            payments: [TemplatePayment(bank)],
          ),
        ),
      );
      await repo.processRecurring(now: start.add(const Duration(hours: 2)));
      final task = repo.data.recurringTasks.single;
      for (final amount in ['12', '13']) {
        final model = EntryViewModel(
          repo,
          template: task.rule.template,
          recurringTask: task,
        )..setAmount(amount);
        addTearDown(model.dispose);
        await model.keepDraft();
      }
      await restart();
      await resume(repo.drafts.value.records.first).save();
      expect(repo.data.entries.single.id, task.key);
      expect(() => resume(), throwsFormatException);
      expect(repo.data.recurringTasks.single.needsAction, isFalse);
    },
  );

  test('local drafts and photos follow their owner across rollback and profile replacement', () async {
    final backup = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(backup.dispose);
    final other = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/other.db',
    );
    addTearDown(other.close);
    final foreign = await other.openBackup((await other.createBackup()).path);
    addTearDown(foreign.dispose);
    final image = await File('${dir.path}/input.jpg').writeAsBytes([5]);
    final plan = await repo.previewRestore(foreign);
    addTearDown(plan.dispose);
    final model = entry()
      ..setAmount('3')
      ..setPhotos([image.path]);
    await model.keepDraft();
    final previous = model.savedDraft!;
    await expectLater(
      repo.restoreBackup(
        plan,
        checkpoint: (phase) {
          if (phase == 'installed') throw const FileSystemException('fixture');
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(repo.drafts.value.records.single.id, previous.id);
    expect(await File(previous.photos.single).readAsBytes(), [5]);
    await repo.restoreBackup(plan);
    await restart();
    expect(repo.drafts.value.records, isEmpty);
    await expectLater(repo.discardDraft(previous), throwsFormatException);
    final restore = await repo.previewRestore(backup);
    addTearDown(restore.dispose);
    await repo.restoreBackup(restore);
    await restart();
    expect(repo.drafts.value.records.single.id, previous.id);
    expect(await File(resume().photos.single).readAsBytes(), [5]);
  });

  test('backup excludes local drafts, replace and merge preserve the local library and files', () async {
    final archive = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(archive.dispose);
    final photo = await File('${dir.path}/local.jpg').writeAsBytes([4]);
    final draft = entry()
      ..setPhotos([photo.path])
      ..setAmount('3.');
    await draft.keepDraft();
    await repo.setDraftMode(DraftMode.ask);
    final after = await repo.openBackup((await repo.createBackup()).path);
    addTearDown(after.dispose);
    expect(after.snapshot.fingerprint, archive.snapshot.fingerprint);
    expect(after.snapshot.photos, isEmpty);
    for (final mode in RestoreMode.values) {
      final plan = await repo.previewRestore(archive, mode: mode);
      addTearDown(plan.dispose);
      await repo.restoreBackup(plan);
      await restart();
      expect(repo.drafts.value.mode, DraftMode.ask);
      final result = resume();
      expect(result.amount, '3.');
      expect(await File(result.photos.single).readAsBytes(), [4]);
    }
  });
}
