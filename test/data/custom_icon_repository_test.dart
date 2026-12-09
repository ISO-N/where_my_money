import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
  }

  test('a PNG icon is copied into the private tree and registered', () async {
    await openLedger();
    final icon = await ledger.store.icons.importIcon(
      name: '咖啡',
      file: pickedMedia(ledger.platform, 'coffee.png', pngBytes(padding: 24)),
    );

    expect(icon.id, greaterThan(0));
    expect(icon.name, '咖啡');
    expect(icon.mimeType, 'image/png');
    expect(icon.relativePath, startsWith('icon/'));
    expect(await ledger.store.mediaFiles.exists(icon.relativePath), isTrue);

    final icons = await ledger.store.icons.loadIcons();
    expect(icons, hasLength(1));
    expect((await ledger.store.icons.find(icon.id))!.name, '咖啡');
    expect(await ledger.store.icons.find(999), isNull);

    // A later cleanup keeps the referenced copy and registry row.
    final report = await ledger.store.media.cleanup();
    expect(report.mediaRowsRemoved, 0);
    expect(report.orphanFilesRemoved, 0);
    expect(await ledger.store.mediaFiles.exists(icon.relativePath), isTrue);
  });

  test('a self contained SVG icon is accepted and rendered as SVG', () async {
    await openLedger();
    final icon = await ledger.store.icons.importIcon(
      name: '星形',
      file: pickedMedia(ledger.platform, 'star.svg', svgBytes(validSvg)),
    );
    expect(icon.mimeType, 'image/svg+xml');
    expect(icon.relativePath, endsWith('.svg'));
    expect(await ledger.store.mediaFiles.exists(icon.relativePath), isTrue);
  });

  test('an SVG referencing an external resource is rejected', () async {
    await openLedger();
    final external = svgBytes(
      '<svg xmlns="http://www.w3.org/2000/svg">'
      '<image href="https://example.com/x.png"/></svg>',
    );
    await expectLater(
      ledger.store.icons.importIcon(
        name: '外链',
        file: pickedMedia(ledger.platform, 'external.svg', external),
      ),
      throwsA(isA<MediaFailure>()),
    );
    expect(await ledger.store.icons.loadIcons(), isEmpty);
    expect(mediaFilesIn(ledger.platform, 'icon'), isEmpty);
  });

  test('a file whose content is not PNG or SVG is rejected', () async {
    await openLedger();
    final jpeg = jpegBytes(padding: 24);
    await expectLater(
      ledger.store.icons.importIcon(
        name: '照片',
        file: pickedMedia(ledger.platform, 'photo.png', jpeg),
      ),
      throwsA(isA<MediaFailure>()),
    );
    expect(await ledger.store.icons.loadIcons(), isEmpty);
    expect(mediaFilesIn(ledger.platform, 'icon'), isEmpty);
  });

  test('a corrupt or unreadable file leaves the library untouched', () async {
    await openLedger();
    final good = await ledger.store.icons.importIcon(
      name: '保留',
      file: pickedMedia(ledger.platform, 'keep.png', pngBytes(padding: 16)),
    );

    final missing = File(
      p.join(ledger.platform.root.path, 'picked', 'missing.png'),
    );
    await expectLater(
      ledger.store.icons.importIcon(
        name: '丢失',
        file: PickedMediaFile(
          path: missing.path,
          name: 'missing.png',
          byteSize: 0,
        ),
      ),
      throwsA(isA<MediaFailure>()),
    );
    final icons = await ledger.store.icons.loadIcons();
    expect(icons, hasLength(1));
    expect(icons.single.id, good.id);
  });

  test('importing into a failing database leaves no copy behind', () async {
    await openLedger();
    // A duplicate icon name is fine; a failing registration is simulated by
    // dropping the media registry table's write target.
    await ledger.database.customStatement(
      'CREATE TRIGGER reject_icon_insert BEFORE INSERT ON custom_icons '
      "BEGIN SELECT RAISE(ABORT, 'rejected'); END",
    );
    await expectLater(
      ledger.store.icons.importIcon(
        name: '失败',
        file: pickedMedia(ledger.platform, 'fail.png', pngBytes(padding: 24)),
      ),
      throwsA(isA<Object>()),
    );
    expect(await ledger.store.icons.loadIcons(), isEmpty);
    // The published copy was removed right away and nothing is registered.
    expect(mediaFilesIn(ledger.platform, 'icon'), isEmpty);
    final rows = await ledger.database
        .customSelect('SELECT COUNT(*) AS c FROM media_files')
        .getSingle();
    expect(rows.read<int>('c'), 0);
  });

  test(
    'an icon used by a group, account or category cannot be deleted',
    () async {
      await openLedger();
      final icon = await ledger.store.icons.importIcon(
        name: '共用',
        file: pickedMedia(ledger.platform, 'shared.png', pngBytes(padding: 24)),
      );
      final groupId = await ledger.store.accounts.createGroup(
        AccountGroupDraft(
          name: '组',
          builtinIconKey: null,
          customIconId: icon.id,
        ),
      );
      final accountId = await ledger.store.accounts.createAccount(
        AccountDraft(
          name: '账户',
          type: AccountType.cash,
          currencyCode: 'CNY',
          groupId: groupId,
          builtinIconKey: null,
          customIconId: icon.id,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final categoryId = await ledger.store.categories.createCategory(
        CategoryDraft(
          kind: TransactionKind.expense,
          parentId: null,
          name: '分类',
          colorRgb: 0,
          builtinIconKey: null,
          customIconId: icon.id,
        ),
      );

      final usages = await ledger.store.icons.usages(icon.id);
      expect(usages, hasLength(3));
      expect(usages.join(), contains('组'));
      expect(usages.join(), contains('账户'));
      expect(usages.join(), contains('分类'));

      await expectLater(
        ledger.store.icons.deleteIcon(icon.id),
        throwsA(
          isA<LedgerFailure>().having(
            (LedgerFailure failure) => failure.message,
            'message',
            contains('无法删除'),
          ),
        ),
      );
      expect(await ledger.store.icons.find(icon.id), isNotNull);

      // Removing every reference makes it deletable.
      await ledger.store.categories.deleteCategory(categoryId);
      await ledger.store.accounts.deleteAccount(accountId);
      await ledger.store.accounts.deleteGroup(groupId);
      expect(await ledger.store.icons.usages(icon.id), isEmpty);
      await ledger.store.icons.deleteIcon(icon.id);
      expect(await ledger.store.icons.find(icon.id), isNull);
      // The purge of the private copy is best effort; cleanup finishes the job.
      await ledger.store.media.cleanup();
      expect(await ledger.store.mediaFiles.exists(icon.relativePath), isFalse);

      // Only this icon's file is gone: another icon and a receipt survive.
      final other = await ledger.store.icons.importIcon(
        name: '另一个',
        file: pickedMedia(ledger.platform, 'other.png', pngBytes(padding: 32)),
      );
      final receipt = await ledger.store.mediaFiles.stage(
        pickedMedia(ledger.platform, 'receipt.png', pngBytes(padding: 48)),
        kind: MediaKind.receipt,
      );
      final batch = await ledger.store.media.publish(<PreparedMediaFile>[
        receipt,
      ]);
      addTearDown(batch.release);
      await ledger.store.icons.deleteIcon(
        (await ledger.store.icons.importIcon(
          name: '临时',
          file: pickedMedia(ledger.platform, 'temp.png', pngBytes(padding: 56)),
        )).id,
      );
      expect(await ledger.store.mediaFiles.exists(other.relativePath), isTrue);
      expect(
        await ledger.store.mediaFiles.exists(batch.files.single.relativePath),
        isTrue,
      );
    },
  );

  test('deleting an icon keeps a media row another object still shares', () async {
    await openLedger();
    final icon = await ledger.store.icons.importIcon(
      name: '共享文件',
      file: pickedMedia(ledger.platform, 'shared-file.png', pngBytes()),
    );
    // Register the very same published file as a draft image too, so the media
    // row is shared and must not be deleted with the icon record.
    final mediaRow = await ledger.database
        .customSelect(
          'SELECT media_file_id FROM custom_icons WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(icon.id)],
        )
        .getSingle();
    final mediaId = mediaRow.read<int>('media_file_id');
    await ledger.store.drafts.save(
      DraftSlot.newTransaction,
      const TransactionDraftPayload.single(DraftFormPayload()),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.existing(mediaId),
          ],
        ),
      ],
    );

    await ledger.store.icons.deleteIcon(icon.id);
    final rows = await ledger.database
        .customSelect(
          'SELECT COUNT(*) AS c FROM media_files WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(mediaId)],
        )
        .getSingle();
    expect(rows.read<int>('c'), 1);
    expect(await ledger.store.mediaFiles.exists(icon.relativePath), isTrue);
  });

  test('deleting a missing icon is reported', () async {
    await openLedger();
    await expectLater(
      ledger.store.icons.deleteIcon(1234),
      throwsA(isA<LedgerFailure>()),
    );
  });
}
