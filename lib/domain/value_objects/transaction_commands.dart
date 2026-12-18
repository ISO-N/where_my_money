import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../entities/logical_transaction.dart';

/// Fix this command (including ID and hash) before submitting or persisting a retry.
final class CreateTransaction {
  CreateTransaction({
    required this.id,
    required this.details,
    String? creationHash,
    this.draftId,
    Set<String> tagIds = const {},
  }) : tagIds = Set.unmodifiable(tagIds),
       creationHash =
           creationHash ??
           transactionCreationHash(
             id,
             details,
             draftId: draftId,
             tagIds: tagIds,
           );
  final String id;
  final TransactionDetails details;
  final String creationHash;
  final String? draftId;
  final Set<String> tagIds;
}

typedef ReplaceTransaction = TransactionDetails;

/// Canonical v1 JSON: fixed keys, UTF-8, integer monetary/time quantities as strings.
/// The hash describes the original command; updates never recompute the stored hash.
String transactionCreationHash(
  String id,
  TransactionDetails d, {
  String? draftId,
  Set<String> tagIds = const {},
}) => sha256
    .convert(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'id': id,
          'kind': d.kind.name,
          'accountId': d.accountId,
          'currency': d.currencyCode,
          'amountMinor': d.amountMinor.toString(),
          'counterAccountId': d.counterAccountId,
          'counterCurrency': d.counterCurrencyCode,
          'counterAmountMinor': d.counterAmountMinor?.toString(),
          'categoryId': d.categoryId,
          'occurredAt': d.occurredAt.toString(),
          'utcOffsetMinutes': d.utcOffsetMinutes,
          'note': d.note,
          'hideAmount': d.hideAmount,
          'scheduledOccurrenceId': d.scheduledOccurrenceId,
          'draftId': ?draftId,
          if (tagIds.isNotEmpty) 'tagIds': (tagIds.toList()..sort()),
        }),
      ),
    )
    .toString();
