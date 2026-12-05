import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/features/ledger/view_models/transaction_form_controller.dart';

/// Real private root under the device temporary directory.
class _DevicePlatform implements LedgerPlatform {
  _DevicePlatform(this.root);

  final String root;

  @override
  Future<String> privateRootPath() async => root;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';
}

/// Picker double handing back files the test wrote to disk.
class _FilePicker implements MediaPicker {
  List<PickedMediaFile> next = <PickedMediaFile>[];
  List<PickedMediaFile> recovered = <PickedMediaFile>[];

  @override
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages}) async =>
      MediaPickResult(files: next.take(limit).toList());

  @override
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  }) async => MediaPickResult(files: next.take(1).toList());

  @override
  Future<List<PickedMediaFile>> recoverLostImages() async => recovered;
}

Uint8List _png({int padding = 32}) => Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  ...List<int>.filled(padding, 0x00),
]);

const String _svg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<path d="M3 3h18v18H3z"/></svg>';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  late Directory root;
  late LedgerStore store;
  late _FilePicker picker;
  late int accountId;
  late int categoryId;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wmm_flow');
    picker = _FilePicker();
    store = await LedgerStore.open(
      platform: _DevicePlatform(root.path),
      picker: picker,
    );
    accountId = await store.accounts.createAccount(
      const AccountDraft(
        name: '集成现金',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    categoryId = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
  });

  tearDown(() async {
    await store.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  testWidgets('offline image, replaced failure, draft restart and shared icon', (
    WidgetTester tester,
  ) async {
    // ---- an image survives removing the original file ----------------------
    final picked = await _writePicked(root, 'receipt.png', _png());
    picker.next = <PickedMediaFile>[picked];
    final controller = TransactionFormController(
      store: store,
      initialAccountId: accountId,
    );
    addTearDown(controller.dispose);
    await controller.load();
    controller
      ..setSource(accountId)
      ..setCategory((await store.categories.findCategory(categoryId))!);
    controller.amountController.text = '12';
    await controller.addImages();
    expect(controller.attachments, hasLength(1));
    final relativePath = controller.attachments.single.relativePath;

    // The original picker file is removed before the transaction is saved.
    await File(picked.path).delete();
    final result = await controller.save();
    expect(result.succeeded, isTrue);
    final rows = await store.database
        .customSelect('SELECT id FROM transactions')
        .get();
    final transactionId = rows.single.read<int>('id');
    final item = await store.transactions.findTransaction(transactionId);
    expect(item!.attachments.single.relativePath, relativePath);
    expect(await store.mediaFiles.exists(relativePath), isTrue);

    // ---- a failed replacement keeps the saved image ------------------------
    picker.next = <PickedMediaFile>[
      PickedMediaFile(
        path: p.join(root.path, 'picked', 'gone.png'),
        name: 'gone.png',
        byteSize: 0,
      ),
    ];
    final edit = TransactionFormController(
      store: store,
      transactionId: transactionId,
    );
    addTearDown(edit.dispose);
    await edit.load();
    await edit.replaceAttachment(0);
    expect(edit.attachments.single.relativePath, relativePath);
    expect(edit.attachmentError, isNotNull);
    expect(await store.mediaFiles.exists(relativePath), isTrue);

    // ---- a draft survives closing and reopening the ledger -----------------
    final draftController = TransactionFormController(store: store);
    addTearDown(draftController.dispose);
    await draftController.load();
    draftController.amountController.text = '88.50';
    draftController.noteController.text = '进程中断前';
    await draftController.flushDraft();
    expect(draftController.draftSaved, isTrue);
    final draftSlot = draftController.draftSlot!;
    await store.close();

    store = await LedgerStore.open(
      platform: _DevicePlatform(root.path),
      picker: picker,
    );
    final reopened = await store.drafts.find(draftSlot);
    expect(reopened, isNotNull);
    expect(reopened!.payload.form!.amountText, '88.50');
    expect(reopened.payload.form!.note, '进程中断前');

    // ---- one custom icon serves a group, an account and a category --------
    final icon = await store.icons.importIcon(
      name: '集成图标',
      file: await _writePicked(root, 'icon.png', _png(padding: 64)),
    );
    expect(await store.mediaFiles.exists(icon.relativePath), isTrue);
    final groupId = await store.accounts.createGroup(
      AccountGroupDraft(
        name: '集成组',
        builtinIconKey: null,
        customIconId: icon.id,
      ),
    );
    final iconAccount = await store.accounts.createAccount(
      AccountDraft(
        name: '图标账户',
        type: AccountType.checking,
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
    final iconCategory = await store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '图标分类',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
        customIconId: icon.id,
      ),
    );
    // The same library item is referenced three times and cannot be deleted.
    expect(await store.icons.usages(icon.id), hasLength(3));
    await expectLater(
      store.icons.deleteIcon(icon.id),
      throwsA(isA<Object>()),
    );

    // ---- an SVG icon also survives a reopen -------------------------------
    final svgIcon = await store.icons.importIcon(
      name: '集成 SVG',
      file: await _writePicked(root, 'star.svg', Uint8List.fromList(
        _svg.codeUnits,
      )),
    );
    expect(svgIcon.mimeType, 'image/svg+xml');
    await store.close();

    store = await LedgerStore.open(
      platform: _DevicePlatform(root.path),
      picker: picker,
    );
    final reopenedIcon = await store.icons.find(icon.id);
    expect(reopenedIcon, isNotNull);
    expect(reopenedIcon!.relativePath, icon.relativePath);
    final account = await store.accounts.findAccount(iconAccount);
    final category = await store.categories.findCategory(iconCategory);
    expect(account!.customIconId, icon.id);
    expect(category!.customIconId, icon.id);
    expect(await store.mediaFiles.exists(svgIcon.relativePath), isTrue);

    // ---- cleanup keeps every referenced copy ------------------------------
    await store.media.cleanup();
    expect(await store.mediaFiles.exists(relativePath), isTrue);
    expect(await store.mediaFiles.exists(icon.relativePath), isTrue);
  });
}

Future<PickedMediaFile> _writePicked(
  Directory root,
  String name,
  Uint8List bytes,
) async {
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
