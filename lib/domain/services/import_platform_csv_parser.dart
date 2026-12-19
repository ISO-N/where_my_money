import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/money/money_parser.dart';
import '../entities/import_models.dart';
import '../value_objects/ledger_validation.dart';

const wechatPayCsvHeaderV1 = [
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

const alipayWebCsvHeaderV1 = [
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

const alipayAppCsvHeaderV1 = [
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

const alipayAppCsvHeaderV1Legacy = [
  '交易时间',
  '交易分类',
  '交易对方',
  '对方账户',
  '商品说明',
  '收/支',
  '金额',
  '收/付款方式',
  '交易状态',
  '交易订单号',
  '商家订单号',
  '备注',
];

const _wechatTransactionNamespace = 'wechat.pay.csv.v1.transaction';
const _wechatMerchantNamespace = 'wechat.pay.csv.v1.merchant';
const _alipayWebTradeNamespace = 'alipay.web.csv.v1.trade';
const _alipayWebMerchantNamespace = 'alipay.web.csv.v1.merchant';
const _alipayAppTradeNamespace = 'alipay.app.csv.v1.trade';
const _alipayAppMerchantNamespace = 'alipay.app.csv.v1.merchant';
const _platformTimezone = 'Asia/Shanghai';

ImportSourceFormat? detectPlatformImportFormat(List<ImportCsvRecord> records) {
  for (final record in records) {
    final signature = _headerSignature(record.fields);
    if (_sameSignature(signature, wechatPayCsvHeaderV1)) {
      return ImportSourceFormat.wechatPayCsvV1;
    }
    if (_sameSignature(signature, alipayWebCsvHeaderV1)) {
      return ImportSourceFormat.alipayWebCsvV1;
    }
    if (_sameSignature(signature, alipayAppCsvHeaderV1) ||
        _sameSignature(signature, alipayAppCsvHeaderV1Legacy)) {
      return ImportSourceFormat.alipayAppCsvV1;
    }
  }
  return null;
}

List<ImportRowDraft> parsePlatformCsv({
  required List<ImportCsvRecord> records,
  required ImportSourceFormat format,
}) {
  final headerIndex = records.indexWhere(
    (record) => _matchesFormatHeader(format, record.fields),
  );
  if (headerIndex < 0) {
    final expected = switch (format) {
      ImportSourceFormat.wechatPayCsvV1 => '微信支付官方 11 列明文 CSV 表头',
      ImportSourceFormat.alipayWebCsvV1 => '支付宝网页版官方 16 列明文 CSV 表头',
      ImportSourceFormat.alipayAppCsvV1 => '支付宝 App 官方 12 列明文 CSV 表头',
      _ => '官方 CSV 表头',
    };
    throw ImportFormatFailure(
      '未识别到受支持的$expected。'
      '不支持的版本、缺失关键列、加密压缩包、PDF 或 XLSX 账单均不会做模糊猜测。',
      field: 'header',
    );
  }
  final headerFields = records[headerIndex].fields;
  final columns = <String, int>{};
  for (var index = 0; index < headerFields.length; index++) {
    final name = headerFields[index].trim();
    if (name.isNotEmpty) columns[name] = index;
  }
  final data = <ImportCsvRecord>[];
  for (var index = headerIndex + 1; index < records.length; index++) {
    final record = records[index];
    if (_isOfficialFooter(record.fields)) break;
    if (record.fields.every((field) => field.trim().isEmpty)) continue;
    data.add(record);
  }
  if (data.length > importMaxRawRows) {
    throw const ImportLimitExceeded('CSV 数据行数超过 20,000 行上限。', field: 'rows');
  }
  if (data.isEmpty) {
    throw const ImportFormatFailure('CSV 文件没有数据行。', field: 'rows');
  }
  final expectedColumns = _matchingHeader(format, headerFields).length;
  return switch (format) {
    ImportSourceFormat.wechatPayCsvV1 => _parseWechat(
      data: data,
      columns: columns,
      expectedColumns: expectedColumns,
    ),
    ImportSourceFormat.alipayWebCsvV1 => _parseAlipayWeb(
      data: data,
      columns: columns,
      expectedColumns: expectedColumns,
    ),
    ImportSourceFormat.alipayAppCsvV1 => _parseAlipayApp(
      data: data,
      columns: columns,
      expectedColumns: expectedColumns,
    ),
    _ => throw const ImportFormatFailure('不支持的平台账单格式。', field: 'format'),
  };
}

List<ImportRowDraft> _parseWechat({
  required List<ImportCsvRecord> data,
  required Map<String, int> columns,
  required int expectedColumns,
}) {
  final result = <ImportRowDraft>[];
  for (var rowIndex = 0; rowIndex < data.length; rowIndex++) {
    final record = data[rowIndex];
    final rowNumber = rowIndex + 1;
    final rawContent = jsonEncode(record.fields);
    if (!_validColumnCount(record, expectedColumns)) {
      result.add(
        _columnCountDraft(
          rowNumber: rowNumber,
          record: record,
          rawContent: rawContent,
          expected: expectedColumns,
          formatLabel: '微信支付官方 CSV',
        ),
      );
      continue;
    }
    String cell(String name) {
      final index = columns[name];
      return index == null ? '' : record.fields[index].trim();
    }

    final issues = <ImportRowIssue>[];
    final specialKinds = <ImportRowSpecialKind>{};
    final occurredLocal = _parseYmdHms(cell('交易时间'));
    if (occurredLocal == null) {
      issues.add(
        const ImportRowIssue(
          code: 'invalid_date_time',
          message: '交易时间必须为 yyyy-MM-dd HH:mm:ss。',
          field: 'occurredAt',
        ),
      );
    }
    final rawAmount = cell('金额(元)');
    final parsedAmount = _parsePlatformAmount(rawAmount, issues, 'amount');
    final transactionNo = _validIssuerId(cell('交易单号'));
    final merchantNo = _validIssuerId(cell('商户单号'));
    final typeToken = cell('交易类型');
    final counterparty = _validToken(cell('交易对方'));
    final product = _validToken(cell('商品'));
    final direction = cell('收/支');
    final payment = _validToken(cell('支付方式'));
    final status = cell('当前状态');
    final remark = _validToken(cell('备注'));

    final statusProblem = _wechatStatusProblem(status);
    if (statusProblem != null) {
      specialKinds.add(ImportRowSpecialKind.nonPostedExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: transactionNo != null
              ? _wechatTransactionNamespace
              : merchantNo != null
              ? _wechatMerchantNamespace
              : null,
          strongSourceId: transactionNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: statusProblem,
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    final refunded = status.contains('退款');
    ImportRowKind kind;
    int? signedAmount = parsedAmount;
    ImportTransferSide? transferSide;
    String? accountName;
    String? counterAccountName;
    var isTransferSideRecord = false;
    final isNeutralDirection =
        direction == '/' || direction == '不计收支' || direction.isEmpty;

    if (direction == '收入') {
      if (refunded) {
        final incomeReversal = _mentionsIncomeReversal(
          '$typeToken $product ${remark ?? ''}',
        );
        kind = incomeReversal ? ImportRowKind.income : ImportRowKind.expense;
        signedAmount = signedAmount == null ? null : -signedAmount.abs();
        specialKinds.add(ImportRowSpecialKind.refund);
      } else {
        kind = ImportRowKind.income;
      }
      accountName = payment ?? '微信零钱';
    } else if (direction == '支出') {
      kind = ImportRowKind.expense;
      accountName = payment ?? '微信零钱';
      if (signedAmount != null && signedAmount == 0) {
        specialKinds.add(ImportRowSpecialKind.neutralExcluded);
        result.add(
          ImportRowDraft(
            rowKey: 'record:$rowNumber',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.unsupported,
            strongSourceNamespace: transactionNo != null
                ? _wechatTransactionNamespace
                : merchantNo != null
                ? _wechatMerchantNamespace
                : null,
            strongSourceId: transactionNo ?? merchantNo,
            automaticallyExcluded: true,
            automaticExclusionReason: '金额为 0.00，不会造零金额交易，默认排除。',
            issues: issues,
            specialKinds: specialKinds,
            requiresExplicitAccountMapping: true,
          ),
        );
        continue;
      }
    } else if (isNeutralDirection) {
      final transfer = _classifyWechatTransfer(
        typeToken: typeToken,
        payment: payment,
        counterparty: counterparty,
        product: product,
        remark: remark,
      );
      if (refunded && !typeToken.contains('转账') && !typeToken.contains('零钱通')) {
        final reversal = _mentionsIncomeReversal(
          '$typeToken ${product ?? ''} ${remark ?? ''}',
        );
        kind = reversal ? ImportRowKind.income : ImportRowKind.expense;
        signedAmount = signedAmount == null ? null : -signedAmount.abs();
        accountName = payment ?? '微信零钱';
        specialKinds.add(ImportRowSpecialKind.refund);
      } else if (transfer != null) {
        kind = ImportRowKind.transfer;
        signedAmount = signedAmount?.abs();
        accountName = transfer.accountName;
        counterAccountName = transfer.counterAccountName;
        transferSide = transfer.side;
        isTransferSideRecord = !transfer.isFull;
        specialKinds.add(
          transfer.isFull
              ? ImportRowSpecialKind.transferPairCandidate
              : ImportRowSpecialKind.transferSingleSide,
        );
      } else {
        specialKinds.add(ImportRowSpecialKind.neutralExcluded);
        result.add(
          ImportRowDraft(
            rowKey: 'record:$rowNumber',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.unsupported,
            strongSourceNamespace: transactionNo != null
                ? _wechatTransactionNamespace
                : merchantNo != null
                ? _wechatMerchantNamespace
                : null,
            strongSourceId: transactionNo ?? merchantNo,
            automaticallyExcluded: true,
            automaticExclusionReason:
                '收/支为“$direction”且交易类型“$typeToken”无法归属为本地转账或退款，默认排除；不造零金额或伪收支。',
            issues: issues,
            specialKinds: specialKinds,
            requiresExplicitAccountMapping: true,
          ),
        );
        continue;
      }
    } else {
      specialKinds.add(ImportRowSpecialKind.neutralExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: transactionNo != null
              ? _wechatTransactionNamespace
              : merchantNo != null
              ? _wechatMerchantNamespace
              : null,
          strongSourceId: transactionNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason:
              '收/支“$direction”无法归属为收入、支出或内部转账，默认排除；请核对官方账单。',
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    if (signedAmount == 0) {
      specialKinds.add(ImportRowSpecialKind.neutralExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: transactionNo != null
              ? _wechatTransactionNamespace
              : merchantNo != null
              ? _wechatMerchantNamespace
              : null,
          strongSourceId: transactionNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: '金额为 0.00，不会造零金额交易，默认排除。',
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    final category = _categoryFor(
      platform: '微信支付',
      kind: kind,
      sourceType: typeToken,
      product: product,
    );
    final note = _composeNote(remark, product, counterparty);
    _validateNote(note, issues);
    final requiresSplit =
        !isTransferSideRecord &&
        kind != ImportRowKind.transfer &&
        _hasMultiplePaymentMethods(payment);
    if (requiresSplit) {
      specialKinds.add(ImportRowSpecialKind.paymentSplit);
    }
    final mentionsFee = _mentionsIncludedFee(
      '$typeToken ${product ?? ''} ${remark ?? ''}',
    );
    if (mentionsFee) {
      specialKinds.add(ImportRowSpecialKind.feeSplitRequired);
    }
    final counterCurrencyCode =
        kind == ImportRowKind.transfer && counterAccountName != null
        ? 'CNY'
        : null;
    final counterAmountMinor = counterCurrencyCode == null
        ? null
        : signedAmount?.abs();
    final mainSpec = ImportRowEffectSpec(
      effectKey: 'main',
      kind: kind,
      accountName: accountName,
      currencyCode: 'CNY',
      amountMinor: signedAmount,
      counterAccountName: counterAccountName,
      counterCurrencyCode: counterCurrencyCode,
      counterAmountMinor: counterAmountMinor,
      categoryParentName: category.$1,
      categoryChildName: category.$2,
      note: note,
    );
    result.add(
      ImportRowDraft(
        rowKey: 'record:$rowNumber',
        recordIndex: rowNumber,
        startLine: record.startLine,
        rawContent: rawContent,
        kind: kind,
        strongSourceNamespace: transactionNo != null
            ? _wechatTransactionNamespace
            : merchantNo != null
            ? _wechatMerchantNamespace
            : null,
        strongSourceId: transactionNo ?? merchantNo,
        accountName: accountName,
        currencyCode: 'CNY',
        amountMinor: signedAmount,
        counterAccountName: counterAccountName,
        counterCurrencyCode: counterCurrencyCode,
        counterAmountMinor: counterAmountMinor,
        categoryParentName: category.$1,
        categoryChildName: category.$2,
        note: note,
        localDateTime: occurredLocal,
        sourceTimezoneName: _platformTimezone,
        timezoneRequiresConfirmation: true,
        issues: issues,
        effectSpecs: [mainSpec],
        specialKinds: specialKinds,
        requiresExplicitAccountMapping: true,
        isTransferSideRecord: isTransferSideRecord,
        transferSide: transferSide,
        transferLinkKey: merchantNo == null
            ? null
            : 'wechat.merchant:$merchantNo',
        requiresPaymentSplit: requiresSplit,
        feeIncludedInAmount: mentionsFee,
      ),
    );
  }
  return result;
}

List<ImportRowDraft> _parseAlipayWeb({
  required List<ImportCsvRecord> data,
  required Map<String, int> columns,
  required int expectedColumns,
}) {
  final result = <ImportRowDraft>[];
  for (var rowIndex = 0; rowIndex < data.length; rowIndex++) {
    final record = data[rowIndex];
    final rowNumber = rowIndex + 1;
    final rawContent = jsonEncode(record.fields);
    if (!_validColumnCount(record, expectedColumns)) {
      result.add(
        _columnCountDraft(
          rowNumber: rowNumber,
          record: record,
          rawContent: rawContent,
          expected: expectedColumns,
          formatLabel: '支付宝网页版官方 CSV',
        ),
      );
      continue;
    }
    String cell(String name) {
      final index = columns[name];
      return index == null ? '' : record.fields[index].trim();
    }

    final issues = <ImportRowIssue>[];
    final specialKinds = <ImportRowSpecialKind>{};
    final occurredLocal = _parseYmdHms(cell('交易创建时间'));
    if (occurredLocal == null) {
      issues.add(
        const ImportRowIssue(
          code: 'invalid_date_time',
          message: '交易创建时间必须为 yyyy-MM-dd HH:mm:ss。',
          field: 'occurredAt',
        ),
      );
    }
    final parsedAmount = _parsePlatformAmount(cell('金额（元）'), issues, 'amount');
    final successRefundMinor = _parseOptionalAmount(
      cell('成功退款（元）'),
      issues,
      'successRefund',
      nonNegative: true,
    );
    final feeMinor = _parseOptionalAmount(
      cell('服务费（元）'),
      issues,
      'fee',
      nonNegative: true,
    );
    final tradeNo = _validIssuerId(cell('交易号'));
    final merchantNo = _validIssuerId(cell('商家订单号'));
    final typeToken = cell('类型');
    final counterparty = _validToken(cell('交易对方'));
    final product = _validToken(cell('商品名称'));
    final direction = cell('收/支');
    final status = cell('交易状态');
    final fundsStatus = cell('资金状态');
    final remark = _validToken(cell('备注'));
    var accountName = '支付宝账户';

    final statusProblem = _alipayStatusProblem(status, fundsStatus);
    if (statusProblem != null) {
      specialKinds.add(ImportRowSpecialKind.nonPostedExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: tradeNo != null
              ? _alipayWebTradeNamespace
              : merchantNo != null
              ? _alipayWebMerchantNamespace
              : null,
          strongSourceId: tradeNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: statusProblem,
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    final refunded = status.contains('退款');
    final taxRefund = status.contains('退税');
    ImportRowKind kind;
    int? signedAmount = parsedAmount;
    String? counterAccountName;
    ImportTransferSide? transferSide;
    var isTransferSideRecord = false;
    final neutral =
        direction == '不计收支' || direction == '/' || direction.isEmpty;

    if (direction == '收入') {
      if (taxRefund) {
        kind = ImportRowKind.income;
      } else if (refunded) {
        final reversal = _mentionsIncomeReversal(
          '$typeToken ${product ?? ''} ${remark ?? ''}',
        );
        kind = reversal ? ImportRowKind.income : ImportRowKind.expense;
        signedAmount = _refundAmount(parsedAmount, successRefundMinor);
        specialKinds.add(ImportRowSpecialKind.refund);
      } else {
        kind = ImportRowKind.income;
      }
    } else if (direction == '支出') {
      kind = ImportRowKind.expense;
    } else if (neutral) {
      final investmentNeutral = _isInvestmentNeutral(product, typeToken);
      final transfer = investmentNeutral
          ? null
          : _classifyAlipayTransfer(
              product: product,
              counterparty: counterparty,
              payment: null,
              sourceType: typeToken,
            );
      if (refunded && !investmentNeutral) {
        final reversal = _mentionsIncomeReversal(
          '$typeToken ${product ?? ''} ${remark ?? ''}',
        );
        kind = reversal ? ImportRowKind.income : ImportRowKind.expense;
        signedAmount = _refundAmount(parsedAmount, successRefundMinor);
        specialKinds.add(ImportRowSpecialKind.refund);
      } else if (transfer != null) {
        kind = ImportRowKind.transfer;
        signedAmount = signedAmount?.abs();
        accountName = transfer.accountName ?? accountName;
        counterAccountName = transfer.counterAccountName;
        transferSide = transfer.side;
        isTransferSideRecord = !transfer.isFull;
        specialKinds.add(
          transfer.isFull
              ? ImportRowSpecialKind.transferPairCandidate
              : ImportRowSpecialKind.transferSingleSide,
        );
      } else {
        specialKinds.add(ImportRowSpecialKind.neutralExcluded);
        result.add(
          ImportRowDraft(
            rowKey: 'record:$rowNumber',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.unsupported,
            strongSourceNamespace: tradeNo != null
                ? _alipayWebTradeNamespace
                : merchantNo != null
                ? _alipayWebMerchantNamespace
                : null,
            strongSourceId: tradeNo ?? merchantNo,
            automaticallyExcluded: true,
            automaticExclusionReason: investmentNeutral
                ? '不计收支的投资/理财交易无法用本地收支或转账等价表达，默认排除。'
                : '不计收支且商品“${product ?? '未知'}”无法归属为内部转账或退款，默认排除；不造零金额或伪收支。',
            issues: issues,
            specialKinds: specialKinds,
            requiresExplicitAccountMapping: true,
          ),
        );
        continue;
      }
    } else {
      specialKinds.add(ImportRowSpecialKind.neutralExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: tradeNo != null
              ? _alipayWebTradeNamespace
              : merchantNo != null
              ? _alipayWebMerchantNamespace
              : null,
          strongSourceId: tradeNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: '收/支“$direction”无法归属为收入、支出或内部转账，默认排除。',
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    if (signedAmount == 0) {
      specialKinds.add(ImportRowSpecialKind.neutralExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: tradeNo != null
              ? _alipayWebTradeNamespace
              : merchantNo != null
              ? _alipayWebMerchantNamespace
              : null,
          strongSourceId: tradeNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: '金额为 0.00，不会造零金额交易，默认排除。',
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    final category = _categoryFor(
      platform: '支付宝',
      kind: kind,
      sourceType: typeToken,
      product: product,
    );
    final note = _composeNote(remark, product, counterparty);
    _validateNote(note, issues);
    final counterCurrencyCode =
        kind == ImportRowKind.transfer && counterAccountName != null
        ? 'CNY'
        : null;
    final counterAmountMinor = counterCurrencyCode == null
        ? null
        : signedAmount?.abs();
    final effectSpecs = <ImportRowEffectSpec>[
      ImportRowEffectSpec(
        effectKey: 'main',
        kind: kind,
        accountName: accountName,
        currencyCode: 'CNY',
        amountMinor: signedAmount,
        counterAccountName: counterAccountName,
        counterCurrencyCode: counterCurrencyCode,
        counterAmountMinor: counterAmountMinor,
        categoryParentName: category.$1,
        categoryChildName: category.$2,
        note: note,
      ),
    ];
    if (feeMinor != null && feeMinor > 0) {
      effectSpecs.add(
        ImportRowEffectSpec(
          effectKey: 'fee',
          kind: ImportRowKind.expense,
          accountName: accountName,
          currencyCode: 'CNY',
          amountMinor: feeMinor,
          categoryParentName: '手续费',
          categoryChildName: '服务费',
          note: '服务费',
          isFee: true,
        ),
      );
      specialKinds.add(ImportRowSpecialKind.fee);
    }
    if (successRefundMinor != null &&
        successRefundMinor > 0 &&
        !refunded &&
        signedAmount != null &&
        kind == ImportRowKind.expense) {
      effectSpecs.add(
        ImportRowEffectSpec(
          effectKey: 'refund',
          kind: ImportRowKind.expense,
          accountName: accountName,
          currencyCode: 'CNY',
          amountMinor: -successRefundMinor,
          categoryParentName: category.$1,
          categoryChildName: category.$2,
          note: '成功退款',
        ),
      );
      specialKinds.add(ImportRowSpecialKind.refund);
    }
    final mentionsFee =
        feeMinor == null &&
        _mentionsIncludedFee('$typeToken ${product ?? ''} ${remark ?? ''}');
    if (mentionsFee) {
      specialKinds.add(ImportRowSpecialKind.feeSplitRequired);
    }
    final requiresSplit =
        kind != ImportRowKind.transfer && _hasMultiplePaymentMethods(typeToken);
    if (requiresSplit) {
      specialKinds.add(ImportRowSpecialKind.paymentSplit);
    }
    result.add(
      ImportRowDraft(
        rowKey: 'record:$rowNumber',
        recordIndex: rowNumber,
        startLine: record.startLine,
        rawContent: rawContent,
        kind: kind,
        strongSourceNamespace: tradeNo != null
            ? _alipayWebTradeNamespace
            : merchantNo != null
            ? _alipayWebMerchantNamespace
            : null,
        strongSourceId: tradeNo ?? merchantNo,
        accountName: accountName,
        currencyCode: 'CNY',
        amountMinor: signedAmount,
        counterAccountName: counterAccountName,
        counterCurrencyCode: counterCurrencyCode,
        counterAmountMinor: counterAmountMinor,
        categoryParentName: category.$1,
        categoryChildName: category.$2,
        note: note,
        localDateTime: occurredLocal,
        sourceTimezoneName: _platformTimezone,
        timezoneRequiresConfirmation: true,
        issues: issues,
        effectSpecs: effectSpecs,
        specialKinds: specialKinds,
        requiresExplicitAccountMapping: true,
        isTransferSideRecord: isTransferSideRecord,
        transferSide: transferSide,
        transferLinkKey: merchantNo == null
            ? null
            : 'alipay.merchant:$merchantNo',
        requiresPaymentSplit: requiresSplit,
        feeIncludedInAmount: mentionsFee,
      ),
    );
  }
  return result;
}

List<ImportRowDraft> _parseAlipayApp({
  required List<ImportCsvRecord> data,
  required Map<String, int> columns,
  required int expectedColumns,
}) {
  final result = <ImportRowDraft>[];
  for (var rowIndex = 0; rowIndex < data.length; rowIndex++) {
    final record = data[rowIndex];
    final rowNumber = rowIndex + 1;
    final rawContent = jsonEncode(record.fields);
    if (!_validColumnCount(record, expectedColumns)) {
      result.add(
        _columnCountDraft(
          rowNumber: rowNumber,
          record: record,
          rawContent: rawContent,
          expected: expectedColumns,
          formatLabel: '支付宝 App 官方 CSV',
        ),
      );
      continue;
    }
    String cell(String name) {
      final index = columns[name];
      return index == null ? '' : record.fields[index].trim();
    }

    final issues = <ImportRowIssue>[];
    final specialKinds = <ImportRowSpecialKind>{};
    final occurredLocal = _parseYmdHms(cell('交易时间'));
    if (occurredLocal == null) {
      issues.add(
        const ImportRowIssue(
          code: 'invalid_date_time',
          message: '交易时间必须为 yyyy-MM-dd HH:mm:ss。',
          field: 'occurredAt',
        ),
      );
    }
    final parsedAmount = _parsePlatformAmount(cell('金额'), issues, 'amount');
    final tradeNo = _validIssuerId(cell('交易订单号'));
    final merchantNo = _validIssuerId(cell('商家订单号'));
    final categoryToken = cell('交易分类');
    final counterparty = _validToken(cell('交易对方'));
    final product = _validToken(cell('商品说明'));
    final direction = cell('收/支');
    final payment = _validToken(cell('收/付款方式'));
    final status = cell('交易状态');
    final remark = _validToken(cell('备注'));
    var accountName = payment ?? '支付宝账户';

    final statusProblem = _alipayStatusProblem(status, '');
    if (statusProblem != null) {
      specialKinds.add(ImportRowSpecialKind.nonPostedExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: tradeNo != null
              ? _alipayAppTradeNamespace
              : merchantNo != null
              ? _alipayAppMerchantNamespace
              : null,
          strongSourceId: tradeNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: statusProblem,
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    final refunded = status.contains('退款');
    final taxRefund = status.contains('退税');
    ImportRowKind kind;
    int? signedAmount = parsedAmount;
    String? counterAccountName;
    ImportTransferSide? transferSide;
    var isTransferSideRecord = false;
    final neutral =
        direction == '不计收支' || direction == '/' || direction.isEmpty;

    if (direction == '收入') {
      if (taxRefund) {
        kind = ImportRowKind.income;
      } else if (refunded) {
        final reversal = _mentionsIncomeReversal(
          '$categoryToken ${product ?? ''} ${remark ?? ''}',
        );
        kind = reversal ? ImportRowKind.income : ImportRowKind.expense;
        signedAmount = signedAmount == null ? null : -signedAmount.abs();
        specialKinds.add(ImportRowSpecialKind.refund);
      } else {
        kind = ImportRowKind.income;
      }
    } else if (direction == '支出') {
      kind = ImportRowKind.expense;
    } else if (neutral) {
      final investmentNeutral = _isInvestmentNeutral(product, categoryToken);
      final transfer = investmentNeutral
          ? null
          : _classifyAlipayTransfer(
              product: product,
              counterparty: counterparty,
              payment: payment,
              sourceType: categoryToken,
            );
      if (refunded && !investmentNeutral) {
        final reversal = _mentionsIncomeReversal(
          '$categoryToken ${product ?? ''} ${remark ?? ''}',
        );
        kind = reversal ? ImportRowKind.income : ImportRowKind.expense;
        signedAmount = signedAmount == null ? null : -signedAmount.abs();
        specialKinds.add(ImportRowSpecialKind.refund);
      } else if (transfer != null) {
        kind = ImportRowKind.transfer;
        signedAmount = signedAmount?.abs();
        accountName = transfer.accountName ?? accountName;
        counterAccountName = transfer.counterAccountName;
        transferSide = transfer.side;
        isTransferSideRecord = !transfer.isFull;
        specialKinds.add(
          transfer.isFull
              ? ImportRowSpecialKind.transferPairCandidate
              : ImportRowSpecialKind.transferSingleSide,
        );
      } else {
        specialKinds.add(ImportRowSpecialKind.neutralExcluded);
        result.add(
          ImportRowDraft(
            rowKey: 'record:$rowNumber',
            recordIndex: rowNumber,
            startLine: record.startLine,
            rawContent: rawContent,
            kind: ImportRowKind.unsupported,
            strongSourceNamespace: tradeNo != null
                ? _alipayAppTradeNamespace
                : merchantNo != null
                ? _alipayAppMerchantNamespace
                : null,
            strongSourceId: tradeNo ?? merchantNo,
            automaticallyExcluded: true,
            automaticExclusionReason: investmentNeutral
                ? '不计收支的投资/理财交易无法用本地收支或转账等价表达，默认排除。'
                : '不计收支且商品“${product ?? '未知'}”无法归属为内部转账或退款，默认排除；不造零金额或伪收支。',
            issues: issues,
            specialKinds: specialKinds,
            requiresExplicitAccountMapping: true,
          ),
        );
        continue;
      }
    } else {
      specialKinds.add(ImportRowSpecialKind.neutralExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: tradeNo != null
              ? _alipayAppTradeNamespace
              : merchantNo != null
              ? _alipayAppMerchantNamespace
              : null,
          strongSourceId: tradeNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: '收/支“$direction”无法归属为收入、支出或内部转账，默认排除。',
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    if (signedAmount == 0) {
      specialKinds.add(ImportRowSpecialKind.neutralExcluded);
      result.add(
        ImportRowDraft(
          rowKey: 'record:$rowNumber',
          recordIndex: rowNumber,
          startLine: record.startLine,
          rawContent: rawContent,
          kind: ImportRowKind.unsupported,
          strongSourceNamespace: tradeNo != null
              ? _alipayAppTradeNamespace
              : merchantNo != null
              ? _alipayAppMerchantNamespace
              : null,
          strongSourceId: tradeNo ?? merchantNo,
          automaticallyExcluded: true,
          automaticExclusionReason: '金额为 0.00，不会造零金额交易，默认排除。',
          issues: issues,
          specialKinds: specialKinds,
          requiresExplicitAccountMapping: true,
        ),
      );
      continue;
    }

    final category = _categoryFor(
      platform: '支付宝',
      kind: kind,
      sourceType: categoryToken,
      product: product,
    );
    final note = _composeNote(remark, product, counterparty);
    _validateNote(note, issues);
    final requiresSplit =
        kind != ImportRowKind.transfer && _hasMultiplePaymentMethods(payment);
    if (requiresSplit) {
      specialKinds.add(ImportRowSpecialKind.paymentSplit);
    }
    final mentionsFee = _mentionsIncludedFee(
      '$categoryToken ${product ?? ''} ${remark ?? ''}',
    );
    if (mentionsFee) {
      specialKinds.add(ImportRowSpecialKind.feeSplitRequired);
    }
    final counterCurrencyCode =
        kind == ImportRowKind.transfer && counterAccountName != null
        ? 'CNY'
        : null;
    final counterAmountMinor = counterCurrencyCode == null
        ? null
        : signedAmount?.abs();
    final mainSpec = ImportRowEffectSpec(
      effectKey: 'main',
      kind: kind,
      accountName: accountName,
      currencyCode: 'CNY',
      amountMinor: signedAmount,
      counterAccountName: counterAccountName,
      counterCurrencyCode: counterCurrencyCode,
      counterAmountMinor: counterAmountMinor,
      categoryParentName: category.$1,
      categoryChildName: category.$2,
      note: note,
    );
    result.add(
      ImportRowDraft(
        rowKey: 'record:$rowNumber',
        recordIndex: rowNumber,
        startLine: record.startLine,
        rawContent: rawContent,
        kind: kind,
        strongSourceNamespace: tradeNo != null
            ? _alipayAppTradeNamespace
            : merchantNo != null
            ? _alipayAppMerchantNamespace
            : null,
        strongSourceId: tradeNo ?? merchantNo,
        accountName: accountName,
        currencyCode: 'CNY',
        amountMinor: signedAmount,
        counterAccountName: counterAccountName,
        counterCurrencyCode: counterCurrencyCode,
        counterAmountMinor: counterAmountMinor,
        categoryParentName: category.$1,
        categoryChildName: category.$2,
        note: note,
        localDateTime: occurredLocal,
        sourceTimezoneName: _platformTimezone,
        timezoneRequiresConfirmation: true,
        issues: issues,
        effectSpecs: [mainSpec],
        specialKinds: specialKinds,
        requiresExplicitAccountMapping: true,
        isTransferSideRecord: isTransferSideRecord,
        transferSide: transferSide,
        transferLinkKey: merchantNo == null
            ? null
            : 'alipay.merchant:$merchantNo',
        requiresPaymentSplit: requiresSplit,
        feeIncludedInAmount: mentionsFee,
      ),
    );
  }
  return result;
}

final class _TransferClassification {
  const _TransferClassification({
    required this.accountName,
    required this.counterAccountName,
    required this.side,
  });

  final String? accountName;
  final String? counterAccountName;
  final ImportTransferSide? side;

  bool get isFull => accountName != null && counterAccountName != null;
}

_TransferClassification _fullTransfer({
  required String source,
  required String destination,
}) => _TransferClassification(
  accountName: source,
  counterAccountName: destination,
  side: ImportTransferSide.outgoing,
);

_TransferClassification _singleTransfer({
  String? localAccount,
  String? knownCounterpart,
  required ImportTransferSide? localSide,
}) {
  if (localAccount != null) {
    return _TransferClassification(
      accountName: localAccount,
      counterAccountName: null,
      side: localSide,
    );
  }
  if (knownCounterpart != null && localSide != null) {
    return _TransferClassification(
      accountName: knownCounterpart,
      counterAccountName: null,
      side: localSide == ImportTransferSide.outgoing
          ? ImportTransferSide.incoming
          : ImportTransferSide.outgoing,
    );
  }
  return _TransferClassification(
    accountName: null,
    counterAccountName: null,
    side: localSide,
  );
}

_TransferClassification? _classifyWechatTransfer({
  required String typeToken,
  required String? payment,
  required String? counterparty,
  required String? product,
  required String? remark,
}) {
  if (typeToken == '零钱充值') {
    if (payment != null && payment != '微信零钱') {
      return _fullTransfer(source: payment, destination: '微信零钱');
    }
    return _singleTransfer(
      localAccount: '微信零钱',
      localSide: ImportTransferSide.incoming,
    );
  }
  if (typeToken == '零钱提现') {
    final destination = payment ?? counterparty;
    if (destination != null && destination != '微信零钱') {
      return _fullTransfer(source: '微信零钱', destination: destination);
    }
    return _singleTransfer(
      localAccount: '微信零钱',
      localSide: ImportTransferSide.outgoing,
    );
  }
  if (typeToken == '信用卡还款') {
    if (payment != null && counterparty != null && payment != counterparty) {
      return _fullTransfer(source: payment, destination: counterparty);
    }
    return _singleTransfer(
      localAccount: payment,
      knownCounterpart: counterparty,
      localSide: ImportTransferSide.outgoing,
    );
  }
  const outPrefix = '零钱通转出-到';
  if (typeToken.startsWith(outPrefix)) {
    final target = _validToken(typeToken.substring(outPrefix.length));
    final destination = target ?? payment;
    if (destination != null && destination != '零钱通') {
      return _fullTransfer(source: '零钱通', destination: destination);
    }
    return _singleTransfer(
      localAccount: '零钱通',
      localSide: ImportTransferSide.outgoing,
    );
  }
  const inPrefix = '转入零钱通-来自';
  if (typeToken.startsWith(inPrefix)) {
    final source = _validToken(typeToken.substring(inPrefix.length));
    final funding = source ?? payment;
    if (funding != null && funding != '零钱通') {
      return _fullTransfer(source: funding, destination: '零钱通');
    }
    return _singleTransfer(
      localAccount: '零钱通',
      localSide: ImportTransferSide.incoming,
    );
  }
  if (typeToken.contains('转账') || typeToken.contains('零钱通')) {
    final side = _inferTransferSide(
      '$typeToken ${product ?? ''} ${remark ?? ''}',
    );
    if (payment != null &&
        counterparty != null &&
        payment != counterparty &&
        side != null) {
      return side == ImportTransferSide.incoming
          ? _fullTransfer(source: counterparty, destination: payment)
          : _fullTransfer(source: payment, destination: counterparty);
    }
    return _singleTransfer(
      localAccount: payment,
      knownCounterpart: counterparty,
      localSide: side,
    );
  }
  return null;
}

_TransferClassification? _classifyAlipayTransfer({
  required String? product,
  required String? counterparty,
  required String? payment,
  required String? sourceType,
  String defaultLocalAccount = '支付宝账户',
}) {
  final token = '${product ?? ''} ${sourceType ?? ''}'.trim();
  if (token.isEmpty) return null;
  if (token.startsWith('充值-') || token.contains('充值-')) {
    final funding = payment ?? counterparty;
    if (funding != null && funding != defaultLocalAccount) {
      return _fullTransfer(source: funding, destination: defaultLocalAccount);
    }
    return _singleTransfer(
      localAccount: defaultLocalAccount,
      localSide: ImportTransferSide.incoming,
    );
  }
  if (token.startsWith('提现-') || token.contains('提现-')) {
    final destination = counterparty ?? payment;
    if (destination != null && destination != defaultLocalAccount) {
      return _fullTransfer(
        source: defaultLocalAccount,
        destination: destination,
      );
    }
    return _singleTransfer(
      localAccount: defaultLocalAccount,
      localSide: ImportTransferSide.outgoing,
    );
  }
  if (token.contains('转账') ||
      token.contains('转入') ||
      token.contains('转出') ||
      token.contains('还款')) {
    final local = payment ?? defaultLocalAccount;
    final side = _inferTransferSide(token) ?? ImportTransferSide.outgoing;
    if (counterparty != null && counterparty != local) {
      return side == ImportTransferSide.incoming
          ? _fullTransfer(source: counterparty, destination: local)
          : _fullTransfer(source: local, destination: counterparty);
    }
    return _singleTransfer(localAccount: local, localSide: side);
  }
  return null;
}

ImportTransferSide? _inferTransferSide(String text) {
  final out =
      text.contains('提现') ||
      text.contains('转出') ||
      text.contains('还款') ||
      text.contains('充值');
  final inbound = text.contains('转入') || text.contains('收款');
  if (out == inbound) return null;
  return out ? ImportTransferSide.outgoing : ImportTransferSide.incoming;
}

String? _wechatStatusProblem(String status) {
  if (status.isEmpty) return '当前状态为空，无法确认已入账，默认排除。';
  if (_containsAny(status, const [
    '未成功',
    '失败',
    '关闭',
    '等待',
    '待确认',
    '确认中',
    '处理中',
    '待支付',
    '未支付',
    '取消',
    '撤销',
    '撤回',
    '冻结',
  ])) {
    return '当前状态“$status”尚未入账或已终止，默认排除，不伪装成已入账交易。';
  }
  if (_containsAny(status, const [
    '支付成功',
    '已收钱',
    '收款成功',
    '已存入零钱',
    '充值成功',
    '充值完成',
    '提现成功',
    '提现已到账',
    '转账成功',
    '转入成功',
    '转出成功',
    '已转账',
    '已收款',
    '交易成功',
    '已到账',
    '资金已到账',
    '还款成功',
    '退款成功',
    '已全额退款',
    '已部分退款',
    '已退款',
  ])) {
    return null;
  }
  return '当前状态“$status”无法确认已入账，默认排除；请核对官方账单。';
}

String? _alipayStatusProblem(String status, String fundsStatus) {
  if (status.isEmpty) return '交易状态为空，无法确认已入账，默认排除。';
  final combined = '$status $fundsStatus';
  if (_containsAny(combined, const [
    '交易关闭',
    '已关闭',
    '等待确认',
    '等待付款',
    '处理中',
    '未成功',
    '失败',
    '取消',
    '撤销',
    '撤回',
    '冻结',
    '未支付',
  ])) {
    return '交易状态“$status”尚未入账或已终止，默认排除，不伪装成已入账交易。';
  }
  if (_containsAny(status, const [
    '交易成功',
    '支付成功',
    '还款成功',
    '退款成功',
    '退税成功',
    '充值成功',
    '提现成功',
    '转账成功',
    '已到账',
    '资金已到账',
  ])) {
    return null;
  }
  return '交易状态“$status”无法确认已入账，默认排除；请核对官方账单。';
}

bool _isInvestmentNeutral(String? product, String? typeToken) {
  final text = '${product ?? ''} ${typeToken ?? ''}';
  return _containsAny(text, const ['买入', '卖出', '基金', '理财', '收益发放', '股票', '债券']);
}

bool _mentionsIncomeReversal(String text) =>
    text.contains('冲销') || text.contains('收入冲销');

bool _mentionsIncludedFee(String text) =>
    text.contains('含手续费') || text.contains('手续费已包含') || text.contains('包含手续费');

bool _hasMultiplePaymentMethods(String? payment) {
  if (payment == null) return false;
  final parts = payment
      .split(RegExp(r'\s*(?:\+|；|;|\|)\s*'))
      .where((part) => part.trim().isNotEmpty)
      .toList();
  return parts.length > 1;
}

int? _refundAmount(int? parsedAmount, int? successRefundMinor) {
  final magnitude = (parsedAmount?.abs() ?? 0) > 0
      ? parsedAmount!.abs()
      : (successRefundMinor ?? 0);
  return magnitude <= 0 ? parsedAmount : -magnitude;
}

(String, String) _categoryFor({
  required String platform,
  required ImportRowKind kind,
  required String sourceType,
  required String? product,
}) {
  final parent = switch (kind) {
    ImportRowKind.income => '$platform收入',
    ImportRowKind.transfer => '转账',
    _ => '$platform支出',
  };
  final child = _sanitizeCategoryName(
    _validToken(sourceType) ?? product ?? '其他',
  );
  return (parent, child);
}

String _sanitizeCategoryName(String value) {
  final cleaned = value.replaceAll(String.fromCharCode(0), '').trim();
  if (cleaned.isEmpty || cleaned == '/') return '其他';
  final runes = cleaned.runes.toList();
  if (runes.length <= 64) return cleaned;
  return String.fromCharCodes(runes.take(64));
}

String _composeNote(String? remark, String? product, String? counterparty) {
  if (remark != null && remark.isNotEmpty) return remark;
  if (product != null && product.isNotEmpty) return product;
  return counterparty ?? '';
}

void _validateNote(String note, List<ImportRowIssue> issues) {
  if (note.runes.length > 1000 || note.contains(String.fromCharCode(0))) {
    issues.add(
      const ImportRowIssue(
        code: 'invalid_note',
        message: '备注超过 1000 个字符或包含空字符。',
        field: 'note',
      ),
    );
  }
}

ImportLocalDateTime? _parseYmdHms(String raw) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})$')
      .firstMatch(raw.trim());
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final second = int.parse(match.group(6)!);
  if (year < 1 ||
      year > 9999 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59 ||
      second < 0 ||
      second > 59) {
    return null;
  }
  final checked = DateTime.utc(year, month, day);
  if (checked.year != year || checked.month != month || checked.day != day) {
    return null;
  }
  return ImportLocalDateTime(
    year: year,
    month: month,
    day: day,
    hour: hour,
    minute: minute,
    second: second,
  );
}

int? _parsePlatformAmount(
  String raw,
  List<ImportRowIssue> issues,
  String field,
) {
  var value = raw.trim();
  if (value.isEmpty) {
    issues.add(
      ImportRowIssue(code: 'invalid_amount', message: '金额列为空。', field: field),
    );
    return null;
  }
  var negative = false;
  while (value.isNotEmpty) {
    if (value.startsWith('-')) {
      negative = !negative;
      value = value.substring(1).trimLeft();
      continue;
    }
    if (value.startsWith('+')) {
      value = value.substring(1).trimLeft();
      continue;
    }
    if (value.startsWith('¥') || value.startsWith('￥')) {
      value = value.substring(1).trimLeft();
      continue;
    }
    break;
  }
  if (value.endsWith('元')) {
    value = value.substring(0, value.length - 1).trimRight();
  }
  value = value.replaceAll(',', '');
  final normalized = '${negative ? '-' : ''}$value';
  final parsed = MoneyParser().parse(normalized);
  switch (parsed) {
    case Success(:final value):
      try {
        validateAmount(value);
        return value;
      } on AppFailure catch (error) {
        issues.add(
          ImportRowIssue(
            code: 'amount_overflow',
            message: error.message,
            field: field,
          ),
        );
        return null;
      }
    case Failure(:final error):
      issues.add(
        ImportRowIssue(
          code: 'invalid_amount',
          message: error is AmountOverflow
              ? '金额超出允许范围（绝对值最大 9999999999999.99）。'
              : '金额必须是纯十进制数字，且最多保留两位小数。',
          field: field,
        ),
      );
      return null;
  }
}

int? _parseOptionalAmount(
  String raw,
  List<ImportRowIssue> issues,
  String field, {
  required bool nonNegative,
}) {
  final value = raw.trim();
  if (value.isEmpty || value == '-' || value == '/') return null;
  final parsed = _parsePlatformAmount(value, issues, field);
  if (parsed != null && nonNegative && parsed < 0) {
    issues.add(
      ImportRowIssue(
        code: 'invalid_amount',
        message: '费用或退款金额不能为负数。',
        field: field,
      ),
    );
    return null;
  }
  return parsed;
}

String? _validToken(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed == '/') return null;
  return trimmed;
}

String? _validIssuerId(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty ||
      trimmed == '/' ||
      trimmed.runes.length > 256 ||
      trimmed.contains(String.fromCharCode(0))) {
    return null;
  }
  return trimmed;
}

bool _validColumnCount(ImportCsvRecord record, int expected) {
  if (record.fields.length == expected) return true;
  return record.fields.length == expected + 1 &&
      record.fields.last.trim().isEmpty;
}

ImportRowDraft _columnCountDraft({
  required int rowNumber,
  required ImportCsvRecord record,
  required String rawContent,
  required int expected,
  required String formatLabel,
}) => ImportRowDraft(
  rowKey: 'record:$rowNumber',
  recordIndex: rowNumber,
  startLine: record.startLine,
  rawContent: rawContent,
  kind: ImportRowKind.unsupported,
  issues: [
    ImportRowIssue(
      code: 'column_count',
      message:
          '$formatLabel 每行必须恰好 $expected 列，第 ${record.startLine} 行实际为 ${record.fields.length} 列。',
      field: 'columns',
    ),
  ],
  requiresExplicitAccountMapping: true,
);

List<String> _matchingHeader(ImportSourceFormat format, List<String> fields) {
  final signature = _headerSignature(fields);
  return switch (format) {
    ImportSourceFormat.wechatPayCsvV1 => wechatPayCsvHeaderV1,
    ImportSourceFormat.alipayWebCsvV1 => alipayWebCsvHeaderV1,
    ImportSourceFormat.alipayAppCsvV1 =>
      _sameSignature(signature, alipayAppCsvHeaderV1Legacy)
          ? alipayAppCsvHeaderV1Legacy
          : alipayAppCsvHeaderV1,
    _ => const [],
  };
}

bool _matchesFormatHeader(ImportSourceFormat format, List<String> fields) {
  final signature = _headerSignature(fields);
  return switch (format) {
    ImportSourceFormat.wechatPayCsvV1 => _sameSignature(
      signature,
      wechatPayCsvHeaderV1,
    ),
    ImportSourceFormat.alipayWebCsvV1 => _sameSignature(
      signature,
      alipayWebCsvHeaderV1,
    ),
    ImportSourceFormat.alipayAppCsvV1 =>
      _sameSignature(signature, alipayAppCsvHeaderV1) ||
          _sameSignature(signature, alipayAppCsvHeaderV1Legacy),
    _ => false,
  };
}

List<String> _headerSignature(List<String> fields) {
  final values = [for (final field in fields) field.trim()];
  while (values.isNotEmpty && values.last.isEmpty) {
    values.removeLast();
  }
  return values;
}

bool _sameSignature(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

bool _isOfficialFooter(List<String> fields) {
  if (fields.isEmpty) return false;
  final first = fields.first.trim();
  if (first.length < 8 || !RegExp(r'^-+$').hasMatch(first)) return false;
  return fields.skip(1).every((field) => field.trim().isEmpty);
}

bool _containsAny(String value, List<String> tokens) =>
    tokens.any(value.contains);
