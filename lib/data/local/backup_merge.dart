import 'package:uuid/uuid.dart';

import '../../domain/backup.dart';
import '../../domain/presets.dart';
import '../../domain/receipt.dart';
import 'backup_snapshot.dart';

class RestoreRename {
  const RestoreRename(this.key, this.label, this.name);
  final String key, label, name;
}

class BackupMerge {
  const BackupMerge(this.snapshot, this.conflicts, this.changes, this.renames);
  final BackupSnapshot snapshot;
  final List<RestoreConflict> conflicts;
  final RestoreChanges changes;
  final List<RestoreRename> renames;
}

class _Group {
  _Group(this.entity, this.key);
  final String entity, key;
  final tables = <String, List<BackupRow>>{};
  final tombstones = <BackupRow>[];
  void add(String table, BackupRow row) => (tables[table] ??= []).add(row);
  List<BackupRow> get records => entity == 'category_catalog'
      ? [...?tables['categories'], ...?tables['category_groups']]
      : tables[_tableFor(entity)] ?? [];

  Object get contents => {
    'tables': {
      for (final t in tables.entries)
        t.key: t.value.map((r) => canonicalJson(_businessRow(r))).toList()
          ..sort(),
    },
    'deleted': [
      for (final row in tombstones)
        canonicalJson({'entity': row['entity'], 'id': row['record_id']}),
    ]..sort(),
  };
}

String _tableFor(String entity) => switch (entity) {
  'account' => 'accounts',
  'ledger' => 'ledgers',
  'category' => 'categories',
  'category_group' => 'category_groups',
  'recurring' => 'recurring_rule',
  'transaction' => 'transactions',
  'valuation' => 'asset_valuation',
  'template' => 'entry_template',
  'rate' => 'exchange_rate',
  _ => throw const FormatException('备份的记录类型无效'),
};

BackupRow _businessRow(BackupRow row) => {
  for (final field in row.entries)
    if (!{'rowid', 'version', 'fetched'}.contains(field.key))
      field.key: field.value,
};
String _rateId(BackupRow row) =>
    '${row['source']}/${row['target']}/${row['day']}';

Map<String, _Group> _groups(
  BackupSnapshot snapshot,
  Map<String, String> roots,
  Map<String, String> valuationKeys,
) {
  final groups = <String, _Group>{};
  final recurringEntries = {
    for (final row in snapshot.rows('recurring_occurrence'))
      if (row['entry_id'] is String)
        row['entry_id'] as String: row['rule_id'] as String,
  };
  _Group group(String entity, String id) {
    if (entity == 'category' || entity == 'category_group') {
      return groups.putIfAbsent(
        'category_catalog:all',
        () => _Group('category_catalog', 'all'),
      );
    }
    if (entity == 'transaction') {
      final rule = recurringEntries[roots[id] ?? id];
      if (rule != null) {
        return groups.putIfAbsent(
          'recurring:$rule',
          () => _Group('recurring', rule),
        );
      }
    }
    final key = switch (entity) {
      'transaction' => roots[id] ?? id,
      'valuation' => valuationKeys[id] ?? id,
      _ => id,
    };
    return groups.putIfAbsent('$entity:$key', () => _Group(entity, key));
  }

  for (final entity in [
    'account',
    'ledger',
    'category_group',
    'category',
    'transaction',
    'valuation',
    'template',
    'rate',
    'recurring',
  ]) {
    final table = _tableFor(entity);
    for (final row in snapshot.rows(table)) {
      if (entity == 'rate' && row['manual'] != 1) continue;
      group(
        entity,
        entity == 'rate' ? _rateId(row) : row['id'] as String,
      ).add(table, row);
    }
  }
  for (final table in [
    'account_movement',
    'line_item',
    'transaction_fx',
    'attachments',
  ]) {
    for (final row in snapshot.rows(table)) {
      group('transaction', row['tx'] as String).add(table, row);
    }
  }
  for (final table in ['template_item', 'template_payment']) {
    for (final row in snapshot.rows(table)) {
      group('template', row['template'] as String).add(table, row);
    }
  }
  for (final row in snapshot.rows('recurring_occurrence')) {
    group(
      'recurring',
      row['rule_id'] as String,
    ).add('recurring_occurrence', row);
  }
  for (final row in snapshot.rows('pending_changes')) {
    final entity = row['entity'];
    if (row['deleted'] == 1 &&
        {
          'account',
          'ledger',
          'category',
          'category_group',
          'transaction',
          'valuation',
          'template',
          'rate',
          'recurring',
        }.contains(entity)) {
      group(entity as String, row['record_id'] as String).tombstones.add(row);
    }
  }
  for (final row in snapshot.rows('category_ledger_visibility')) {
    groups['category_catalog:all']?.add('category_ledger_visibility', row);
  }
  for (final row in snapshot.rows('category_group_ledger_visibility')) {
    groups['category_catalog:all']?.add(
      'category_group_ledger_visibility',
      row,
    );
  }
  return groups;
}

BackupMerge mergeBackup(
  BackupSnapshot local,
  BackupSnapshot backup, {
  Map<String, RestoreChoice> choices = const {},
  Map<String, String> renameChoices = const {},
}) {
  if (local.ownerId != backup.ownerId) {
    throw const FormatException('只能合并同一份个人数据的备份，请选择完整替换');
  }
  final roots = <String, String>{};
  final valuationKeys = <String, String>{};
  for (final source in [local, backup]) {
    for (final row in source.rows('transactions')) {
      roots[row['id'] as String] = (row['refund_of'] ?? row['id']) as String;
    }
    for (final row in source.rows('asset_valuation')) {
      valuationKeys[row['id'] as String] =
          '${row['account']}/${row['occurred']}';
    }
  }
  final current = _groups(local, roots, valuationKeys);
  final incoming = _groups(backup, roots, valuationKeys);
  final tables = <String, List<BackupRow>>{
    for (final table in backupColumns.keys) table: [],
  };
  for (final table in ['profile', 'rate_refresh']) {
    tables[table]!.addAll(local.rows(table).map(Map<String, Object?>.from));
  }
  final public = <String, BackupRow>{};
  for (final source in [backup, local]) {
    for (final row
        in source.rows('exchange_rate').where((r) => r['manual'] != 1)) {
      public['${_rateId(row)}/${row['provider']}'] = row;
    }
  }
  tables['exchange_rate']!.addAll(public.values.map(Map<String, Object?>.from));
  final pending = {
    for (final row in local.rows('pending_changes'))
      '${row['entity']}:${row['record_id']}': Map<String, Object?>.from(row),
  };
  final conflicts = <RestoreConflict>[];
  final imported = <String>{};
  var added = 0, replaced = 0, deleted = 0, skipped = 0;
  for (final id in {...current.keys, ...incoming.keys}) {
    final before = current[id], after = incoming[id];
    final same =
        before != null &&
        after != null &&
        canonicalJson(before.contents) == canonicalJson(after.contents);
    var selected = before ?? after!;
    var changed = before == null;
    if (before != null && after != null && !same) {
      conflicts.add(
        RestoreConflict(
          id,
          _title(before.records.isEmpty ? after : before),
          _describe(before, local),
          _describe(after, backup),
        ),
      );
      if (choices[id] == RestoreChoice.backup) {
        selected = after;
        changed = true;
      }
    }
    if (same || after == null || !changed) {
      skipped++;
    } else if (before == null) {
      if (selected.records.isNotEmpty) added++;
    } else if (selected.records.isEmpty) {
      deleted++;
    } else {
      replaced++;
    }
    for (final entry in selected.tables.entries) {
      for (final original in entry.value) {
        final row = Map<String, Object?>.from(original);
        if (changed) {
          row.remove('rowid');
          final old = local
              .rows(entry.key)
              .where((r) => r['id'] != null && r['id'] == row['id'])
              .firstOrNull;
          if (old != null) row['rowid'] = old['rowid'];
          if (row.containsKey('version') && old != null) {
            row['version'] = (old['version'] as int) + 1;
          }
          if (row['id'] is String) imported.add('${entry.key}:${row['id']}');
        }
        tables[entry.key]!.add(row);
      }
    }
    if (changed) {
      final entity = selected.entity;
      if (entity == 'category_catalog' || entity == 'recurring') {
        final entityTables = entity == 'category_catalog'
            ? {'categories': 'category', 'category_groups': 'category_group'}
            : {'recurring_rule': 'recurring', 'transactions': 'transaction'};
        for (final entry in entityTables.entries) {
          final oldIds = {
            for (final row in before?.tables[entry.key] ?? <BackupRow>[])
              row['id'] as String,
          };
          final newIds = {
            for (final row in selected.tables[entry.key] ?? <BackupRow>[])
              row['id'] as String,
          };
          for (final record in {
            ...oldIds,
            ...newIds,
            for (final row in selected.tombstones)
              if (row['entity'] == entry.value) row['record_id'] as String,
          }) {
            pending['${entry.value}:$record'] = {
              'entity': entry.value,
              'record_id': record,
              'operation_id': const Uuid().v4(),
              'deleted': newIds.contains(record) ? 0 : 1,
            };
          }
        }
        continue;
      }
      final oldIds = {
        if (before != null)
          for (final r in before.records)
            entity == 'rate' ? _rateId(r) : r['id'] as String,
      };
      final newIds = {
        for (final r in selected.records)
          entity == 'rate' ? _rateId(r) : r['id'] as String,
      };
      for (final record in {
        ...oldIds,
        ...newIds,
        for (final r in selected.tombstones) r['record_id'] as String,
      }) {
        pending['$entity:$record'] = {
          'entity': entity,
          'record_id': record,
          'operation_id': const Uuid().v4(),
          'deleted': newIds.contains(record) ? 0 : 1,
        };
      }
    }
  }
  tables['pending_changes']!.addAll(pending.values);
  // A ledger deletion also removes its local category visibility overrides,
  // even when the category catalog was chosen from the other snapshot.
  final bookIds = tables['ledgers']!.map((row) => row['id']).toSet();
  for (final table in [
    'category_ledger_visibility',
    'category_group_ledger_visibility',
  ]) {
    tables[table]!.removeWhere((row) => !bookIds.contains(row['ledger']));
  }
  final renames = <RestoreRename>[];
  for (final table in ['accounts', 'ledgers']) {
    final field = table == 'accounts' ? 'name' : 'label';
    String unique(BackupRow row, String name) => table == 'accounts'
        ? canonicalJson([row['group_name'], name, row['currency']])
        : name;
    final used = <String>{};
    for (final row in tables[table]!) {
      if (!imported.contains('$table:${row['id']}')) {
        used.add(unique(row, row[field] as String));
      }
    }
    for (final row in tables[table]!) {
      final key = '$table:${row['id']}';
      if (!imported.contains(key)) continue;
      final original = row[field] as String;
      var name = renameChoices[key]?.trim() ?? original;
      if (name.isEmpty ||
          renameChoices.containsKey(key) && used.contains(unique(row, name))) {
        throw const FormatException('导入的账户或账本名称为空或重复，请重新命名');
      }
      var suffix = 1;
      while (used.contains(unique(row, name))) {
        name = '$original（备份${suffix == 1 ? '' : ' $suffix'}）';
        suffix++;
      }
      if (name != original || renameChoices.containsKey(key)) {
        renames.add(RestoreRename(key, original, name));
      }
      row[field] = name;
      used.add(unique(row, name));
    }
  }
  for (final entry in tables.entries) {
    final used = <int>{};
    var next = local
        .rows(entry.key)
        .fold<int>(
          0,
          (n, r) => (r['rowid'] as int) > n ? r['rowid'] as int : n,
        );
    for (final row in entry.value) {
      final old = row['rowid'];
      if (old is! int || !used.add(old)) {
        do {
          next++;
        } while (used.contains(next));
        row['rowid'] = next;
        used.add(next);
      }
    }
    entry.value.sort(
      (a, b) => (a['rowid'] as int).compareTo(b['rowid'] as int),
    );
  }
  return BackupMerge(
    BackupSnapshot(tables),
    List.unmodifiable(conflicts),
    RestoreChanges(
      added: added,
      replaced: replaced,
      deleted: deleted,
      skipped: skipped,
    ),
    List.unmodifiable(renames),
  );
}

String _title(_Group group) {
  final row = group.records.firstOrNull;
  final kind = switch (group.entity) {
    'account' => '账户',
    'ledger' => '账本',
    'category' => '分类',
    'category_group' => '一级分类',
    'category_catalog' => '分类目录',
    'recurring' => '周期交易',
    'transaction' => '小票组',
    'valuation' => '资产估值',
    'template' => '模板',
    'rate' => '手工汇率',
    _ => '记录',
  };
  final name = row?['title'] ?? row?['name'] ?? row?['label'];
  return name is String && name.isNotEmpty ? '$kind：$name' : kind;
}

String _describe(_Group group, BackupSnapshot snapshot) {
  if (group.records.isEmpty) return '已删除';
  String ref(String table, Object? id, String column) =>
      snapshot
          .rows(table)
          .where((r) => r['id'] == id)
          .firstOrNull?[column]
          ?.toString() ??
      '未指定';
  String amount(Object? value, Object? code) =>
      value is int && code is String && currencies.containsKey(code)
      ? '${formatAmount(value, code)} $code'
      : '$value';
  String time(BackupRow r) =>
      DateTime.fromMillisecondsSinceEpoch(r['occurred'] as int, isUtc: true)
          .add(Duration(minutes: r['offset_minutes'] as int))
          .toIso8601String()
          .replaceFirst('T', ' ')
          .replaceFirst('.000Z', '');
  final descriptions = <String>[];
  for (final row in group.records) {
    switch (group.entity) {
      case 'transaction':
        final id = row['id'];
        descriptions.add(
          [
            row['refund_of'] != null ? '退款' : '原交易',
            if ((row['title'] as String).isNotEmpty) row['title'],
            '时间：${time(row)}',
            '金额：${amount(row['total'], row['currency'])}',
            for (final p
                in snapshot
                    .rows('account_movement')
                    .where((r) => r['tx'] == id))
              '账户：${ref('accounts', p['account'], 'name')} ${amount(p['amount'], snapshot.rows('accounts').where((r) => r['id'] == p['account']).first['currency'])}',
            for (final p
                in snapshot.rows('line_item').where((r) => r['tx'] == id))
              '明细：${p['name']} ×${units(p['quantity'] as int)} · ${ref('ledgers', p['ledger'], 'label')} · ${ref('categories', p['category'], 'label')} · ${amount(p['actual'], row['currency'])}'
                  '${p['returned_quantity'] != null ? ' · 退货 ${units(p['returned_quantity'] as int)}' : ''}'
                  ' · 原单价 ${amount(p['price'], row['currency'])}'
                  '${p['fixed_discount'] != null ? ' · 指定优惠 ${amount(p['fixed_discount'], row['currency'])}' : ''}',
            for (final p
                in snapshot.rows('transaction_fx').where((r) => r['tx'] == id))
              '汇率：${p['source']} → ${p['target']} ${p['rate']}（${p['day']}）',
            '照片：${snapshot.rows('attachments').where((r) => r['tx'] == id).length} 张',
            if ((row['note'] as String).isNotEmpty) '备注：${row['note']}',
          ].join('\n'),
        );
      case 'account':
        descriptions.add(
          '${row['group_name']} ${row['name']}\n币种：${row['currency']}\n期初：${amount(row['opening'], row['currency'])}\n类型：${accountTypes[row['type']]?.label ?? row['type']}\n图标：${row['icon']}，颜色：${row['color']}',
        );
      case 'ledger':
        descriptions.add(
          '${row['label']} · ${row['hidden'] == 1 ? '已隐藏' : '显示中'}\n排序：${(row['position'] as int) + 1}\n默认账户：${ref('accounts', row['default_account'], 'name')}',
        );
      case 'category':
        final parent = snapshot
            .rows('category_groups')
            .where((g) => g['id'] == row['group_id'])
            .firstOrNull?['label'];
        descriptions.add(
          '${parent ?? row['parent']} → ${row['label']}\n图标：${row['icon']}，颜色：${row['color']}${row['hidden'] == 1 ? ' · 已隐藏' : ''}',
        );
      case 'category_group':
        descriptions.add(
          '${row['label']}\n图标：${row['icon']}，颜色：${row['color']}${row['hidden'] == 1 ? ' · 已隐藏' : ''}',
        );
      case 'category_catalog':
        descriptions.add(
          '${row['label']} · ${row['kind']}${row['hidden'] == 1 ? ' · 已隐藏' : ''}',
        );
      case 'recurring':
        descriptions.add('规则及其到期事项、已生成交易将一起恢复');
      case 'valuation':
        final account = snapshot
            .rows('accounts')
            .where((r) => r['id'] == row['account'])
            .first;
        descriptions.add(
          '${ref('accounts', row['account'], 'name')}\n时间：${time(row)}\n估值：${amount(row['value'], account['currency'])}\n备注：${row['note']}',
        );
      case 'template':
        final position = row['position'] as int;
        final preceding = snapshot.rows('entry_template').where((other) {
          final slot = other['position'] as int;
          return slot > position ||
              slot == position &&
                  (other['rowid'] as int) > (row['rowid'] as int);
        });
        descriptions.add(
          '${row['name']} · ${row['hidden'] == 1 ? '已隐藏' : '显示中'}\n排序：${preceding.length + 1}\n'
          '标题：${row['title']}\n金额：${row['total'] == null ? '待填写' : amount(row['total'], row['currency'])}\n账本：${ref('ledgers', row['ledger'], 'label')}\n分类：${ref('categories', row['category'], 'label')}\n备注：${row['note']}\n明细 ${group.tables['template_item']?.length ?? 0} 项，账户 ${group.tables['template_payment']?.length ?? 0} 个',
        );
      case 'rate':
        descriptions.add(
          '${row['source']} → ${row['target']}\n日期：${row['day']}\n汇率：${row['rate']}',
        );
    }
  }
  if (group.tombstones.isNotEmpty) descriptions.add('另有已删除的关联记录');
  return descriptions.join('\n\n');
}
