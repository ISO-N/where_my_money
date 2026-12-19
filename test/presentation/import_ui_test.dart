import 'dart:convert';
import 'dart:io';

import 'package:chinese_codec/chinese_codec.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/data/attachments/file_attachment_blob_store.dart';
import 'package:where_my_money/data/import/chinese_codec_text_decoder.dart';
import 'package:where_my_money/data/import/file_import_source_reader.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/import_config.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/attachment_service.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/import_preset_service.dart';
import 'package:where_my_money/domain/services/import_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/import_ui_harness.dart';
import '../support/ledger_harness.dart';
import '../support/p1_5a_fixtures.dart' show webpImageBytes;

const _ezHeader = [
  'Time',
  'Timezone',
  'Type',
  'Category',
  'Sub Category',
  'Account',
  'Account Currency',
  'Amount',
  'Account2',
  'Account2 Currency',
  'Account2 Amount',
  'Geographic Location',
  'Tags',
  'Description',
];

String _ezCsv(List<List<String>> rows) =>
    [_ezHeader.join(','), for (final row in rows) row.join(',')].join('\r\n');

List<String> _ezExpense({
  String time = '2026-06-01 12:00:00',
  String account = '现金',
  String amount = '20.00',
  String tags = '旅行',
  String note = '午餐',
  String parent = '日常',
  String child = '餐饮',
}) => [
  time,
  '+08:00',
  'Expense',
  parent,
  child,
  account,
  'CNY',
  amount,
  '',
  '',
  '',
  '',
  tags,
  note,
];

const _wechatUiHeader = [
  '交易时间',
  '交易类型',
  '交易对方',
  '商品',
  '收/支',
  '金额(元)',
  '支付方式',
  '当前状态',
  '交易单号',
  '商户单号',
  '备注',
];

const _alipayWebUiHeader = [
  '交易号',
  '商家订单号',
  '交易创建时间',
  '付款时间',
  '最近修改时间',
  '交易来源地',
  '类型',
  '交易对方',
  '商品名称',
  '金额（元）',
  '收/支',
  '交易状态',
  '服务费（元）',
  '成功退款（元）',
  '备注',
  '资金状态',
];

String _csvLine(List<String> cells) => cells
    .map(
      (value) =>
          value.contains(',') || value.contains('"') || value.contains('\n')
          ? '"${value.replaceAll('"', '""')}"'
          : value,
    )
    .join(',');

List<String> _wechatUiRow({
  required String time,
  required String type,
  required String payment,
  required String amount,
  required String txNo,
  required String merchantNo,
  String direction = '支出',
  String status = '支付成功',
  String product = '商品',
  String counterparty = '测试商户',
  String remark = '',
}) => [
  time,
  type,
  counterparty,
  product,
  direction,
  amount,
  payment,
  status,
  txNo,
  merchantNo,
  remark,
];

String _wechatUiCsv(List<List<String>> rows) => [
  '微信支付账单明细',
  '微信昵称：[测试用户]',
  '',
  '----------------------微信支付账单明细列表--------------------',
  _csvLine(_wechatUiHeader),
  for (final row in rows) _csvLine(row),
  '-' * 80,
].join('\r\n');

String _alipayWebUiCsv(List<List<String>> rows) => [
  '支付宝交易记录明细查询',
  '账号:[test@example.com]',
  '---------------------------------交易记录明细列表------------------------------------',
  _csvLine(_alipayWebUiHeader),
  for (final row in rows) _csvLine(row),
  '-' * 80,
].join('\r\n');

List<String> _alipayWebUiRow({
  required String tradeNo,
  required String merchantNo,
  String time = '2026-06-01 12:00:00',
  String type = '购物',
  String counterparty = '测试商户',
  String product = '商品',
  String amount = '100.00',
  String direction = '支出',
  String status = '交易成功',
  String fee = '',
  String refund = '',
  String remark = '',
  String funds = '已支出',
}) => [
  tradeNo,
  merchantNo,
  time,
  time,
  time,
  '网页',
  type,
  counterparty,
  product,
  amount,
  direction,
  status,
  fee,
  refund,
  remark,
  funds,
];

Finder _keyStartingWith(String prefix) => find.byWidgetPredicate((widget) {
  final key = widget.key;
  return key is ValueKey<String> && key.value.startsWith(prefix);
});

void main() {
  late LedgerHarness ledger;
  late Directory workspace;
  late ImportTestFileAdapter adapter;
  late ProviderContainer scope;
  late String accountId;
  late String expenseCategoryId;
  final subscriptions = <ProviderSubscription<Object?>>[];
  var cleaned = false;
  var cleanupRegistered = false;

  Future<void> cleanup() async {
    if (cleaned) return;
    for (final subscription in subscriptions) {
      subscription.close();
    }
    subscriptions.clear();
    scope.dispose();
    await Future<void>.delayed(Duration.zero);
    await ledger.close();
    if (await workspace.exists()) {
      await workspace.delete(recursive: true);
    }
    cleaned = true;
  }

  setUp(() async {
    cleaned = false;
    cleanupRegistered = false;
    subscriptions.clear();
    ledger = LedgerHarness();
    ledger.clock.nowMs = DateTime.utc(2026, 12, 18, 4).millisecondsSinceEpoch;
    success(await ledger.settings.set('ledger.timezone', 'Asia/Shanghai'));
    accountId = await ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
      openingTime: 4000,
    );
    final root = await ledger.createCategory('日常');
    expenseCategoryId = await ledger.createCategory('餐饮', parent: root);
    workspace = await Directory.systemTemp.createTemp('wmm_import_ui_');
    adapter = ImportTestFileAdapter(workspace);
    scope = await createImportScope(
      ledger: ledger,
      adapter: adapter,
      location: '/settings/data',
      subscriptions: subscriptions,
    );
  });

  tearDown(() async {
    if (!cleaned) await cleanup();
  });

  Future<void> showApp(WidgetTester tester) async {
    if (!cleanupRegistered) {
      cleanupRegistered = true;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
        await tester.runAsync(cleanup);
        await tester.pump(const Duration(milliseconds: 1));
      });
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const LedgerApp()),
    );
    await settleImportUi(tester);
  }

  Future<void> go(WidgetTester tester, String path) async {
    scope.read(appRouterProvider).go(path);
    await settleImportUi(tester);
  }

  String currentPath() => scope.read(appRouterProvider).state.uri.path;

  Future<void> ensurePresetExpanded(
    WidgetTester tester,
    String title,
    String presetId,
  ) async {
    final editButton = find.byKey(Key('edit-preset-$presetId'));
    if (editButton.evaluate().isEmpty) {
      await pressImportWidget(tester, find.text(title));
    }
    await waitForImportWidget(tester, editButton);
  }

  Future<File> writeTextFile(
    String name,
    String text, {
    List<int>? bytes,
  }) async {
    final file = File(p.join(workspace.path, name));
    await file.writeAsBytes(bytes ?? utf8.encode(text), flush: true);
    return file;
  }

  Future<ImportCommitResult> seedBatch({
    required String fileName,
    required String amount,
    required String note,
  }) async {
    final file = await writeTextFile(
      fileName,
      _ezCsv([_ezExpense(amount: amount, note: note, tags: '')]),
    );
    final importer = ImportService(
      ledger.uow,
      ids: ledger.ids,
      sourceReader: FileImportSourceReader(const ChineseCodecTextDecoder()),
    );
    final document = success(
      await importer.parseFile(
        privateFilePath: file.path,
        displayName: fileName,
        format: ImportSourceFormat.ezBookkeepingCsv,
      ),
    );
    final suggestion = success(await importer.suggestMapping(document));
    final preflight = success(
      await importer.preflight(document, suggestion.mapping),
    );
    return success(
      await importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: suggestion.mapping,
          expectedPlanToken: preflight.planToken,
          batchId: ledger.ids.generate().value,
        ),
      ),
    );
  }

  Future<({String bank, String wallet})> seedWechatPlatformData() async {
    final bank = await ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final wallet = await ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final expenseRoot = await ledger.createCategory('微信支付支出');
    for (final child in const ['商户消费', '商户消费-退款']) {
      await ledger.createCategory(child, parent: expenseRoot);
    }
    final feeRoot = await ledger.createCategory('手续费');
    await ledger.createCategory('服务费', parent: feeRoot);
    final transferRoot = await ledger.createCategory(
      '转账',
      kind: CategoryKind.transfer,
    );
    for (final child in const ['微信转账转出', '微信转账转入']) {
      await ledger.createCategory(
        child,
        parent: transferRoot,
        kind: CategoryKind.transfer,
      );
    }
    return (bank: bank, wallet: wallet);
  }

  Future<({String manualId, File file})> prepareFullWizard() async {
    final manualId = success(
      await TransactionService(ledger.uow, ids: ledger.ids).create(
        CreateTransaction(
          id: ledger.ids.generate().value,
          details: TransactionDetails(
            kind: TransactionKind.expense,
            accountId: accountId,
            currencyCode: 'CNY',
            amountMinor: 2000,
            categoryId: expenseCategoryId,
            occurredAt: DateTime.utc(2026, 6, 1, 4).millisecondsSinceEpoch,
            utcOffsetMinutes: 480,
            note: '手工记账',
          ),
        ),
      ),
    ).id;
    final tagId = await ledger.createTag('旅行');
    final presetPayload = ImportPresetPayload(
      sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
      customConfig: null,
      mapping: ImportMapping(
        accountMappings: {ImportScenarioKey.account('现金', 'CNY'): accountId},
        categoryMappings: {
          ImportScenarioKey.category(ImportRowKind.expense, '日常', '餐饮'):
              expenseCategoryId,
        },
        tagMappings: {ImportScenarioKey.tag('旅行'): tagId},
        timezoneOverride: 'Asia/Shanghai',
      ),
      timezone: 'Asia/Shanghai',
      dstPolicy: ImportDstPolicy.ask,
    );
    success(
      await ImportPresetService(ledger.uow, ids: ledger.ids).create(
        name: '日常账单',
        sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
        config: presetPayload.toJson(),
      ),
    );
    return (
      manualId: manualId,
      file: await writeTextFile(
        'daily.csv',
        _ezCsv([_ezExpense(tags: '旅行', note: '账单导入')]),
      ),
    );
  }

  testWidgets(
    'data management exposes wizard, presets, and batch history entries',
    (tester) async {
      await showApp(tester);
      expect(currentPath(), '/settings/data');

      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      expect(currentPath(), '/settings/data/import');
      expect(find.text('选择账单文件'), findsOneWidget);

      await go(tester, '/settings/data');
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-presets')),
      );
      expect(currentPath(), '/settings/data/import/presets');
      expect(find.text('导入预设'), findsOneWidget);

      await go(tester, '/settings/data');
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-batches')),
      );
      expect(currentPath(), '/settings/data/import/batches');
      expect(find.text('导入记录'), findsOneWidget);
    },
  );

  testWidgets(
    'full wizard selects preset, confirms timezone, resolves similar decision, commits, and reports result',
    (tester) async {
      final prepared = (await tester.runAsync(prepareFullWizard))!;
      final manualId = prepared.manualId;
      adapter.nextFile = prepared.file;
      adapter.nextName = 'daily.csv';

      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-card')),
      );
      expect(find.textContaining('ezBookkeeping CSV'), findsOneWidget);
      expect(find.byKey(const Key('wizard-file-sha256')), findsOneWidget);

      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-format')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('wizard-preset-select')),
        '日常账单 · ezBookkeeping CSV',
      );
      expect(find.textContaining('已加载预设“日常账单”'), findsOneWidget);

      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-timezone')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-timezone-override')),
      );
      expect(find.text('已显式确认该批次时区。'), findsOneWidget);

      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-parse-next')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );
      await revealImportWidget(
        tester,
        find.byKey(
          Key('mapping-need-account-${ImportScenarioKey.account('现金', 'CNY')}'),
        ),
      );
      expect(find.text('已匹配：现金 · CNY'), findsOneWidget);
      await revealImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );
      await tester.enterText(
        find.byKey(const Key('wizard-mapping-search')),
        '旅行',
      );
      await settleImportUi(tester);
      await revealImportWidget(
        tester,
        find.byKey(Key('mapping-need-tag-${ImportScenarioKey.tag('旅行')}')),
      );
      expect(
        find.byKey(Key('mapping-need-tag-${ImportScenarioKey.tag('旅行')}')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          Key('mapping-need-account-${ImportScenarioKey.account('现金', 'CNY')}'),
        ),
        findsNothing,
      );

      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-run-preflight')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('preflight-summary')),
      );
      expect(find.textContaining('仅相似待决定 1'), findsOneWidget);

      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-decisions')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('decision-filter-similar')),
      );
      final stillImport = _keyStartingWith('decision-still-import-');
      await revealImportWidget(tester, stillImport);
      expect(stillImport, findsOneWidget);
      await pressImportWidget(tester, stillImport);

      await waitForImportCondition(tester, () {
        final button = tester.widget<FilledButton>(
          find.byKey(const Key('wizard-next-confirm')),
        );
        return button.onPressed != null;
      }, reason: 'next-confirm enabled after similar decision');
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-confirm')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-commit-confirm-check')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-submit-import')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-result-title')),
      );
      expect(find.text('导入已整批提交'), findsOneWidget);
      expect(find.textContaining('新建 1 条 · 关联旧交易 0 条'), findsOneWidget);
      expect(await tester.runAsync(() => ledger.count('transactions')), 3);
      expect(await tester.runAsync(() => ledger.count('import_batches')), 1);
      expect(
        await tester.runAsync(() => ledger.count('transaction_import_links')),
        1,
      );
      final balance = await tester.runAsync(
        () => ledger.uow.run((tx) => tx.projection(accountId)),
      );
      expect(balance!.balanceMinor, 96000);
      await tester.runAsync(() async {
        for (var attempt = 0; attempt < 50; attempt++) {
          if (adapter.cleanupCount >= 1) break;
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      expect(adapter.cleanupCount, 1);
      expect(adapter.activeTemporaryDirectories, 0);
      expect(manualId, isNotEmpty);
    },
  );

  testWidgets(
    'wizard requires explicit GBK/GB18030 selection and rejects invalid bytes without replacement characters',
    (tester) async {
      final csv = _ezCsv([_ezExpense(note: '中文常用字生僻字')]);
      adapter.nextFile = await tester.runAsync(
        () => writeTextFile('gbk.csv', '', bytes: gbk.encode(csv)),
      );
      adapter.nextName = 'gbk.csv';
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-encoding-card')),
      );
      expect(find.textContaining('不会使用替换字符容错'), findsOneWidget);
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('wizard-encoding-select')),
        'GBK',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-decode-retry')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-sha256')),
      );
      expect(find.textContaining('GBK · ezBookkeeping CSV'), findsOneWidget);

      adapter.nextFile = await tester.runAsync(
        () => writeTextFile('invalid.csv', '', bytes: const [0x81]),
      );
      adapter.nextName = 'invalid.csv';
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-encoding-card')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('wizard-encoding-select')),
        'GBK',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-decode-retry')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-encoding-error')),
      );
      expect(find.textContaining('非法 GBK 字节序列'), findsOneWidget);
      expect(await tester.runAsync(() => ledger.count('import_batches')), 0);

      adapter.nextFile = await tester.runAsync(
        () => writeTextFile(
          'bom-invalid.csv',
          '',
          bytes: const [0xef, 0xbb, 0xbf, 0x81],
        ),
      );
      adapter.nextName = 'bom-invalid.csv';
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(tester, find.byKey(const Key('wizard-error')));
      expect(find.byKey(const Key('wizard-encoding-card')), findsNothing);
      expect(find.textContaining('非法 UTF-8 字节序列'), findsOneWidget);

      adapter.nextFile = await tester.runAsync(() async {
        final oversized = File(p.join(workspace.path, 'oversize.csv'));
        final raf = await oversized.open(mode: FileMode.write);
        await raf.setPosition(importMaxFileBytes);
        await raf.writeByte(1);
        await raf.close();
        return oversized;
      });
      adapter.nextName = 'oversize.csv';
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(tester, find.byKey(const Key('wizard-error')));
      expect(find.textContaining('超过允许的大小上限'), findsOneWidget);
      expect(adapter.lastMaxBytes, importMaxFileBytes);
    },
  );

  testWidgets(
    'custom CSV configuration and explicit new-account/category/tag dialogs feed mapping and preflight',
    (tester) async {
      final file = await tester.runAsync(
        () => writeTextFile(
          'custom-ui.csv',
          [
            '日期^类型^账户^币种^金额^一级分类^二级分类^标签^备注',
            '2026-06-01 12:00:00^支出^新钱包^CNY^12.34^日常^新分类^新标签^自定义导入',
          ].join('\n'),
        ),
      );
      adapter.nextFile = file;
      adapter.nextName = 'custom-ui.csv';
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-card')),
      );
      expect(find.textContaining('未识别内置格式'), findsWidgets);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-format')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('wizard-format-select')),
        '通用自定义 CSV',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-custom-config')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('custom-delimiter')),
        '自定义单个字符',
      );
      await revealImportWidget(
        tester,
        find.byKey(const Key('custom-delimiter-value')),
      );
      await tester.enterText(
        find.byKey(const Key('custom-delimiter-value')),
        '^',
      );
      await revealImportWidget(
        tester,
        find.byKey(const Key('custom-timezone')),
      );
      await tester.enterText(
        find.byKey(const Key('custom-timezone')),
        'Asia/Shanghai',
      );
      await revealImportWidget(
        tester,
        find.byKey(const Key('custom-column-tags')),
      );
      await tester.enterText(find.byKey(const Key('custom-column-tags')), '标签');
      await pressImportWidget(
        tester,
        find.byKey(const Key('save-custom-config')),
      );
      await waitForImportWidget(
        tester,
        find.textContaining('时区：Asia/Shanghai'),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-timezone')),
      );
      await waitForImportWidget(
        tester,
        find.text('时区由声明式自定义 CSV 配置固定，并已显式确认。'),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-parse-next')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );

      final accountKey = ImportScenarioKey.account('新钱包', 'CNY');
      await revealImportWidget(
        tester,
        find.byKey(Key('map-account-new-$accountKey')),
      );
      await pressImportWidget(
        tester,
        find.byKey(Key('map-account-new-$accountKey')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('new-account-name')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('new-account-type')),
        '现金',
      );
      await revealImportWidget(
        tester,
        find.byKey(const Key('new-account-opening-date')),
      );
      await tester.enterText(
        find.byKey(const Key('new-account-opening-date')),
        '2026-01-01',
      );
      await tester.enterText(
        find.byKey(const Key('new-account-opening-time')),
        '00:01',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-new-account')),
      );
      await waitForImportWidget(
        tester,
        _keyStartingWith('new-account-target-'),
      );

      final categoryKey = ImportScenarioKey.category(
        ImportRowKind.expense,
        '日常',
        '新分类',
      );
      await revealImportWidget(
        tester,
        find.byKey(Key('map-category-new-$categoryKey')),
      );
      await pressImportWidget(
        tester,
        find.byKey(Key('map-category-new-$categoryKey')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('new-category-name')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-new-category')),
      );
      await waitForImportWidget(
        tester,
        _keyStartingWith('new-category-target-'),
      );

      final tagKey = ImportScenarioKey.tag('新标签');
      await revealImportWidget(tester, find.byKey(Key('map-tag-new-$tagKey')));
      await pressImportWidget(tester, find.byKey(Key('map-tag-new-$tagKey')));
      await waitForImportWidget(
        tester,
        find.byKey(const Key('new-import-tag-name')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-new-import-tag')),
      );
      await waitForImportWidget(tester, _keyStartingWith('new-tag-target-'));

      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-run-preflight')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('preflight-summary')),
      );
      expect(find.textContaining('待新建 1'), findsOneWidget);
      expect(find.textContaining('已阻断 0'), findsOneWidget);
    },
  );

  testWidgets(
    'preset with a deleted target is highlighted as unresolved in the mapping step',
    (tester) async {
      final accountKey = ImportScenarioKey.account('现金', 'CNY');
      await tester.runAsync(() async {
        final deletedAccountId = await ledger.createAccount(
          name: '旧账户',
          currency: 'CNY',
          amount: 1000,
        );
        final deletedAccount = (await ledger.uow.run(
          (tx) => tx.account(deletedAccountId),
        ))!;
        success(
          await ledger.accounts.delete(
            deletedAccountId,
            Revision(deletedAccount.metadata.revision),
          ),
        );
        success(
          await ImportPresetService(ledger.uow, ids: ledger.ids).create(
            name: '失效预设',
            sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
            config: ImportPresetPayload(
              sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
              customConfig: null,
              mapping: ImportMapping(
                accountMappings: {accountKey: deletedAccountId},
              ),
              timezone: 'Asia/Shanghai',
              dstPolicy: ImportDstPolicy.ask,
            ).toJson(),
          ),
        );
      });
      final file = await tester.runAsync(
        () => writeTextFile(
          'invalid-preset.csv',
          _ezCsv([_ezExpense(tags: '', note: '失效目标')]),
        ),
      );
      adapter.nextFile = file;
      adapter.nextName = 'invalid-preset.csv';
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-card')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-format')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('wizard-preset-select')),
        '失效预设 · ezBookkeeping CSV',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-timezone')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-timezone-override')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-parse-next')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );
      final cardFinder = find.byKey(Key('mapping-need-account-$accountKey'));
      await revealImportWidget(tester, cardFinder);
      expect(find.textContaining('预设目标账户已删除'), findsOneWidget);
      final card = tester.widget<Card>(cardFinder);
      final theme = Theme.of(tester.element(cardFinder));
      expect(card.color, theme.colorScheme.errorContainer);
    },
  );

  testWidgets(
    'definite duplicates expose a batch-skip action and commit without new transactions',
    (tester) async {
      await tester.runAsync(
        () => seedBatch(
          fileName: 'duplicate-ui.csv',
          amount: '20.00',
          note: '已有消费',
        ),
      );
      adapter.nextFile = File(p.join(workspace.path, 'duplicate-ui.csv'));
      adapter.nextName = 'duplicate-ui.csv';
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-card')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-format')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-timezone')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-timezone-override')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-parse-next')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-run-preflight')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('preflight-summary')),
      );
      expect(find.textContaining('确定重复 1'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-decisions')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('definite-duplicates-card')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-skip-definite-duplicates')),
      );
      expect(find.textContaining('已确认批量跳过 1 条'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-confirm')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-commit-confirm-check')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-submit-import')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-result-title')),
      );
      expect(
        find.textContaining('新建 0 条 · 关联旧交易 0 条 · 确定重复跳过 1 条'),
        findsOneWidget,
      );
      expect(await tester.runAsync(() => ledger.count('transactions')), 2);
      expect(await tester.runAsync(() => ledger.count('import_batches')), 2);
    },
  );

  testWidgets(
    'preset management UI creates, updates, and soft deletes a preset',
    (tester) async {
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-presets')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('create-import-preset')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('create-import-preset')),
      );
      await tester.enterText(
        find.byKey(const Key('preset-name-field')),
        '自定义账单预设',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('save-import-preset')),
      );
      await waitForImportWidget(tester, find.text('自定义账单预设'));

      final created = await tester.runAsync(
        () => scope.read(importPresetServiceProvider).list(),
      );
      expect(created, isNotNull);
      final preset = success(created!).single;
      await ensurePresetExpanded(tester, '自定义账单预设', preset.id);
      await pressImportWidget(
        tester,
        find.byKey(Key('edit-preset-${preset.id}')),
      );
      await tester.enterText(
        find.byKey(const Key('preset-name-field')),
        '更新后的预设',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('save-import-preset')),
      );
      await waitForImportWidget(tester, find.text('更新后的预设'));

      await ensurePresetExpanded(tester, '更新后的预设', preset.id);
      await pressImportWidget(
        tester,
        find.byKey(Key('delete-preset-${preset.id}')),
      );
      await pressImportWidget(tester, find.text('确认删除'));
      await waitForImportWidget(tester, find.text('已删除导入预设“更新后的预设”。'));
      expect(await tester.runAsync(() => ledger.count('import_presets')), 1);
      final stored = await tester.runAsync(
        () => ledger.uow.run((tx) => tx.importPreset(preset.id)),
      );
      expect(stored!.metadata.isDeleted, isTrue);
    },
  );

  testWidgets(
    'batch history previews and reverts an entire batch from the UI',
    (tester) async {
      final committed = (await tester.runAsync(
        () => seedBatch(
          fileName: 'revert-ui.csv',
          amount: '25.00',
          note: '待撤销批次',
        ),
      ))!;
      final batchId = committed.batch.id;
      await showApp(tester);
      await go(tester, '/settings/data/import/batches');
      await waitForImportWidget(
        tester,
        find.byKey(Key('import-batch-$batchId')),
      );
      expect(find.text('待撤销批次'), findsNothing);
      await pressImportWidget(
        tester,
        find.byKey(Key('preview-revert-$batchId')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(Key('revert-batch-$batchId')),
      );
      expect(find.text('本批新建交易'), findsOneWidget);
      await pressImportWidget(tester, find.byKey(Key('revert-batch-$batchId')));
      await pressImportWidget(tester, find.text('确认撤销'));
      await waitForImportWidget(tester, find.byKey(const Key('batch-notice')));
      expect(find.textContaining('批次已撤销'), findsOneWidget);
      final batch = await tester.runAsync(
        () => ledger.uow.run((tx) => tx.importBatch(batchId)),
      );
      expect(batch!.status, ImportBatchStatus.reverted);
      expect(batch.metadata.isDeleted, isFalse);
      final liveTransactions = await tester.runAsync(
        () => ledger.db
            .customSelect(
              'SELECT COUNT(*) AS n FROM transactions WHERE deleted_at IS NULL',
            )
            .getSingle(),
      );
      expect(liveTransactions!.read<int>('n'), 1);
      final balance = await tester.runAsync(
        () => ledger.uow.run((tx) => tx.projection(accountId)),
      );
      expect(balance!.balanceMinor, 100000);
    },
  );

  testWidgets(
    'batch preview displays live-attachment blocking reason and hides revert action',
    (tester) async {
      final committed = (await tester.runAsync(
        () =>
            seedBatch(fileName: 'blocked-ui.csv', amount: '30.00', note: '含附件'),
      ))!;
      final batchId = committed.batch.id;
      final transactionId = committed.createdTransactionIds.single;
      final attachmentResult = await tester.runAsync(() async {
        final blobDir = Directory(p.join(workspace.path, 'blobs'));
        await blobDir.create();
        final attachments = AttachmentService(
          ledger.uow,
          ids: ledger.ids,
          blobs: FileAttachmentBlobStore(blobDir),
        );
        return attachments.add(
          transactionId: transactionId,
          originalName: 'receipt.webp',
          bytes: webpImageBytes(width: 12, height: 8),
        );
      });
      success(attachmentResult!);
      await showApp(tester);
      await go(tester, '/settings/data/import/batches');
      await waitForImportWidget(
        tester,
        find.byKey(Key('import-batch-$batchId')),
      );
      await pressImportWidget(
        tester,
        find.byKey(Key('preview-revert-$batchId')),
      );
      await waitForImportWidget(tester, find.textContaining('当前不能撤销'));
      expect(find.textContaining('仍有 1 个存活附件，不能整批撤销'), findsOneWidget);
      expect(find.byKey(Key('revert-batch-$batchId')), findsNothing);
    },
  );

  testWidgets(
    'import wizard, preset, and batch pages fit 360x800 at 2.5x in light and dark themes',
    (tester) async {
      final prepared = (await tester.runAsync(() async {
        final preset = success(
          await ImportPresetService(ledger.uow, ids: ledger.ids).create(
            name: '大字号预设',
            sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
            config: ImportPresetPayload(
              sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
              customConfig: null,
              mapping: ImportMapping(timezoneOverride: 'Asia/Shanghai'),
              timezone: 'Asia/Shanghai',
              dstPolicy: ImportDstPolicy.ask,
            ).toJson(),
          ),
        );
        final committed = await seedBatch(
          fileName: 'layout-seed.csv',
          amount: '30.00',
          note: '大字号批次',
        );
        return (
          presetId: preset.id,
          batchId: committed.batch.id,
          file: await writeTextFile(
            'layout.csv',
            _ezCsv([_ezExpense(tags: '', note: '大字号导入')]),
          ),
        );
      }))!;

      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });
      await showApp(tester);

      for (final brightness in [Brightness.light, Brightness.dark]) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await settleImportUi(tester);
        await go(tester, '/settings/data');
        expect(
          Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
          brightness,
        );
        await revealImportWidget(
          tester,
          find.byKey(const Key('open-import-batches')),
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/settings/data/import/presets');
        await waitForImportWidget(
          tester,
          find.byKey(const Key('create-import-preset')),
        );
        await ensurePresetExpanded(tester, '大字号预设', prepared.presetId);
        expect(tester.takeException(), isNull);

        await go(tester, '/settings/data/import/batches');
        await waitForImportWidget(
          tester,
          find.byKey(Key('import-batch-${prepared.batchId}')),
        );
        await revealImportWidget(
          tester,
          find.byKey(Key('preview-revert-${prepared.batchId}')),
        );
        expect(tester.takeException(), isNull);

        await go(tester, '/settings/data/import');
        adapter.nextFile = prepared.file;
        adapter.nextName = 'layout.csv';
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-pick-file')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('wizard-file-card')),
        );
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-next-format')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-confirm-timezone')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('confirm-timezone-override')),
        );
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-parse-next')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('wizard-mapping-search')),
        );
        await revealImportWidget(
          tester,
          find.byKey(
            Key(
              'mapping-need-account-${ImportScenarioKey.account('现金', 'CNY')}',
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-run-preflight')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('preflight-summary')),
        );
        await revealImportWidget(tester, _keyStartingWith('preflight-row-'));
        await pressImportWidget(tester, _keyStartingWith('preflight-row-'));
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-next-decisions')),
        );
        if (brightness == Brightness.dark) {
          await revealImportWidget(
            tester,
            find.byKey(const Key('wizard-skip-definite-duplicates')),
          );
        }
        await waitForImportCondition(tester, () {
          final button = tester.widget<FilledButton>(
            find.byKey(const Key('wizard-next-confirm')),
          );
          return button.onPressed != null;
        }, reason: 'next-confirm enabled at large text');
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-next-confirm')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-commit-confirm-check')),
        );
        expect(
          tester
              .widget<CheckboxListTile>(
                find.byKey(const Key('wizard-commit-confirm-check')),
              )
              .value,
          isTrue,
        );
        expect(tester.takeException(), isNull);
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('wizard-submit-import')),
              )
              .onPressed,
          isNotNull,
        );
        final submitButton = find.byKey(const Key('wizard-submit-import'));
        await revealImportWidget(tester, submitButton);
        expect(tester.widget<FilledButton>(submitButton).onPressed, isNotNull);
        final submitRect = tester.getRect(submitButton);
        await tester.runAsync(
          () => tester.tap(submitButton).timeout(const Duration(seconds: 5)),
        );
        await settleImportUi(tester);
        if (find.byKey(const Key('wizard-result-title')).evaluate().isEmpty &&
            find.byKey(const Key('wizard-progress')).evaluate().isEmpty &&
            find.byKey(const Key('wizard-error')).evaluate().isEmpty) {
          fail(
            'Submit button tap did not start or complete commit in $brightness; '
            'rect=$submitRect',
          );
        }
        await waitForImportCondition(
          tester,
          () =>
              find
                  .byKey(const Key('wizard-result-title'))
                  .evaluate()
                  .isNotEmpty ||
              find.byKey(const Key('wizard-error')).evaluate().isNotEmpty,
          reason: 'submit result or error in $brightness',
        );
        expect(
          find.byKey(const Key('wizard-error')),
          findsNothing,
          reason: find.byKey(const Key('wizard-error')).evaluate().isEmpty
              ? null
              : tester.widget<Text>(find.byKey(const Key('wizard-error'))).data,
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('wizard-result-title')),
        );
        await revealImportWidget(
          tester,
          find.byKey(const Key('wizard-open-batches')),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('import dialogs remain reachable at 360x800 with 2.5x text', (
    tester,
  ) async {
    final file = (await tester.runAsync(
      () => writeTextFile(
        'dialog-large.csv',
        _ezCsv([
          _ezExpense(
            account: '新账户',
            parent: '日常',
            child: '新分类',
            tags: '',
            note: '大字号映射',
          ),
        ]),
      ),
    ))!;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await showApp(tester);

    await go(tester, '/settings/data/import/presets');
    await waitForImportWidget(
      tester,
      find.byKey(const Key('create-import-preset')),
    );
    await pressImportWidget(
      tester,
      find.byKey(const Key('create-import-preset')),
    );
    await waitForImportWidget(
      tester,
      find.byKey(const Key('preset-name-field')),
    );
    expect(tester.takeException(), isNull);
    await pressImportWidget(tester, find.text('取消').last);

    await go(tester, '/settings/data/import');
    adapter.nextFile = file;
    adapter.nextName = 'dialog-large.csv';
    await pressImportWidget(tester, find.byKey(const Key('wizard-pick-file')));
    await waitForImportWidget(
      tester,
      find.byKey(const Key('wizard-file-card')),
    );
    await pressImportWidget(
      tester,
      find.byKey(const Key('wizard-next-format')),
    );
    await chooseImportDropdown(
      tester,
      find.byKey(const Key('wizard-format-select')),
      '通用自定义 CSV',
    );
    await pressImportWidget(
      tester,
      find.byKey(const Key('wizard-custom-config')),
    );
    await waitForImportWidget(
      tester,
      find.byKey(const Key('custom-delimiter')),
    );
    expect(tester.takeException(), isNull);
    await pressImportWidget(tester, find.text('取消').last);

    await chooseImportDropdown(
      tester,
      find.byKey(const Key('wizard-format-select')),
      'ezBookkeeping CSV',
    );
    await pressImportWidget(
      tester,
      find.byKey(const Key('wizard-confirm-timezone')),
    );
    await waitForImportWidget(
      tester,
      find.byKey(const Key('timezone-override-field')),
    );
    await revealImportWidget(
      tester,
      find.byKey(const Key('timezone-override-field')),
    );
    await tester.enterText(
      find.byKey(const Key('timezone-override-field')),
      'Not/AZone',
    );
    await pressImportWidget(
      tester,
      find.byKey(const Key('confirm-timezone-override')),
    );
    await waitForImportWidget(tester, find.textContaining('请输入有效的 IANA 时区'));
    expect(find.textContaining('Unknown IANA timezone'), findsNothing);
    expect(tester.takeException(), isNull);
    await revealImportWidget(
      tester,
      find.byKey(const Key('timezone-override-field')),
    );
    await tester.enterText(
      find.byKey(const Key('timezone-override-field')),
      'Asia/Shanghai',
    );
    await pressImportWidget(
      tester,
      find.byKey(const Key('confirm-timezone-override')),
    );
    await pressImportWidget(tester, find.byKey(const Key('wizard-parse-next')));
    await waitForImportWidget(
      tester,
      find.byKey(const Key('wizard-mapping-search')),
    );
    expect(tester.takeException(), isNull);

    final accountKey = ImportScenarioKey.account('新账户', 'CNY');
    await pressImportWidget(
      tester,
      find.byKey(Key('map-account-new-$accountKey')),
    );
    await waitForImportWidget(
      tester,
      find.byKey(const Key('new-account-name')),
    );
    expect(tester.takeException(), isNull);
    await chooseImportDropdown(
      tester,
      find.byKey(const Key('new-account-type')),
      '现金',
    );
    await revealImportWidget(
      tester,
      find.byKey(const Key('new-account-opening-date')),
    );
    await tester.enterText(
      find.byKey(const Key('new-account-opening-date')),
      '2026-02-30',
    );
    await pressImportWidget(
      tester,
      find.byKey(const Key('confirm-new-account')),
    );
    await waitForImportWidget(tester, find.textContaining('日期无效'));
    expect(find.textContaining('Invalid local date'), findsNothing);
    expect(tester.takeException(), isNull);
    await pressImportWidget(tester, find.text('取消').last);

    final categoryKey = ImportScenarioKey.category(
      ImportRowKind.expense,
      '日常',
      '新分类',
    );
    await pressImportWidget(
      tester,
      find.byKey(Key('map-category-new-$categoryKey')),
    );
    await waitForImportWidget(
      tester,
      find.byKey(const Key('new-category-name')),
    );
    expect(tester.takeException(), isNull);
    await pressImportWidget(tester, find.text('取消').last);

    await pressImportWidget(
      tester,
      find.byKey(const Key('wizard-save-preset')),
    );
    await waitForImportWidget(
      tester,
      find.byKey(const Key('wizard-preset-name-field')),
    );
    expect(tester.takeException(), isNull);
    await pressImportWidget(tester, find.text('取消').last);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'WeChat wizard adjudicates refund, fee split, multi-account split, single-side counterpart and manual pairing end to end',
    (tester) async {
      final accounts = (await tester.runAsync(seedWechatPlatformData))!;
      final file = (await tester.runAsync(
        () => writeTextFile(
          'wechat-special-ui.csv',
          _wechatUiCsv([
            _wechatUiRow(
              time: '2026-06-01 10:00:00',
              type: '商户消费',
              payment: '微信零钱',
              amount: '￥100.00',
              product: '包含手续费的商品',
              txNo: 'W-UI-FEE',
              merchantNo: 'M-UI-FEE',
            ),
            _wechatUiRow(
              time: '2026-06-01 11:00:00',
              type: '商户消费-退款',
              payment: '微信零钱',
              amount: '￥30.00',
              direction: '收入',
              status: '已全额退款',
              product: '退款商品',
              txNo: 'W-UI-REFUND',
              merchantNo: 'M-UI-REFUND',
            ),
            _wechatUiRow(
              time: '2026-06-01 12:00:00',
              type: '商户消费',
              payment: '微信零钱',
              amount: '￥20.00',
              status: '已关闭',
              txNo: 'W-UI-CLOSED',
              merchantNo: 'M-UI-CLOSED',
            ),
            _wechatUiRow(
              time: '2026-06-01 13:00:00',
              type: '未知中性类型',
              payment: '微信零钱',
              amount: '￥5.00',
              direction: '/',
              txNo: 'W-UI-NEUTRAL',
              merchantNo: 'M-UI-NEUTRAL',
            ),
            _wechatUiRow(
              time: '2026-06-01 14:00:00',
              type: '微信转账转出',
              payment: '招商银行(1234)',
              counterparty: '/',
              product: '/',
              amount: '￥50.00',
              direction: '/',
              status: '已转账',
              txNo: 'W-UI-SINGLE',
              merchantNo: 'M-UI-SINGLE',
              remark: '/',
            ),
            _wechatUiRow(
              time: '2026-06-01 15:00:00',
              type: '微信转账转出',
              payment: '招商银行(1234)',
              counterparty: '/',
              product: '/',
              amount: '￥50.00',
              direction: '/',
              status: '已转账',
              txNo: 'W-UI-PAIR-OUT',
              merchantNo: 'M-UI-PAIR-OUT',
              remark: '/',
            ),
            _wechatUiRow(
              time: '2026-06-01 15:00:00',
              type: '微信转账转入',
              payment: '微信零钱',
              counterparty: '/',
              product: '/',
              amount: '￥50.00',
              direction: '/',
              status: '已转账',
              txNo: 'W-UI-PAIR-IN',
              merchantNo: 'M-UI-PAIR-IN',
              remark: '/',
            ),
            _wechatUiRow(
              time: '2026-06-01 16:00:00',
              type: '商户消费',
              payment: '招商银行(1234)+微信零钱',
              amount: '￥100.00',
              product: '多账户支付',
              txNo: 'W-UI-SPLIT',
              merchantNo: 'M-UI-SPLIT',
            ),
          ]),
        ),
      ))!;
      adapter.nextFile = file;
      adapter.nextName = 'wechat-special-ui.csv';
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-card')),
      );
      expect(find.textContaining('微信支付 CSV · 官方 11 列表头'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-format')),
      );
      await revealImportWidget(
        tester,
        find.byKey(const Key('wizard-official-format-card')),
      );
      expect(find.textContaining('官方表头指纹：微信支付 CSV'), findsOneWidget);
      expect(find.textContaining('11 列：交易时间'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-timezone')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-timezone-override')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-parse-next')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-run-preflight')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('preflight-summary')),
      );
      expect(find.textContaining('待新建 1'), findsOneWidget);
      expect(find.textContaining('已阻断 5'), findsOneWidget);
      expect(find.textContaining('已排除 2'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-decisions')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('decision-filter-blocked')),
      );

      await pressImportWidget(
        tester,
        find.byKey(const Key('decision-fee-split-record:1')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('fee-split-amount')),
      );
      await tester.enterText(find.byKey(const Key('fee-split-amount')), '2.00');
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-fee-split')),
      );
      await waitForImportCondition(
        tester,
        () => find.byType(CustomScrollView).evaluate().isNotEmpty,
        reason: 'preflight rerun after fee split',
      );

      await pressImportWidget(
        tester,
        find.byKey(const Key('decision-payment-split-record:8')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('payment-split-account-0')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('payment-split-account-0')),
        '招商银行(1234) · CNY',
      );
      await tester.enterText(
        find.byKey(const Key('payment-split-amount-0')),
        '60.00',
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('payment-split-account-1')),
        '微信零钱 · CNY',
      );
      await tester.enterText(
        find.byKey(const Key('payment-split-amount-1')),
        '40.00',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-payment-split')),
      );
      await waitForImportCondition(
        tester,
        () => find.byType(CustomScrollView).evaluate().isNotEmpty,
        reason: 'preflight rerun after payment split',
      );

      await pressImportWidget(
        tester,
        find.byKey(const Key('decision-transfer-counter-record:5')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(Key('picker-option-${accounts.wallet}')),
      );
      await pressImportWidget(
        tester,
        find.byKey(Key('picker-option-${accounts.wallet}')),
      );
      await waitForImportCondition(
        tester,
        () => find.byType(CustomScrollView).evaluate().isNotEmpty,
        reason: 'preflight rerun after counterpart selection',
      );

      await pressImportWidget(
        tester,
        find.byKey(const Key('decision-manual-pair-record:6')),
      );
      await waitForImportWidget(tester, find.byKey(const Key('picker-search')));
      await pressImportWidget(
        tester,
        find.byKey(const Key('picker-option-record:7')),
      );
      await waitForImportWidget(tester, find.text('确认本行转账方向'));
      await pressImportWidget(tester, find.text('本行视为转出（付款方）').last);

      await waitForImportCondition(tester, () {
        final button = tester.widget<FilledButton>(
          find.byKey(const Key('wizard-next-confirm')),
        );
        return button.onPressed != null;
      }, reason: 'all special decisions resolved');
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-confirm')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-summary')),
      );
      expect(find.textContaining('计划逻辑交易 7 条'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-commit-confirm-check')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-submit-import')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-result-title')),
      );
      expect(find.textContaining('新建 7 条'), findsOneWidget);
      expect(find.textContaining('排除 2 条'), findsOneWidget);
      expect(await tester.runAsync(() => ledger.count('transactions')), 10);
      expect(await tester.runAsync(() => ledger.count('import_batches')), 1);
      expect(
        await tester.runAsync(() => ledger.count('transaction_import_links')),
        8,
      );
      expect(
        (await tester.runAsync(
          () => ledger.uow.run(
            (tx) async => (await tx.projection(accounts.bank))!.balanceMinor,
          ),
        ))!,
        84000,
      );
      expect(
        (await tester.runAsync(
          () => ledger.uow.run(
            (tx) async => (await tx.projection(accounts.wallet))!.balanceMinor,
          ),
        ))!,
        99000,
      );
      final audit = (await tester.runAsync(
        () => ledger.uow.run((tx) => auditLedger(tx)),
      ))!;
      expect(audit.isClean, isTrue);
    },
  );

  testWidgets(
    'Alipay GB18030 official web CSV is detected by header fingerprint, parsed, preflighted and committed with fee effect',
    (tester) async {
      await tester.runAsync(() async {
        await ledger.createAccount(
          name: '支付宝账户',
          currency: 'CNY',
          amount: 100000,
          openingTime: 1000,
        );
        final expenseRoot = await ledger.createCategory('支付宝支出');
        await ledger.createCategory('购物', parent: expenseRoot);
        final feeRoot = await ledger.createCategory('手续费');
        await ledger.createCategory('服务费', parent: feeRoot);
      });
      final csv = _alipayWebUiCsv([
        _alipayWebUiRow(
          tradeNo: 'A-UI-GBK-1',
          merchantNo: 'M-UI-GBK-1',
          fee: '1.50',
        ),
      ]);
      final file = (await tester.runAsync(
        () =>
            writeTextFile('alipay-gb18030.csv', '', bytes: gb18030.encode(csv)),
      ))!;
      adapter.nextFile = file;
      adapter.nextName = 'alipay-gb18030.csv';
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-encoding-card')),
      );
      await chooseImportDropdown(
        tester,
        find.byKey(const Key('wizard-encoding-select')),
        'GB18030',
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-decode-retry')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-sha256')),
      );
      expect(
        find.textContaining('GB18030 · 支付宝 CSV · 网页版 16 列表头'),
        findsOneWidget,
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-format')),
      );
      await revealImportWidget(
        tester,
        find.byKey(const Key('wizard-official-format-card')),
      );
      expect(find.textContaining('16 列：交易号'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-timezone')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-timezone-override')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-parse-next')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-run-preflight')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('preflight-summary')),
      );
      expect(find.textContaining('待新建 1'), findsOneWidget);
      expect(find.textContaining('逻辑交易 2'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-decisions')),
      );
      await waitForImportCondition(tester, () {
        final button = tester.widget<FilledButton>(
          find.byKey(const Key('wizard-next-confirm')),
        );
        return button.onPressed != null;
      }, reason: 'Alipay fee split ready to commit');
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-confirm')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-commit-confirm-check')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-submit-import')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-result-title')),
      );
      expect(find.textContaining('新建 2 条'), findsOneWidget);
      expect(await tester.runAsync(() => ledger.count('transactions')), 4);
      expect(
        await tester.runAsync(() => ledger.count('transaction_import_links')),
        2,
      );
      final account = (await tester.runAsync(
        () => ledger.uow.run((tx) async {
          final accounts = await tx.accounts();
          return accounts.where((item) => item.details.name == '支付宝账户').single;
        }),
      ))!;
      expect(
        (await tester.runAsync(
          () => ledger.uow.run(
            (tx) async => (await tx.projection(account.id))!.balanceMinor,
          ),
        ))!,
        89850,
      );
      final audit = (await tester.runAsync(
        () => ledger.uow.run((tx) => auditLedger(tx)),
      ))!;
      expect(audit.isClean, isTrue);
    },
  );

  testWidgets(
    'WeChat duplicate issuer numbers show a conflict card and commit after explicit exclusion',
    (tester) async {
      final accounts = (await tester.runAsync(seedWechatPlatformData))!;
      final file = (await tester.runAsync(
        () => writeTextFile(
          'wechat-conflict.csv',
          _wechatUiCsv([
            _wechatUiRow(
              time: '2026-06-01 10:00:00',
              type: '商户消费',
              payment: '微信零钱',
              amount: '￥10.00',
              txNo: 'W-UI-DUP',
              merchantNo: 'M-UI-DUP-1',
              product: '冲突一',
            ),
            _wechatUiRow(
              time: '2026-06-01 10:01:00',
              type: '商户消费',
              payment: '微信零钱',
              amount: '￥20.00',
              txNo: 'W-UI-DUP',
              merchantNo: 'M-UI-DUP-2',
              product: '冲突二',
            ),
            _wechatUiRow(
              time: '2026-06-01 10:02:00',
              type: '商户消费',
              payment: '微信零钱',
              amount: '￥30.00',
              txNo: 'W-UI-UNIQUE',
              merchantNo: 'M-UI-UNIQUE',
              product: '正常消费',
            ),
          ]),
        ),
      ))!;
      adapter.nextFile = file;
      adapter.nextName = 'wechat-conflict.csv';
      await showApp(tester);
      await pressImportWidget(
        tester,
        find.byKey(const Key('open-import-wizard')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-pick-file')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-file-card')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-format')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-confirm-timezone')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('confirm-timezone-override')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-parse-next')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-mapping-search')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-run-preflight')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('preflight-summary')),
      );
      expect(find.textContaining('待新建 1'), findsOneWidget);
      expect(find.textContaining('已阻断 2'), findsOneWidget);
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-decisions')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('decision-filter-blocked')),
      );
      await revealImportWidget(
        tester,
        find.byKey(const Key('decision-row-record:1')),
      );
      expect(find.text('同号冲突'), findsWidgets);
      expect(find.textContaining('同一发行方交易号在本文件中异常重复'), findsWidgets);
      await pressImportWidget(
        tester,
        find.byKey(const Key('decision-toggle-exclude-record:1')),
      );
      await waitForImportCondition(tester, () {
        final button = tester.widget<FilledButton>(
          find.byKey(const Key('wizard-next-confirm')),
        );
        return button.onPressed != null;
      }, reason: 'duplicate conflict resolved by exclusion');
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-next-confirm')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-commit-confirm-check')),
      );
      await pressImportWidget(
        tester,
        find.byKey(const Key('wizard-submit-import')),
      );
      await waitForImportWidget(
        tester,
        find.byKey(const Key('wizard-result-title')),
      );
      expect(find.textContaining('新建 2 条'), findsOneWidget);
      expect(find.textContaining('排除 1 条'), findsOneWidget);
      expect(await tester.runAsync(() => ledger.count('transactions')), 5);
      expect(
        await tester.runAsync(() => ledger.count('transaction_import_links')),
        2,
      );
      expect(
        (await tester.runAsync(
          () => ledger.uow.run(
            (tx) async => (await tx.projection(accounts.wallet))!.balanceMinor,
          ),
        ))!,
        95000,
      );
      expect(
        (await tester.runAsync(() => ledger.uow.run((tx) => auditLedger(tx))))!
            .isClean,
        isTrue,
      );
    },
  );

  testWidgets(
    'WeChat special decision cards and fee/split/pair dialogs fit 360x800 at 2.5x in light and dark themes',
    (tester) async {
      await tester.runAsync(seedWechatPlatformData);
      final file = (await tester.runAsync(
        () => writeTextFile(
          'wechat-large-special.csv',
          _wechatUiCsv([
            _wechatUiRow(
              time: '2026-06-01 10:00:00',
              type: '商户消费',
              payment: '微信零钱',
              amount: '￥100.00',
              product: '包含手续费的商品',
              txNo: 'W-LARGE-FEE',
              merchantNo: 'M-LARGE-FEE',
            ),
            _wechatUiRow(
              time: '2026-06-01 11:00:00',
              type: '商户消费',
              payment: '招商银行(1234)+微信零钱',
              amount: '￥100.00',
              product: '多账户支付',
              txNo: 'W-LARGE-SPLIT',
              merchantNo: 'M-LARGE-SPLIT',
            ),
            _wechatUiRow(
              time: '2026-06-01 12:00:00',
              type: '微信转账转出',
              payment: '招商银行(1234)',
              counterparty: '/',
              product: '/',
              amount: '￥50.00',
              direction: '/',
              status: '已转账',
              txNo: 'W-LARGE-SINGLE',
              merchantNo: 'M-LARGE-SINGLE',
              remark: '/',
            ),
            _wechatUiRow(
              time: '2026-06-01 13:00:00',
              type: '微信转账转出',
              payment: '招商银行(1234)',
              counterparty: '/',
              product: '/',
              amount: '￥50.00',
              direction: '/',
              status: '已转账',
              txNo: 'W-LARGE-PAIR-OUT',
              merchantNo: 'M-LARGE-PAIR-OUT',
              remark: '/',
            ),
            _wechatUiRow(
              time: '2026-06-01 13:00:00',
              type: '微信转账转入',
              payment: '微信零钱',
              counterparty: '/',
              product: '/',
              amount: '￥50.00',
              direction: '/',
              status: '已转账',
              txNo: 'W-LARGE-PAIR-IN',
              merchantNo: 'M-LARGE-PAIR-IN',
              remark: '/',
            ),
            _wechatUiRow(
              time: '2026-06-01 14:00:00',
              type: '未知中性类型',
              payment: '微信零钱',
              amount: '￥5.00',
              direction: '/',
              txNo: 'W-LARGE-NEUTRAL',
              merchantNo: 'M-LARGE-NEUTRAL',
            ),
          ]),
        ),
      ))!;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });
      await showApp(tester);

      for (final brightness in [Brightness.light, Brightness.dark]) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await settleImportUi(tester);
        await go(tester, '/settings/data');
        await go(tester, '/settings/data/import');
        adapter.nextFile = file;
        adapter.nextName = 'wechat-large-special.csv';
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-pick-file')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('wizard-file-card')),
        );
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-next-format')),
        );
        await revealImportWidget(
          tester,
          find.byKey(const Key('wizard-official-format-card')),
        );
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-confirm-timezone')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('confirm-timezone-override')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-parse-next')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('wizard-mapping-search')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-run-preflight')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('preflight-summary')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('wizard-next-decisions')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('decision-filter-blocked')),
        );

        await revealImportWidget(
          tester,
          find.byKey(const Key('decision-row-record:1')),
        );
        expect(find.text('总额含手续费待拆分'), findsWidgets);
        expect(tester.takeException(), isNull);
        await pressImportWidget(
          tester,
          find.byKey(const Key('decision-fee-split-record:1')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('fee-split-amount')),
        );
        await revealImportWidget(
          tester,
          find.byKey(const Key('confirm-fee-split')),
        );
        expect(tester.takeException(), isNull);
        if (brightness == Brightness.light) {
          await tester.enterText(
            find.byKey(const Key('fee-split-amount')),
            '2.00',
          );
          await pressImportWidget(
            tester,
            find.byKey(const Key('confirm-fee-split')),
          );
          await waitForImportCondition(
            tester,
            () => find.byType(CustomScrollView).evaluate().isNotEmpty,
            reason: 'preflight rerun after fee split at 2.5x',
          );
        } else {
          await pressImportWidget(tester, find.text('取消').last);
        }
        expect(tester.takeException(), isNull);

        await pressImportWidget(
          tester,
          find.byKey(const Key('decision-payment-split-record:2')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('payment-split-account-0')),
        );
        await revealImportWidget(
          tester,
          find.byKey(const Key('confirm-payment-split')),
        );
        expect(tester.takeException(), isNull);
        await pressImportWidget(tester, find.text('取消').last);
        expect(tester.takeException(), isNull);

        await pressImportWidget(
          tester,
          find.byKey(const Key('decision-transfer-counter-record:3')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('picker-search')),
        );
        expect(tester.takeException(), isNull);
        await pressImportWidget(tester, find.byKey(const Key('picker-close')));

        await pressImportWidget(
          tester,
          find.byKey(const Key('decision-manual-pair-record:4')),
        );
        await waitForImportWidget(
          tester,
          find.byKey(const Key('picker-search')),
        );
        await pressImportWidget(
          tester,
          find.byKey(const Key('picker-option-record:5')),
        );
        await waitForImportWidget(tester, find.text('确认本行转账方向'));
        await revealImportWidget(tester, find.text('本行视为转出（付款方）').last);
        expect(tester.takeException(), isNull);
        await pressImportWidget(tester, find.byKey(const Key('picker-close')));

        if (brightness == Brightness.light) {
          await pressImportWidget(
            tester,
            find.byKey(const Key('decision-filter-excluded')),
          );
          await revealImportWidget(
            tester,
            find.byKey(const Key('decision-row-record:6')),
          );
          expect(find.text('中性/不计收支排除'), findsWidgets);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
}
