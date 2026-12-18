import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/settings_policy.dart';
import 'package:where_my_money/domain/value_objects/transaction_edit_scope.dart';

Account _account(String id, {int? reconciledUntilAt}) => Account(
  metadata: RowMetadata(id: id, createdAt: 0, updatedAt: 0, revision: 1),
  details: const AccountDetails(name: '账户', currencyCode: 'CNY'),
  nameKey: '账户',
  reconciledUntilAt: reconciledUntilAt,
);

TransactionDetails _details(int occurredAt) => TransactionDetails(
  kind: TransactionKind.opening,
  accountId: '01900000-0000-7000-8000-000000000001',
  currencyCode: 'CNY',
  amountMinor: 0,
  occurredAt: occurredAt,
  utcOffsetMinutes: 480,
);

void main() {
  final calendar = LedgerCalendar('Asia/Shanghai');
  final todayStart = calendar.startOfDate(LocalDate(2026, 12, 18));
  final monthStart = calendar.startOfDate(LocalDate(2026, 12, 1));
  final now = todayStart + 12 * 60 * 60 * 1000;

  test(
    'edit scope wire names round-trip and settings policy validates them',
    () {
      for (final scope in TransactionEditScope.values) {
        expect(TransactionEditScope.decode(scope.wireName), scope);
        expect(scope.label, isNotEmpty);
      }
      expect(
        () => TransactionEditScope.decode('unknown'),
        throwsA(isA<IntegrityFailure>()),
      );
      const policy = SettingsPolicy();
      for (final scope in TransactionEditScope.values) {
        expect(
          policy.encode('edit_scope', scope.wireName),
          '"${scope.wireName}"',
        );
      }
      expect(
        () => policy.encode('edit_scope', 'today'),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        policy.defaults(
          ledgerId: '01900000-0000-7000-8000-000000000001',
          timezone: 'Asia/Shanghai',
          displayCurrency: 'CNY',
        )['edit_scope'],
        TransactionEditScope.all.wireName,
      );
    },
  );

  test('all scope never restricts historical transactions', () {
    final policy = TransactionEditScopePolicy(
      scope: TransactionEditScope.all,
      nowMs: now,
      calendar: calendar,
    );
    expect(policy.allows(_details(0), const []), isTrue);
  });

  test(
    'today scope uses strict start-of-today boundary in ledger timezone',
    () {
      final policy = TransactionEditScopePolicy(
        scope: TransactionEditScope.todayOrLater,
        nowMs: now,
        calendar: calendar,
      );
      expect(policy.allows(_details(todayStart), const []), isFalse);
      expect(policy.allows(_details(todayStart + 1), const []), isTrue);
      expect(policy.allows(_details(todayStart - 1), const []), isFalse);
    },
  );

  test('last seven days scope is a rolling 7x24h strict boundary', () {
    final policy = TransactionEditScopePolicy(
      scope: TransactionEditScope.last7DaysOrLater,
      nowMs: now,
      calendar: calendar,
    );
    final cutoff = now - 7 * 24 * 60 * 60 * 1000;
    expect(policy.allows(_details(cutoff), const []), isFalse);
    expect(policy.allows(_details(cutoff + 1), const []), isTrue);
  });

  test('this month scope uses strict local month start boundary', () {
    final policy = TransactionEditScopePolicy(
      scope: TransactionEditScope.thisMonthOrLater,
      nowMs: now,
      calendar: calendar,
    );
    expect(policy.allows(_details(monthStart), const []), isFalse);
    expect(policy.allows(_details(monthStart + 1), const []), isTrue);
    expect(policy.allows(_details(monthStart - 1), const []), isFalse);
  });

  test('reconciled scope compares against the later account watermark', () {
    final policy = TransactionEditScopePolicy(
      scope: TransactionEditScope.lastReconciledOrLater,
      nowMs: now,
      calendar: calendar,
    );
    final accounts = [
      _account('a', reconciledUntilAt: 1000),
      _account('b', reconciledUntilAt: 2000),
    ];
    expect(policy.allows(_details(2000), accounts), isFalse);
    expect(policy.allows(_details(2001), accounts), isTrue);
    expect(policy.allows(_details(1500), accounts), isFalse);
    expect(policy.allows(_details(1), [_account('a'), _account('b')]), isTrue);
    expect(policy.allows(_details(0), [_account('a')]), isFalse);
  });

  test('restricted scope throws the stable error code and Chinese message', () {
    final policy = TransactionEditScopePolicy(
      scope: TransactionEditScope.todayOrLater,
      nowMs: now,
      calendar: calendar,
    );
    expect(
      () => policy.requireEditable(
        details: _details(todayStart - 1),
        accounts: const [],
        transactionId: 'tx',
      ),
      throwsA(
        isA<TransactionEditScopeRestricted>()
            .having(
              (error) => error.code,
              'code',
              'transaction_edit_scope_restricted',
            )
            .having((error) => error.message, 'message', contains('可编辑范围')),
      ),
    );
  });
}
