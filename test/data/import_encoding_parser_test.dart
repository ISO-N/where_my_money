import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chinese_codec/chinese_codec.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/import/chinese_codec_text_decoder.dart';
import 'package:where_my_money/data/import/file_import_source_reader.dart';
import 'package:where_my_money/domain/entities/import_config.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/services/import_format_parser.dart';
import 'package:where_my_money/domain/services/import_normalizer.dart';
import 'package:where_my_money/domain/services/import_rfc4180_parser.dart';
import 'package:where_my_money/domain/value_objects/wmm_csv_contract.dart';

void main() {
  const decoder = ChineseCodecTextDecoder();

  test('strict UTF-8 BOM, GBK and GB18030 four-byte decode and invalid bytes reject', () {
    final text = '中文账户，余额 123.45';
    final utf8Bytes = Uint8List.fromList(utf8.encode(text));
    expect(decoder.decode(utf8Bytes).encoding, ImportTextEncoding.utf8);
    expect(decoder.decode(utf8Bytes).text, text);

    final bomBytes = Uint8List.fromList([
      0xef,
      0xbb,
      0xbf,
      ...utf8.encode(text),
    ]);
    final bom = decoder.decode(bomBytes);
    expect(bom.encoding, ImportTextEncoding.utf8);
    expect(bom.text, text);
    expect(
      () => decoder.decode(bomBytes, selectedEncoding: ImportTextEncoding.gbk),
      throwsA(
        isA<ImportEncodingFailure>().having(
          (error) => error.canRetryWithAnotherEncoding,
          'canRetryWithAnotherEncoding',
          isFalse,
        ),
      ),
    );
    expect(
      () => decoder.decode(forTestBytes([0xef, 0xbb, 0xbf, 0xc3, 0x28])),
      throwsA(
        isA<ImportEncodingFailure>().having(
          (error) => error.canRetryWithAnotherEncoding,
          'canRetryWithAnotherEncoding',
          isFalse,
        ),
      ),
    );

    final gbkBytes = Uint8List.fromList(gbk.encode('中文常用字'));
    final gbkDecoded = decoder.decode(
      gbkBytes,
      selectedEncoding: ImportTextEncoding.gbk,
    );
    expect(gbkDecoded.text, '中文常用字');
    expect(
      decoder
          .decode(
            forTestBytes([0xd6, 0xd0, 0xce, 0xc4]),
            selectedEncoding: ImportTextEncoding.gbk,
          )
          .text,
      '中文',
    );
    expect(
      () => decoder.decode(
        forTestBytes([0x81]),
        selectedEncoding: ImportTextEncoding.gbk,
      ),
      throwsA(
        isA<ImportEncodingFailure>().having(
          (error) => error.canRetryWithAnotherEncoding,
          'canRetryWithAnotherEncoding',
          isTrue,
        ),
      ),
    );

    const rare = '生僻字𠀀';
    final gb18030Bytes = Uint8List.fromList(gb18030.encode(rare));
    expect(gb18030Bytes.length, greaterThan(gb18030.encode('生僻字').length));
    expect(gb18030.encode('𠀀'), [0x95, 0x32, 0x82, 0x36]);
    expect(
      decoder
          .decode(
            forTestBytes([0x95, 0x32, 0x82, 0x36]),
            selectedEncoding: ImportTextEncoding.gb18030,
          )
          .text,
      '𠀀',
    );
    expect(
      decoder
          .decode(gb18030Bytes, selectedEncoding: ImportTextEncoding.gb18030)
          .text,
      rare,
    );
    expect(
      () => decoder.decode(
        forTestBytes([0x81, 0x30, 0x81]),
        selectedEncoding: ImportTextEncoding.gb18030,
      ),
      throwsA(isA<ImportEncodingFailure>()),
    );
    expect(
      () => decoder.decode(
        forTestBytes([0xc3, 0x28]),
        selectedEncoding: ImportTextEncoding.utf8,
      ),
      throwsA(
        isA<ImportEncodingFailure>().having(
          (error) => error.canRetryWithAnotherEncoding,
          'canRetryWithAnotherEncoding',
          isTrue,
        ),
      ),
    );
    expect(
      () => decoder.decode(forTestBytes([0xc3, 0x28])),
      throwsA(isA<ImportEncodingSelectionRequired>()),
    );
  });

  test('RFC 4180 supports quoted newlines, custom delimiters, literal formulas and rejects malformed input', () {
    const source =
        'name;note\r\n'
        '"第一行\n第二行";"a ""quoted"" value"\r\n'
        '"=SUM(A1;B1)";@cmd\r\n';
    final records = ImportRfc4180Parser(delimiter: ';').parse(source);
    expect(records, hasLength(3));
    expect(records[0].fields, ['name', 'note']);
    expect(records[1].fields, ['第一行\n第二行', 'a "quoted" value']);
    expect(records[1].startLine, 2);
    expect(records[1].endLine, 3);
    expect(records[2].fields, ['=SUM(A1;B1)', '@cmd']);
    final carriageReturnRecords = ImportRfc4180Parser(delimiter: ',')
        .parse('"a\r"\r\n"b\r""c"\n');
    expect(carriageReturnRecords, hasLength(2));
    expect(carriageReturnRecords[0].fields, ['a\r']);
    expect(carriageReturnRecords[0].startLine, 1);
    expect(carriageReturnRecords[0].endLine, 2);
    expect(carriageReturnRecords[1].fields, ['b\r"c']);
    expect(carriageReturnRecords[1].startLine, 3);
    expect(carriageReturnRecords[1].endLine, 4);
    final streaming = ImportRfc4180Parser(delimiter: ';');
    for (final chunk in [
      'name;no',
      'te\r',
      '\n"第一',
      '行\n第二行";"a ""quoted"" value"\r',
      '\n"=SUM(A1;B1)";@cmd',
    ]) {
      streaming.feed(chunk);
    }
    final streamedRecords = streaming.finish();
    expect(
      streamedRecords.map((record) => record.fields).toList(),
      records.map((record) => record.fields).toList(),
    );
    expect(
      () => ImportRfc4180Parser(delimiter: ',').parse('a,"unterminated'),
      throwsA(isA<ImportFormatFailure>()),
    );
    expect(
      () => ImportRfc4180Parser(delimiter: ',').parse('a,b"bad"'),
      throwsA(isA<ImportFormatFailure>()),
    );
    expect(
      () => ImportRfc4180Parser(delimiter: '😀'),
      throwsA(isA<ImportFormatFailure>()),
    );
  });

  test(
    'parser enforces source byte bounds and strict ISO calendar components',
    () {
      const parser = ImportFormatParser();
      final header = wmmCsvV1Header.join(',');
      final invalidDate = _wmmRow(
        id: '01900000-0000-7000-8000-000000000099',
        kind: 'expense',
        occurredAt: '2026-02-30T04:00:00.000Z',
        account: '现金',
        currency: 'CNY',
        amountMinor: '100',
        amount: '1.00',
        categoryPath: '日常 / 餐饮',
        note: '',
      );
      final parsed = parser.parse(
        source: _source('$header\n$invalidDate'),
        format: ImportSourceFormat.wmmCsvV1,
      );
      expect(
        parsed.rows.single.issues.map((issue) => issue.code),
        contains('invalid_date_time'),
      );
      expect(
        () => parser.parse(
          source: ImportDecodedSource(
            displayName: 'too-large.csv',
            byteLength: importMaxFileBytes + 1,
            sha256: 'a' * 64,
            encoding: ImportTextEncoding.utf8,
            text: 'a',
          ),
          format: ImportSourceFormat.customCsv,
        ),
        throwsA(isA<ImportLimitExceeded>()),
      );
    },
  );

  test(
    'raw row limit and 64 MiB file limit are enforced before import',
    () async {
      final tooMany = StringBuffer('h\n');
      for (var i = 0; i < importMaxRawRows + 1; i++) {
        tooMany.writeln('$i');
      }
      expect(
        () => ImportRfc4180Parser(delimiter: ',').parse(tooMany.toString()),
        throwsA(isA<ImportLimitExceeded>()),
      );

      final directory = await Directory.systemTemp.createTemp(
        'wmm_import_limit_',
      );
      try {
        final file = File('${directory.path}/oversize.csv');
        final raf = await file.open(mode: FileMode.write);
        await raf.setPosition(importMaxFileBytes);
        await raf.writeByte(1);
        await raf.close();
        final reader = FileImportSourceReader(decoder);
        await expectLater(
          reader.read(privateFilePath: file.path, displayName: 'oversize.csv'),
          throwsA(isA<ImportLimitExceeded>()),
        );
        final small = File('${directory.path}/账单.csv');
        final raw = <int>[0xef, 0xbb, 0xbf, ...utf8.encode('a,b')];
        await small.writeAsBytes(raw);
        final decoded = await reader.read(
          privateFilePath: small.path,
          displayName: '/sdcard/Download/账单.csv',
        );
        expect(decoded.displayName, '账单.csv');
        expect(decoded.text, 'a,b');
        expect(decoded.encoding, ImportTextEncoding.utf8);
        expect(decoded.byteLength, raw.length);
        expect(decoded.sha256, sha256.convert(raw).toString());
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('WMM CSV v1 adapter strictly maps 21 columns and excludes opening without trusting source metadata', () {
    final rows = <String>[
      _wmmRow(
        id: '01900000-0000-7000-8000-000000000001',
        kind: 'expense',
        occurredAt: '2026-06-01T04:00:00.000Z',
        account: '现金',
        currency: 'CNY',
        amountMinor: '12345',
        amount: '123.45',
        categoryPath: '日常 / 餐饮',
        note: "'=1+1",
      ),
      _wmmRow(
        id: '01900000-0000-7000-8000-000000000002',
        kind: 'opening',
        occurredAt: '2026-01-01T00:00:00.000Z',
        account: '现金',
        currency: 'CNY',
        amountMinor: '1000',
        amount: '10.00',
        categoryPath: '',
        note: '',
      ),
      _wmmRow(
        id: '01900000-0000-7000-8000-000000000003',
        kind: 'transfer',
        occurredAt: '2026-06-02T04:00:00.000Z',
        account: '现金',
        currency: 'CNY',
        amountMinor: '50000',
        amount: '500.00',
        categoryPath: '转账 / 换汇',
        note: '换汇',
        counterAccount: '美元账户',
        counterCurrency: 'USD',
        counterAmountMinor: '7000',
        counterAmount: '70.00',
      ),
    ];
    final source = _source([wmmCsvV1Header.join(','), ...rows].join('\r\n'));
    final document = const ImportFormatParser().parse(
      source: source,
      format: ImportSourceFormat.wmmCsvV1,
      ledgerTimezone: 'Etc/UTC',
    );
    expect(document.timezoneName, 'Asia/Shanghai');
    expect(document.rows, hasLength(3));
    final expense = document.rows[0];
    expect(expense.kind, ImportRowKind.expense);
    expect(expense.amountMinor, 12345);
    expect(expense.categoryParentName, '日常');
    expect(expense.categoryChildName, '餐饮');
    expect(expense.note, '=1+1');
    expect(expense.utcOffsetMinutes, 480);
    expect(expense.strongSourceId, '01900000-0000-7000-8000-000000000001');
    expect(document.rows[1].automaticallyExcluded, isTrue);
    expect(document.rows[1].kind, ImportRowKind.opening);
    final transfer = document.rows[2];
    expect(transfer.kind, ImportRowKind.transfer);
    expect(transfer.counterAccountName, '美元账户');
    expect(transfer.counterAmountMinor, 7000);
  });

  test('ezBookkeeping adapter maps Transfer and blocks Balance Modification and location loss', () {
    final header = ezBookkeepingCsvHeader.join('\t');
    final transfer = [
      '2026-06-01 12:00:00',
      '+08:00',
      'Transfer',
      '转账',
      '换汇',
      '现金',
      'CNY',
      '500.00',
      '美元账户',
      'USD',
      '70.00',
      '',
      '旅行;报销',
      '换汇备注',
    ].join('\t');
    final balance = [
      '2026-06-02 12:00:00',
      '+08:00',
      'Balance Modification',
      '',
      '',
      '现金',
      'CNY',
      '100.00',
      '',
      '',
      '',
      '',
      '',
      '',
    ].join('\t');
    final location = [
      '2026-06-03 12:00:00',
      '+08:00',
      'Expense',
      '日常',
      '餐饮',
      '现金',
      'CNY',
      '20.00',
      '',
      '',
      '',
      '121.47 31.23',
      '',
      '午餐',
    ].join('\t');
    final document = const ImportFormatParser().parse(
      source: _source([header, transfer, balance, location].join('\n')),
      format: ImportSourceFormat.ezBookkeepingTsv,
      ledgerTimezone: 'Asia/Shanghai',
    );
    expect(document.rows[0].kind, ImportRowKind.transfer);
    expect(document.rows[0].tagNames, ['旅行', '报销']);
    expect(document.rows[0].counterCurrencyCode, 'USD');
    expect(document.rows[0].counterAmountMinor, 7000);
    expect(document.rows[0].explicitOffsetMinutes, 480);
    expect(document.rows[1].kind, ImportRowKind.balanceModification);
    expect(
      document.rows[1].issues.map((issue) => issue.code),
      contains('unsupported_balance_modification'),
    );
    expect(
      document.rows[2].issues.map((issue) => issue.code),
      contains('unsupported_geographic_location'),
    );
  });

  test('custom CSV mapping parses declarative formats and requires explicit timezone and DST resolution', () {
    final config = ImportCustomCsvConfig(
      delimiter: ';',
      columns: const ImportCustomColumns(
        date: '日期',
        timezone: '时区',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
        category: '一级',
        subCategory: '二级',
        tags: '标签',
        note: '备注',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
      decimalSeparator: ',',
      thousandsSeparator: '.',
      timezoneColumn: '时区',
      tagSeparator: '|',
    )..validate();
    final source = _source(
      [
        '日期;时区;类型;账户;币种;金额;一级;二级;标签;备注',
        '2026-11-01 01:30:00;America/New_York;支出;现金;USD;1.234,56;日常;餐饮;午餐|工作;回拨时刻',
      ].join('\n'),
    );
    final document = const ImportFormatParser().parse(
      source: source,
      format: ImportSourceFormat.customCsv,
      customConfig: config,
      ledgerTimezone: 'Asia/Shanghai',
    );
    final row = document.rows.single;
    expect(row.amountMinor, 123456);
    expect(row.tagNames, ['午餐', '工作']);
    expect(row.sourceTimezoneName, 'America/New_York');

    final ambiguous = resolveImportTime(row, ImportMapping());
    expect(ambiguous.issue?.code, 'dst_ambiguous');
    final earlier = resolveImportTime(
      row,
      ImportMapping(
        timezoneConfirmed: true,
        dstPolicy: ImportDstPolicy.earlier,
      ),
    );
    final later = resolveImportTime(
      row,
      ImportMapping(timezoneConfirmed: true, dstPolicy: ImportDstPolicy.later),
    );
    expect(earlier.isResolved, isTrue);
    expect(later.isResolved, isTrue);
    expect(later.occurredAtMs! - earlier.occurredAtMs!, 3600000);

    final gapRow = row.copyWith(
      localDateTime: const ImportLocalDateTime(
        year: 2026,
        month: 3,
        day: 8,
        hour: 2,
        minute: 30,
        second: 0,
      ),
    );
    expect(
      resolveImportTime(
        gapRow,
        ImportMapping(timezoneConfirmed: true),
      ).issue?.code,
      'dst_nonexistent',
    );
    final shifted = resolveImportTime(
      gapRow,
      ImportMapping(
        timezoneConfirmed: true,
        dstPolicy: ImportDstPolicy.shiftForward,
      ),
    );
    expect(shifted.isResolved, isTrue);
    expect(
      shifted.occurredAtMs,
      DateTime.utc(2026, 3, 8, 7, 30).millisecondsSinceEpoch,
    );
    expect(shifted.utcOffsetMinutes, -240);

    final noZone = ImportRowDraft(
      rowKey: 'manual:1',
      recordIndex: 1,
      startLine: 2,
      rawContent: 'raw',
      kind: ImportRowKind.expense,
      accountName: '现金',
      currencyCode: 'CNY',
      amountMinor: 100,
      categoryParentName: '日常',
      categoryChildName: '餐饮',
      localDateTime: const ImportLocalDateTime(
        year: 2026,
        month: 6,
        day: 1,
        hour: 12,
        minute: 0,
        second: 0,
      ),
    );
    expect(
      resolveImportTime(noZone, ImportMapping()).issue?.code,
      'timezone_required',
    );
  });

  test('fixed custom timezone wins over stale mapping override and undeclared fields reject', () {
    final config = ImportCustomCsvConfig(
      delimiter: ';',
      columns: const ImportCustomColumns(
        date: '日期',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
        category: '一级分类',
        subCategory: '二级分类',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
      timezone: 'America/New_York',
    )..validate();
    final document = const ImportFormatParser().parse(
      source: _source(
        [
          '日期;类型;账户;币种;金额;一级分类;二级分类',
          '2026-11-01 01:30:00;支出;现金;USD;1.00;日常;餐饮',
        ].join('\n'),
      ),
      format: ImportSourceFormat.customCsv,
      customConfig: config,
      ledgerTimezone: 'Asia/Shanghai',
    );
    final ambiguous = resolveImportTime(
      document.rows.single,
      ImportMapping(timezoneOverride: 'Asia/Shanghai', timezoneConfirmed: true),
    );
    expect(ambiguous.issue?.code, 'dst_ambiguous');
    final later = resolveImportTime(
      document.rows.single,
      ImportMapping(
        timezoneOverride: 'Asia/Shanghai',
        timezoneConfirmed: true,
        dstPolicy: ImportDstPolicy.later,
      ),
    );
    expect(later.isResolved, isTrue);
    expect(later.timezoneName, 'America/New_York');
    expect(later.utcOffsetMinutes, -300);

    final unsupportedCurrency = const ImportFormatParser().parse(
      source: _source(
        [
          '日期;类型;账户;币种;金额;一级分类;二级分类',
          '2026-11-01 01:30:00;支出;现金;XXX;1.00;日常;餐饮',
        ].join('\n'),
      ),
      format: ImportSourceFormat.customCsv,
      customConfig: config,
    );
    expect(
      unsupportedCurrency.rows.single.issues.map((issue) => issue.code),
      contains('invalid_currency'),
    );

    final validPayload = ImportPresetPayload(
      sourceFormat: ImportSourceFormat.customCsv,
      customConfig: config,
      mapping: ImportMapping(),
      timezone: 'America/New_York',
      dstPolicy: ImportDstPolicy.ask,
    ).toJson();
    expect(
      () => ImportPresetPayload.fromJson({
        ...validPayload,
        'script': 'return 1;',
      }),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => ImportCustomCsvConfig.fromJson({
        ...config.toJson(),
        'expression': 'amount * 2',
      }),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test('logical transaction limit rejects more than 10000 rows', () {
    final buffer = StringBuffer('${ezBookkeepingCsvHeader.join(',')}\n');
    for (var index = 0; index < importMaxLogicalTransactions + 1; index++) {
      buffer.writeln(
        [
          '2026-06-01 12:00:00',
          '+08:00',
          'Expense',
          '日常',
          '餐饮',
          '现金',
          'CNY',
          '10.00',
          '',
          '',
          '',
          '',
          '',
          '批量行',
        ].join(','),
      );
    }
    expect(
      () => const ImportFormatParser().parse(
        source: _source(buffer.toString()),
        format: ImportSourceFormat.ezBookkeepingCsv,
      ),
      throwsA(
        isA<ImportLimitExceeded>().having(
          (error) => error.field,
          'field',
          'logicalRows',
        ),
      ),
    );
  });

  test('custom CSV rejects conflicting timezone declarations, duplicate type keys, and sign-only amounts', () {
    final fixedAndMappedZone = ImportCustomCsvConfig(
      columns: const ImportCustomColumns(
        date: '日期',
        timezone: '时区',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
      timezone: 'Asia/Shanghai',
    );
    expect(fixedAndMappedZone.validate, throwsA(isA<ValidationFailure>()));

    final duplicateTypes = ImportCustomCsvConfig(
      columns: const ImportCustomColumns(
        date: '日期',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
      typeDictionary: const {
        'Income': ImportRowKind.income,
        'income': ImportRowKind.expense,
      },
    );
    expect(duplicateTypes.validate, throwsA(isA<ValidationFailure>()));

    final config = ImportCustomCsvConfig(
      columns: const ImportCustomColumns(
        date: '日期',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
        category: '一级分类',
        subCategory: '二级分类',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
      timezone: 'Asia/Shanghai',
    )..validate();
    final document = const ImportFormatParser().parse(
      source: _source(
        '日期,类型,账户,币种,金额,一级分类,二级分类\n'
        '2026-06-01 12:00:00,支出,现金,CNY,-,日常,餐饮',
      ),
      format: ImportSourceFormat.customCsv,
      customConfig: config,
    );
    expect(
      document.rows.single.issues.map((issue) => issue.code),
      contains('invalid_amount'),
    );
    expect(document.rows.single.issues.single.message, '金额符号后必须包含数字。');
  });

  test('ezBookkeeping and custom CSV preserve signed amounts for refunds and reversals', () {
    String ezRow(String type, String amount, {String account2 = ''}) => [
      '2026-06-01 12:00:00',
      '+08:00',
      type,
      '日常',
      '餐饮',
      '现金',
      'CNY',
      amount,
      account2,
      account2.isEmpty ? '' : 'USD',
      account2.isEmpty ? '' : '7.00',
      '',
      '',
      '符号测试',
    ].join(',');
    final ez = const ImportFormatParser().parse(
      source: _source(
        [
          ezBookkeepingCsvHeader.join(','),
          ezRow('Expense', '20.00'),
          ezRow('Expense', '-5.00'),
          ezRow('Income', '10.00'),
          ezRow('Income', '-3.00'),
          ezRow('Transfer', '50.00', account2: '美元账户'),
          ezRow('Transfer', '-50.00', account2: '美元账户'),
        ].join('\n'),
      ),
      format: ImportSourceFormat.ezBookkeepingCsv,
    );
    expect(ez.rows.map((row) => row.amountMinor), [
      2000,
      -500,
      1000,
      -300,
      5000,
      -5000,
    ]);
    expect(ez.rows[4].counterAmountMinor, 700);
    expect(ez.rows[5].counterAmountMinor, 700);

    final config = ImportCustomCsvConfig(
      delimiter: ';',
      columns: const ImportCustomColumns(
        date: '日期',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
        category: '一级分类',
        subCategory: '二级分类',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
      timezone: 'Asia/Shanghai',
    )..validate();
    final custom = const ImportFormatParser().parse(
      source: _source(
        [
          '日期;类型;账户;币种;金额;一级分类;二级分类',
          '2026-06-01 12:00:00;支出;现金;CNY;-12.34;日常;餐饮',
          '2026-06-02 12:00:00;收入;现金;CNY;-1.00;收入;冲销',
        ].join('\n'),
      ),
      format: ImportSourceFormat.customCsv,
      customConfig: config,
    );
    expect(custom.rows.map((row) => row.amountMinor), [-1234, -100]);
  });
}

Uint8List forTestBytes(List<int> values) => Uint8List.fromList(values);

ImportDecodedSource _source(String text) => ImportDecodedSource(
  displayName: 'test.csv',
  byteLength: utf8.encode(text).length,
  sha256: 'a' * 64,
  encoding: ImportTextEncoding.utf8,
  text: text,
);

String _wmmRow({
  required String id,
  required String kind,
  required String occurredAt,
  required String account,
  required String currency,
  required String amountMinor,
  required String amount,
  required String categoryPath,
  required String note,
  String counterAccount = '',
  String counterCurrency = '',
  String counterAmountMinor = '',
  String counterAmount = '',
}) => [
  '1',
  id,
  kind,
  occurredAt,
  'Asia/Shanghai',
  '01900000-0000-7000-8000-000000000099',
  account,
  currency,
  amountMinor,
  amount,
  '',
  counterAccount,
  counterCurrency,
  counterAmountMinor,
  counterAmount,
  '',
  categoryPath,
  note,
  '2026-06-01T00:00:00.000Z',
  '2026-06-01T00:00:00.000Z',
  '1',
].map(_csv).join(',');

String _csv(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
