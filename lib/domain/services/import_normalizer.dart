import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/errors/app_failure.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/import_models.dart';

final class ImportResolvedTime {
  const ImportResolvedTime({
    this.occurredAtMs,
    this.utcOffsetMinutes,
    this.timezoneName,
    this.issue,
  });

  final int? occurredAtMs;
  final int? utcOffsetMinutes;
  final String? timezoneName;
  final ImportRowIssue? issue;

  bool get isResolved => issue == null && occurredAtMs != null;
}

ImportResolvedTime resolveImportTime(
  ImportRowDraft draft,
  ImportMapping mapping,
) {
  if (draft.occurredAtMs != null) {
    final offset = draft.utcOffsetMinutes;
    if (offset == null || offset < -840 || offset > 840) {
      return const ImportResolvedTime(
        issue: ImportRowIssue(
          code: 'invalid_time_offset',
          message: '交易时间缺少有效 UTC 偏移，无法入账。',
          field: 'occurredAt',
        ),
      );
    }
    return ImportResolvedTime(
      occurredAtMs: draft.occurredAtMs,
      utcOffsetMinutes: offset,
      timezoneName: draft.sourceTimezoneName,
    );
  }
  final local = draft.localDateTime;
  if (local == null) {
    return const ImportResolvedTime(
      issue: ImportRowIssue(
        code: 'invalid_date_time',
        message: '无法解析交易日期和时间。',
        field: 'occurredAt',
      ),
    );
  }

  final explicitOffset = draft.explicitOffsetMinutes;
  if (explicitOffset != null) {
    if (explicitOffset < -840 || explicitOffset > 840) {
      return const ImportResolvedTime(
        issue: ImportRowIssue(
          code: 'invalid_time_offset',
          message: '时区偏移必须在 UTC-14:00 到 UTC+14:00 之间。',
          field: 'occurredAt',
        ),
      );
    }
    final wall = _wallMs(local);
    if (wall == null) {
      return const ImportResolvedTime(
        issue: ImportRowIssue(
          code: 'invalid_date_time',
          message: '交易日期或时间无效。',
          field: 'occurredAt',
        ),
      );
    }
    final instant = wall - explicitOffset * 60000;
    if (instant < 0) {
      return const ImportResolvedTime(
        issue: ImportRowIssue(
          code: 'invalid_date_time',
          message: '交易时间早于 Unix 纪元，不受支持。',
          field: 'occurredAt',
        ),
      );
    }
    return ImportResolvedTime(
      occurredAtMs: instant,
      utcOffsetMinutes: explicitOffset,
      timezoneName: draft.sourceTimezoneName,
    );
  }

  final override = draft.timezoneLockedByConfig
      ? null
      : mapping.timezoneOverride?.trim();
  final hasOverride = override != null && override.isNotEmpty;
  final zoneName = hasOverride ? override : draft.sourceTimezoneName;
  if (zoneName == null) {
    return const ImportResolvedTime(
      issue: ImportRowIssue(
        code: 'timezone_required',
        message: '来源缺少时区，且未提供明确确认的 IANA 时区；系统不会默认为 UTC。',
        field: 'timezone',
      ),
    );
  }
  final mustConfirm =
      hasOverride ||
      draft.timezoneRequiresConfirmation ||
      draft.sourceTimezoneName == null;
  if (mustConfirm && !mapping.timezoneConfirmed) {
    return ImportResolvedTime(
      timezoneName: zoneName,
      issue: const ImportRowIssue(
        code: 'timezone_confirmation_required',
        message: '请显式确认该批次所用 IANA 时区，再继续预检。',
        field: 'timezone',
      ),
    );
  }

  final tz.Location location;
  try {
    location = LedgerCalendar.validateTimezone(zoneName);
  } on AppFailure {
    return ImportResolvedTime(
      timezoneName: zoneName,
      issue: ImportRowIssue(
        code: 'invalid_timezone',
        message: '时区“$zoneName”不是有效的 IANA 时区。',
        field: 'timezone',
      ),
    );
  }

  final wall = _wallMs(local);
  if (wall == null) {
    return ImportResolvedTime(
      timezoneName: zoneName,
      issue: const ImportRowIssue(
        code: 'invalid_date_time',
        message: '交易日期或时间无效。',
        field: 'occurredAt',
      ),
    );
  }
  final candidates = _validCandidates(local, zoneName, location, wall);
  if (candidates.isEmpty) {
    if (mapping.dstPolicy != ImportDstPolicy.shiftForward) {
      return ImportResolvedTime(
        timezoneName: zoneName,
        issue: const ImportRowIssue(
          code: 'dst_nonexistent',
          message: '该当地时间处于夏令时跳过的空档，不存在对应时刻。请在重复与特殊项中显式选择“顺延”或排除该行。',
          field: 'occurredAt',
        ),
      );
    }
    final shifted = tz.TZDateTime(
      location,
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
      local.second,
    );
    return ImportResolvedTime(
      occurredAtMs: shifted.millisecondsSinceEpoch,
      utcOffsetMinutes: shifted.timeZoneOffset.inMinutes,
      timezoneName: zoneName,
    );
  }
  if (candidates.length > 1) {
    if (mapping.dstPolicy == ImportDstPolicy.earlier) {
      return _resolvedCandidate(candidates.first, zoneName);
    }
    if (mapping.dstPolicy == ImportDstPolicy.later) {
      return _resolvedCandidate(candidates.last, zoneName);
    }
    return ImportResolvedTime(
      timezoneName: zoneName,
      issue: const ImportRowIssue(
        code: 'dst_ambiguous',
        message: '该当地时间在夏令时回拨时出现两次。请在重复与特殊项中显式选择较早或较晚时刻，或排除该行。',
        field: 'occurredAt',
      ),
    );
  }
  return _resolvedCandidate(candidates.single, zoneName);
}

/// Timezone stored in batch history and summaries. A fixed custom-CSV timezone
/// wins because the parser applies it directly; otherwise an explicit mapping
/// override is the user-visible batch timezone and finally the ledger timezone.
String resolveImportBatchTimezone(
  ImportParsedDocument document,
  ImportMapping mapping,
) {
  final custom = document.configuration['custom'];
  if (custom is Map) {
    final fixed = custom['timezone'];
    if (fixed is String && fixed.trim().isNotEmpty) {
      return LedgerCalendar(fixed.trim()).timezoneName;
    }
  }
  final override = mapping.timezoneOverride?.trim();
  if (override != null && override.isNotEmpty) {
    return LedgerCalendar(override).timezoneName;
  }
  return LedgerCalendar(document.timezoneName).timezoneName;
}

ImportResolvedTime _resolvedCandidate((int, int) candidate, String zoneName) {
  final (instant, offset) = candidate;
  return ImportResolvedTime(
    occurredAtMs: instant,
    utcOffsetMinutes: offset,
    timezoneName: zoneName,
  );
}

int? _wallMs(ImportLocalDateTime local) {
  if (local.year < 1 ||
      local.year > 9999 ||
      local.month < 1 ||
      local.month > 12 ||
      local.day < 1 ||
      local.day > 31 ||
      local.hour < 0 ||
      local.hour > 23 ||
      local.minute < 0 ||
      local.minute > 59 ||
      local.second < 0 ||
      local.second > 59) {
    return null;
  }
  final date = DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
    local.second,
  );
  if (date.year != local.year ||
      date.month != local.month ||
      date.day != local.day) {
    return null;
  }
  return date.millisecondsSinceEpoch;
}

List<(int, int)> _validCandidates(
  ImportLocalDateTime local,
  String zoneName,
  tz.Location location,
  int wallMs,
) {
  final offsets = <int>{};
  for (var hours = -60; hours <= 60; hours += 6) {
    final sample = tz.TZDateTime.fromMillisecondsSinceEpoch(
      location,
      wallMs + hours * Duration.millisecondsPerHour,
    );
    offsets.add(sample.timeZoneOffset.inMilliseconds);
  }
  final candidates = <(int, int)>{};
  for (final offset in offsets) {
    final instant = wallMs - offset;
    if (instant < 0) continue;
    final value = tz.TZDateTime.fromMillisecondsSinceEpoch(location, instant);
    if (value.year == local.year &&
        value.month == local.month &&
        value.day == local.day &&
        value.hour == local.hour &&
        value.minute == local.minute &&
        value.second == local.second &&
        value.timeZoneOffset.inMilliseconds == offset) {
      candidates.add((instant, value.timeZoneOffset.inMinutes));
    }
  }
  final result = candidates.toList()..sort((a, b) => a.$1.compareTo(b.$1));
  return result;
}

String importSourceIdentityHash({
  required String fileSha256,
  required int recordIndex,
  required String rawContent,
  required int sameContentOrdinal,
  String? strongNamespace,
  String? strongSourceId,
}) {
  final String input;
  if (strongNamespace != null && strongSourceId != null) {
    input = jsonEncode(['strong-source-v1', strongNamespace, strongSourceId]);
  } else {
    final contentDigest = sha256.convert(utf8.encode(rawContent)).toString();
    input = jsonEncode([
      'file-record-v1',
      fileSha256,
      recordIndex,
      contentDigest,
      sameContentOrdinal,
    ]);
  }
  return sha256.convert(utf8.encode(input)).toString();
}

String importContentFingerprintHash({
  required String kind,
  required int occurredAtMs,
  required String accountId,
  required String currencyCode,
  required int amountMinor,
  String? counterAccountId,
  String? counterCurrencyCode,
  int? counterAmountMinor,
}) {
  final minute = occurredAtMs ~/ 60000;
  return sha256
      .convert(
        utf8.encode(
          jsonEncode([
            'semantic-fingerprint-v1',
            kind,
            minute,
            accountId,
            currencyCode,
            amountMinor,
            counterAccountId,
            counterCurrencyCode,
            counterAmountMinor,
          ]),
        ),
      )
      .toString();
}

String canonicalizeImportJson(Object? value) =>
    jsonEncode(_canonicalizeImportValue(value));

Object? _canonicalizeImportValue(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return {
      for (final key in keys)
        key: _canonicalizeImportValue(
          value.containsKey(key) ? value[key] : null,
        ),
    };
  }
  if (value is Iterable) {
    return [for (final item in value) _canonicalizeImportValue(item)];
  }
  return value;
}
