import '../../core/errors/app_failure.dart';
import '../../core/money/money_parser.dart';
import '../../core/time/ledger_calendar.dart';
import 'ledger_validation.dart';

final class CreditCardStatementCycle {
  const CreditCardStatementCycle({
    required this.statementDay,
    required this.startInclusive,
    required this.endExclusive,
  });

  final int statementDay;
  final LocalDate startInclusive;
  final LocalDate endExclusive;

  bool contains(LocalDate date) =>
      date.compareTo(startInclusive) >= 0 && date.compareTo(endExclusive) < 0;

  UtcDateRange utcRange(LedgerCalendar calendar) =>
      calendar.between(startInclusive, endExclusive);
}

int _daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

(int, int) _shiftMonth(int year, int month, int delta) {
  final zeroBased = year * 12 + (month - 1) + delta;
  return (zeroBased ~/ 12, zeroBased % 12 + 1);
}

LocalDate statementDateForMonth({
  required int year,
  required int month,
  required int statementDay,
}) {
  if (statementDay < 1 || statementDay > 31) {
    throw const ValidationFailure(
      '账单日必须为 1～31；短月会自动按当月最后一天处理。',
      field: 'statementDay',
    );
  }
  if (month < 1 || month > 12 || year < 1 || year > 9999) {
    throw const ValidationFailure('Invalid statement month.', field: 'date');
  }
  final day = statementDay < _daysInMonth(year, month)
      ? statementDay
      : _daysInMonth(year, month);
  return LocalDate(year, month, day);
}

/// Returns the statement cycle containing [today].
///
/// A cycle starts on the clamped monthly statement date and ends on the next
/// month's clamped statement date (exclusive). Days 29–31 therefore fall back
/// to the last day of shorter months, including leap-year February.
CreditCardStatementCycle currentCreditCardStatementCycle({
  required int statementDay,
  required LocalDate today,
}) {
  final thisMonth = statementDateForMonth(
    year: today.year,
    month: today.month,
    statementDay: statementDay,
  );
  final LocalDate start;
  final LocalDate end;
  if (today.compareTo(thisMonth) >= 0) {
    start = thisMonth;
    final (nextYear, nextMonth) = _shiftMonth(today.year, today.month, 1);
    end = statementDateForMonth(
      year: nextYear,
      month: nextMonth,
      statementDay: statementDay,
    );
  } else {
    final (previousYear, previousMonth) = _shiftMonth(
      today.year,
      today.month,
      -1,
    );
    start = statementDateForMonth(
      year: previousYear,
      month: previousMonth,
      statementDay: statementDay,
    );
    end = thisMonth;
  }
  return CreditCardStatementCycle(
    statementDay: statementDay,
    startInclusive: start,
    endExclusive: end,
  );
}

CreditCardStatementCycle currentCreditCardStatementCycleAt({
  required int nowMs,
  required String timezone,
  required int statementDay,
}) {
  if (nowMs < 0) {
    throw const ValidationFailure('Invalid statement clock.', field: 'clock');
  }
  final calendar = LedgerCalendar(timezone);
  return currentCreditCardStatementCycle(
    statementDay: statementDay,
    today: calendar.localDateAt(nowMs),
  );
}

enum CreditCardBalanceStatus { zeroDebt, normalDebt, overLimit, overpayment }

final class CreditLimitSnapshot {
  const CreditLimitSnapshot({
    required this.creditLimitMinor,
    required this.balanceMinor,
  });

  final int creditLimitMinor;
  final int balanceMinor;

  BigInt get limitMinor => BigInt.from(creditLimitMinor);
  BigInt get currentBalanceMinor => BigInt.from(balanceMinor);
  BigInt get usedCreditMinor {
    final balance = currentBalanceMinor;
    return balance.isNegative ? -balance : BigInt.zero;
  }

  /// Positive remaining credit, zero at full utilization, or negative when
  /// the card is over its limit.
  BigInt get availableCreditMinor => limitMinor + currentBalanceMinor;

  BigInt get overLimitMinor {
    final available = availableCreditMinor;
    return available.isNegative ? -available : BigInt.zero;
  }

  BigInt get overpaymentMinor =>
      currentBalanceMinor > BigInt.zero ? currentBalanceMinor : BigInt.zero;

  /// Exact utilization in basis points (floor), or null when the limit is
  /// zero and a nonzero debt has no meaningful denominator.
  BigInt? get utilizationBasisPoints {
    final limit = limitMinor;
    if (limit == BigInt.zero) {
      return usedCreditMinor == BigInt.zero ? BigInt.zero : null;
    }
    return (usedCreditMinor * BigInt.from(10000)) ~/ limit;
  }

  CreditCardBalanceStatus get status {
    if (currentBalanceMinor > BigInt.zero) {
      return CreditCardBalanceStatus.overpayment;
    }
    if (currentBalanceMinor == BigInt.zero) {
      return CreditCardBalanceStatus.zeroDebt;
    }
    if (overLimitMinor > BigInt.zero) {
      return CreditCardBalanceStatus.overLimit;
    }
    return CreditCardBalanceStatus.normalDebt;
  }
}

CreditLimitSnapshot creditLimitSnapshot({
  required int? creditLimitMinor,
  required int balanceMinor,
}) {
  final limit = creditLimitMinor ?? 0;
  if (limit < 0 ||
      BigInt.from(limit) > BigInt.from(MoneyParser.maxAmountMinor)) {
    throw const ValidationFailure(
      '信用额度必须为非负整数且不超过单笔金额上限。',
      field: 'creditLimitMinor',
    );
  }
  checkedBalance(BigInt.from(balanceMinor));
  return CreditLimitSnapshot(
    creditLimitMinor: limit,
    balanceMinor: balanceMinor,
  );
}
