import 'dart:async';
import 'dart:convert';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/rates.dart';
import '../../../domain/receipt.dart';
import '../../../domain/refund.dart';
import '../../../domain/transaction_draft.dart';
import '../../core/draft_lifecycle.dart';

/// Drafts keep raw editor fields and independent attachments. A pending write
/// must finish before posting, so its exact revision can be consumed atomically.
abstract class TransactionDraftModel extends DraftLifecycle
    implements DraftPersistence {
  TransactionDraftModel(this.repository, {this.persistent = true});

  final MoneyRepository repository;
  final bool persistent;
  Timer? _timer;
  Future<void>? _writing;
  DraftRecord? _saved;
  bool _resumed = false;
  bool _ready = false;
  bool _disposed = false;
  int _revision = 0, _written = 0;
  final _managed = <String, String>{};
  String? _error;

  String get draftTitle;
  Map<String, Object?> get fields;
  Map<String, Object?> get editorState => const {};
  List<String> get photoInputs => const [];
  List<String> get managedPhotos => List.unmodifiable([
    for (final path in photoInputs) _managed[path] ?? path,
  ]);
  DraftRecord? get savedDraft => _saved;
  bool get draftUpToDate => _saved != null && _written == _revision;
  @override
  String? get draftError => _error;
  @override
  bool get hasCheckpoint => _saved != null || _writing != null;
  @override
  bool get canKeepDraft =>
      persistent &&
      (repository.drafts.value.mode != DraftMode.off || _saved != null);
  bool get _automatic =>
      persistent && repository.drafts.value.mode == DraftMode.automatic;
  @override
  bool get dirty => _resumed || super.dirty;

  @override
  Object? draftState() => [fields, photoInputs];

  @override
  void beginDraft() {
    super.beginDraft();
    _ready = true;
    _resumed = false;
  }

  void resumeDraft(DraftRecord saved) {
    beginDraft();
    _saved = saved;
    _resumed = true;
  }

  @override
  void draftChanged() {
    if (_ready && !_disposed) {
      _revision++;
      _schedule();
    }
    super.draftChanged();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_disposed && _automatic && !busy) {
      _timer = Timer(const Duration(milliseconds: 600), flushDraft);
    }
  }

  @override
  Future<void> flushDraft() async {
    _timer?.cancel();
    while (_writing != null) {
      await _writing;
    }
    if (_disposed || busy || !_automatic || _written == _revision) return;
    _writing = _autoSave();
    try {
      await _writing;
    } finally {
      _writing = null;
    }
  }

  Future<void> _autoSave() async {
    try {
      await _persist();
      _error = null;
    } catch (error) {
      _error = error is FormatException ? error.message : '草稿自动保存失败，请检查存储空间和图片';
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _persist() async {
    final revision = _revision;
    if (!dirty) {
      await _discard();
    } else if (!draftUpToDate) {
      if (!canKeepDraft) throw const FormatException('请先开启草稿保存');
      final paths = photoInputs;
      final saved = await repository.saveDraft(
        previous: _saved,
        title: draftTitle,
        payload: jsonEncode({'format': 1, ...fields, ...editorState}),
        photos: managedPhotos,
      );
      _saved = saved;
      _managed
        ..clear()
        ..addEntries([
          for (final (i, path) in paths.indexed)
            MapEntry(path, saved.photos[i]),
        ]);
    }
    _written = revision;
  }

  Future<void> _discard() async {
    if (_saved case final saved?) await repository.discardDraft(saved);
    _saved = null;
    _managed.clear();
  }

  @override
  Future<void> discardDraft() => submit(_discard);

  @override
  Future<void> keepDraft() => submit(_persist, completesDraft: false);

  @override
  Future<T> submit<T>(
    Future<T> Function() write, {
    bool completesDraft = true,
  }) async {
    if (busy) throw const FormatException('正在保存');
    _timer?.cancel();
    try {
      return await super.submit(() async {
        if (_writing != null) await _writing;
        final result = await write();
        if (completesDraft) {
          _saved = null;
          _managed.clear();
          _written = _revision;
        }
        _error = null;
        return result;
      }, completesDraft: completesDraft);
    } finally {
      if (_written != _revision) _schedule();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

Map<String, dynamic> readDraft(DraftRecord record) {
  final Object? fields;
  try {
    fields = jsonDecode(record.payload);
  } on FormatException {
    throw const FormatException('草稿内容不完整，无法继续编辑');
  }
  if (fields is! Map<String, dynamic>) {
    throw const FormatException('草稿格式无效，无法继续编辑');
  }
  if (fields['format'] != 1) throw const FormatException('请升级应用后再打开这份草稿');
  return fields;
}

String draftPreview(DraftRecord record, Journal data) {
  try {
    final raw = readDraft(record);
    final code = raw['code'] as String?;
    String payment(Map row) {
      final account = data.accounts[row['account']];
      final settled = row['settled'];
      final actual = row['actual'];
      return [
        account?.title ?? '已删除的账户',
        if (settled != '') '结清 $settled $code',
        if (actual != '' && (actual != settled || account?.code != code))
          '实际 $actual ${account?.code ?? ''}',
      ].join(' · ');
    }

    return [
      record.title,
      if (raw['note'] case final String note when note.isNotEmpty) note,
      if (code != null)
        for (final row in raw['items'] as List)
          '${row['name']} · ${formatAmount(row['price'] as int, code)} × ${units(row['quantity'] as int)}',
      if (raw['itemInput'] case final Map input)
        '${input['name']} · ${input['price']} × ${input['quantity']}',
      for (final row in raw['payments'] as List? ?? const []) payment(row),
      if (raw['lines'] case final Map lines)
        for (final row in lines.values)
          '退款 ${row['amount']} · 数量 ${row['quantity']}',
    ].join('\n');
  } catch (_) {
    return record.title;
  }
}

Entry? draftOriginal(Journal data, Map<String, dynamic> fields) {
  final id = fields['original'] as String?;
  if (id == null) return null;
  final original = data.entryById(id);
  if (original == null) throw const FormatException('原交易已删除，无法继续编辑');
  if (original.version != fields['version']) {
    throw const FormatException('原交易已更改，请核对最新记录，草稿已保留');
  }
  return original;
}

Map<String, Object?>? draftQuote(Quote? quote) => quote == null
    ? null
    : {
        'from': quote.from,
        'to': quote.to,
        'day': quote.day,
        'rate': quote.rate,
        'manual': quote.manual,
        'provider': quote.providerId,
        'numerator': quote.numerator,
        'denominator': quote.denominator,
        'fetched': quote.fetched,
      };

Quote? readDraftQuote(Object? raw) {
  if (raw == null) return null;
  final row = raw as Map<String, dynamic>;
  final quote = Quote(
    row['from'] as String,
    row['to'] as String,
    row['day'] as String,
    row['rate'] as String,
    manual: row['manual'] as bool,
    providerId: row['provider'] as String?,
    numerator: row['numerator'] as String?,
    denominator: row['denominator'] as String?,
    fetched: row['fetched'] as int?,
  );
  if (!quote.valid) throw const FormatException('草稿汇率无效，请核对');
  return quote;
}
