import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../../core/time/ledger_calendar.dart';
import '../entities/logical_transaction.dart';
import '../entities/template.dart';
import 'currency.dart';
import 'ledger_validation.dart';

void validateTemplateDetails(TemplateDetails details) {
  validateName(details.name);
  if (details.transactionKind == TransactionKind.opening) {
    throw const ValidationFailure(
      'Templates cannot use the opening transaction kind.',
      field: 'kind',
    );
  }
  UuidV7.parse(details.accountId);
  Currency(details.currencyCode);
  validateAmount(details.amountMinor);
  UuidV7.parse(details.categoryId);
  if (details.note.runes.length > 1000 ||
      details.note.contains(String.fromCharCode(0))) {
    throw const ValidationFailure(
      'Note exceeds 1000 characters or contains NUL.',
      field: 'note',
    );
  }
  if (details.transactionKind == TransactionKind.transfer) {
    if (details.counterAccountId == null ||
        details.counterCurrencyCode == null ||
        details.counterAmountMinor == null) {
      throw const ValidationFailure(
        'Transfer template requires both original-currency legs.',
        field: 'counterAccount',
      );
    }
    UuidV7.parse(details.counterAccountId!);
    Currency(details.counterCurrencyCode!);
    validateAmount(details.counterAmountMinor!);
    if (details.accountId == details.counterAccountId) {
      throw const SameAccountTransfer(
        'Template source and destination accounts must differ.',
      );
    }
    if (details.amountMinor < 0 || details.counterAmountMinor! < 0) {
      throw const ValidationFailure(
        'Transfer template amounts must be nonnegative.',
        field: 'amount',
      );
    }
    if (details.currencyCode == details.counterCurrencyCode &&
        details.amountMinor != details.counterAmountMinor) {
      throw const CurrencyMismatch(
        'Same-currency template transfer amounts must be equal.',
      );
    }
  } else if (details.counterAccountId != null ||
      details.counterCurrencyCode != null ||
      details.counterAmountMinor != null) {
    throw const ValidationFailure(
      'Only transfer templates may contain a counter leg.',
      field: 'counterAccount',
    );
  }

  if (details.templateKind == TemplateKind.normal) {
    if (details.scheduleEnabled ||
        details.scheduleRule != null ||
        details.scheduleTimezone != null ||
        details.startsAt != null ||
        details.endsAt != null ||
        details.scannedThroughLocalDate != null) {
      throw const ValidationFailure(
        'Normal templates cannot contain schedule fields.',
        field: 'scheduleRule',
      );
    }
    return;
  }

  if (!details.scheduleEnabled) {
    throw const ValidationFailure(
      'Scheduled templates must be enabled.',
      field: 'scheduleRule',
    );
  }
  final rule = details.scheduleRule;
  final timezone = details.scheduleTimezone;
  if (rule == null || timezone == null || details.startsAt == null) {
    throw const ValidationFailure(
      'Scheduled template needs rule, timezone and start boundary.',
      field: 'scheduleRule',
    );
  }
  LedgerCalendar.validateTimezone(timezone);
  if (details.startsAt! < 0 ||
      (details.endsAt != null &&
          (details.endsAt! < details.startsAt! || details.endsAt! < 0))) {
    throw const ValidationFailure(
      'Schedule boundaries are invalid.',
      field: 'scheduleRule',
    );
  }
  if (details.ruleVersion < 1) {
    throw const ValidationFailure(
      'Schedule rule version must be positive.',
      field: 'scheduleRule',
    );
  }
}
