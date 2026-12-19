import '../../core/errors/app_failure.dart';
import '../entities/import_models.dart';

/// Bounded RFC 4180 state machine with streaming chunk input.
///
/// Quoted newlines are preserved in the field value. Formula-looking cells are
/// emitted as ordinary strings and are never interpreted.
final class ImportRfc4180Parser {
  ImportRfc4180Parser({
    required this.delimiter,
    this.maxRecords = importMaxRawRows + 1,
    this.maxColumns = 512,
  }) {
    if (delimiter.runes.length != 1 ||
        delimiter.length != 1 ||
        '\r\n"'.contains(delimiter)) {
      throw const ImportFormatFailure('CSV 分隔符无效。', field: 'delimiter');
    }
  }

  final String delimiter;
  final int maxRecords;
  final int maxColumns;

  final List<ImportCsvRecord> _records = [];
  final List<String> _fields = [];
  final StringBuffer _field = StringBuffer();
  int _recordStartLine = 1;
  int _physicalLine = 1;
  int _delimiterCode = 0;
  int _quoteCode = 0;
  bool _started = false;
  bool _inQuotes = false;
  bool _quotePending = false;
  bool _recordOpen = false;
  bool _skipLf = false;
  bool _finished = false;
  bool _insidePrevCr = false;

  List<ImportCsvRecord> parse(String text) {
    const chunkSize = 64 * 1024;
    for (var offset = 0; offset < text.length; offset += chunkSize) {
      final end = offset + chunkSize < text.length
          ? offset + chunkSize
          : text.length;
      feed(text.substring(offset, end));
    }
    return finish();
  }

  void feed(String chunk) {
    if (_finished) {
      throw StateError('RFC 4180 parser is already finished.');
    }
    if (!_started) {
      _started = true;
      _delimiterCode = delimiter.codeUnitAt(0);
      _quoteCode = '"'.codeUnitAt(0);
    }
    for (var i = 0; i < chunk.length; i++) {
      final code = chunk.codeUnitAt(i);
      if (_inQuotes) {
        _feedQuoted(code);
      } else {
        _feedUnquoted(code);
      }
    }
  }

  List<ImportCsvRecord> finish() {
    if (_finished) return List.unmodifiable(_records);
    _finished = true;
    if (_inQuotes && !_quotePending) {
      throw ImportFormatFailure(
        'CSV 第 $_recordStartLine 行存在未闭合的引号字段。',
        field: 'csv',
      );
    }
    if (_quotePending) {
      _quotePending = false;
      _inQuotes = false;
    }
    if (_recordOpen || _fields.isNotEmpty || _field.isNotEmpty) {
      _endField();
      _emitRecord(_physicalLine);
    }
    return List.unmodifiable(_records);
  }

  void _feedQuoted(int code) {
    if (_quotePending) {
      if (code == _quoteCode) {
        if (_insidePrevCr) {
          _physicalLine++;
          _insidePrevCr = false;
        }
        _field.writeCharCode(code);
        _quotePending = false;
        return;
      }
      _quotePending = false;
      _inQuotes = false;
      if (_insidePrevCr) {
        _physicalLine++;
        _insidePrevCr = false;
      }
      if (code == _delimiterCode) {
        _endField();
        return;
      }
      if (code == 0x0d || code == 0x0a) {
        _endField();
        _endRecordOnNewline(code);
        return;
      }
      throw ImportFormatFailure(
        'CSV 第 $_physicalLine 行的闭合引号后只能出现分隔符或换行。',
        field: 'csv',
      );
    }

    if (code == _quoteCode) {
      if (_insidePrevCr) {
        _physicalLine++;
        _insidePrevCr = false;
      }
      _quotePending = true;
      return;
    }
    _field.writeCharCode(code);
    if (code == 0x0a) {
      _physicalLine++;
      _insidePrevCr = false;
    } else if (code == 0x0d) {
      _insidePrevCr = true;
    } else if (_insidePrevCr) {
      _physicalLine++;
      _insidePrevCr = false;
    }
  }

  void _feedUnquoted(int code) {
    if (_skipLf) {
      _skipLf = false;
      if (code == 0x0a) return;
    }
    if (!_recordOpen) {
      _recordStartLine = _physicalLine;
      _recordOpen = true;
      _fields.clear();
      _field.clear();
    }
    if (code == _delimiterCode) {
      _endField();
      return;
    }
    if (code == 0x0d || code == 0x0a) {
      _endField();
      _endRecordOnNewline(code);
      return;
    }
    if (code == _quoteCode) {
      if (_field.isNotEmpty) {
        throw ImportFormatFailure(
          'CSV 第 $_physicalLine 行引号只能出现在字段开头。',
          field: 'csv',
        );
      }
      _inQuotes = true;
      _quotePending = false;
      return;
    }
    _field.writeCharCode(code);
  }

  void _endRecordOnNewline(int code) {
    _emitRecord(_physicalLine);
    _recordOpen = false;
    if (code == 0x0d) {
      _physicalLine++;
      _skipLf = true;
    } else {
      _physicalLine++;
    }
  }

  void _endField() {
    if (_fields.length >= maxColumns) {
      throw const ImportLimitExceeded('CSV 单行字段数超过 512 列上限。', field: 'columns');
    }
    _fields.add(_field.toString());
    _field.clear();
  }

  void _emitRecord(int endLine) {
    if (_records.length >= maxRecords) {
      throw const ImportLimitExceeded('CSV 原始记录数超过 20,000 行上限。', field: 'rows');
    }
    _records.add(
      ImportCsvRecord(
        recordIndex: _records.length + 1,
        startLine: _recordStartLine,
        endLine: endLine,
        fields: List.unmodifiable(_fields),
      ),
    );
    _fields.clear();
  }
}
