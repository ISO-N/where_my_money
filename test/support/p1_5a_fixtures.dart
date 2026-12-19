import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

const v1TableNames = <String>[
  'accounts',
  'transaction_categories',
  'exchange_rates',
  'app_settings',
  'tags',
  'templates',
  'scheduled_occurrences',
  'transactions',
  'transaction_tags',
  'template_tags',
  'account_balance_projections',
];

const v2AddedTableNames = <String>[
  'import_presets',
  'import_batches',
  'transaction_import_links',
  'transaction_attachments',
];

const fixtureLedgerId = '019b2619-b800-7000-8000-000000000001';
const fixtureGroupAccountId = '019b2619-b800-7000-8000-000000000002';
const fixtureCnyAccountId = '019b2619-b800-7000-8000-000000000003';
const fixtureCreditCardId = '019b2619-b800-7000-8000-000000000004';
const fixtureUsdAccountId = '019b2619-b800-7000-8000-000000000005';
const fixtureDeletedAccountId = '019b2619-b800-7000-8000-000000000006';
const fixtureExpenseCategoryId = '019b2619-b800-7000-8000-000000000012';
const fixtureIncomeCategoryId = '019b2619-b800-7000-8000-000000000014';
const fixtureTransferCategoryId = '019b2619-b800-7000-8000-000000000016';
const fixtureUsdTransactionId = '019b2619-b800-7000-8000-000000000025';

List<String> frozenV1Statements() {
  final file = File(
    p.join(
      Directory.current.path,
      'lib',
      'data',
      'local',
      'migrations',
      'drift_schema_v1.json',
    ),
  );
  final raw = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  return [
    for (final entity in raw['fixed_sql']! as List)
      (((entity as Map<String, Object?>)['sql']! as List).single
              as Map<String, Object?>)['sql']!
          as String,
  ];
}

Database createV1DatabaseFile(File file, {bool withFixture = false}) {
  final database = sqlite3.open(file.path);
  database.execute('PRAGMA foreign_keys = ON');
  for (final statement in frozenV1Statements()) {
    database.execute(statement);
  }
  if (withFixture) _insertV1Fixture(database);
  database.execute('PRAGMA user_version = 1');
  return database;
}

Map<String, List<Map<String, Object?>>> readTables(
  Database database,
  Iterable<String> tables,
) => {
  for (final table in tables)
    table: [
      for (final row in database.select('SELECT * FROM "$table" ORDER BY 1'))
        Map<String, Object?>.from(row),
    ],
};

void _insertV1Fixture(Database db) {
  Map<String, Object?> meta(
    String id, {
    int created = 1000,
    int updated = 1000,
    int? deleted,
    int revision = 1,
  }) => {
    'id': id,
    'created_at': created,
    'updated_at': updated,
    'deleted_at': deleted,
    'revision': revision,
  };

  void insert(String table, Map<String, Object?> row) {
    final names = row.keys.map((key) => '"$key"').join(', ');
    final marks = List.filled(row.length, '?').join(', ');
    db.execute(
      'INSERT INTO "$table" ($names) VALUES ($marks)',
      row.values.toList(),
    );
  }

  insert('accounts', {
    ...meta(fixtureGroupAccountId),
    'name': '组合账户',
    'name_key': '组合账户',
    'kind': 'group',
    'account_type': 'cash',
    'nature': 'asset',
  });
  insert('accounts', {
    ...meta(fixtureCnyAccountId),
    'name': '人民币现金',
    'name_key': '人民币现金',
    'kind': 'leaf',
    'account_type': 'cash',
    'nature': 'asset',
    'currency_code': 'CNY',
  });
  insert('accounts', {
    ...meta(fixtureCreditCardId),
    'name': '信用卡',
    'name_key': '信用卡',
    'kind': 'leaf',
    'account_type': 'credit_card',
    'nature': 'liability',
    'currency_code': 'CNY',
    'statement_day': 15,
    'credit_limit_minor': 500000,
    'reconciled_until_at': 4000,
  });
  insert('accounts', {
    ...meta(fixtureUsdAccountId),
    'name': '美元账户',
    'name_key': '美元账户',
    'kind': 'leaf',
    'account_type': 'bank',
    'nature': 'asset',
    'currency_code': 'USD',
  });
  insert('accounts', {
    ...meta(fixtureDeletedAccountId, updated: 3000, deleted: 2500, revision: 2),
    'name': '已删除账户',
    'name_key': '已删除账户',
    'kind': 'leaf',
    'account_type': 'other',
    'nature': 'asset',
    'currency_code': 'CNY',
  });

  const categoryRoots = [
    ('019b2619-b800-7000-8000-000000000011', 'expense', '支出'),
    ('019b2619-b800-7000-8000-000000000013', 'income', '收入'),
    ('019b2619-b800-7000-8000-000000000015', 'transfer', '转账'),
  ];
  for (final (id, kind, name) in categoryRoots) {
    insert('transaction_categories', {
      ...meta(id),
      'kind': kind,
      'level': 1,
      'name': name,
      'name_key': name,
    });
  }
  insert('transaction_categories', {
    ...meta(fixtureExpenseCategoryId),
    'kind': 'expense',
    'level': 2,
    'parent_id': '019b2619-b800-7000-8000-000000000011',
    'name': '餐饮',
    'name_key': '餐饮',
  });
  insert('transaction_categories', {
    ...meta(fixtureIncomeCategoryId),
    'kind': 'income',
    'level': 2,
    'parent_id': '019b2619-b800-7000-8000-000000000013',
    'name': '工资',
    'name_key': '工资',
  });
  insert('transaction_categories', {
    ...meta(fixtureTransferCategoryId),
    'kind': 'transfer',
    'level': 2,
    'parent_id': '019b2619-b800-7000-8000-000000000015',
    'name': '互转',
    'name_key': '互转',
  });
  insert('transaction_categories', {
    ...meta(
      '019b2619-b800-7000-8000-000000000017',
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
    'kind': 'expense',
    'level': 2,
    'parent_id': '019b2619-b800-7000-8000-000000000011',
    'name': '已删分类',
    'name_key': '已删分类',
  });

  insert('exchange_rates', {
    ...meta('019b2619-b800-7000-8000-000000000021'),
    'base_currency': 'EUR',
    'quote_currency': 'CNY',
    'numerator': 750,
    'denominator': 100,
    'quoted_at': 1500,
    'source': 'manual',
    'note': '手工汇率',
  });
  insert('exchange_rates', {
    ...meta(
      '019b2619-b800-7000-8000-000000000022',
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
    'base_currency': 'GBP',
    'quote_currency': 'CNY',
    'numerator': 900,
    'denominator': 100,
    'quoted_at': 1500,
    'source': 'manual',
  });

  final settings = <String, Object?>{
    'ledger.identity': {'ledgerId': fixtureLedgerId},
    'display.currency': 'CNY',
    'ledger.timezone': 'Asia/Shanghai',
    'locale': 'zh-CN',
    'format.preferences': {
      'dateFormat': 'yyyy-MM-dd',
      'useGrouping': true,
      'weekStartsOn': 1,
    },
    'ui.preferences': {'hideAmounts': false, 'themeMode': 'system'},
    'entry.preferences': <String, Object?>{},
    'edit_scope': 'all',
    'reports.default_scope': {
      'accountIds': null,
      'excludedCategoryIds': <String>[],
    },
  };
  var settingIndex = 0;
  for (final entry in settings.entries) {
    settingIndex++;
    insert('app_settings', {
      ...meta(
        '019b2619-b800-7000-8000-${settingIndex.toString().padLeft(12, '0')}',
      ),
      'setting_key': entry.key,
      'value_json': jsonEncode(entry.value),
    });
  }

  insert('tags', {
    ...meta('019b2619-b800-7000-8000-000000000041'),
    'name': '标签',
    'name_key': '标签',
  });
  insert('tags', {
    ...meta(
      '019b2619-b800-7000-8000-000000000042',
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
    'name': '已删标签',
    'name_key': '已删标签',
  });

  insert('templates', {
    ...meta('019b2619-b800-7000-8000-000000000051'),
    'name': '普通模板',
    'template_kind': 'normal',
    'transaction_kind': 'expense',
    'account_id': fixtureCnyAccountId,
    'currency_code': 'CNY',
    'amount_minor': 1200,
    'category_id': fixtureExpenseCategoryId,
  });
  insert('templates', {
    ...meta('019b2619-b800-7000-8000-000000000052'),
    'name': '计划模板',
    'template_kind': 'scheduled',
    'transaction_kind': 'expense',
    'account_id': fixtureCnyAccountId,
    'currency_code': 'CNY',
    'amount_minor': 300,
    'category_id': fixtureExpenseCategoryId,
    'schedule_enabled': 1,
    'schedule_rule_json': '{"version":1,"frequency":"monthly","day":1}',
    'schedule_timezone': 'Asia/Shanghai',
    'starts_at': 1000,
    'scanned_through_local_date': '2026-06-01',
  });
  insert('templates', {
    ...meta(
      '019b2619-b800-7000-8000-000000000053',
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
    'name': '已删模板',
    'template_kind': 'normal',
    'transaction_kind': 'income',
    'account_id': fixtureCnyAccountId,
    'currency_code': 'CNY',
    'amount_minor': 100,
    'category_id': fixtureIncomeCategoryId,
  });

  insert('scheduled_occurrences', {
    ...meta('019b2619-b800-7000-8000-000000000061'),
    'template_id': '019b2619-b800-7000-8000-000000000052',
    'scheduled_local_date': '2026-06-01',
    'scheduled_at': 6000,
    'timezone_name': 'Asia/Shanghai',
    'rule_version': 1,
    'status': 'applied',
  });
  insert('scheduled_occurrences', {
    ...meta('019b2619-b800-7000-8000-000000000062'),
    'template_id': '019b2619-b800-7000-8000-000000000052',
    'scheduled_local_date': '2026-07-01',
    'scheduled_at': 7000,
    'timezone_name': 'Asia/Shanghai',
    'rule_version': 1,
    'status': 'pending',
  });
  insert('scheduled_occurrences', {
    ...meta(
      '019b2619-b800-7000-8000-000000000063',
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
    'template_id': '019b2619-b800-7000-8000-000000000053',
    'scheduled_local_date': '2026-05-01',
    'scheduled_at': 5000,
    'timezone_name': 'Asia/Shanghai',
    'rule_version': 1,
    'status': 'cancelled',
  });

  Map<String, Object?> transaction(
    String id, {
    required String kind,
    required String accountId,
    required String currency,
    required int amount,
    required int occurredAt,
    String? categoryId,
    String? counterAccountId,
    String? counterCurrency,
    int? counterAmount,
    String? occurrenceId,
    int created = 1000,
    int updated = 1000,
    int? deleted,
    int revision = 1,
  }) => {
    ...meta(
      id,
      created: created,
      updated: updated,
      deleted: deleted,
      revision: revision,
    ),
    'kind': kind,
    'account_id': accountId,
    'currency_code': currency,
    'amount_minor': amount,
    'counter_account_id': counterAccountId,
    'counter_currency_code': counterCurrency,
    'counter_amount_minor': counterAmount,
    'category_id': categoryId,
    'occurred_at': occurredAt,
    'utc_offset_minutes': 480,
    'note': '$kind note',
    'hide_amount': 0,
    'scheduled_occurrence_id': occurrenceId,
    'creation_hash': id.replaceAll('-', '').padRight(64, '0'),
  };

  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000071',
      kind: 'opening',
      accountId: fixtureCnyAccountId,
      currency: 'CNY',
      amount: 100000,
      occurredAt: 2000,
    ),
  );
  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000072',
      kind: 'opening',
      accountId: fixtureCreditCardId,
      currency: 'CNY',
      amount: -5000,
      occurredAt: 2000,
    ),
  );
  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000073',
      kind: 'opening',
      accountId: fixtureUsdAccountId,
      currency: 'USD',
      amount: 20000,
      occurredAt: 2000,
    ),
  );
  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000074',
      kind: 'opening',
      accountId: fixtureDeletedAccountId,
      currency: 'CNY',
      amount: 0,
      occurredAt: 2000,
      created: 1000,
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
  );
  insert(
    'transactions',
    transaction(
      fixtureUsdTransactionId,
      kind: 'income',
      accountId: fixtureUsdAccountId,
      currency: 'USD',
      amount: 12345,
      occurredAt: 5000,
      categoryId: fixtureIncomeCategoryId,
    ),
  );
  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000026',
      kind: 'expense',
      accountId: fixtureCnyAccountId,
      currency: 'CNY',
      amount: 2500,
      occurredAt: 5100,
      categoryId: fixtureExpenseCategoryId,
    ),
  );
  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000027',
      kind: 'transfer',
      accountId: fixtureCnyAccountId,
      currency: 'CNY',
      amount: 10000,
      occurredAt: 5200,
      categoryId: fixtureTransferCategoryId,
      counterAccountId: fixtureUsdAccountId,
      counterCurrency: 'USD',
      counterAmount: 1400,
    ),
  );
  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000028',
      kind: 'expense',
      accountId: fixtureCnyAccountId,
      currency: 'CNY',
      amount: 300,
      occurredAt: 5300,
      categoryId: fixtureExpenseCategoryId,
      occurrenceId: '019b2619-b800-7000-8000-000000000061',
    ),
  );
  insert(
    'transactions',
    transaction(
      '019b2619-b800-7000-8000-000000000029',
      kind: 'expense',
      accountId: fixtureCnyAccountId,
      currency: 'CNY',
      amount: 999,
      occurredAt: 5400,
      categoryId: fixtureExpenseCategoryId,
      created: 1000,
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
  );

  insert('transaction_tags', {
    ...meta('019b2619-b800-7000-8000-000000000081'),
    'transaction_id': fixtureUsdTransactionId,
    'tag_id': '019b2619-b800-7000-8000-000000000041',
  });
  insert('transaction_tags', {
    ...meta(
      '019b2619-b800-7000-8000-000000000082',
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
    'transaction_id': fixtureUsdTransactionId,
    'tag_id': '019b2619-b800-7000-8000-000000000042',
  });
  insert('template_tags', {
    ...meta('019b2619-b800-7000-8000-000000000083'),
    'template_id': '019b2619-b800-7000-8000-000000000051',
    'tag_id': '019b2619-b800-7000-8000-000000000041',
  });
  insert('template_tags', {
    ...meta(
      '019b2619-b800-7000-8000-000000000084',
      updated: 3000,
      deleted: 2500,
      revision: 2,
    ),
    'template_id': '019b2619-b800-7000-8000-000000000053',
    'tag_id': '019b2619-b800-7000-8000-000000000042',
  });

  for (final (account, balance) in [
    (fixtureCnyAccountId, 87200),
    (fixtureCreditCardId, -5000),
    (fixtureUsdAccountId, 33745),
    (fixtureDeletedAccountId, 0),
  ]) {
    insert('account_balance_projections', {
      'account_id': account,
      'balance_minor': balance,
      'calculated_at': 9000,
    });
  }
}

void appendPngChunk(List<int> out, String type, List<int> data) {
  final length = data.length;
  out
    ..add((length >> 24) & 0xff)
    ..add((length >> 16) & 0xff)
    ..add((length >> 8) & 0xff)
    ..add(length & 0xff);
  final typeBytes = type.codeUnits;
  out.addAll(typeBytes);
  out.addAll(data);
  final crc = _crc32([...typeBytes, ...data]);
  out
    ..add((crc >> 24) & 0xff)
    ..add((crc >> 16) & 0xff)
    ..add((crc >> 8) & 0xff)
    ..add(crc & 0xff);
}

List<int> pngImageBytes({int width = 2, int height = 3}) {
  final out = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  appendPngChunk(out, 'IHDR', [
    (width >> 24) & 0xff,
    (width >> 16) & 0xff,
    (width >> 8) & 0xff,
    width & 0xff,
    (height >> 24) & 0xff,
    (height >> 16) & 0xff,
    (height >> 8) & 0xff,
    height & 0xff,
    8,
    6,
    0,
    0,
    0,
  ]);
  appendPngChunk(out, 'IDAT', [0x78, 0x9c, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01]);
  appendPngChunk(out, 'IEND', const []);
  return out;
}

List<int> jpegImageBytes({int width = 4, int height = 5}) {
  List<int> u16(int value) => [(value >> 8) & 0xff, value & 0xff];
  final out = <int>[0xff, 0xd8, 0xff, 0xc0, ...u16(17), 8];
  out
    ..addAll(u16(height))
    ..addAll(u16(width))
    ..addAll([3, 1, 0x11, 0, 2, 0x11, 1, 3, 0x11, 1])
    ..addAll([0xff, 0xda, ...u16(12), 3, 1, 0x00, 2, 0x11, 3, 0x11, 0, 63, 0])
    ..addAll([0x12, 0x34, 0xff, 0xd9]);
  return out;
}

List<int> webpImageBytes({int width = 7, int height = 9}) {
  List<int> u32(int value) => [
    value & 0xff,
    (value >> 8) & 0xff,
    (value >> 16) & 0xff,
    (value >> 24) & 0xff,
  ];
  final bits = (width - 1) | ((height - 1) << 14);
  final payload = [0x2f, ...u32(bits)];
  final chunk = [...'VP8L'.codeUnits, ...u32(payload.length), ...payload, 0];
  final riffSize = 4 + chunk.length;
  return [...'RIFF'.codeUnits, ...u32(riffSize), ...'WEBP'.codeUnits, ...chunk];
}

int _crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) != 0 ? 0xedb88320 ^ (crc >>> 1) : crc >>> 1;
    }
  }
  return (crc ^ 0xffffffff) & 0xffffffff;
}
