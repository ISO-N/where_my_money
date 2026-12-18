import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/entities/backup.dart';
import '../../domain/value_objects/transaction_query.dart';
import 'backup_service.dart';
import 'platform_file_adapter.dart';
import 'private_file_io.dart';

enum FileDeliveryMode { save, share }

final class CsvDeliveryResult {
  const CsvDeliveryResult({required this.export, required this.delivery});

  final CsvExportResult export;
  final PlatformFileDeliveryResult delivery;
}

final class BackupDeliveryResult {
  const BackupDeliveryResult({required this.export, required this.delivery});

  final BackupExportResult export;
  final PlatformFileDeliveryResult delivery;
}

final class DataTransferService {
  DataTransferService(
    this.backupService,
    this.fileAdapter, {
    PrivateTempDirectoryFactory? createTempDirectory,
  }) : _createTempDirectory = createTempDirectory ?? createPrivateTempDirectory;

  final BackupService backupService;
  final PlatformFileAdapter fileAdapter;
  final PrivateTempDirectoryFactory _createTempDirectory;

  Future<CsvDeliveryResult> exportCsv({
    TransactionQuery? query,
    bool includeBom = false,
    FileDeliveryMode mode = FileDeliveryMode.save,
  }) async {
    Directory? directory;
    try {
      final working = await _createTempDirectory();
      directory = working;
      final target = File(p.join(working.path, 'temporary.csv'));
      final export = await backupService.exportCsv(
        target: target,
        query: query,
        includeBom: includeBom,
      );
      final suggestedName =
          'transactions-${_fileTimestamp(export.generatedAtUtc)}'
          '${export.filtered ? '-filtered' : ''}.csv';
      final delivery = switch (mode) {
        FileDeliveryMode.save => await fileAdapter.saveFile(
          source: target,
          suggestedName: suggestedName,
          mimeType: 'text/csv',
        ),
        FileDeliveryMode.share => await fileAdapter.shareFile(
          source: target,
          suggestedName: suggestedName,
          mimeType: 'text/csv',
          subject: '账单 CSV 导出',
        ),
      };
      return CsvDeliveryResult(export: export, delivery: delivery);
    } finally {
      if (directory != null) {
        await deleteTemporaryDirectory(directory);
      }
    }
  }

  Future<BackupDeliveryResult> exportFullBackup({
    FileDeliveryMode mode = FileDeliveryMode.save,
  }) async {
    Directory? directory;
    try {
      final working = await _createTempDirectory();
      directory = working;
      final target = File(p.join(working.path, 'temporary.wmmbackup'));
      final export = await backupService.createFullBackup(target: target);
      final suggestedName =
          'ledger-${export.ledgerId}-${_fileTimestamp(export.createdAtUtc)}'
          '.wmmbackup';
      final delivery = switch (mode) {
        FileDeliveryMode.save => await fileAdapter.saveFile(
          source: target,
          suggestedName: suggestedName,
          mimeType: 'application/octet-stream',
        ),
        FileDeliveryMode.share => await fileAdapter.shareFile(
          source: target,
          suggestedName: suggestedName,
          mimeType: 'application/octet-stream',
          subject: '完整本地账本备份',
        ),
      };
      return BackupDeliveryResult(export: export, delivery: delivery);
    } finally {
      if (directory != null) {
        await deleteTemporaryDirectory(directory);
      }
    }
  }
}

String _fileTimestamp(DateTime utc) {
  final value = utc.toUtc();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${value.year.toString().padLeft(4, '0')}'
      '${two(value.month)}${two(value.day)}T'
      '${two(value.hour)}${two(value.minute)}${two(value.second)}Z';
}
