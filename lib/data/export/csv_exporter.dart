import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show QueryRow;

import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/entities/backup.dart';
import '../../domain/value_objects/transaction_query.dart';
import '../backup/private_file_io.dart';
import '../local/app_database.dart';
import '../repositories/drift_transaction_filter.dart';

const csvV1Header = [
  'schema_version',
  'transaction_id',
  'kind',
  'occurred_at_utc',
  'ledger_timezone',
  'account_id',
  'account_name',
  'currency',
  'amount_minor',
  'amount',
  'counter_account_id',
  'counter_account_name',
  'counter_currency',
  'counter_amount_minor',
  'counter_amount',
  'category_id',
  'category_path',
  'note',
  'created_at_utc',
  'updated_at_utc',
  'revision',
];

final class CsvExportSnapshot {
  CsvExportSnapshot({
    required Iterable<CsvExportRow> rows,
    required this.ledgerTimezone,
    required this.generatedAt,
    required this.filtered,
  }) : rows = List.unmodifiable(rows);

  final List<CsvExportRow> rows;
  final String ledgerTimezone;
  final DateTime generatedAt;
  final bool filtered;
}

final class CsvExportRow {
  const CsvExportRow({
    required this.transactionId,
    required this.kind,
    required this.occurredAt,
    required this.accountId,
    required this.accountName,
    required this.currency,
    required this.amountMinor,
    required this.counterAccountId,
    required this.counterAccountName,
    required this.counterCurrency,
    required this.counterAmountMinor,
    required this.categoryId,
    required this.categoryPath,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    required this.revision,
    required this.hideAmount,
  });

  final String transactionId;
  final String kind;
  final int occurredAt;
  final String accountId;
  final String accountName;
  final String currency;
  final int amountMinor;
  final String? counterAccountId;
  final String? counterAccountName;
  final String? counterCurrency;
  final int? counterAmountMinor;
  final String? categoryId;
  final String? categoryPath;
  final String note;
  final int createdAt;
  final int updatedAt;
  final int revision;
  final bool hideAmount;
}

String formatCsvAmount(int minor) {
  final value = BigInt.from(minor);
  final magnitude = value.abs();
  final scale = BigInt.from(100);
  return '${value.isNegative ? '-' : ''}${magnitude ~/ scale}.${(magnitude % scale).toString().padLeft(2, '0')}';
}

String protectCsvFormula(String value) {
  final effective = value.trimLeft();
  if (effective.isNotEmpty && '=+-@'.contains(effective[0])) {
    return "'$value";
  }
  return value;
}

String _csvField(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\r') ||
      value.contains('\n')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _utcText(int milliseconds) {
  if (milliseconds < 0) {
    throw const IntegrityFailure('CSV timestamp cannot be negative.');
  }
  try {
    return DateTime.fromMillisecondsSinceEpoch(
      milliseconds,
      isUtc: true,
    ).toIso8601String();
  } on ArgumentError catch (error) {
    throw IntegrityFailure('CSV timestamp is out of range.', cause: error);
  }
}

final class CsvExporter {
  CsvExporter({
    PrivateTempDirectoryFactory? createTempDirectory,
    PrivateDestinationWriter? destinationWriter,
  }) : _createTempDirectory = createTempDirectory ?? createPrivateTempDirectory,
       _destinationWriter = destinationWriter ?? publishPrivateFile;

  final PrivateTempDirectoryFactory _createTempDirectory;
  final PrivateDestinationWriter _destinationWriter;

  Future<CsvExportSnapshot> readSnapshot(
    AppDatabase database, {
    TransactionQuery? query,
    required int generatedAtMs,
  }) async {
    if (generatedAtMs < 0) {
      throw const IntegrityFailure('CSV generated time cannot be negative.');
    }
    final timezoneRows = await database
        .customSelect(
          "SELECT value_json FROM app_settings WHERE setting_key = 'ledger.timezone' AND deleted_at IS NULL",
        )
        .get();
    if (timezoneRows.length != 1) {
      throw const IntegrityFailure(
        'CSV export requires exactly one live ledger timezone.',
      );
    }
    Object? timezoneValue;
    try {
      timezoneValue = jsonDecode(
        timezoneRows.single.read<String>('value_json'),
      );
    } on FormatException catch (error) {
      throw IntegrityFailure(
        'Ledger timezone setting is not valid JSON.',
        cause: error,
      );
    }
    if (timezoneValue is! String) {
      throw const IntegrityFailure('Ledger timezone is not a string.');
    }
    LedgerCalendar(timezoneValue);

    final filter = await buildTransactionFilterSql(
      database,
      query ?? TransactionQuery(),
      includeCursor: false,
    );
    final rows = await database
        .customSelect(
          'SELECT t.*, a.name AS account_name, '
          'ca.name AS counter_account_name, c.name AS category_name, '
          'c.parent_id AS category_parent_id, '
          'cp.name AS category_parent_name '
          'FROM transactions t '
          'LEFT JOIN accounts a ON a.id = t.account_id '
          'LEFT JOIN accounts ca ON ca.id = t.counter_account_id '
          'LEFT JOIN transaction_categories c ON c.id = t.category_id '
          'LEFT JOIN transaction_categories cp ON cp.id = c.parent_id '
          'WHERE ${filter.where} '
          'ORDER BY t.occurred_at ASC, t.id ASC',
          variables: filter.variables,
        )
        .get();
    return CsvExportSnapshot(
      rows: rows.map(_row).toList(),
      ledgerTimezone: timezoneValue,
      generatedAt: DateTime.fromMillisecondsSinceEpoch(
        generatedAtMs,
        isUtc: true,
      ),
      filtered: query != null,
    );
  }

  CsvExportRow _row(QueryRow row) {
    final id = row.read<String>('id');
    final kind = row.read<String>('kind');
    final accountName = row.readNullable<String>('account_name');
    if (accountName == null) {
      throw IntegrityFailure('Transaction $id references a missing account.');
    }
    final transfer = kind == 'transfer';
    final counterId = row.readNullable<String>('counter_account_id');
    final counterName = row.readNullable<String>('counter_account_name');
    if (transfer && (counterId == null || counterName == null)) {
      throw IntegrityFailure(
        'Transfer $id references a missing counter account.',
      );
    }
    final categoryId = row.readNullable<String>('category_id');
    final categoryName = row.readNullable<String>('category_name');
    final parentId = row.readNullable<String>('category_parent_id');
    final parentName = row.readNullable<String>('category_parent_name');
    String? categoryPath;
    if (categoryId != null) {
      if (categoryName == null) {
        throw IntegrityFailure(
          'Transaction $id references a missing category.',
        );
      }
      if (parentId != null) {
        if (parentName == null) {
          throw IntegrityFailure(
            'Transaction $id references a missing category parent.',
          );
        }
        categoryPath = '$parentName / $categoryName';
      } else {
        categoryPath = categoryName;
      }
    } else if (kind != 'opening') {
      throw IntegrityFailure('Non-opening transaction $id has no category.');
    }
    return CsvExportRow(
      transactionId: id,
      kind: kind,
      occurredAt: row.read<int>('occurred_at'),
      accountId: row.read<String>('account_id'),
      accountName: accountName,
      currency: row.read<String>('currency_code'),
      amountMinor: row.read<int>('amount_minor'),
      counterAccountId: counterId,
      counterAccountName: counterName,
      counterCurrency: row.readNullable<String>('counter_currency_code'),
      counterAmountMinor: row.readNullable<int>('counter_amount_minor'),
      categoryId: categoryId,
      categoryPath: categoryPath,
      note: row.read<String>('note'),
      createdAt: row.read<int>('created_at'),
      updatedAt: row.read<int>('updated_at'),
      revision: row.read<int>('revision'),
      hideAmount: row.read<int>('hide_amount') == 1,
    );
  }

  Future<CsvExportResult> write({
    required CsvExportSnapshot snapshot,
    required File target,
    bool includeBom = false,
  }) async {
    Directory? directory;
    try {
      final working = await _createTempDirectory();
      directory = working;
      final temporary = File('${working.path}/export.csv');
      final output = await temporary.open(mode: FileMode.write);
      try {
        if (includeBom) {
          await output.writeFrom(const [0xef, 0xbb, 0xbf]);
        }
        await output.writeFrom(utf8.encode('${csvV1Header.join(',')}\r\n'));
        for (final row in snapshot.rows) {
          final fields = [
            '1',
            row.transactionId,
            row.kind,
            _utcText(row.occurredAt),
            snapshot.ledgerTimezone,
            row.accountId,
            protectCsvFormula(row.accountName),
            row.currency,
            row.amountMinor.toString(),
            formatCsvAmount(row.amountMinor),
            row.counterAccountId ?? '',
            row.counterAccountName == null
                ? ''
                : protectCsvFormula(row.counterAccountName!),
            row.counterCurrency ?? '',
            row.counterAmountMinor?.toString() ?? '',
            row.counterAmountMinor == null
                ? ''
                : formatCsvAmount(row.counterAmountMinor!),
            row.categoryId ?? '',
            row.categoryPath == null
                ? ''
                : protectCsvFormula(row.categoryPath!),
            protectCsvFormula(row.note),
            _utcText(row.createdAt),
            _utcText(row.updatedAt),
            row.revision.toString(),
          ];
          await output.writeFrom(
            utf8.encode('${fields.map(_csvField).join(',')}\r\n'),
          );
        }
        await output.flush();
      } finally {
        await output.close();
      }
      await _destinationWriter(temporary, target);
      return CsvExportResult(
        filePath: target.path,
        rowCount: snapshot.rows.length,
        generatedAtUtc: snapshot.generatedAt,
        filtered: snapshot.filtered,
        includeBom: includeBom,
        containsHiddenAmounts: snapshot.rows.any((row) => row.hideAmount),
      );
    } on AppFailure {
      rethrow;
    } catch (error) {
      throw StorageFailure('Could not create CSV export.', cause: error);
    } finally {
      if (directory != null) {
        await deleteTemporaryDirectory(directory);
      }
    }
  }
}
