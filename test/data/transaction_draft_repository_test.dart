import 'dart:convert';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/services/debouncer.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/domain/models/media_file.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;
  final batches = <MediaPublishBatch>[];

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
    addTearDown(() {
      for (final batch in batches) {
        batch.release();
      }
      batches.clear();
    });
  }

  Future<PublishedMediaFile> publishReceipt({int padding = 16}) async {
    final prepared = await ledger.store.mediaFiles.stage(
      pickedMedia(ledger.platform, 'r-$padding.png', pngBytes(padding: padding)),
      kind: MediaKind.receipt,
    );
    final batch = await ledger.store.media.publish(<PreparedMediaFile>[
      prepared,
    ]);
    batches.add(batch);
    return batch.files.single;
  }

  DraftFormPayload sampleForm({String amountText = '12.50'}) {
    return DraftFormPayload(
      kind: TransactionKind.expense,
      amountText: amountText,
      destinationAmountText: '',
      targetText: '',
      sourceAccountId: 1,
      destinationAccountId: null,
      categoryId: 2,
      tagIds: const <int>{3, 4},
      note: '午饭',
      dateText: '2026-06-10',
      timeText: '14:05',
      timezoneId: 'Asia/Shanghai',
    );
  }

  Future<int> count(String table) async {
    final row = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM $table')
        .getSingle();
    return row.read<int>('c');
  }

  test('a single draft round trips every field and its images', () async {
    await openLedger();
    final first = await publishReceipt(padding: 16);
    final second = await publishReceipt(padding: 32);

    final stored = await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(sampleForm()),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.published(second),
            AttachmentSelection.published(first),
          ],
        ),
      ],
    );
    expect(stored.slot, DraftSlot.newTransaction);
    expect(stored.payloadVersion, kDraftPayloadVersion);
    expect(stored.updatedAtMs, greaterThanOrEqualTo(0));

    final found = await ledger.store.drafts.find(DraftSlot.newTransaction);
    expect(found, isNotNull);
    final form = found!.payload.form!;
    expect(form.kind, TransactionKind.expense);
    expect(form.amountText, '12.50');
    expect(form.sourceAccountId, 1);
    expect(form.categoryId, 2);
    expect(form.tagIds, <int>{3, 4});
    expect(form.note, '午饭');
    expect(form.dateText, '2026-06-10');
    expect(form.timeText, '14:05');
    expect(form.timezoneId, 'Asia/Shanghai');

    final images = found.imagesFor('');
    expect(images.map((a) => a.relativePath), <String>[
      second.relativePath,
      first.relativePath,
    ]);
    expect(images.map((a) => a.mimeType), everyElement('image/png'));
    // The new files are registered so cleanup sees the draft reference.
    expect(await count('media_files'), 2);
    final report = await ledger.store.media.cleanup();
    expect(report.mediaRowsRemoved, 0);
  });

  test('saving a slot again replaces the previous snapshot', () async {
    await openLedger();
    final first = await publishReceipt(padding: 16);
    final second = await publishReceipt(padding: 32);
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(sampleForm(amountText: '10')),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.published(first),
          ],
        ),
      ],
    );
    final firstSnapshot = await ledger.store.drafts.find(
      DraftSlot.newTransaction,
    );

    final secondSnapshot = await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(sampleForm(amountText: '20')),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.published(second),
          ],
        ),
      ],
    );
    expect(secondSnapshot.id, firstSnapshot!.id);
    expect(secondSnapshot.payload.form!.amountText, '20');
    expect(await count('transaction_drafts'), 1);
    expect(await count('draft_attachments'), 1);
    expect(
      (await ledger.store.drafts.find(DraftSlot.newTransaction))!
          .imagesFor('')
          .single
          .relativePath,
      second.relativePath,
    );

    // The replaced image is no longer referenced by the draft.
    for (final batch in batches) {
      batch.release();
    }
    batches.clear();
    final report = await ledger.store.media.cleanup();
    expect(report.mediaRowsRemoved, 1);
    expect(await ledger.store.mediaFiles.exists(first.relativePath), isFalse);
    expect(await ledger.store.mediaFiles.exists(second.relativePath), isTrue);
  });

  test('a batch draft keeps item identities, order and per item images',
      () async {
    await openLedger();
    final first = await publishReceipt(padding: 16);
    final second = await publishReceipt(padding: 32);

    final payload = TransactionDraftPayload.batch(<DraftBatchItemPayload>[
      DraftBatchItemPayload(
        itemKey: 'item-a',
        joinSequence: 1,
        form: sampleForm(amountText: '11'),
      ),
      DraftBatchItemPayload(
        itemKey: 'item-b',
        joinSequence: 2,
        form: sampleForm(amountText: '22'),
      ),
    ]);
    await ledger.store.drafts.save(
      DraftSlot.batch,
      payload,
      images: <DraftImages>[
        DraftImages(
          itemKey: 'item-a',
          selections: <AttachmentSelection>[
            AttachmentSelection.published(first),
          ],
        ),
        DraftImages(
          itemKey: 'item-b',
          selections: <AttachmentSelection>[
            AttachmentSelection.published(second),
          ],
        ),
      ],
    );

    final found = await ledger.store.drafts.find(DraftSlot.batch);
    expect(found, isNotNull);
    expect(found!.payload.items.map((item) => item.itemKey), <String>[
      'item-a',
      'item-b',
    ]);
    expect(found.payload.items.map((item) => item.joinSequence), <int>[1, 2]);
    expect(found.payload.items.first.form.amountText, '11');
    expect(found.imagesFor('item-a').single.relativePath, first.relativePath);
    expect(found.imagesFor('item-b').single.relativePath, second.relativePath);
    expect(await count('draft_attachments'), 2);
  });

  test('each slot stores its own snapshot', () async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(sampleForm(amountText: '1')),
    );
    await ledger.store.drafts.save(
      DraftSlot.edit(7),
      TransactionDraftPayload.single(sampleForm(amountText: '2')),
    );
    await ledger.store.drafts.save(
      DraftSlot.edit(8),
      TransactionDraftPayload.single(sampleForm(amountText: '3')),
    );

    final newDraft = await ledger.store.drafts.find(DraftSlot.newTransaction);
    final editSeven = await ledger.store.drafts.find(DraftSlot.edit(7));
    final editEight = await ledger.store.drafts.find(DraftSlot.edit(8));
    expect(newDraft!.payload.form!.amountText, '1');
    expect(editSeven!.payload.form!.amountText, '2');
    expect(editEight!.payload.form!.amountText, '3');
    expect(editSeven.slot.transactionId, 7);
    expect(DraftSlot.parse('edit:7'), DraftSlot.edit(7));
    expect(DraftSlot.parse('unknown'), isNull);
  });

  test('deleting a slot removes its rows and releases its images', () async {
    await openLedger();
    final image = await publishReceipt();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(sampleForm()),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.published(image),
          ],
        ),
      ],
    );

    await ledger.store.drafts.delete(DraftSlot.newTransaction);
    expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
    expect(await count('transaction_drafts'), 0);
    expect(await count('draft_attachments'), 0);

    for (final batch in batches) {
      batch.release();
    }
    batches.clear();
    final report = await ledger.store.media.cleanup();
    expect(report.mediaRowsRemoved, 1);
    expect(await ledger.store.mediaFiles.exists(image.relativePath), isFalse);

    // Deleting an empty slot is not an error.
    await ledger.store.drafts.delete(DraftSlot.newTransaction);
  });

  test('an unknown payload version is ignored instead of reinterpreted',
      () async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(sampleForm()),
    );
    final row = await ledger.database
        .customSelect('SELECT id FROM transaction_drafts')
        .getSingle();
    await (ledger.database.update(ledger.database.transactionDrafts)
          ..where(
            (table) => table.id.equals(row.read<int>('id')),
          ))
        .write(
          const TransactionDraftsCompanion(
            payloadVersion: Value<int>(kDraftPayloadVersion + 1),
          ),
        );

    expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
  });

  test('a corrupt payload is ignored', () async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(sampleForm()),
    );
    final row = await ledger.database
        .customSelect('SELECT id FROM transaction_drafts')
        .getSingle();
    await (ledger.database.update(ledger.database.transactionDrafts)
          ..where(
            (table) => table.id.equals(row.read<int>('id')),
          ))
        .write(
          const TransactionDraftsCompanion(payloadJson: Value<String>('{oops')),
        );

    expect(await ledger.store.drafts.find(DraftSlot.newTransaction), isNull);
  });

  test('more than ten images on one item is rejected without writing',
      () async {
    await openLedger();
    final selections = <AttachmentSelection>[];
    for (var index = 0; index < kMaxTransactionAttachments + 1; index++) {
      selections.add(
        AttachmentSelection.published(
          await publishReceipt(padding: 10 + index),
        ),
      );
    }

    await expectLater(
      ledger.store.drafts.save(
        DraftSlot.newTransaction,
        TransactionDraftPayload.single(sampleForm()),
        images: <DraftImages>[DraftImages(selections: selections)],
      ),
      throwsA(isA<LedgerFailure>()),
    );
    expect(await count('transaction_drafts'), 0);
    expect(await count('draft_attachments'), 0);
    expect(await count('media_files'), 0);
  });

  test('a stored payload always serializes to valid JSON', () async {
    await openLedger();
    await ledger.store.drafts.save(
      DraftSlot.batch,
      TransactionDraftPayload.batch(<DraftBatchItemPayload>[
        DraftBatchItemPayload(
          itemKey: 'k',
          joinSequence: 3,
          form: sampleForm(),
        ),
      ]),
    );
    final row = await ledger.database
        .customSelect(
          'SELECT payload_json FROM transaction_drafts WHERE slot_key = ?',
          variables: <Variable<Object>>[Variable<String>('batch')],
        )
        .getSingle();
    final decoded = jsonDecode(row.read<String>('payload_json'));
    expect(decoded, isA<Map<String, Object?>>());
    final items = (decoded as Map<String, Object?>)['items'] as List<Object?>;
    expect((items.single as Map<String, Object?>)['itemKey'], 'k');
  });

  group('debouncer', () {
    test('coalesces rapid requests into the latest action', () async {
      var runs = 0;
      var last = '';
      final debouncer = Debouncer(window: const Duration(milliseconds: 20));
      for (var index = 0; index < 5; index++) {
        final value = 'v$index';
        debouncer.schedule(() async {
          runs++;
          last = value;
        });
      }
      expect(debouncer.isPending, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(runs, 1);
      expect(last, 'v4');
      expect(debouncer.isPending, isFalse);
    });

    test('flush runs the waiting action immediately', () async {
      var runs = 0;
      final debouncer = Debouncer(window: const Duration(seconds: 5));
      debouncer.schedule(() async {
        runs++;
      });
      await debouncer.flush();
      expect(runs, 1);
      // Nothing else is pending, so a second flush is a no-op.
      await debouncer.flush();
      expect(runs, 1);
    });

    test('cancel drops the waiting action', () async {
      var runs = 0;
      final debouncer = Debouncer(window: const Duration(milliseconds: 20));
      debouncer.schedule(() async {
        runs++;
      });
      debouncer.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(runs, 0);
      expect(debouncer.isPending, isFalse);
    });

    test('a failed run does not block the next snapshot', () async {
      var runs = 0;
      final debouncer = Debouncer(window: const Duration(milliseconds: 10));
      debouncer.schedule(() async {
        runs++;
        throw StateError('write failed');
      });
      await expectLater(debouncer.flush(), throwsA(isA<StateError>()));
      debouncer.schedule(() async {
        runs++;
      });
      await debouncer.flush();
      expect(runs, 2);
    });
  });
}
