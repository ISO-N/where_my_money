import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import '../../core/errors/app_failure.dart';
import '../../domain/value_objects/ledger_validation.dart';
import 'backup_table_specs.dart';

final _decimal = RegExp(r'^-?(0|[1-9][0-9]*)$');
final _minInt64 = -maxInt64 - 1;

final class BackupDataset {
  BackupDataset(Map<String, List<Map<String, Object?>>> tables)
    : tables = Map<String, List<Map<String, Object?>>>.unmodifiable({
        for (final spec in backupTableSpecs)
          spec.name: List<Map<String, Object?>>.unmodifiable(
            (tables[spec.name] ?? const <Map<String, Object?>>[]).map(
              (row) => Map<String, Object?>.unmodifiable(row),
            ),
          ),
      });

  final Map<String, List<Map<String, Object?>>> tables;
}

Map<String, Object?> serializeBackupRow(
  BackupTableSpec spec,
  Map<String, Object?> row,
) => {
  for (final column in spec.columns)
    column.name: switch (row[column.name]) {
      null => null,
      final value when column.kind == BackupValueKind.decimalInteger =>
        value.toString(),
      final value => value,
    },
};

Map<String, Object?> decodeBackupRow(
  BackupTableSpec spec,
  Object? value, {
  required String path,
  required int line,
}) {
  if (value is! Map<String, Object?>) {
    throw BackupIncompatible('$path:$line must be a JSON object.');
  }
  final expected = {for (final column in spec.columns) column.name};
  if (value.length != expected.length ||
      value.keys.any((key) => !expected.contains(key))) {
    throw BackupIncompatible('$path:$line has missing or unknown columns.');
  }
  final decoded = <String, Object?>{};
  for (final column in spec.columns) {
    final raw = value[column.name];
    if (raw == null) {
      if (!column.nullable) {
        throw BackupIncompatible(
          '$path:$line column ${column.name} cannot be NULL.',
        );
      }
      decoded[column.name] = null;
      continue;
    }
    switch (column.kind) {
      case BackupValueKind.text:
        if (raw is! String) {
          throw BackupIncompatible(
            '$path:$line column ${column.name} must be a JSON string.',
          );
        }
        decoded[column.name] = raw;
      case BackupValueKind.integer:
        if (raw is! int) {
          throw BackupIncompatible(
            '$path:$line column ${column.name} must be a JSON integer.',
          );
        }
        decoded[column.name] = raw;
      case BackupValueKind.decimalInteger:
        if (raw is! String || !_decimal.hasMatch(raw)) {
          throw BackupIncompatible(
            '$path:$line column ${column.name} must be a canonical decimal string.',
          );
        }
        final parsed = BigInt.tryParse(raw);
        if (parsed == null ||
            parsed < BigInt.from(_minInt64) ||
            parsed > BigInt.from(maxInt64)) {
          throw BackupIncompatible(
            '$path:$line column ${column.name} exceeds int64.',
          );
        }
        decoded[column.name] = parsed.toInt();
    }
  }
  return decoded;
}

String encodeJsonLine(Map<String, Object?> row) => jsonEncode(row);

List<Map<String, Object?>> decodeJsonLines(
  BackupTableSpec spec,
  List<int> bytes, {
  required String path,
}) {
  if (bytes.isEmpty) return const [];
  final text = _decodeUtf8(bytes, path);
  if (!text.endsWith('\n') || text.contains('\r')) {
    throw BackupIncompatible('$path must use LF-terminated JSONL.');
  }
  final lines = text.substring(0, text.length - 1).split('\n');
  final rows = <Map<String, Object?>>[];
  for (var index = 0; index < lines.length; index++) {
    if (lines[index].isEmpty) {
      throw BackupIncompatible('$path:${index + 1} is an empty JSONL row.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(lines[index]);
    } on FormatException catch (error) {
      throw BackupIncompatible(
        '$path:${index + 1} is not valid JSON.',
        cause: error,
      );
    }
    rows.add(decodeBackupRow(spec, decoded, path: path, line: index + 1));
  }
  return rows;
}

String _decodeUtf8(List<int> bytes, String path) {
  try {
    return utf8.decode(bytes);
  } on FormatException catch (error) {
    throw BackupIncompatible('$path is not valid UTF-8.', cause: error);
  }
}

String sha256String(String value) => sha256Bytes(utf8.encode(value));

String sha256Bytes(List<int> bytes) => crypto.sha256.convert(bytes).toString();
