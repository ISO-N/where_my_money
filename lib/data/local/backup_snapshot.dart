import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../domain/receipt.dart';

typedef BackupRow = Map<String, Object?>;

const backupSchema = 10;

// Ordered for insertion; deferred foreign keys permit ledger defaults and refunds.
const backupColumns = <String, String>{
  'profile': 'id,base,rate_provider,rate_auto_update,rate_cache_seconds',
  'accounts': 'id,name,type,group_name,currency,opening,icon,color,hidden,include_in_assets,position,version',
  'ledgers': 'id,label,default_account,hidden,position,version',
  'categories':
      'id,parent,label,kind,color,icon,group_id,position,hidden,preset_key',
  'category_groups': 'id,kind,label,icon,color,position,hidden',
  'category_ledger_visibility': 'ledger,category',
  'category_group_ledger_visibility': 'ledger,category_group',
  'recurring_rule': 'id,version,snapshot,checked_through',
  'recurring_occurrence': 'id,rule_id,planned,snapshot,status,entry_id,error',
  'transactions': 'id,version,type,occurred,offset_minutes,currency,total,title,note,refund_of',
  'account_movement': 'id,tx,position,account,amount,settled',
  'line_item': 'id,tx,position,ledger,category,name,price,quantity,fixed_discount,actual,original_item,returned_quantity',
  'transaction_fx':
      'tx,source,target,day,rate,manual,provider,numerator,denominator',
  'attachments': 'file,tx',
  'asset_valuation': 'id,account,version,occurred,offset_minutes,value,note',
  'entry_template': 'id,version,name,type,currency,total,title,note,ledger,category,hidden,position',
  'template_item':
      'template,position,ledger,category,name,price,quantity,fixed_discount',
  'template_payment': 'template,position,account,settled,actual',
  'exchange_rate':
      'source,target,day,rate,manual,fetched,provider,numerator,denominator',
  'rate_refresh': 'provider,checked,day,complete',
  'pending_changes': 'entity,record_id,operation_id,deleted',
};

Object? _canonical(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _canonical(value[key])};
  }
  if (value is List) return value.map(_canonical).toList();
  return value;
}

String canonicalJson(Object? value) => jsonEncode(_canonical(value));
String backupDigest(Object? value) =>
    sha256.convert(utf8.encode(canonicalJson(value))).toString();

class BackupSnapshot {
  BackupSnapshot(
    Map<String, List<BackupRow>> tables, {
    this.schema = backupSchema,
  }) : tables = Map.unmodifiable({
         for (final entry in tables.entries)
           entry.key: List<BackupRow>.unmodifiable(
             entry.value.map((r) => Map<String, Object?>.unmodifiable(r)),
           ),
       });
  final Map<String, List<BackupRow>> tables;
  final int schema;
  List<BackupRow> rows(String table) => tables[table]!;
  String get ownerId => rows('profile').single['id'] as String;
  Set<String> get photos => {
    for (final row in rows('attachments')) row['file'] as String,
  };
  String get fingerprint => backupDigest(tables);

  // Public quote refreshes and operation bookkeeping aren't user edits.
  String get personalFingerprint => backupDigest({
    for (final entry in tables.entries)
      if (entry.key != 'rate_refresh' &&
          entry.key != 'pending_changes' &&
          backupColumns.containsKey(entry.key))
        entry.key: entry.key == 'exchange_rate'
            ? entry.value.where((r) => r['manual'] == 1).toList()
            : entry.value,
  });

  Map<String, Object?> toJson() => {'schema': schema, 'tables': tables};

  factory BackupSnapshot.fromJson(Map<String, dynamic> json) {
    final schema = json['schema'];
    if (schema is! int || schema < 5 || schema > backupSchema) {
      throw const FormatException('此备份的数据版本暂不支持，请更新应用后重试');
    }
    final source = json['tables'];
    if (source is! Map) {
      throw const FormatException('备份缺少必要的数据');
    }
    final columnsByTable = switch (schema) {
      5 => _schema5Columns,
      6 => _schema6Columns,
      7 => _schema7Columns,
      8 => _schema8Columns,
      9 => _schema9Columns,
      _ => backupColumns,
    };
    if (source.length != columnsByTable.length ||
        !columnsByTable.keys.every(source.containsKey)) {
      throw const FormatException('备份缺少必要的数据');
    }
    final tables = <String, List<BackupRow>>{};
    List<BackupRow>? upgradedGroups;
    for (final entry in columnsByTable.entries) {
      final columns = {'rowid', ...entry.value.split(',')};
      final raw = source[entry.key];
      if (raw is! List) throw const FormatException('备份数据格式不正确');
      final parsed = [
        for (final row in raw)
          if (row is Map &&
              row.length == columns.length &&
              columns.every(row.containsKey) &&
              row['rowid'] is int &&
              (row['rowid'] as int) > 0 &&
              row.values.every((v) => v == null || v is String || v is int))
            Map<String, Object?>.from(row)
          else
            throw const FormatException('备份中的记录格式不正确'),
      ];
      if (schema == 5 && entry.key == 'categories') {
        final (rows, groups) = _upgradeV5CategoryRows(parsed);
        tables[entry.key] = rows;
        upgradedGroups = groups;
      } else {
        tables[entry.key] = parsed;
      }
    }
    if (upgradedGroups != null) {
      tables['category_groups'] = upgradedGroups;
      tables['category_ledger_visibility'] = const [];
    }
    if (schema < 7) {
      tables['category_group_ledger_visibility'] = const [];
      tables['recurring_rule'] = const [];
      tables['recurring_occurrence'] = const [];
    }
    if (schema < 8) {
      for (final row in tables['accounts']!) {
        row.addAll({
          'hidden': 0,
          'include_in_assets': 1,
          'position': (row['rowid'] as int) - 1,
          'version': 1,
        });
      }
    }
    if (schema < 9) {
      for (final row in tables['ledgers']!) {
        row.addAll({
          'hidden': 0,
          'position': (row['rowid'] as int) - 1,
          'version': 1,
        });
      }
    }
    if (schema < 10) {
      for (final row in tables['entry_template']!) {
        row['hidden'] = 0;
        row['position'] = (row['rowid'] as int) - 1;
      }
    }
    final snapshot = BackupSnapshot(tables);
    if (snapshot.rows('profile').length != 1 ||
        snapshot.ownerId.isEmpty ||
        snapshot.photos.any((name) => !safeBackupName(name))) {
      throw const FormatException('备份的个人数据或照片信息不正确');
    }
    return snapshot;
  }
}

final _schema9Columns = <String, String>{
  ...backupColumns,
  'entry_template':
      'id,version,name,type,currency,total,title,note,ledger,category',
};

final _schema8Columns = <String, String>{
  ..._schema9Columns,
  'ledgers': 'id,label,default_account',
};

final _schema7Columns = <String, String>{
  ..._schema8Columns,
  'accounts': 'id,name,type,group_name,currency,opening,icon,color',
};

final _schema6Columns = <String, String>{
  for (final entry in _schema7Columns.entries)
    if (!{
      'category_group_ledger_visibility',
      'recurring_rule',
      'recurring_occurrence',
    }.contains(entry.key))
      entry.key: entry.value,
};

final _schema5Columns = <String, String>{
  for (final entry in _schema6Columns.entries)
    if (entry.key != 'category_groups' &&
        entry.key != 'category_ledger_visibility')
      entry.key: entry.key == 'categories'
          ? 'id,parent,label,kind,color,icon'
          : entry.value,
};

(List<BackupRow>, List<BackupRow>) _upgradeV5CategoryRows(
  List<BackupRow> categories,
) {
  final groups = <String, BackupRow>{};
  var categoryPosition = 0;
  for (final row in categories) {
    final id = row['id'] as String;
    final kind = row['kind'] as String;
    final parent = row['parent'] as String;
    final set = Category.values.where((c) => c.id == id).firstOrNull;
    final groupId = set?.groupId ?? 'legacy/$kind/$parent';
    final groupPosition = groups.length;
    groups.putIfAbsent(
      groupId,
      () => {
        'rowid': groupPosition + 1,
        'id': groupId,
        'kind': kind,
        'label': parent,
        'icon': row['icon'],
        'color': row['color'],
        'position': groupPosition,
        'hidden': 0,
      },
    );
    row['group_id'] = groupId;
    row['position'] = categoryPosition++;
    row['hidden'] = 0;
    row['preset_key'] = set?.presetKey;
  }
  return (categories, groups.values.toList());
}

bool safeBackupName(String name) =>
    name.isNotEmpty &&
    name != '.' &&
    name != '..' &&
    !name.contains(RegExp(r'[/ :]'));
