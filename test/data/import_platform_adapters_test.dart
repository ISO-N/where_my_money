import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/import/chinese_codec_text_decoder.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/import_platform_csv_parser.dart';

import '../support/import_harness.dart';
import '../support/ledger_harness.dart';

const _wechatHeader = [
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

const _alipayWebHeader = [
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

const _alipayAppHeader = [
  '交易时间',
  '交易分类',
  '交易对方',
  '对方账号',
  '商品说明',
  '收/支',
  '金额',
  '收/付款方式',
  '交易状态',
  '交易订单号',
  '商家订单号',
  '备注',
];

List<String> _wechatRow({
  String time = '2026-06-01 12:00:00',
  String type = '商户消费',
  String counterparty = '测试商户',
  String product = '商品',
  String direction = '支出',
  String amount = '￥100.00',
  String payment = '微信零钱',
  String status = '支付成功',
  required String txNo,
  String merchantNo = 'M-1',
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

List<String> _alipayWebRow({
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
  required String tradeNo,
  String merchantNo = 'MW-1',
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

List<String> _alipayAppRow({
  String time = '2026-06-01 12:00:00',
  String category = '餐饮美食',
  String counterparty = '测试商户',
  String product = '商品',
  String direction = '支出',
  String amount = '100.00',
  String payment = '支付宝账户',
  String status = '支付成功',
  String remark = '',
  required String orderNo,
  String merchantNo = 'MA-1',
}) => [
  time,
  category,
  counterparty,
  'merchant@example.com',
  product,
  direction,
  amount,
  payment,
  status,
  orderNo,
  merchantNo,
  remark,
];

String _csvRow(Iterable<String> cells) => cells.map(_csvCell).join(',');

String _csvCell(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _wechatDocument(List<List<String>> rows) => [
  '微信支付账单明细',
  '微信昵称：[测试用户]',
  '起始时间：[2026-06-01 00:00:00] 终止时间：[2026-06-30 23:59:59]',
  '',
  '----------------------微信支付账单明细列表--------------------',
  _csvRow(_wechatHeader),
  for (final row in rows) _csvRow(row),
  '-' * 80,
].join('\r\n');

String _alipayWebDocument(List<List<String>> rows) => [
  '支付宝交易记录明细查询',
  '账号:[test@example.com]',
  '起始日期:[2026-06-01 00:00:00]    终止日期:[2026-06-30 23:59:59]',
  '---------------------------------交易记录明细列表------------------------------------',
  _csvRow(_alipayWebHeader),
  for (final row in rows) _csvRow(row),
  '-' * 80,
].join('\r\n');

String _alipayAppDocument(List<List<String>> rows) => [
  '-' * 80,
  '导出信息：',
  '姓名：测试用户',
  '支付宝账户：test@example.com',
  '------------------------支付宝（中国）网络技术有限公司  电子客户回单------------------------',
  _csvRow(_alipayAppHeader),
  for (final row in rows) _csvRow(row),
].join('\r\n');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late ImportHarness h;

  setUp(() async {
    h = ImportHarness();
    await h.initialize();
  });

  tearDown(() => h.dispose());

  test('official header fingerprints skip metadata and support BOM, GBK, GB18030 while rejecting unknown or container files', () async {
    final wechat = await h.parseText(
      'wechat.csv',
      _wechatDocument([
        _wechatRow(txNo: 'W-1', merchantNo: 'MW-1', product: '咖啡'),
      ]),
      bom: true,
    );
    expect(wechat.format, ImportSourceFormat.wechatPayCsvV1);
    expect(wechat.encoding, ImportTextEncoding.utf8);
    expect(wechat.timezoneName, 'Asia/Shanghai');
    final wechatRow = wechat.rows.single;
    expect(wechatRow.strongSourceNamespace, 'wechat.pay.csv.v1.transaction');
    expect(wechatRow.strongSourceId, 'W-1');
    expect(wechatRow.localDateTime!.year, 2026);
    expect(wechatRow.timezoneRequiresConfirmation, isTrue);

    final alipayWebText = _alipayWebDocument([
      _alipayWebRow(tradeNo: 'A-1', merchantNo: 'MA-1'),
    ]);
    final gb18030Path = await h.writeText(
      'alipay-gb18030.csv',
      alipayWebText,
      gb18030: true,
    );
    final selectionRequired = await h.importer.parseFile(
      privateFilePath: gb18030Path,
      displayName: 'alipay-gb18030.csv',
    );
    expect(failure(selectionRequired), isA<ImportEncodingSelectionRequired>());
    final gb18030 = success(
      await h.importer.parseFile(
        privateFilePath: gb18030Path,
        displayName: 'alipay-gb18030.csv',
        encoding: ImportTextEncoding.gb18030,
      ),
    );
    expect(gb18030.format, ImportSourceFormat.alipayWebCsvV1);
    expect(gb18030.encoding, ImportTextEncoding.gb18030);
    expect(gb18030.rows.single.strongSourceId, 'A-1');

    final gbkPath = await h.writeText(
      'alipay-gbk.csv',
      alipayWebText,
      gbk: true,
    );
    final gbk = success(
      await h.importer.parseFile(
        privateFilePath: gbkPath,
        displayName: 'alipay-gbk.csv',
        encoding: ImportTextEncoding.gbk,
      ),
    );
    expect(gbk.format, ImportSourceFormat.alipayWebCsvV1);
    expect(gbk.encoding, ImportTextEncoding.gbk);

    final alipayApp = await h.parseText(
      'alipay-app.csv',
      _alipayAppDocument([
        _alipayAppRow(orderNo: 'APP-1', merchantNo: 'MAPP-1'),
      ]),
    );
    expect(alipayApp.format, ImportSourceFormat.alipayAppCsvV1);
    expect(
      alipayApp.rows.single.strongSourceNamespace,
      'alipay.app.csv.v1.trade',
    );

    final legacyApp = await h.parseText(
      'alipay-app-legacy.csv',
      [
        '支付宝（中国）网络技术有限公司  电子客户回单',
        _csvRow(alipayAppCsvHeaderV1Legacy),
        _csvRow([
          '2026-06-01 12:00:00',
          '餐饮美食',
          '测试商户',
          'merchant@example.com',
          '商品',
          '支出',
          '12.00',
          '支付宝账户',
          '支付成功',
          'A-LEGACY-1',
          'M-LEGACY-1',
          '',
        ]),
      ].join('\r\n'),
    );
    expect(legacyApp.format, ImportSourceFormat.alipayAppCsvV1);
    expect(legacyApp.rows.single.strongSourceId, 'A-LEGACY-1');

    final webFallback = await h.parseText(
      'alipay-web-merchant.csv',
      _alipayWebDocument([
        _alipayWebRow(tradeNo: '/', merchantNo: 'MW-FALLBACK'),
      ]),
    );
    expect(
      webFallback.rows.single.strongSourceNamespace,
      'alipay.web.csv.v1.merchant',
    );

    final unknown = await h.importer.parseFile(
      privateFilePath: await h.writeText('unknown.csv', 'foo,bar\r\n1,2'),
      displayName: 'unknown.csv',
    );
    expect(failure(unknown), isA<ImportFormatFailure>());
    final missingColumnHeader = _wechatHeader.toList()..removeAt(9);
    final missingColumn = await h.importer.parseFile(
      privateFilePath: await h.writeText(
        'missing-column.csv',
        '${_csvRow(missingColumnHeader)}\r\n${_csvRow(_wechatRow(txNo: 'W-2'))}',
      ),
      displayName: 'missing-column.csv',
    );
    expect(failure(missingColumn), isA<ImportFormatFailure>());

    const decoder = ChineseCodecTextDecoder();
    expect(
      () => decoder.decode(
        Uint8List.fromList(utf8.encode('%PDF-1.7\nencrypted')),
      ),
      throwsA(isA<ImportFormatFailure>()),
    );
    expect(
      () => decoder.decode(
        Uint8List.fromList([0x50, 0x4b, 0x03, 0x04, 0, 0, 0, 0]),
      ),
      throwsA(isA<ImportFormatFailure>()),
    );
    expect(
      () => decoder.decode(
        Uint8List.fromList(utf8.encode('-----BEGIN PGP MESSAGE-----\nabc')),
      ),
      throwsA(isA<ImportFormatFailure>()),
    );
    for (final name in const [
      'encrypted.pdf',
      'statement.xlsx',
      'statement.xls',
      'bundle.zip',
    ]) {
      final rejected = await h.importer.parseFile(
        privateFilePath: await h.writeText(name, 'not a csv'),
        displayName: name,
      );
      expect(failure(rejected), isA<ImportFormatFailure>(), reason: name);
    }
  });

  test('WeChat refunds use negative expense, non-posted and neutral rows are excluded, and revert restores balances', () async {
    final wallet = await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 10000,
      openingTime: 1000,
    );
    final expenseParent = await h.ledger.createCategory('微信支付支出');
    await h.ledger.createCategory('商户消费', parent: expenseParent);
    await h.ledger.createCategory('商户消费-退款', parent: expenseParent);
    final document = await h.parseText(
      'refund.csv',
      _wechatDocument([
        _wechatRow(
          type: '商户消费',
          direction: '支出',
          amount: '￥100.00',
          status: '支付成功',
          txNo: 'W-BUY-1',
          merchantNo: 'M-BUY-1',
        ),
        _wechatRow(
          type: '商户消费-退款',
          direction: '收入',
          amount: '￥30.00',
          status: '已全额退款',
          txNo: 'W-REFUND-1',
          merchantNo: 'M-REFUND-1',
        ),
        _wechatRow(
          type: '商户消费',
          direction: '支出',
          amount: '￥20.00',
          status: '已关闭',
          txNo: 'W-CLOSED-1',
          merchantNo: 'M-CLOSED-1',
        ),
        _wechatRow(
          type: '未知中性类型',
          direction: '/',
          amount: '￥5.00',
          status: '支付成功',
          txNo: 'W-NEUTRAL-1',
          merchantNo: 'M-NEUTRAL-1',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final mapping = suggestion.mapping.copyWith(timezoneConfirmed: true);
    final preflight = success(await h.importer.preflight(document, mapping));
    expect(preflight.summary.readyCreate, 2);
    expect(preflight.summary.excluded, 2);
    expect(preflight.rows[1].amountMinor, -3000);
    expect(
      preflight.rows[1].specialKinds,
      contains(ImportRowSpecialKind.refund),
    );
    expect(preflight.rows[2].action, ImportRowAction.excluded);
    expect(preflight.rows[2].reason, contains('默认排除'));
    expect(preflight.rows[3].action, ImportRowAction.excluded);
    expect(preflight.rows[3].reason, contains('无法归属'));

    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: mapping,
          expectedPlanToken: preflight.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(2));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wallet))!.balanceMinor,
      ),
      3000,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.auditSnapshot())).issues,
      isEmpty,
    );

    final revertPreview = success(
      await h.importer.previewRevert(committed.batch.id),
    );
    expect(revertPreview.canRevert, isTrue);
    final reverted = success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: committed.batch.id,
          expectedBatchRevision: revertPreview.batch.metadata.revision,
          expectedTransactionRevisions:
              revertPreview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(reverted.revertedTransactionIds, hasLength(2));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wallet))!.balanceMinor,
      ),
      10000,
    );
  });

  test('WeChat income reversal remains negative income while waiting, processing and neutral rows are excluded with reasons', () async {
    final wallet = await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('微信支付收入', '收入冲销', kind: CategoryKind.income);
    final document = await h.parseText(
      'wechat-reversal.csv',
      _wechatDocument([
        _wechatRow(
          type: '收入冲销',
          product: '收入冲销',
          direction: '收入',
          amount: '￥25.00',
          status: '退款成功',
          txNo: 'W-REV-1',
          merchantNo: 'M-REV-1',
        ),
        _wechatRow(
          type: '商户消费',
          amount: '￥10.00',
          status: '等待确认收货',
          txNo: 'W-WAIT-1',
          merchantNo: 'M-WAIT-1',
        ),
        _wechatRow(
          type: '商户消费',
          amount: '￥11.00',
          status: '处理中',
          txNo: 'W-PROC-1',
          merchantNo: 'M-PROC-1',
        ),
        _wechatRow(
          type: '未知中性类型',
          direction: '/',
          amount: '￥12.00',
          status: '支付成功',
          txNo: 'W-NEUTRAL-2',
          merchantNo: 'M-NEUTRAL-2',
        ),
      ]),
    );
    final mapping = success(await h.importer.suggestMapping(document)).mapping
        .copyWith(timezoneConfirmed: true);
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.rows[0].action, ImportRowAction.readyCreate);
    expect(report.rows[0].effectiveEffects.single.kind, ImportRowKind.income);
    expect(report.rows[0].amountMinor, -2500);
    expect(report.rows[0].specialKinds, contains(ImportRowSpecialKind.refund));
    for (final index in const [1, 2]) {
      expect(report.rows[index].action, ImportRowAction.excluded);
      expect(report.rows[index].reason, contains('默认排除'));
      expect(
        report.rows[index].specialKinds,
        contains(ImportRowSpecialKind.nonPostedExcluded),
      );
    }
    expect(report.rows[3].action, ImportRowAction.excluded);
    expect(
      report.rows[3].specialKinds,
      contains(ImportRowSpecialKind.neutralExcluded),
    );
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: mapping,
          expectedPlanToken: report.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(1));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wallet))!.balanceMinor,
      ),
      97500,
    );
    expect((await h.ledger.uow.run((tx) => auditLedger(tx))).isClean, isTrue);
  });

  test('Alipay web refunds use negative expense and exact successful-refund fields create independent refund effects', () async {
    final alipay = await h.ledger.createAccount(
      name: '支付宝账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('支付宝支出', '购物');
    final document = await h.parseText(
      'alipay-refunds.csv',
      _alipayWebDocument([
        _alipayWebRow(
          tradeNo: 'A-REF-1',
          merchantNo: 'MR-1',
          product: '商品-退款',
          direction: '不计收支',
          amount: '30.00',
          status: '退款成功',
          refund: '30.00',
        ),
        _alipayWebRow(
          tradeNo: 'A-PART-1',
          merchantNo: 'MP-1',
          amount: '100.00',
          status: '交易成功',
          refund: '20.00',
        ),
        _alipayWebRow(
          tradeNo: 'A-TAX-1',
          merchantNo: 'MT-1',
          direction: '收入',
          amount: '10.00',
          status: '退税成功',
        ),
      ]),
    );
    final mapping = success(await h.importer.suggestMapping(document)).mapping
        .copyWith(timezoneConfirmed: true);
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.rows[0].action, ImportRowAction.readyCreate);
    expect(report.rows[0].effectiveEffects.single.kind, ImportRowKind.expense);
    expect(report.rows[0].amountMinor, -3000);
    expect(report.rows[0].specialKinds, contains(ImportRowSpecialKind.refund));
    expect(report.rows[1].action, ImportRowAction.readyCreate);
    expect(
      report.rows[1].effectiveEffects
          .map((effect) => (effect.effectKey, effect.amountMinor))
          .toList(),
      [('main', 10000), ('refund', -2000)],
    );
    expect(report.rows[2].action, ImportRowAction.readyCreate);
    expect(report.rows[2].effectiveEffects.single.kind, ImportRowKind.expense);
    expect(report.rows[2].amountMinor, -1000);
    expect(report.rows[2].specialKinds, contains(ImportRowSpecialKind.refund));
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: mapping,
          expectedPlanToken: report.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(4));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(alipay))!.balanceMinor,
      ),
      96000,
    );
    expect((await h.ledger.uow.run((tx) => auditLedger(tx))).isClean, isTrue);
  });

  test('closed, waiting and processing Alipay rows and unattributable neutral transactions are excluded without zero records', () async {
    await h.ledger.createAccount(
      name: '支付宝账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('支付宝支出', '购物');
    final document = await h.parseText(
      'alipay-statuses.csv',
      _alipayAppDocument([
        _alipayAppRow(orderNo: 'A-CLOSED', status: '交易关闭'),
        _alipayAppRow(orderNo: 'A-WAIT', status: '等待确认收货'),
        _alipayAppRow(orderNo: 'A-PROC', status: '处理中'),
        _alipayAppRow(orderNo: 'A-ZERO', amount: '0.00', status: '支付成功'),
        _alipayAppRow(
          orderNo: 'A-FUND',
          category: '投资理财',
          product: '基金买入',
          direction: '不计收支',
          status: '交易成功',
        ),
        _alipayAppRow(
          orderNo: 'A-UNKNOWN',
          product: '未知不计收支',
          direction: '不计收支',
          status: '交易成功',
        ),
      ]),
    );
    final mapping = success(await h.importer.suggestMapping(document)).mapping
        .copyWith(timezoneConfirmed: true);
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.summary.excluded, 6);
    expect(report.summary.readyCreate, 0);
    for (final row in report.rows) {
      expect(row.action, ImportRowAction.excluded);
      expect(row.reason, isNotEmpty);
    }
    expect(
      report.rows
          .take(3)
          .every(
            (row) => row.specialKinds.contains(
              ImportRowSpecialKind.nonPostedExcluded,
            ),
          ),
      isTrue,
    );
    expect(report.rows[3].reason, contains('金额为 0.00'));
    expect(
      report.rows
          .skip(4)
          .every(
            (row) =>
                row.specialKinds.contains(ImportRowSpecialKind.neutralExcluded),
          ),
      isTrue,
    );
  });

  test('issuer-linked transfer sides merge into one row with two links; no-link equal rows stay unpaired; single-side supports explicit counterpart', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final wallet = await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 0,
      openingTime: 1000,
    );
    await h.createCategoryPath('转账', '微信转账转出', kind: CategoryKind.transfer);

    List<String> outRow(String txNo, String merchantNo) => _wechatRow(
      type: '微信转账转出',
      payment: '招商银行(1234)',
      counterparty: '/',
      product: '/',
      direction: '/',
      amount: '￥50.00',
      status: '已转账',
      txNo: txNo,
      merchantNo: merchantNo,
      remark: '/',
    );
    List<String> inRow(String txNo, String merchantNo) => _wechatRow(
      type: '微信转账转入',
      payment: '微信零钱',
      counterparty: '/',
      product: '/',
      direction: '/',
      amount: '￥50.00',
      status: '已转账',
      txNo: txNo,
      merchantNo: merchantNo,
      remark: '/',
    );

    final linkedDoc = await h.parseText(
      'linked.csv',
      _wechatDocument([
        outRow('W-OUT-1', 'LINK-001'),
        inRow('W-IN-1', 'LINK-001'),
      ]),
    );
    final linkedSuggestion = success(
      await h.importer.suggestMapping(linkedDoc),
    );
    final linkedMapping = linkedSuggestion.mapping.copyWith(
      timezoneConfirmed: true,
    );
    final linkedPreflight = success(
      await h.importer.preflight(linkedDoc, linkedMapping),
    );
    expect(linkedPreflight.summary.readyCreate, 2);
    expect(linkedPreflight.rows[0].action, ImportRowAction.readyCreate);
    expect(linkedPreflight.rows[1].action, ImportRowAction.readyCreate);
    expect(
      linkedPreflight.rows[0].effectiveEffects.single.transactionGroupKey,
      isNotNull,
    );
    expect(
      linkedPreflight.rows[0].effectiveEffects.single.transactionGroupKey,
      linkedPreflight.rows[1].effectiveEffects.single.transactionGroupKey,
    );
    final linkedCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: linkedDoc,
          mapping: linkedMapping,
          expectedPlanToken: linkedPreflight.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(linkedCommit.createdTransactionIds, hasLength(1));
    expect(linkedCommit.linkedTransactionIds, isEmpty);
    expect(linkedCommit.batch.createdTransactionCount, 1);
    final transferId = linkedCommit.createdTransactionIds.single;
    final links = await h.ledger.uow.run(
      (tx) => tx.importLinksForTransaction(transferId),
    );
    expect(links, hasLength(2));
    expect(links.map((link) => link.transactionId).toSet(), {transferId});
    expect(links.where((link) => link.createdTransaction), hasLength(1));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(bank))!.balanceMinor,
      ),
      95000,
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wallet))!.balanceMinor,
      ),
      5000,
    );

    final unpairedDoc = await h.parseText(
      'unpaired.csv',
      _wechatDocument([outRow('W-OUT-2', 'ONE-2'), inRow('W-IN-2', 'TWO-2')]),
    );
    final unpairedMapping = success(
      await h.importer.suggestMapping(unpairedDoc),
    ).mapping.copyWith(timezoneConfirmed: true);
    final unpairedPreflight = success(
      await h.importer.preflight(unpairedDoc, unpairedMapping),
    );
    expect(unpairedPreflight.summary.blocked, 2);
    expect(
      unpairedPreflight.rows
          .expand((row) => row.issues)
          .map((issue) => issue.code),
      contains('transfer_counterparty_required'),
    );
    expect(
      unpairedPreflight.rows
          .map((row) => row.effectiveEffects.single.transactionGroupKey)
          .whereType<String>()
          .toSet(),
      isEmpty,
    );

    final singleDoc = await h.parseText(
      'single.csv',
      _wechatDocument([
        _wechatRow(
          time: '2026-06-02 12:00:00',
          type: '微信转账转出',
          payment: '招商银行(1234)',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥50.00',
          status: '已转账',
          txNo: 'W-OUT-3',
          merchantNo: 'SINGLE-3',
          remark: '/',
        ),
      ]),
    );
    final singleSuggestion = success(
      await h.importer.suggestMapping(singleDoc),
    );
    final singleMapping = singleSuggestion.mapping.copyWith(
      timezoneConfirmed: true,
      transferCounterAccountMappings: {singleDoc.rows.single.rowKey: wallet},
    );
    final singlePreflight = success(
      await h.importer.preflight(singleDoc, singleMapping),
    );
    expect(singlePreflight.summary.readyCreate, 1);
    final singleCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: singleDoc,
          mapping: singleMapping,
          expectedPlanToken: singlePreflight.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    final singleTx = await h.ledger.uow.run(
      (tx) => tx.transaction(singleCommit.createdTransactionIds.single),
    );
    expect(singleTx!.details.kind, TransactionKind.transfer);
    expect(singleTx.details.accountId, bank);
    expect(singleTx.details.counterAccountId, wallet);
    expect(singleTx.details.amountMinor, 5000);
    expect(singleTx.details.counterAmountMinor, 5000);
  });

  test('incoming single-side transfer with explicit counterpart debits the selected account and credits the known account', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final wallet = await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('转账', '微信转账转入', kind: CategoryKind.transfer);
    final document = await h.parseText(
      'incoming-single.csv',
      _wechatDocument([
        _wechatRow(
          type: '微信转账转入',
          payment: '微信零钱',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥50.00',
          status: '已转账',
          txNo: 'W-IN-ONLY',
          merchantNo: 'M-IN-ONLY',
          remark: '/',
        ),
      ]),
    );
    final draft = document.rows.single;
    expect(draft.isTransferSideRecord, isTrue);
    expect(draft.transferSide, ImportTransferSide.incoming);
    final mapping = success(await h.importer.suggestMapping(document)).mapping
        .copyWith(
          timezoneConfirmed: true,
          transferCounterAccountMappings: {draft.rowKey: bank},
        );
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.rows.single.action, ImportRowAction.readyCreate);
    expect(
      report.rows.single.specialKinds,
      contains(ImportRowSpecialKind.transferSingleSide),
    );
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: mapping,
          expectedPlanToken: report.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    final transaction = await h.ledger.uow.run(
      (tx) => tx.transaction(committed.createdTransactionIds.single),
    );
    expect(transaction!.details.kind, TransactionKind.transfer);
    expect(transaction.details.accountId, bank);
    expect(transaction.details.counterAccountId, wallet);
    expect(transaction.details.amountMinor, 5000);
    expect(transaction.details.counterAmountMinor, 5000);
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(bank))!.balanceMinor,
      ),
      95000,
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wallet))!.balanceMinor,
      ),
      105000,
    );
  });

  test('single official transfer rows with both parties mapped commit as one transfer and block when either side is unmapped', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final wechatWallet = await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 0,
      openingTime: 1000,
    );
    final alipay = await h.ledger.createAccount(
      name: '支付宝账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final transferRoot = await h.ledger.createCategory(
      '转账',
      kind: CategoryKind.transfer,
    );
    await h.ledger.createCategory(
      '零钱充值',
      parent: transferRoot,
      kind: CategoryKind.transfer,
    );
    await h.ledger.createCategory(
      '充值',
      parent: transferRoot,
      kind: CategoryKind.transfer,
    );

    final wechatDoc = await h.parseText(
      'wechat-full-transfer.csv',
      _wechatDocument([
        _wechatRow(
          type: '零钱充值',
          payment: '招商银行(1234)',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥50.00',
          status: '充值成功',
          txNo: 'W-FULL-1',
          merchantNo: 'M-FULL-1',
          remark: '/',
        ),
      ]),
    );
    expect(wechatDoc.rows.single.counterCurrencyCode, 'CNY');
    expect(wechatDoc.rows.single.counterAmountMinor, 5000);
    final wechatMapping = success(await h.importer.suggestMapping(wechatDoc))
        .mapping
        .copyWith(timezoneConfirmed: true);
    for (final missing in const ['招商银行(1234)', '微信零钱']) {
      final unmapped = wechatMapping.copyWith(
        accountMappings: {...wechatMapping.accountMappings}
          ..remove(ImportScenarioKey.account(missing, 'CNY')),
      );
      final blocked = success(await h.importer.preflight(wechatDoc, unmapped));
      expect(
        blocked.rows.single.action,
        ImportRowAction.blocked,
        reason: missing,
      );
      expect(
        blocked.rows.single.issues.map((issue) => issue.code),
        contains('account_mapping_required'),
        reason: missing,
      );
    }

    final wechatReport = success(
      await h.importer.preflight(wechatDoc, wechatMapping),
    );
    expect(wechatReport.rows.single.action, ImportRowAction.readyCreate);
    final wechatCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: wechatDoc,
          mapping: wechatMapping,
          expectedPlanToken: wechatReport.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    final wechatTx = await h.ledger.uow.run(
      (tx) => tx.transaction(wechatCommit.createdTransactionIds.single),
    );
    expect(wechatTx!.details.kind, TransactionKind.transfer);
    expect(wechatTx.details.accountId, bank);
    expect(wechatTx.details.counterAccountId, wechatWallet);
    expect(wechatTx.details.amountMinor, 5000);
    expect(wechatTx.details.counterAmountMinor, 5000);

    final alipayDoc = await h.parseText(
      'alipay-full-transfer.csv',
      _alipayWebDocument([
        _alipayWebRow(
          tradeNo: 'A-FULL-1',
          merchantNo: 'MA-FULL-1',
          type: '充值',
          counterparty: '招商银行(1234)',
          product: '充值-招商银行(1234)',
          direction: '不计收支',
          amount: '60.00',
        ),
      ]),
    );
    final alipayMapping = success(await h.importer.suggestMapping(alipayDoc))
        .mapping
        .copyWith(timezoneConfirmed: true);
    final alipayReport = success(
      await h.importer.preflight(alipayDoc, alipayMapping),
    );
    expect(alipayReport.rows.single.action, ImportRowAction.readyCreate);
    final alipayCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: alipayDoc,
          mapping: alipayMapping,
          expectedPlanToken: alipayReport.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    final alipayTx = await h.ledger.uow.run(
      (tx) => tx.transaction(alipayCommit.createdTransactionIds.single),
    );
    expect(alipayTx!.details.kind, TransactionKind.transfer);
    expect(alipayTx.details.accountId, bank);
    expect(alipayTx.details.counterAccountId, alipay);
    expect(alipayTx.details.amountMinor, 6000);
    expect(alipayTx.details.counterAmountMinor, 6000);

    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(bank))!.balanceMinor,
      ),
      89000,
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wechatWallet))!.balanceMinor,
      ),
      5000,
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(alipay))!.balanceMinor,
      ),
      106000,
    );
    expect((await h.ledger.uow.run((tx) => auditLedger(tx))).isClean, isTrue);
  });

  test('manual transfer pairing merges two same-time same-amount sides without an issuer link key', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final wallet = await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final transferRoot = await h.ledger.createCategory(
      '转账',
      kind: CategoryKind.transfer,
    );
    await h.ledger.createCategory(
      '微信转账转出',
      parent: transferRoot,
      kind: CategoryKind.transfer,
    );
    await h.ledger.createCategory(
      '微信转账转入',
      parent: transferRoot,
      kind: CategoryKind.transfer,
    );
    final document = await h.parseText(
      'manual-pair.csv',
      _wechatDocument([
        _wechatRow(
          type: '微信转账转出',
          payment: '招商银行(1234)',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥50.00',
          status: '已转账',
          txNo: 'W-PAIR-OUT',
          merchantNo: 'M-PAIR-OUT',
          remark: '/',
        ),
        _wechatRow(
          type: '微信转账转入',
          payment: '微信零钱',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥50.00',
          status: '已转账',
          txNo: 'W-PAIR-IN',
          merchantNo: 'M-PAIR-IN',
          remark: '/',
        ),
      ]),
    );
    final baseMapping = success(await h.importer.suggestMapping(document))
        .mapping
        .copyWith(timezoneConfirmed: true);
    final unpaired = success(await h.importer.preflight(document, baseMapping));
    expect(unpaired.summary.blocked, 2);
    expect(
      unpaired.rows.expand((row) => row.issues).map((issue) => issue.code),
      contains('transfer_counterparty_required'),
    );
    final outKey = document.rows[0].rowKey;
    final inKey = document.rows[1].rowKey;
    final pairedMapping = baseMapping.copyWith(
      transferPairDecisions: {
        outKey: ImportTransferPairDecision(
          partnerRowKey: inKey,
          currentSide: ImportTransferSide.outgoing,
        ),
        inKey: ImportTransferPairDecision(
          partnerRowKey: outKey,
          currentSide: ImportTransferSide.incoming,
        ),
      },
    );
    final report = success(await h.importer.preflight(document, pairedMapping));
    expect(report.summary.readyCreate, 2);
    final groupKeys = report.rows
        .map((row) => row.effectiveEffects.single.transactionGroupKey)
        .toSet();
    expect(groupKeys, hasLength(1));
    expect(groupKeys.single, isNotNull);
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: pairedMapping,
          expectedPlanToken: report.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(1));
    expect(committed.batch.createdTransactionCount, 1);
    final links = await h.ledger.uow.run(
      (tx) =>
          tx.importLinksForTransaction(committed.createdTransactionIds.single),
    );
    expect(links, hasLength(2));
    expect(links.where((link) => link.createdTransaction), hasLength(1));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(bank))!.balanceMinor,
      ),
      95000,
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wallet))!.balanceMinor,
      ),
      105000,
    );
  });

  test('single-side counterpart mapping rejects group, hidden and deleted accounts', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('转账', '微信转账转出', kind: CategoryKind.transfer);
    final document = await h.parseText(
      'invalid-counterpart.csv',
      _wechatDocument([
        _wechatRow(
          type: '微信转账转出',
          payment: '招商银行(1234)',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥50.00',
          status: '已转账',
          txNo: 'W-BAD-COUNTER',
          merchantNo: 'M-BAD-COUNTER',
          remark: '/',
        ),
      ]),
    );
    expect(bank, isNotEmpty);
    final base = success(await h.importer.suggestMapping(document)).mapping
        .copyWith(timezoneConfirmed: true);
    final rowKey = document.rows.single.rowKey;
    final groupId = h.ledger.ids.generate().value;
    await h.ledger.db.customStatement(
      "INSERT INTO accounts(id,name,name_key,kind,account_type,nature,currency_code,created_at,updated_at) VALUES (?, '组合父节点', '组合父节点', 'group', 'other', 'asset', NULL, 1, 1)",
      [groupId],
    );
    final hiddenId = await h.ledger.createAccount(
      name: '隐藏对手',
      currency: 'CNY',
      amount: 0,
      openingTime: 1000,
    );
    await h.ledger.db.customStatement(
      'UPDATE accounts SET is_hidden = 1 WHERE id = ?',
      [hiddenId],
    );
    final deletedId = await h.ledger.createAccount(
      name: '删除对手',
      currency: 'CNY',
      amount: 0,
      openingTime: 1000,
    );
    await h.ledger.db.customStatement(
      'UPDATE accounts SET deleted_at = updated_at, updated_at = updated_at + 1, revision = revision + 1 WHERE id = ?',
      [deletedId],
    );
    for (final targetId in [groupId, hiddenId, deletedId]) {
      final mapping = base.copyWith(
        transferCounterAccountMappings: {rowKey: targetId},
      );
      final report = success(await h.importer.preflight(document, mapping));
      expect(report.rows.single.action, ImportRowAction.blocked);
      expect(
        report.rows.single.issues.map((issue) => issue.code),
        contains('transfer_counterparty_invalid'),
      );
    }
  });

  test('explicit fee creates main and fee effects atomically; fee-included total blocks until an exact fee is supplied', () async {
    final alipay = await h.ledger.createAccount(
      name: '支付宝账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final alipayExpenseParent = await h.ledger.createCategory('支付宝支出');
    for (final child in const ['购物', '餐饮美食', '包含手续费的商品']) {
      await h.ledger.createCategory(child, parent: alipayExpenseParent);
    }
    await h.createCategoryPath('手续费', '服务费');

    final feeDoc = await h.parseText(
      'alipay-fee.csv',
      _alipayWebDocument([
        _alipayWebRow(tradeNo: 'A-FEE-1', merchantNo: 'MF-1', fee: '1.50'),
      ]),
    );
    expect(feeDoc.format, ImportSourceFormat.alipayWebCsvV1);
    expect(feeDoc.rows.single.effectSpecs, hasLength(2));
    final feeMapping = success(await h.importer.suggestMapping(feeDoc)).mapping
        .copyWith(timezoneConfirmed: true);
    final feePreflight = success(
      await h.importer.preflight(feeDoc, feeMapping),
    );
    expect(feePreflight.rows.single.effectiveEffects, hasLength(2));
    expect(feePreflight.summary.logicalEffects, 2);
    final feeCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: feeDoc,
          mapping: feeMapping,
          expectedPlanToken: feePreflight.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(feeCommit.createdTransactionIds, hasLength(2));
    expect(feeCommit.batch.createdTransactionCount, 2);
    final feeLinks = await h.ledger.uow.run(
      (tx) => tx.importLinksForBatch(feeCommit.batch.id),
    );
    expect(feeLinks.map((link) => link.effectKey).toSet(), {'main', 'fee'});
    expect(
      feeLinks.map((link) => link.sourceIdentityHash).toSet(),
      hasLength(1),
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(alipay))!.balanceMinor,
      ),
      89850,
    );
    final revertPreview = success(
      await h.importer.previewRevert(feeCommit.batch.id),
    );
    success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: feeCommit.batch.id,
          expectedBatchRevision: revertPreview.batch.metadata.revision,
          expectedTransactionRevisions:
              revertPreview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(alipay))!.balanceMinor,
      ),
      100000,
    );

    final includedDoc = await h.parseText(
      'alipay-included.csv',
      _alipayAppDocument([
        _alipayAppRow(
          product: '包含手续费的商品',
          amount: '100.00',
          orderNo: 'A-INC-1',
          merchantNo: 'MI-1',
        ),
      ]),
    );
    final includedSuggestion = success(
      await h.importer.suggestMapping(includedDoc),
    );
    final confirmed = includedSuggestion.mapping.copyWith(
      timezoneConfirmed: true,
    );
    final blocked = success(await h.importer.preflight(includedDoc, confirmed));
    expect(blocked.rows.single.action, ImportRowAction.blocked);
    expect(
      blocked.rows.single.issues.map((issue) => issue.code),
      contains('fee_split_required'),
    );
    final withFee = confirmed.copyWith(
      feeAmountDecisions: {includedDoc.rows.single.rowKey: 200},
    );
    final ready = success(await h.importer.preflight(includedDoc, withFee));
    expect(ready.rows.single.action, ImportRowAction.readyCreate);
    expect(
      ready.rows.single.effectiveEffects
          .map((effect) => effect.amountMinor)
          .toList(),
      [9800, 200],
    );
    final includedCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: includedDoc,
          mapping: withFee,
          expectedPlanToken: ready.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(includedCommit.createdTransactionIds, hasLength(2));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(alipay))!.balanceMinor,
      ),
      90000,
    );
  });

  test(
    'paired transfer rows keep exact fees as independent linked expenses',
    () async {
      final bank = await h.ledger.createAccount(
        name: '招商银行(1234)',
        currency: 'CNY',
        amount: 100000,
        openingTime: 1000,
      );
      final wallet = await h.ledger.createAccount(
        name: '微信零钱',
        currency: 'CNY',
        amount: 100000,
        openingTime: 1000,
      );
      await h.createCategoryPath('转账', '内部转账', kind: CategoryKind.transfer);
      await h.createCategoryPath('手续费', '服务费');

      ImportRowDraft pairedDraft({
        required String rowKey,
        required int recordIndex,
        required String accountName,
        required String sourceId,
        required ImportTransferSide side,
        required bool withFee,
      }) => ImportRowDraft(
        rowKey: rowKey,
        recordIndex: recordIndex,
        startLine: recordIndex,
        rawContent: 'paired-fee-$sourceId',
        kind: ImportRowKind.transfer,
        accountName: accountName,
        currencyCode: 'CNY',
        amountMinor: 5000,
        categoryParentName: '转账',
        categoryChildName: '内部转账',
        note: '配对转账',
        localDateTime: const ImportLocalDateTime(
          year: 2026,
          month: 6,
          day: 1,
          hour: 12,
          minute: 0,
          second: 0,
        ),
        sourceTimezoneName: 'Asia/Shanghai',
        timezoneRequiresConfirmation: true,
        effectSpecs: [
          ImportRowEffectSpec(
            effectKey: 'main',
            kind: ImportRowKind.transfer,
            accountName: accountName,
            currencyCode: 'CNY',
            amountMinor: 5000,
            categoryParentName: '转账',
            categoryChildName: '内部转账',
            note: '配对转账',
          ),
          if (withFee)
            ImportRowEffectSpec(
              effectKey: 'fee',
              kind: ImportRowKind.expense,
              accountName: accountName,
              currencyCode: 'CNY',
              amountMinor: 200,
              categoryParentName: '手续费',
              categoryChildName: '服务费',
              note: '服务费',
              isFee: true,
            ),
        ],
        specialKinds: {
          ImportRowSpecialKind.transferSingleSide,
          if (withFee) ImportRowSpecialKind.fee,
        },
        requiresExplicitAccountMapping: true,
        isTransferSideRecord: true,
        transferSide: side,
        transferLinkKey: 'merchant:PAIR-FEE-1',
      );

      final document = ImportParsedDocument(
        displayName: 'paired-fee.csv',
        byteLength: 128,
        sha256: 'a' * 64,
        encoding: ImportTextEncoding.utf8,
        format: ImportSourceFormat.wechatPayCsvV1,
        delimiter: ',',
        timezoneName: 'Asia/Shanghai',
        rows: [
          pairedDraft(
            rowKey: 'record:1',
            recordIndex: 1,
            accountName: '招商银行(1234)',
            sourceId: 'OUT-1',
            side: ImportTransferSide.outgoing,
            withFee: true,
          ),
          pairedDraft(
            rowKey: 'record:2',
            recordIndex: 2,
            accountName: '微信零钱',
            sourceId: 'IN-1',
            side: ImportTransferSide.incoming,
            withFee: false,
          ),
        ],
      );
      final mapping = success(await h.importer.suggestMapping(document)).mapping
          .copyWith(timezoneConfirmed: true);
      final report = success(await h.importer.preflight(document, mapping));
      expect(report.canCommit, isTrue);
      expect(report.rows[0].action, ImportRowAction.readyCreate);
      expect(report.rows[1].action, ImportRowAction.readyCreate);
      expect(
        report.rows[0].effectiveEffects.map((effect) => effect.effectKey),
        ['main', 'fee'],
      );
      expect(
        report.rows[1].effectiveEffects.map((effect) => effect.effectKey),
        ['main'],
      );
      expect(report.summary.logicalEffects, 2);

      final committed = success(
        await h.importer.commit(
          ImportCommitCommand(
            document: document,
            mapping: mapping,
            expectedPlanToken: report.planToken,
            batchId: h.ledger.ids.generate().value,
          ),
        ),
      );
      expect(committed.createdTransactionIds, hasLength(2));
      final transactions = await h.ledger.uow.run(
        (tx) => tx.transactionsByIds(committed.createdTransactionIds),
      );
      final transferTx = transactions.singleWhere(
        (transaction) => transaction.details.kind == TransactionKind.transfer,
      );
      final feeTx = transactions.singleWhere(
        (transaction) => transaction.details.kind == TransactionKind.expense,
      );
      expect(transferTx.details.accountId, bank);
      expect(transferTx.details.counterAccountId, wallet);
      expect(transferTx.details.amountMinor, 5000);
      expect(transferTx.details.counterAmountMinor, 5000);
      expect(feeTx.details.accountId, bank);
      expect(feeTx.details.amountMinor, 200);
      final links = await h.ledger.uow.run(
        (tx) => tx.importLinksForBatch(committed.batch.id),
      );
      expect(links, hasLength(3));
      expect(
        links.where((link) => link.transactionId == transferTx.id),
        hasLength(2),
      );
      final feeLink = links.singleWhere(
        (link) => link.transactionId == feeTx.id,
      );
      expect(feeLink.effectKey, 'fee');
      expect(
        feeLink.sourceIdentityHash,
        report.rows[0].effectiveEffects
            .singleWhere((effect) => effect.effectKey == 'fee')
            .sourceIdentityHash,
      );
      expect(
        await h.ledger.uow.run(
          (tx) async => (await tx.projection(bank))!.balanceMinor,
        ),
        94800,
      );
      expect(
        await h.ledger.uow.run(
          (tx) async => (await tx.projection(wallet))!.balanceMinor,
        ),
        105000,
      );
      expect((await h.ledger.uow.run((tx) => auditLedger(tx))).isClean, isTrue);
      final revertPreview = success(
        await h.importer.previewRevert(committed.batch.id),
      );
      expect(revertPreview.canRevert, isTrue);
      expect(revertPreview.expectedTransactionRevisions, hasLength(2));
      success(
        await h.importer.revert(
          ImportRevertCommand(
            batchId: committed.batch.id,
            expectedBatchRevision: revertPreview.batch.metadata.revision,
            expectedTransactionRevisions:
                revertPreview.expectedTransactionRevisions,
          ),
        ),
      );
      expect(
        await h.ledger.uow.run(
          (tx) async => (await tx.projection(bank))!.balanceMinor,
        ),
        100000,
      );
      expect(
        await h.ledger.uow.run(
          (tx) async => (await tx.projection(wallet))!.balanceMinor,
        ),
        100000,
      );
      expect((await h.ledger.uow.run((tx) => auditLedger(tx))).isClean, isTrue);
    },
  );

  test('included-fee split rejects transfer amount rewriting, full-amount fees and non-positive totals without guessing', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.ledger.createAccount(
      name: '支付宝账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final transferRoot = await h.ledger.createCategory(
      '转账',
      kind: CategoryKind.transfer,
    );
    await h.ledger.createCategory(
      '微信转账转出-含手续费',
      parent: transferRoot,
      kind: CategoryKind.transfer,
    );
    await h.ledger.createCategory(
      '微信转账转入',
      parent: transferRoot,
      kind: CategoryKind.transfer,
    );
    await h.createCategoryPath('支付宝支出', '餐饮美食');
    final transferDoc = await h.parseText(
      'transfer-fee-included.csv',
      _wechatDocument([
        _wechatRow(
          type: '微信转账转出-含手续费',
          payment: '招商银行(1234)',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥100.00',
          status: '已转账',
          txNo: 'W-FEE-TRANSFER',
          merchantNo: 'M-FEE-TRANSFER',
          remark: '/',
        ),
      ]),
    );
    expect(bank, isNotEmpty);
    final transferMapping =
        success(await h.importer.suggestMapping(transferDoc)).mapping.copyWith(
          timezoneConfirmed: true,
          feeAmountDecisions: {transferDoc.rows.single.rowKey: 200},
        );
    final transferReport = success(
      await h.importer.preflight(transferDoc, transferMapping),
    );
    expect(transferReport.rows.single.action, ImportRowAction.blocked);
    expect(
      transferReport.rows.single.issues.map((issue) => issue.code),
      contains('transfer_fee_split_unsupported'),
    );
    await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final pairedIncludedDoc = await h.parseText(
      'paired-transfer-fee-included.csv',
      _wechatDocument([
        _wechatRow(
          type: '微信转账转出-含手续费',
          payment: '招商银行(1234)',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥100.00',
          status: '已转账',
          txNo: 'W-PAIR-FEE-OUT',
          merchantNo: 'M-PAIR-FEE-INC',
          remark: '/',
        ),
        _wechatRow(
          type: '微信转账转入',
          payment: '微信零钱',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥100.00',
          status: '已转账',
          txNo: 'W-PAIR-FEE-IN',
          merchantNo: 'M-PAIR-FEE-INC',
          remark: '/',
        ),
      ]),
    );
    final pairedIncludedMapping = success(
      await h.importer.suggestMapping(pairedIncludedDoc),
    ).mapping.copyWith(timezoneConfirmed: true);
    final pairedIncluded = success(
      await h.importer.preflight(pairedIncludedDoc, pairedIncludedMapping),
    );
    expect(pairedIncluded.summary.blocked, 2);
    expect(
      pairedIncluded.rows
          .expand((row) => row.issues)
          .map((issue) => issue.code),
      contains('transfer_fee_split_unsupported'),
    );

    final appDoc = await h.parseText(
      'fee-equal-total.csv',
      _alipayAppDocument([
        _alipayAppRow(
          product: '包含手续费的商品',
          amount: '100.00',
          orderNo: 'A-EQUAL-FEE',
          merchantNo: 'M-EQUAL-FEE',
        ),
      ]),
    );
    final appBase = success(await h.importer.suggestMapping(appDoc)).mapping
        .copyWith(timezoneConfirmed: true);
    final equalFee = appBase.copyWith(
      feeAmountDecisions: {appDoc.rows.single.rowKey: 10000},
    );
    expect(
      success(await h.importer.preflight(appDoc, equalFee)).rows.single.issues
          .map((issue) => issue.code),
      contains('fee_split_invalid'),
    );

    final refundDoc = await h.parseText(
      'fee-refund.csv',
      _alipayAppDocument([
        _alipayAppRow(
          product: '包含手续费的商品-退款',
          direction: '收入',
          status: '退款成功',
          amount: '100.00',
          orderNo: 'A-REFUND-FEE',
          merchantNo: 'M-REFUND-FEE',
        ),
      ]),
    );
    final refundBase = success(await h.importer.suggestMapping(refundDoc))
        .mapping
        .copyWith(timezoneConfirmed: true);
    final refundWithFee = refundBase.copyWith(
      feeAmountDecisions: {refundDoc.rows.single.rowKey: 200},
    );
    expect(
      success(await h.importer.preflight(refundDoc, refundWithFee))
          .rows
          .single
          .issues
          .map((issue) => issue.code),
      contains('fee_split_invalid'),
    );
  });

  test('multi-account splits need exact complete components; duplicate transaction numbers and invalid mapped targets block', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final wallet = await h.ledger.createAccount(
      name: '微信零钱',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('微信支付支出', '商户消费');
    final alipay = await h.ledger.createAccount(
      name: '支付宝账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('支付宝支出', '余额宝+银行卡');
    await h.createCategoryPath('手续费', '服务费');
    await h.createCategoryPath('转账', '转入', kind: CategoryKind.transfer);

    final splitDoc = await h.parseText(
      'split.csv',
      _wechatDocument([
        _wechatRow(
          type: '商户消费',
          payment: '招商银行(1234)+微信零钱',
          amount: '￥100.00',
          txNo: 'W-SPLIT-1',
          merchantNo: 'MS-1',
        ),
      ]),
    );
    final baseMapping = success(await h.importer.suggestMapping(splitDoc))
        .mapping
        .copyWith(timezoneConfirmed: true);
    final missing = success(await h.importer.preflight(splitDoc, baseMapping));
    expect(
      missing.rows.single.issues.map((issue) => issue.code),
      contains('payment_split_required'),
    );
    final incomplete = baseMapping.copyWith(
      paymentSplitDecisions: {
        splitDoc.rows.single.rowKey: ImportPaymentSplitDecision(
          components: [
            ImportPaymentSplitComponent(accountId: bank, amountMinor: 6000),
            ImportPaymentSplitComponent(accountId: wallet, amountMinor: 3000),
          ],
        ),
      },
    );
    expect(
      success(await h.importer.preflight(splitDoc, incomplete))
          .rows
          .single
          .issues
          .map((issue) => issue.code),
      contains('payment_split_incomplete'),
    );
    final duplicateComponent = baseMapping.copyWith(
      paymentSplitDecisions: {
        splitDoc.rows.single.rowKey: ImportPaymentSplitDecision(
          components: [
            ImportPaymentSplitComponent(accountId: bank, amountMinor: 6000),
            ImportPaymentSplitComponent(accountId: bank, amountMinor: 4000),
          ],
        ),
      },
    );
    expect(
      success(await h.importer.preflight(splitDoc, duplicateComponent))
          .rows
          .single
          .issues
          .map((issue) => issue.code),
      contains('payment_split_incomplete'),
    );
    final complete = baseMapping.copyWith(
      paymentSplitDecisions: {
        splitDoc.rows.single.rowKey: ImportPaymentSplitDecision(
          components: [
            ImportPaymentSplitComponent(accountId: bank, amountMinor: 6000),
            ImportPaymentSplitComponent(accountId: wallet, amountMinor: 4000),
          ],
        ),
      },
    );
    final ready = success(await h.importer.preflight(splitDoc, complete));
    expect(ready.rows.single.action, ImportRowAction.readyCreate);
    expect(
      ready.rows.single.effectiveEffects.map((effect) => effect.effectKey),
      ['split_1', 'split_2'],
    );
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: splitDoc,
          mapping: complete,
          expectedPlanToken: ready.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(2));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(bank))!.balanceMinor,
      ),
      94000,
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(wallet))!.balanceMinor,
      ),
      96000,
    );

    final singleFeeDoc = await h.parseText(
      'single-transfer-fee.csv',
      _alipayWebDocument([
        _alipayWebRow(
          tradeNo: 'A-SINGLE-FEE',
          merchantNo: 'MA-SINGLE-FEE',
          type: '转入',
          counterparty: '/',
          product: '转入',
          direction: '不计收支',
          amount: '100.00',
          status: '交易成功',
          fee: '2.00',
        ),
      ]),
    );
    final singleFeeBase = success(await h.importer.suggestMapping(singleFeeDoc))
        .mapping
        .copyWith(timezoneConfirmed: true);
    final singleFeeMapping = singleFeeBase.copyWith(
      transferCounterAccountMappings: {singleFeeDoc.rows.single.rowKey: bank},
    );
    final singleFeeReport = success(
      await h.importer.preflight(singleFeeDoc, singleFeeMapping),
    );
    expect(singleFeeReport.rows.single.action, ImportRowAction.readyCreate);
    final singleFeeEffects = singleFeeReport.rows.single.effectiveEffects;
    expect(singleFeeEffects.map((effect) => effect.effectKey), ['main', 'fee']);
    final feeEffect = singleFeeEffects.singleWhere(
      (effect) => effect.effectKey == 'fee',
    );
    expect(feeEffect.accountId, alipay);
    expect(feeEffect.counterAccountId, isNull);
    final mainEffect = singleFeeEffects.singleWhere(
      (effect) => effect.effectKey == 'main',
    );
    expect(mainEffect.accountId, bank);
    expect(mainEffect.counterAccountId, alipay);
    final singleFeeCommit = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: singleFeeDoc,
          mapping: singleFeeMapping,
          expectedPlanToken: singleFeeReport.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(singleFeeCommit.createdTransactionIds, hasLength(2));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(bank))!.balanceMinor,
      ),
      84000,
    );
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(alipay))!.balanceMinor,
      ),
      109800,
    );

    final splitRefundDoc = await h.parseText(
      'split-refund.csv',
      _alipayWebDocument([
        _alipayWebRow(
          tradeNo: 'A-SPLIT-REFUND',
          merchantNo: 'MA-SPLIT-REFUND',
          type: '余额宝+银行卡',
          amount: '100.00',
          refund: '20.00',
        ),
      ]),
    );
    final splitRefundBase = success(
      await h.importer.suggestMapping(splitRefundDoc),
    ).mapping.copyWith(timezoneConfirmed: true);
    final splitRefundMapping = splitRefundBase.copyWith(
      paymentSplitDecisions: {
        splitRefundDoc.rows.single.rowKey: ImportPaymentSplitDecision(
          components: [
            ImportPaymentSplitComponent(accountId: alipay, amountMinor: 6000),
            ImportPaymentSplitComponent(accountId: bank, amountMinor: 4000),
          ],
        ),
      },
    );
    final splitRefund = success(
      await h.importer.preflight(splitRefundDoc, splitRefundMapping),
    );
    expect(splitRefund.rows.single.action, ImportRowAction.blocked);
    expect(
      splitRefund.rows.single.issues.map((issue) => issue.code),
      contains('payment_split_effect_unallocated'),
    );

    final duplicateDoc = await h.parseText(
      'duplicate.csv',
      _wechatDocument([
        _wechatRow(txNo: 'W-DUP', merchantNo: 'MD-1', amount: '￥10.00'),
        _wechatRow(
          txNo: 'W-DUP',
          merchantNo: 'MD-2',
          amount: '￥20.00',
          time: '2026-06-01 13:00:00',
        ),
      ]),
    );
    final duplicateMapping = success(
      await h.importer.suggestMapping(duplicateDoc),
    ).mapping.copyWith(timezoneConfirmed: true);
    final duplicate = success(
      await h.importer.preflight(duplicateDoc, duplicateMapping),
    );
    expect(duplicate.summary.blocked, 2);
    expect(
      duplicate.rows.expand((row) => row.issues).map((issue) => issue.code),
      contains('source_identity_conflict'),
    );
    expect(
      duplicate.rows.every(
        (row) => row.specialKinds.contains(
          ImportRowSpecialKind.sourceIdentityConflict,
        ),
      ),
      isTrue,
    );

    final targetDoc = await h.parseText(
      'target.csv',
      _wechatDocument([
        _wechatRow(txNo: 'W-TARGET', merchantNo: 'MT-1', amount: '￥12.00'),
      ]),
    );
    final targetMapping = success(await h.importer.suggestMapping(targetDoc))
        .mapping
        .copyWith(timezoneConfirmed: true);
    final groupId = h.ledger.ids.generate().value;
    await h.ledger.db.customStatement(
      "INSERT INTO accounts(id,name,name_key,kind,account_type,nature,currency_code,created_at,updated_at) VALUES (?, '组合父节点', '组合父节点', 'group', 'other', 'asset', NULL, 1, 1)",
      [groupId],
    );
    final hiddenId = await h.ledger.createAccount(
      name: '隐藏目标',
      currency: 'CNY',
      amount: 0,
      openingTime: 1000,
    );
    await h.ledger.db.customStatement(
      'UPDATE accounts SET is_hidden = 1 WHERE id = ?',
      [hiddenId],
    );
    final deletedId = await h.ledger.createAccount(
      name: '删除目标',
      currency: 'CNY',
      amount: 0,
      openingTime: 1000,
    );
    await h.ledger.db.customStatement(
      'UPDATE accounts SET deleted_at = updated_at, updated_at = updated_at + 1, revision = revision + 1 WHERE id = ?',
      [deletedId],
    );
    final sourceAccountKey = ImportScenarioKey.account('微信零钱', 'CNY');
    for (final (targetId, code) in [
      (groupId, 'account_not_leaf'),
      (hiddenId, 'account_hidden'),
      (deletedId, 'account_deleted'),
    ]) {
      final mapped = targetMapping.copyWith(
        accountMappings: {
          ...targetMapping.accountMappings,
          sourceAccountKey: targetId,
        },
      );
      final report = success(await h.importer.preflight(targetDoc, mapped));
      expect(
        report.rows.single.issues.map((issue) => issue.code),
        contains(code),
      );
    }
  });

  test('cross-currency single-side transfer without both exact amounts is blocked instead of using a current rate', () async {
    final bank = await h.ledger.createAccount(
      name: '招商银行(1234)',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    final usd = await h.ledger.createAccount(
      name: '美元账户',
      currency: 'USD',
      amount: 1000,
      openingTime: 1000,
    );
    await h.createCategoryPath('转账', '微信转账转出', kind: CategoryKind.transfer);
    final doc = await h.parseText(
      'cross-currency.csv',
      _wechatDocument([
        _wechatRow(
          type: '微信转账转出',
          payment: '招商银行(1234)',
          counterparty: '/',
          product: '/',
          direction: '/',
          amount: '￥50.00',
          status: '已转账',
          txNo: 'W-FX-1',
          merchantNo: 'MFX-1',
          remark: '/',
        ),
      ]),
    );
    expect(bank, isNotEmpty);
    final mapping = success(await h.importer.suggestMapping(doc)).mapping
        .copyWith(
          timezoneConfirmed: true,
          transferCounterAccountMappings: {doc.rows.single.rowKey: usd},
        );
    final report = success(await h.importer.preflight(doc, mapping));
    expect(report.rows.single.action, ImportRowAction.blocked);
    expect(
      report.rows.single.issues.map((issue) => issue.code),
      contains('cross_currency_amount_required'),
    );
  });

  test('Alipay income reversal remains negative income and neutral rows are excluded with Chinese reasons', () async {
    final alipay = await h.ledger.createAccount(
      name: '支付宝账户',
      currency: 'CNY',
      amount: 100000,
      openingTime: 1000,
    );
    await h.createCategoryPath('支付宝收入', '收入冲销', kind: CategoryKind.income);
    final doc = await h.parseText(
      'income-reversal.csv',
      _alipayAppDocument([
        _alipayAppRow(
          category: '收入冲销',
          product: '收入冲销',
          direction: '收入',
          amount: '10.00',
          status: '退款成功',
          orderNo: 'A-REV-1',
        ),
        _alipayAppRow(
          category: '投资理财',
          product: '基金买入',
          direction: '不计收支',
          amount: '50.00',
          status: '交易成功',
          orderNo: 'A-NEUTRAL-1',
        ),
      ]),
    );
    final mapping = success(await h.importer.suggestMapping(doc)).mapping
        .copyWith(timezoneConfirmed: true);
    final report = success(await h.importer.preflight(doc, mapping));
    expect(report.rows[0].action, ImportRowAction.readyCreate);
    expect(report.rows[0].effectiveEffects.single.kind, ImportRowKind.income);
    expect(report.rows[0].amountMinor, -1000);
    expect(report.rows[1].action, ImportRowAction.excluded);
    expect(report.rows[1].reason, contains('投资/理财'));
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: doc,
          mapping: mapping,
          expectedPlanToken: report.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(1));
    expect(
      await h.ledger.uow.run(
        (tx) async => (await tx.projection(alipay))!.balanceMinor,
      ),
      99000,
    );
  });
}
