import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Opening command canonicalization v1: fixed key order, UTF-8 JSON, integer
/// quantities as decimal strings. Immutable command hash, never a current-row hash.
String openingCreationHash({
  required String id,
  required String accountId,
  required String currency,
  required int amountMinor,
  required int occurredAt,
  required int utcOffsetMinutes,
}) => sha256
    .convert(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'id': id,
          'kind': 'opening',
          'accountId': accountId,
          'currency': currency,
          'amountMinor': amountMinor.toString(),
          'counterAccountId': null,
          'counterCurrency': null,
          'counterAmountMinor': null,
          'categoryId': null,
          'occurredAt': occurredAt.toString(),
          'utcOffsetMinutes': utcOffsetMinutes,
          'note': '',
          'hideAmount': false,
          'scheduledOccurrenceId': null,
        }),
      ),
    )
    .toString();
