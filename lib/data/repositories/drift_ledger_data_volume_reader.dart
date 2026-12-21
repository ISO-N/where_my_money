import '../../domain/entities/ledger_data_volume.dart';
import '../../domain/ports/ledger_data_maintenance.dart';
import '../local/app_database.dart';

final class DriftLedgerDataVolumeReader implements LedgerDataVolumeReader {
  const DriftLedgerDataVolumeReader(this.database);

  final AppDatabase database;

  @override
  Future<LedgerDataVolume> loadVolume() => database.transaction(() async {
    Future<VolumeCount> counts(String table) async {
      final row = await database
          .customSelect(
            'SELECT COUNT(*) AS total, '
            'COALESCE(SUM(CASE WHEN deleted_at IS NULL THEN 1 ELSE 0 END), 0) AS live '
            'FROM "$table"',
          )
          .getSingle();
      final total = row.read<int>('total');
      final live = row.read<int>('live');
      return VolumeCount(live: live, tombstones: total - live);
    }

    Future<List<VolumeSlice>> slices(
      String table,
      String expression,
      Map<String, String> labels,
    ) async {
      final rows = await database
          .customSelect(
            'SELECT $expression AS bucket, COUNT(*) AS n FROM "$table" GROUP BY bucket',
          )
          .get();
      final byKey = <String, int>{for (final key in labels.keys) key: 0};
      for (final row in rows) {
        byKey[row.read<String>('bucket')] = row.read<int>('n');
      }
      return [
        for (final entry in labels.entries)
          VolumeSlice(
            key: entry.key,
            label: entry.value,
            count: byKey[entry.key]!,
          ),
      ];
    }

    Future<LedgerTableVolume> simple(String table, String label) async =>
        LedgerTableVolume(
          table: table,
          label: label,
          counts: await counts(table),
        );

    final tables = <LedgerTableVolume>[
      LedgerTableVolume(
        table: 'accounts',
        label: '账户',
        counts: await counts('accounts'),
        slices: await slices(
          'accounts',
          "CASE WHEN kind = 'group' THEN 'group' "
              "WHEN parent_id IS NOT NULL THEN 'sub' ELSE 'independent' END",
          const {'independent': '独立账户', 'group': '组合父级', 'sub': '子账户'},
        ),
      ),
      LedgerTableVolume(
        table: 'transaction_categories',
        label: '分类',
        counts: await counts('transaction_categories'),
        slices: await slices(
          'transaction_categories',
          "CASE WHEN level = 1 THEN 'level1' ELSE 'level2' END",
          const {'level1': '一级分类', 'level2': '二级分类'},
        ),
      ),
      LedgerTableVolume(
        table: 'transactions',
        label: '交易',
        counts: await counts('transactions'),
        slices: await slices(
          'transactions',
          "CASE WHEN kind = 'opening' THEN 'opening' ELSE 'ordinary' END",
          const {'ordinary': '普通交易', 'opening': '期初'},
        ),
      ),
      LedgerTableVolume(
        table: 'templates',
        label: '模板',
        counts: await counts('templates'),
        slices: await slices('templates', 'template_kind', const {
          'normal': '普通模板',
          'scheduled': '计划模板',
        }),
      ),
      await simple('scheduled_occurrences', '计划发生记录'),
      await simple('exchange_rates', '手工汇率'),
      await simple('app_settings', '设置与偏好'),
      await simple('tags', '标签'),
      await simple('transaction_tags', '交易标签关系'),
      await simple('template_tags', '模板标签关系'),
      await simple('import_presets', '导入预设'),
      LedgerTableVolume(
        table: 'import_batches',
        label: '导入批次',
        counts: await counts('import_batches'),
        slices: await slices('import_batches', 'status', const {
          'committed': '已提交',
          'reverted': '已撤销',
        }),
      ),
      await simple('transaction_import_links', '导入来源链接'),
      LedgerTableVolume(
        table: 'transaction_attachments',
        label: '图片附件',
        counts: await counts('transaction_attachments'),
        slices: await slices(
          'transaction_attachments',
          "CASE WHEN purged_at IS NOT NULL THEN 'purged' "
              "WHEN deleted_at IS NOT NULL THEN 'pending_purge' ELSE 'live' END",
          const {'live': '存活', 'pending_purge': '待回收', 'purged': '已清理'},
        ),
      ),
    ];
    return LedgerDataVolume(tables: tables);
  });
}
