import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/database/ledger_database_opener.dart';
import 'package:where_my_money/data/media/media_file_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

/// Device style private root for one test run.
class _DevicePlatform implements LedgerPlatform {
  _DevicePlatform(this.root);

  final String root;

  @override
  Future<String> privateRootPath() async => root;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';
}

class _NoPicker implements MediaPicker {
  @override
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages}) async =>
      const MediaPickResult();

  @override
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  }) async => const MediaPickResult();

  @override
  Future<List<PickedMediaFile>> recoverLostImages() async =>
      <PickedMediaFile>[];
}

class _FixedTime implements TimeSource {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 4, 10, 30);

  @override
  String deviceTimeZoneId() => 'Asia/Shanghai';
}

Uint8List _png({int padding = 32}) => Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  ...List<int>.filled(padding, 0x00),
]);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  late Directory root;
  LedgerStore? current;

  /// Opens a ledger over the real device file database.
  Future<LedgerStore> openStore({
    Map<MediaIoStep, MediaIoHook> hooks =
        const <MediaIoStep, MediaIoHook>{},
  }) async {
    final platform = _DevicePlatform(root.path);
    final opener = LedgerDatabaseOpener(platform: platform);
    final database = await opener.open();
    final store = await LedgerStore.fromDatabase(
      database,
      timeSource: _FixedTime(),
      platform: platform,
      picker: _NoPicker(),
      mediaFiles: MediaFileStore(platform: platform, hooks: hooks),
    );
    current = store;
    return store;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wmm_recovery');
  });

  tearDown(() async {
    final store = current;
    current = null;
    if (store != null) {
      try {
        await store.close();
      } on Object {
        // Already closed by the test itself.
      }
    }
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  Future<PickedMediaFile> writePicked(String name, Uint8List bytes) async {
    final directory = Directory(p.join(root.path, 'picked'));
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return PickedMediaFile(
      path: file.path,
      name: name,
      byteSize: bytes.length,
    );
  }

  testWidgets('a copy failure leaves no file, row or transaction', (
    WidgetTester tester,
  ) async {
    final store = await openStore(
      hooks: <MediaIoStep, MediaIoHook>{
        MediaIoStep.beforeCopy: (MediaIoStep step, String path) =>
            throw const MediaFailure('模拟复制中断'),
      },
    );
    final accountId = await store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final categoryId = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );

    await expectLater(
      store.mediaFiles.stage(
        await writePicked('broken.png', _png()),
        kind: MediaKind.receipt,
      ),
      throwsA(isA<MediaFailure>()),
    );
    expect(_filesIn(root, 'media/tmp'), isEmpty);
    expect(_filesIn(root, 'media/receipt'), isEmpty);
    final files = await store.database
        .customSelect('SELECT COUNT(*) AS c FROM media_files')
        .getSingle();
    expect(files.read<int>('c'), 0);

    // A save without images still works after the failure.
    final id = await store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 100,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: LedgerTime(
          occurredAtMs: DateTime.utc(2026, 12, 4, 2).millisecondsSinceEpoch,
          timezoneId: 'Asia/Shanghai',
          utcOffsetMinutes: 480,
          localWall: DateTime.utc(2026, 12, 4, 10),
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
      ),
    );
    expect(await store.transactions.findTransaction(id), isNotNull);
  });

  testWidgets('a published file whose commit fails is collected', (
    WidgetTester tester,
  ) async {
    final store = await openStore();
    final accountId = await store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    // Reject every attachment link after the file was published, modelling a
    // process death between publication and the database commit.
    await store.database.customStatement(
      'CREATE TRIGGER reject_attachment BEFORE INSERT ON '
      'transaction_attachments BEGIN SELECT RAISE(ABORT, "interrupted"); END',
    );

    final staged = await store.mediaFiles.stage(
      await writePicked('receipt.png', _png()),
      kind: MediaKind.receipt,
    );
    final batch = await store.media.publish(<PreparedMediaFile>[staged]);
    expect(_filesIn(root, 'media/receipt'), hasLength(1));

    await expectLater(
      store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.expense,
          sourceAccountId: accountId,
          destinationAccountId: null,
          amountMinor: 100,
          destinationAmountMinor: null,
          categoryId: null,
          occurredAt: LedgerTime(
            occurredAtMs: DateTime.utc(2026, 12, 4, 2).millisecondsSinceEpoch,
            timezoneId: 'Asia/Shanghai',
            utcOffsetMinutes: 480,
            localWall: DateTime.utc(2026, 12, 4, 10),
          ),
          note: '',
          isOpeningBalance: false,
          tagIds: const <int>{},
          attachments: <AttachmentSelection>[
            AttachmentSelection.published(batch.files.single),
          ],
        ),
      ),
      throwsA(isA<Object>()),
    );
    final transactions = await store.database
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(transactions.read<int>('c'), 0);
    final links = await store.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_attachments')
        .getSingle();
    expect(links.read<int>('c'), 0);

    // The next cleanup pass removes the unregistered copy.
    batch.release();
    final report = await store.media.cleanup();
    expect(report.orphanFilesRemoved, 1);
    expect(_filesIn(root, 'media/receipt'), isEmpty);
    expect(await store.mediaFiles.exists(batch.files.single.relativePath),
        isFalse);
  });

  testWidgets('a cleanup interrupted after the row delete finishes later', (
    WidgetTester tester,
  ) async {
    final store = await openStore();
    final staged = await store.mediaFiles.stage(
      await writePicked('orphan.png', _png()),
      kind: MediaKind.receipt,
    );
    final batch = await store.media.publish(<PreparedMediaFile>[staged]);
    batch.release();
    // Register the file, then remove only the registry row: exactly the state
    // a crash between "delete row" and "delete file" leaves behind.
    await store.database.customStatement(
      'INSERT INTO media_files (relative_path, mime_type, byte_size, '
      'created_at_ms) VALUES (?, ?, ?, ?)',
      <Object?>[
        batch.files.single.relativePath,
        batch.files.single.mimeType,
        batch.files.single.byteSize,
        0,
      ],
    );
    await store.database.customStatement('DELETE FROM media_files');
    expect(_filesIn(root, 'media/receipt'), hasLength(1));

    final report = await store.media.cleanup();
    expect(report.orphanFilesRemoved, 1);
    expect(_filesIn(root, 'media/receipt'), isEmpty);

    // Repeating the pass is harmless.
    final again = await store.media.cleanup();
    expect(again.orphanFilesRemoved, 0);
  });

  testWidgets('a committed reference stays readable after a reopen', (
    WidgetTester tester,
  ) async {
    var store = await openStore();
    final accountId = await store.accounts.createAccount(
      const AccountDraft(
        name: '现金',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final categoryId = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    final staged = await store.mediaFiles.stage(
      await writePicked('kept.png', _png()),
      kind: MediaKind.receipt,
    );
    final batch = await store.media.publish(<PreparedMediaFile>[staged]);
    final id = await store.transactions.createTransaction(
      TransactionInput(
        kind: TransactionKind.expense,
        sourceAccountId: accountId,
        destinationAccountId: null,
        amountMinor: 100,
        destinationAmountMinor: null,
        categoryId: categoryId,
        occurredAt: LedgerTime(
          occurredAtMs: DateTime.utc(2026, 12, 4, 2).millisecondsSinceEpoch,
          timezoneId: 'Asia/Shanghai',
          utcOffsetMinutes: 480,
          localWall: DateTime.utc(2026, 12, 4, 10),
        ),
        note: '',
        isOpeningBalance: false,
        tagIds: const <int>{},
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(batch.files.single),
        ],
      ),
    );
    batch.release();
    final report = await store.media.cleanup();
    expect(report.mediaRowsRemoved, 0);

    // Reopen the same device database and read the image again.
    await store.close();
    store = await openStore();
    final item = await store.transactions.findTransaction(id);
    expect(item!.attachments, hasLength(1));
    final file = await store.mediaFiles.fileFor(
      item.attachments.single.relativePath,
    );
    expect(file.existsSync(), isTrue);
    expect(await file.length(), greaterThan(8));

    // The next cleanup still keeps it because the row references it.
    final after = await store.media.cleanup();
    expect(after.mediaRowsRemoved, 0);
    expect(after.orphanFilesRemoved, 0);
  });
}

/// Files directly below one media sub directory of the private root.
Set<String> _filesIn(Directory root, String relative) {
  final directory = Directory(p.join(root.path, relative));
  if (!directory.existsSync()) {
    return <String>{};
  }
  return <String>{
    for (final entity in directory.listSync())
      if (entity is File) p.basename(entity.path),
  };
}
