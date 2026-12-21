import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../data/backup/data_transfer_service.dart';
import '../../../data/backup/platform_file_adapter.dart';
import '../../../domain/entities/balance_audit.dart';
import '../../../domain/value_objects/transaction_query.dart';
import '../../shared/feedback.dart';
import '../../shared/formatting.dart';

class DataManagementPage extends ConsumerStatefulWidget {
  const DataManagementPage({super.key, this.initialQuery});

  final TransactionQuery? initialQuery;

  @override
  ConsumerState<DataManagementPage> createState() => _DataManagementPageState();
}

class _DataManagementPageState extends ConsumerState<DataManagementPage> {
  bool _includeBom = false;
  bool _csvBusy = false;
  bool _backupBusy = false;
  bool _auditBusy = false;
  CsvDeliveryResult? _csvReceipt;
  BackupDeliveryResult? _backupReceipt;
  FileDeliveryMode? _lastBackupMode;
  String? _csvMessage;
  String? _backupMessage;
  String? _auditMessage;
  Object? _csvError;
  Object? _backupError;
  Object? _auditError;

  @override
  Widget build(BuildContext context) {
    final audit = ref.watch(balanceAuditProvider);
    final bootstrap = ref.watch(appBootstrapProvider).asData?.value;
    return Scaffold(
      appBar: AppBar(title: const Text('数据管理')),
      body: PageList(
        children: [
          Text('数据量与全量清空', style: Theme.of(context).textTheme.titleLarge),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                '逐表查看存活记录与软删墓碑、数据库和附件占用，并在强二次确认后清空全部账本数据与受管缓存；清空后可直接重新开账或从 .wmmbackup 恢复。',
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              key: const Key('open-data-volume'),
              onPressed: () => context.push('/settings/data/volume'),
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('查看数据量与清空账本'),
            ),
          ),
          const Divider(height: 36),
          Text('本地存储管理', style: Theme.of(context).textTheme.titleLarge),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                '查看账本数据库、去重后的存活原图、缩略图缓存、临时文件与待回收附件空间，'
                '并可独立清理缓存或执行附件空间回收（GC）。',
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonal(
              key: const Key('open-storage-management'),
              onPressed: () => context.push('/settings/storage'),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text('存储与缓存管理', textAlign: TextAlign.center),
              ),
            ),
          ),
          const Divider(height: 36),
          Text('多来源账单导入', style: Theme.of(context).textTheme.titleLarge),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                '可从 Android 系统文件选择器只读选择 WMM CSV v1、ezBookkeeping CSV/TSV 或声明式自定义 CSV。'
                '导入先预检、后单事务原子提交；来源文件 URI 和绝对路径不会写入数据库。',
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('open-import-wizard'),
            onPressed: () => context.push('/settings/data/import'),
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('导入账单'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('open-import-presets'),
            onPressed: () => context.push('/settings/data/import/presets'),
            icon: const Icon(Icons.bookmarks_outlined),
            label: const Text('导入预设'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('open-import-batches'),
            onPressed: () => context.push('/settings/data/import/batches'),
            icon: const Icon(Icons.history),
            label: const Text('导入记录'),
          ),
          const Divider(height: 36),
          Text('CSV 导出', style: Theme.of(context).textTheme.titleLarge),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('CSV 包含真实金额，不受界面“隐藏金额”遮罩影响。CSV 仅用于查看和交换，不能用于完整恢复账本。'),
            ),
          ),
          SwitchListTile(
            key: const Key('csv-include-bom'),
            contentPadding: EdgeInsets.zero,
            title: const Text('包含 UTF-8 BOM'),
            subtitle: const Text('便于部分表格软件识别中文编码'),
            value: _includeBom,
            onChanged: _csvBusy
                ? null
                : (value) => setState(() => _includeBom = value),
          ),
          Text('全部导出范围：全部存活交易（包括收入、支出、转账与期初）。'),
          if (widget.initialQuery != null) ...[
            const SizedBox(height: 8),
            Text(
              '当前筛选范围：${describeTransactionQuery(widget.initialQuery)}',
              key: const Key('csv-filter-scope'),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('export-all-csv'),
            onPressed: _csvBusy ? null : () => _exportCsv(null),
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('导出全部存活交易 CSV'),
          ),
          if (widget.initialQuery != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('export-filtered-csv'),
              onPressed: _csvBusy
                  ? null
                  : () => _exportCsv(widget.initialQuery),
              icon: const Icon(Icons.filter_alt_outlined),
              label: const Text('导出当前筛选范围 CSV'),
            ),
          ],
          if (_csvBusy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(key: Key('csv-generation-progress')),
          ],
          if (_csvMessage != null) ...[
            const SizedBox(height: 8),
            Text(_csvMessage!, key: const Key('csv-status-message')),
          ],
          if (_csvError != null) ...[
            const SizedBox(height: 8),
            _operationError(_csvError!, key: const Key('csv-error')),
          ],
          if (_csvReceipt != null) ...[
            const SizedBox(height: 8),
            _csvReceiptCard(_csvReceipt!),
          ],
          const Divider(height: 36),
          Text('完整本地备份', style: Theme.of(context).textTheme.titleLarge),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                '完整备份包含全部明文账务数据、已删除记录、设置、手工报价及校验信息。请妥善保管，不要发送给不可信对象。',
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('save-full-backup'),
            onPressed: _backupBusy
                ? null
                : () => _exportBackup(FileDeliveryMode.save),
            icon: const Icon(Icons.save_alt),
            label: const Text('保存完整备份 (.wmmbackup)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('share-full-backup'),
            onPressed: _backupBusy
                ? null
                : () => _exportBackup(FileDeliveryMode.share),
            icon: const Icon(Icons.ios_share),
            label: const Text('通过系统分享完整备份'),
          ),
          if (_backupBusy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(
              key: Key('backup-generation-progress'),
            ),
          ],
          if (_backupMessage != null) ...[
            const SizedBox(height: 8),
            Text(_backupMessage!, key: const Key('backup-status-message')),
          ],
          if (_backupError != null) ...[
            const SizedBox(height: 8),
            _operationError(_backupError!, key: const Key('backup-error')),
          ],
          if (_backupReceipt != null) ...[
            const SizedBox(height: 8),
            _backupReceiptCard(_backupReceipt!, _lastBackupMode!),
          ],
          const Divider(height: 36),
          Text('账本完整性诊断', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          _auditSection(audit),
          const Divider(height: 36),
          Text('空库恢复', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('恢复只允许在空库执行；已有数据（包括墓碑）的账本不会被覆盖、合并或重置。'),
          const SizedBox(height: 4),
          Text(switch (bootstrap?.isEmpty) {
            true => '当前状态：空库，可进入恢复页预检。',
            false => '当前状态：账本非空（含墓碑），恢复操作会被拒绝。',
            null => '当前状态：正在读取账本。',
          }, key: const Key('restore-target-status')),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('open-restore'),
            onPressed: bootstrap == null
                ? null
                : () => context.push('/restore'),
            icon: const Icon(Icons.restore),
            label: const Text('进入空库恢复'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCsv(TransactionQuery? query) async {
    if (_csvBusy) return;
    final confirmed = await confirmAction(
      context,
      '确认导出 CSV',
      'CSV 将包含真实金额，即使界面已隐藏金额。CSV 不能用于完整恢复账本。是否继续？',
      confirm: '继续导出',
    );
    if (!mounted) return;
    if (!confirmed) {
      setState(() {
        _csvError = null;
        _csvReceipt = null;
        _csvMessage = '已取消导出，未生成或保存文件。';
      });
      return;
    }
    setState(() {
      _csvBusy = true;
      _csvError = null;
      _csvReceipt = null;
      _csvMessage = null;
    });
    try {
      final result = await ref
          .read(dataTransferServiceProvider)
          .exportCsv(query: query, includeBom: _includeBom);
      if (!mounted) return;
      setState(() {
        _csvReceipt = result;
        _csvMessage = result.delivery.isCancelled
            ? '已取消保存，未登记为成功导出；账本未修改。'
            : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _csvError = error);
    } finally {
      if (mounted) setState(() => _csvBusy = false);
    }
  }

  Future<void> _exportBackup(FileDeliveryMode mode) async {
    if (_backupBusy) return;
    final action = mode == FileDeliveryMode.save ? '保存' : '分享';
    final confirmed = await confirmAction(
      context,
      '确认$action完整备份',
      '完整备份包含全部明文账务数据、已删除记录和设置。文件未加密，请只交给可信位置或对象。是否继续？',
      confirm: '继续$action',
    );
    if (!mounted) return;
    if (!confirmed) {
      setState(() {
        _backupError = null;
        _backupReceipt = null;
        _backupMessage = '已取消$action完整备份，账本未修改。';
      });
      return;
    }
    setState(() {
      _backupBusy = true;
      _lastBackupMode = mode;
      _backupError = null;
      _backupReceipt = null;
      _backupMessage = null;
    });
    try {
      final result = await ref
          .read(dataTransferServiceProvider)
          .exportFullBackup(mode: mode);
      if (!mounted) return;
      setState(() {
        _backupReceipt = result;
        _backupMessage = result.delivery.isCancelled
            ? '已取消$action，未登记为成功；账本未修改。'
            : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _backupError = error);
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _rebuildProjections() async {
    if (_auditBusy) return;
    setState(() {
      _auditBusy = true;
      _auditMessage = null;
      _auditError = null;
    });
    final result = await ref
        .read(balanceProjectionServiceProvider)
        .rebuildAll();
    if (!mounted) return;
    switch (result) {
      case Success():
        ref.invalidate(balanceAuditProvider);
        setState(() {
          _auditBusy = false;
          _auditMessage = '余额投影已从交易事实重建，并重新核对通过。';
        });
      case Failure(:final error):
        setState(() {
          _auditBusy = false;
          _auditError = error;
        });
    }
  }

  Widget _auditSection(AsyncValue<BalanceAudit> state) => state.when(
    loading: () => const Row(
      children: [
        SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        SizedBox(width: 10),
        Expanded(child: Text('正在从交易事实核对余额投影…')),
      ],
    ),
    error: (error, _) => ErrorNotice(error),
    data: (audit) {
      final repairable = audit.issues.where((issue) => issue.repairable).length;
      final badFacts = audit.issues.length - repairable;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            audit.isClean
                ? '审计通过：交易事实与全部账户余额投影一致。'
                : audit.factsValid
                ? '发现 $repairable 项余额投影偏差；交易事实有效，可执行重建。'
                : '发现 $badFacts 项坏事实及 $repairable 项投影偏差；坏事实已明确报错，禁止自动重建。',
            key: const Key('balance-audit-summary'),
          ),
          for (final issue in audit.issues)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _auditIssueText(issue),
                key: Key('audit-issue-${issue.code}'),
              ),
            ),
          if (audit.factsValid && !audit.isClean) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('rebuild-projections'),
              onPressed: _auditBusy ? null : _rebuildProjections,
              icon: const Icon(Icons.build_circle_outlined),
              label: Text(_auditBusy ? '正在重建…' : '重建全部余额投影'),
            ),
          ],
          if (_auditMessage != null) ...[
            const SizedBox(height: 8),
            Text(_auditMessage!, key: const Key('rebuild-success')),
          ],
          if (_auditError != null) ...[
            const SizedBox(height: 8),
            _operationError(_auditError!, key: const Key('rebuild-error')),
          ],
        ],
      );
    },
  );

  Widget _operationError(Object error, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      _operationFailureMessage(error),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _csvReceiptCard(CsvDeliveryResult receipt) {
    final export = receipt.export;
    final delivered = receipt.delivery.isCompleted;
    return Card(
      key: const Key('csv-receipt'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              delivered ? 'CSV 保存成功' : 'CSV 保存已取消',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              '范围：${export.filtered ? describeTransactionQuery(widget.initialQuery) : '全部存活交易'}',
            ),
            Text('条数：${export.rowCount} 条逻辑交易'),
            Text('生成时间（UTC）：${export.generatedAtUtc.toIso8601String()}'),
            Text('UTF-8 BOM：${export.includeBom ? '包含' : '不包含'}'),
            const Text('文件含真实金额，不受界面隐藏金额影响；不可用于完整恢复。'),
          ],
        ),
      ),
    );
  }

  Widget _backupReceiptCard(
    BackupDeliveryResult receipt,
    FileDeliveryMode mode,
  ) {
    final export = receipt.export;
    final delivered = receipt.delivery.isCompleted;
    final rows = export.tables.values.fold<int>(
      0,
      (total, table) => total + table.rowCount,
    );
    final tombstones = export.tables.values.fold<int>(
      0,
      (total, table) => total + table.tombstoneCount,
    );
    return Card(
      key: const Key('backup-receipt'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              delivered
                  ? mode == FileDeliveryMode.save
                        ? '完整备份保存成功'
                        : '已打开系统分享面板'
                  : mode == FileDeliveryMode.save
                  ? '完整备份保存已取消'
                  : '完整备份分享已取消',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text('账本 ID：${export.ledgerId}'),
            Text(
              '格式：备份 v${export.backupFormatVersion} · Schema v${export.databaseSchemaVersion}',
            ),
            Text('数据库表：${export.tables.length} 张，$rows 行，墓碑 $tombstones 行'),
            Text('大小：${_formatBytes(export.byteSize)}'),
            Text('生成时间（UTC）：${export.createdAtUtc.toIso8601String()}'),
            Text('快照时间（UTC）：${export.snapshotAtUtc.toIso8601String()}'),
            SelectableText('SHA-256：${export.sha256}'),
            const Text('备份包含完整明文数据，请妥善保管。'),
          ],
        ),
      ),
    );
  }
}

String describeTransactionQuery(TransactionQuery? query) {
  if (query == null) return '全部存活交易';
  final parts = <String>[];
  if (query.timezone != null) parts.add('时区 ${query.timezone}');
  if (query.startDate != null || query.endDateExclusive != null) {
    parts.add(
      '日期 ${query.startDate?.toString() ?? '不限'} 至 ${query.endDateExclusive?.toString() ?? '不限'}（结束日不含）',
    );
  }
  if (query.kinds.isNotEmpty) {
    parts.add(
      '类型 ${query.kinds.map((kind) => switch (kind.name) {
        'income' => '收入',
        'expense' => '支出',
        'transfer' => '转账',
        'opening' => '期初',
        _ => kind.name,
      }).join('/')}',
    );
  }
  if (query.matchNone) parts.add('明确无匹配');
  if (query.accountIds.isNotEmpty) parts.add('账户 ${query.accountIds.length} 个');
  if (query.categoryIds.isNotEmpty) {
    parts.add('包含分类 ${query.categoryIds.length} 项');
  }
  if (query.excludedCategoryIds.isNotEmpty) {
    parts.add('排除分类 ${query.excludedCategoryIds.length} 项');
  }
  if (query.amount != null) {
    final range = query.amount!;
    parts.add(
      '金额 ${range.currencyCode} '
      '${range.minMinor == null ? '不限' : formatMinorInt(range.minMinor!)}'
      '～${range.maxMinor == null ? '不限' : formatMinorInt(range.maxMinor!)}',
    );
  }
  if (query.noteKeyword?.isNotEmpty == true) parts.add('备注关键词');
  return parts.isEmpty ? '全部存活交易（无额外筛选）' : parts.join(' · ');
}

String _operationFailureMessage(Object error) => switch (error) {
  PlatformFileFailure(:final kind) => switch (kind) {
    PlatformFileFailureKind.permissionDenied => '系统文件授权被拒绝，请重新选择位置并允许访问。',
    PlatformFileFailureKind.unavailable => '当前设备不支持所需的系统文件操作。',
    PlatformFileFailureKind.storageIo => '写入或读取目标失败：存储空间不足或系统文件读写中断。',
    PlatformFileFailureKind.tooLarge => '所选文件超过允许的大小上限，未执行文件操作。',
  },
  StorageFailure() => '生成或写入文件失败：应用私有存储不可用、空间不足或读写中断。',
  IntegrityFailure(:final message) => '账本完整性检查未通过，未生成成功文件：$message',
  BackupIncompatible(:final message) => '备份校验失败：$message',
  AppFailure() => failureMessage(error),
  _ => '操作失败：$error',
};

String _auditIssueText(AuditIssue issue) {
  final target = issue.accountId ?? issue.transactionId;
  final suffix = target == null ? '' : '（对象 $target）';
  final description = switch (issue.code) {
    'balance_mismatch' => '投影余额与交易事实不一致（可重建）',
    'missing_projection' => '叶子账户缺少余额投影（可重建）',
    'duplicate_projection' => '账户存在重复余额投影（可重建）',
    'extra_projection' => '非叶子账户存在多余余额投影（可重建）',
    'invalid_fact' => '坏事实：${issue.message}',
    'deleted_account_contribution' => '已删账户仍保留存活交易贡献：${issue.message}',
    _ => '${issue.code}：${issue.message}',
  };
  return '• $description$suffix';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
