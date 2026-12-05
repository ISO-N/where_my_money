import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';

import '../test/support/v2_fixture.dart';

class _TempLedgerPlatform implements LedgerPlatform {
  _TempLedgerPlatform(this.root);

  final String root;

  @override
  Future<String> privateRootPath() async => root;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';
}

/// Device level acceptance for the atomicity requirements.
///
/// Fault injection uses real SQLite triggers on the device database, then the
/// ledger is closed and reopened. Physical process termination and a device
/// reboot are not automated here and stay recorded as not executed.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  testWidgets(
    'controlled interruptions roll back and reopening shows the same ledger',
    (WidgetTester tester) async {
      final directory = await Directory.systemTemp.createTemp(
        'wmm_interruption',
      );
      final file = File('${directory.path}/ledger.sqlite');
      await createV2Ledger(file);
      final platform = _TempLedgerPlatform(directory.path);
      var store = await LedgerStore.open(platform: platform);
      addTearDown(() async {
        await store.close();
        if (directory.existsSync()) {
          await directory.delete(recursive: true);
        }
      });

      Future<List<Map<String, Object?>>> transactionSnapshot() async {
        final rows = await store.database
            .customSelect(
              'SELECT id, kind, source_account_id, amount_minor, '
              'destination_account_id, occurred_at_ms, updated_at_ms '
              'FROM transactions ORDER BY id',
            )
            .get();
        return <Map<String, Object?>>[
          for (final row in rows) Map<String, Object?>.of(row.data),
        ];
      }

      Future<List<Map<String, Object?>>> accountSnapshot() async {
        final rows = await store.database
            .customSelect(
              'SELECT id, ledger_revision FROM accounts ORDER BY id',
            )
            .get();
        return <Map<String, Object?>>[
          for (final row in rows) Map<String, Object?>.of(row.data),
        ];
      }

      Future<List<Map<String, Object?>>> stateSnapshot() async {
        final rows = await store.database
            .customSelect(
              'SELECT account_id, cutoff_at_ms, review_from_ms, state_revision '
              'FROM account_reconciliations ORDER BY account_id',
            )
            .get();
        return <Map<String, Object?>>[
          for (final row in rows) Map<String, Object?>.of(row.data),
        ];
      }

      // ---- a confirmation is committed on the device -----------------------
      final preview = await store.reconcile.preview(
        accountId: 1,
        startDate: '2026-05-01',
        endDate: '2026-05-31',
        timezoneId: 'Asia/Shanghai',
      );
      expect(
        await store.reconcile.confirm(preview.token),
        isA<ReconciliationConfirmed>(),
      );

      // ---- a failing review write rolls the whole row back -----------------
      final rowsBefore = await transactionSnapshot();
      final accountsBefore = await accountSnapshot();
      final statesBefore = await stateSnapshot();
      await store.database.customStatement(
        'CREATE TRIGGER fail_review BEFORE UPDATE ON account_reconciliations '
        "BEGIN SELECT RAISE(ABORT, 'simulated review failure'); END",
      );
      await expectLater(
        store.transactions.createTransaction(
          TransactionInput(
            kind: TransactionKind.income,
            sourceAccountId: 1,
            destinationAccountId: null,
            amountMinor: 5000,
            destinationAmountMinor: null,
            categoryId: 3,
            occurredAt: store.timeService.resolveLocal(
              wall: DateTime.utc(2026, 5, 10, 10),
              timezoneId: 'Asia/Shanghai',
            ),
            note: '中断验收',
            isOpeningBalance: false,
            tagIds: const <int>{},
          ),
        ),
        throwsA(anything),
      );
      expect(await transactionSnapshot(), rowsBefore);
      expect(await accountSnapshot(), accountsBefore);
      expect(await stateSnapshot(), statesBefore);
      await store.database.customStatement('DROP TRIGGER fail_review');

      // ---- afterwards the same write commits and marks a review ------------
      await store.transactions.createTransaction(
        TransactionInput(
          kind: TransactionKind.income,
          sourceAccountId: 1,
          destinationAccountId: null,
          amountMinor: 5000,
          destinationAmountMinor: null,
          categoryId: 3,
          occurredAt: store.timeService.resolveLocal(
            wall: DateTime.utc(2026, 5, 10, 10),
            timezoneId: 'Asia/Shanghai',
          ),
          note: '中断验收',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final reviewed = await store.reconcile.loadSummary(1);
      expect(reviewed.state!.needsReview, isTrue);

      // ---- a failing migration leaves the whole ledger untouched -----------
      final target = await store.accounts.createAccount(
        const AccountDraft(
          name: '验收目标',
          type: AccountType.checking,
          currencyCode: 'CNY',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      final beforeMigrationRows = await transactionSnapshot();
      final beforeMigrationStates = await stateSnapshot();
      final migrationPreview = await store.migration.preview(
        sourceAccountId: 1,
        targetAccountId: target,
      );
      expect(migrationPreview.canCommit, isTrue);
      await store.database.customStatement(
        'CREATE TRIGGER fail_migration BEFORE UPDATE ON transactions '
        "BEGIN SELECT RAISE(ABORT, 'simulated migration failure'); END",
      );
      await expectLater(
        store.migration.commit(migrationPreview.confirmation),
        throwsA(anything),
      );
      expect(await transactionSnapshot(), beforeMigrationRows);
      expect(await stateSnapshot(), beforeMigrationStates);
      await store.database.customStatement('DROP TRIGGER fail_migration');

      // ---- closing and reopening shows exactly the same pre-migration state
      await store.close();
      store = await LedgerStore.open(platform: platform);
      expect(await transactionSnapshot(), beforeMigrationRows);
      expect(await stateSnapshot(), beforeMigrationStates);
      expect(await store.transactions.accountBalance(target), BigInt.zero);

      // ---- the retry after the fault is gone commits once and persists -----
      final retry = await store.migration.commit(
        (await store.migration.preview(
          sourceAccountId: 1,
          targetAccountId: target,
        )).confirmation,
      );
      expect(retry.committed, isTrue);
      final migratedBalance = await store.transactions.accountBalance(target);
      expect(await store.transactions.accountBalance(1), BigInt.zero);

      await store.close();
      final reopened = await LedgerStore.open(platform: platform);
      expect(
        await reopened.transactions.accountBalance(target),
        migratedBalance,
      );
      expect(await reopened.transactions.accountBalance(1), BigInt.zero);
      expect(
        (await reopened.transactions.findTransaction(1))!.tags,
        hasLength(2),
      );
      await reopened.close();
    },
  );
}
