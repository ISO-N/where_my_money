import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/account_migration.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/repositories/account_reconciliation_repository.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';
import 'package:where_my_money/domain/use_cases/reconcile_account_use_case.dart';
import 'package:where_my_money/ui/features/accounts/view_models/account_migration_controller.dart';
import 'package:where_my_money/ui/features/accounts/view_models/account_reconciliation_controller.dart';

import '../support/test_ledger.dart';

const String kZone = 'Asia/Shanghai';

late LedgerTimeService service;

ReconciliationRange rangeOf(String start, String end) {
  return service.resolveReconciliationRange(
    startDate: start,
    endDate: end,
    timezoneId: kZone,
  );
}

AccountReconciliationSummary summaryOf({
  AccountReconciliationState? state,
  int ledgerRevision = 3,
  int unreconciled = 2,
}) {
  return AccountReconciliationSummary(
    accountId: 1,
    accountName: '现金',
    currencyCode: 'CNY',
    currencyMinorDigits: 2,
    balanceMinor: BigInt.from(1000),
    ledgerRevision: ledgerRevision,
    state: state,
    unreconciledCount: unreconciled,
  );
}

ReconciliationPreview previewOf(
  String start,
  String end, {
  int ledgerRevision = 3,
  AccountReconciliationState? state,
}) {
  final range = rangeOf(start, end);
  return ReconciliationPreview(
    range: range,
    accountId: 1,
    accountName: '现金',
    currencyCode: 'CNY',
    currencyMinorDigits: 2,
    ledgerRevision: ledgerRevision,
    state: state,
    openingBalanceMinor: BigInt.zero,
    entries: const <ReconciliationEntry>[],
    closingBalanceMinor: BigInt.zero,
    unreconciledCount: 0,
    coveredReviewFromMs: state?.reviewFromMs,
    requiredReviewCutoffAtMs: (state?.needsReview ?? false)
        ? state!.cutoffAtMs
        : null,
  );
}

AccountReconciliationState stateOf({int revision = 1}) {
  return AccountReconciliationState(
    confirmedLocalDate: '2026-06-30',
    timezoneId: kZone,
    cutoffAtMs: rangeOf('2026-06-01', '2026-06-30').endExclusiveMs,
    confirmedAtMs: 1,
    reviewFromMs: null,
    stateRevision: revision,
  );
}

class FakeReconciliationRepository implements AccountReconciliationRepository {
  int summaryCalls = 0;
  int previewCalls = 0;
  int confirmCalls = 0;

  AccountReconciliationSummary? summary;
  Object? summaryError;
  int failSummaryAfter = -1;

  ReconciliationPreview Function(int call, String start, String end)?
  previewBuilder;
  Object? previewError;

  Completer<void>? firstPreviewGate;

  ReconciliationConfirmResult Function(int call)? confirmResult;
  Object? confirmError;
  Completer<void>? confirmGate;

  @override
  Future<AccountReconciliationSummary> loadSummary(int accountId) async {
    summaryCalls++;
    if (summaryError != null &&
        (failSummaryAfter < 0 || summaryCalls > failSummaryAfter)) {
      throw summaryError!;
    }
    return summary ?? summaryOf();
  }

  @override
  Future<ReconciliationPreview> preview({
    required int accountId,
    required ReconciliationRange range,
  }) async {
    final call = ++previewCalls;
    if (call == 1 && firstPreviewGate != null) {
      await firstPreviewGate!.future;
    }
    if (previewError != null) {
      throw previewError!;
    }
    final builder = previewBuilder;
    if (builder != null) {
      return builder(call, range.startDateText, range.endDateText);
    }
    return previewOf(range.startDateText, range.endDateText);
  }

  @override
  Future<ReconciliationConfirmResult> confirm(
    ReconciliationPreviewToken token,
  ) async {
    final call = ++confirmCalls;
    if (confirmGate != null) {
      await confirmGate!.future;
    }
    if (confirmError != null) {
      throw confirmError!;
    }
    final builder = confirmResult;
    if (builder != null) {
      return builder(call);
    }
    return ReconciliationConfirmed(state: stateOf(), unreconciledCount: 0);
  }
}

class FakeMigrationRepository implements AccountTransactionMigrationRepository {
  int previewCalls = 0;
  int commitCalls = 0;

  AccountMigrationPreview Function(int call)? previewBuilder;
  Object? previewError;

  AccountMigrationResult Function(int call)? commitResult;
  Object? commitError;
  Completer<void>? commitGate;

  @override
  Future<AccountMigrationPreview> preview({
    required int sourceAccountId,
    required int targetAccountId,
  }) async {
    final call = ++previewCalls;
    if (previewError != null) {
      throw previewError!;
    }
    final builder = previewBuilder;
    if (builder != null) {
      return builder(call);
    }
    return migrationPreviewOf();
  }

  @override
  Future<AccountMigrationResult> commit(
    AccountMigrationConfirmation confirmation,
  ) async {
    final call = ++commitCalls;
    if (commitGate != null) {
      await commitGate!.future;
    }
    if (commitError != null) {
      throw commitError!;
    }
    final builder = commitResult;
    if (builder != null) {
      return builder(call);
    }
    return AccountMigrationResult(
      status: AccountMigrationStatus.committed,
      preview: migrationPreviewOf(),
      migratedCount: 2,
      message: '',
    );
  }
}

MigrationAccountSnapshot snapshotOf({
  int id = 1,
  String name = '现金A',
  String currency = 'CNY',
  int balance = 1000,
  int revision = 3,
  bool hidden = false,
}) {
  return MigrationAccountSnapshot(
    accountId: id,
    name: name,
    currencyCode: currency,
    currencyMinorDigits: 2,
    balanceMinor: BigInt.from(balance),
    ledgerRevision: revision,
    hidden: hidden,
    groupHidden: false,
  );
}

AccountMigrationPreview migrationPreviewOf({
  List<int> ids = const <int>[1, 2],
  List<MigrationConflict> conflicts = const <MigrationConflict>[],
  String? targetInvalidReason,
  int sourceRevision = 3,
  int targetRevision = 5,
}) {
  return AccountMigrationPreview(
    source: snapshotOf(revision: sourceRevision),
    target: snapshotOf(
      id: 2,
      name: '现金B',
      balance: 500,
      revision: targetRevision,
    ),
    transactionIds: ids,
    conflicts: conflicts,
    targetInvalidReason: targetInvalidReason,
  );
}

Future<int> newAccount(TestLedger ledger, String name) {
  return ledger.store.accounts.createAccount(
    AccountDraft(
      name: name,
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
}

void main() {
  late TestLedger ledger;

  setUpAll(ensureTimeZonesInitialized);

  setUp(() async {
    ledger = await openTestLedger();
    service = ledger.store.timeService;
  });

  tearDown(() => ledger.close());

  group('reconciliation controller', () {
    late FakeReconciliationRepository repository;
    late AccountReconciliationController controller;

    setUp(() {
      repository = FakeReconciliationRepository();
      controller = AccountReconciliationController(
        timeService: ledger.store.timeService,
        accountId: 1,
        reconcile: ReconcileAccountUseCase(
          repository: repository,
          timeService: ledger.store.timeService,
        ),
      );
    });

    tearDown(() => controller.dispose());

    test('an older preview never overwrites a newer condition', () async {
      final gate = Completer<void>();
      repository.firstPreviewGate = gate;
      final initialize = controller.initialize();
      // Wait until the first preview is parked behind the gate.
      while (repository.previewCalls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final change = controller.setStartDate('2026-06-05');
      await change;
      expect(controller.preview!.range.startDateText, '2026-06-05');

      gate.complete();
      await initialize;
      // The late first result was ignored.
      expect(controller.preview!.range.startDateText, '2026-06-05');
      expect(repository.previewCalls, 2);
    });

    test(
      'a confirmation that saved but failed to refresh only re-reads',
      () async {
        repository.summary = summaryOf();
        await controller.initialize();
        repository.failSummaryAfter = repository.summaryCalls;
        repository.summaryError = StateError('read failed');

        await controller.confirm();
        expect(repository.confirmCalls, 1);
        expect(controller.savedButRefreshFailed, isTrue);
        expect(controller.errorMessage, contains('刷新失败'));

        // Retrying reads only; it never confirms again.
        repository.summaryError = null;
        await controller.retryRead();
        expect(repository.confirmCalls, 1);
        expect(controller.savedButRefreshFailed, isFalse);
      },
    );

    test('an unknown result reads the ledger instead of replaying', () async {
      repository.summary = summaryOf();
      await controller.initialize();
      repository.confirmError = StateError('connection lost');
      final summaryBefore = repository.summaryCalls;

      await controller.confirm();
      expect(repository.confirmCalls, 1);
      expect(controller.unknownResult, isTrue);
      expect(controller.errorMessage, contains('结果无法确认'));
      expect(repository.summaryCalls, greaterThan(summaryBefore));

      repository.confirmError = null;
      await controller.retryRead();
      expect(repository.confirmCalls, 1);
      expect(controller.unknownResult, isFalse);
    });

    test('two quick confirmations call the repository once', () async {
      repository.summary = summaryOf();
      await controller.initialize();
      final gate = Completer<void>();
      repository.confirmGate = gate;

      final first = controller.confirm();
      final second = controller.confirm();
      gate.complete();
      await Future.wait<void>(<Future<void>>[first, second]);
      expect(repository.confirmCalls, 1);
    });

    test(
      'a stale result replaces the preview and keeps the conditions',
      () async {
        repository.summary = summaryOf();
        await controller.initialize();
        final fresh = previewOf('2026-06-01', '2026-06-30', ledgerRevision: 9);
        repository.confirmResult = (_) =>
            ReconciliationStale(preview: fresh, message: '该账户的流水已变化');

        await controller.confirm();
        expect(controller.message, contains('流水已变化'));
        expect(identical(controller.preview, fresh), isTrue);
        expect(controller.startDateText, isNotEmpty);
        expect(repository.confirmCalls, 1);
      },
    );

    test(
      'an insufficient range keeps the marker and shows the reason',
      () async {
        final state = AccountReconciliationState(
          confirmedLocalDate: '2026-06-30',
          timezoneId: kZone,
          cutoffAtMs: rangeOf('2026-06-01', '2026-06-30').endExclusiveMs,
          confirmedAtMs: 1,
          reviewFromMs: rangeOf('2026-06-01', '2026-06-10').startAtMs,
          stateRevision: 2,
        );
        repository.summary = summaryOf(state: state);
        await controller.initialize();
        final fresh = previewOf('2026-06-05', '2026-06-30', state: state);
        repository.confirmResult = (_) => ReconciliationCoverageInsufficient(
          preview: fresh,
          message: '需要覆盖更早',
        );

        await controller.confirm();
        expect(controller.errorMessage, contains('需要覆盖'));
        expect(controller.canConfirm, isFalse);
      },
    );
  });

  group('migration controller', () {
    late FakeMigrationRepository repository;
    late AccountMigrationController controller;
    late int source;
    late int target;

    setUp(() async {
      source = await newAccount(ledger, '迁移来源');
      target = await newAccount(ledger, '迁移目标');
      repository = FakeMigrationRepository();
      controller = AccountMigrationController(
        accounts: ledger.store.accounts,
        migration: repository,
        sourceAccountId: source,
      );
    });

    tearDown(() => controller.dispose());

    test('only usable same currency accounts are candidates', () async {
      await newAccount(
        ledger,
        '隐藏候选',
      ).then((int id) => ledger.store.accounts.setAccountHidden(id, true));
      await ledger.store.accounts.createAccount(
        const AccountDraft(
          name: '美元候选',
          type: AccountType.checking,
          currencyCode: 'USD',
          groupId: null,
          builtinIconKey: null,
          creditLimitMinor: null,
          statementDay: null,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      await controller.initialize();
      final names = controller.candidates.map((a) => a.name).toList();
      expect(names, contains('迁移目标'));
      expect(names, isNot(contains('隐藏候选')));
      expect(names, isNot(contains('美元候选')));
    });

    test('two quick confirmations run one commit', () async {
      await controller.initialize();
      await controller.selectTarget(target);
      final gate = Completer<void>();
      repository.commitGate = gate;

      final first = controller.commit();
      final second = controller.commit();
      gate.complete();
      await Future.wait<void>(<Future<void>>[first, second]);
      expect(repository.commitCalls, 1);
      expect(controller.changed, isTrue);
      expect(controller.message, contains('已迁移 2 笔流水'));
    });

    test(
      'a stale result keeps the selection and refreshes the preview',
      () async {
        await controller.initialize();
        await controller.selectTarget(target);
        final fresh = migrationPreviewOf(ids: const <int>[1, 2, 3]);
        repository.commitResult = (_) => AccountMigrationResult(
          status: AccountMigrationStatus.stale,
          preview: fresh,
          migratedCount: 0,
          message: '账户流水已变化',
        );
        await controller.commit();
        expect(controller.targetId, target);
        expect(controller.errorMessage, contains('再次确认'));
        expect(controller.preview!.transactionIds, hasLength(3));
        expect(controller.changed, isFalse);
      },
    );

    test('a rejected target keeps everything and writes nothing', () async {
      await controller.initialize();
      await controller.selectTarget(target);
      repository.commitResult = (_) => AccountMigrationResult(
        status: AccountMigrationStatus.rejected,
        preview: migrationPreviewOf(targetInvalidReason: '目标账户已隐藏'),
        migratedCount: 0,
        message: '目标账户已隐藏，不能接收迁移',
      );
      await controller.commit();
      expect(controller.errorMessage, contains('已隐藏'));
      expect(controller.targetId, target);
      expect(controller.changed, isFalse);
    });

    test('an unknown commit result only reads and never replays', () async {
      await controller.initialize();
      await controller.selectTarget(target);
      repository.commitError = StateError('feedback lost');
      await controller.commit();
      expect(repository.commitCalls, 1);
      expect(controller.unknownResult, isTrue);
      expect(controller.errorMessage, contains('结果无法确认'));

      repository.commitError = null;
      await controller.retryRead();
      expect(repository.commitCalls, 1);
      expect(controller.unknownResult, isFalse);
    });

    test('a preview error keeps the target but shows the reason', () async {
      await controller.initialize();
      repository.previewError = StateError('read failed');
      await controller.selectTarget(target);
      expect(controller.targetId, target);
      expect(controller.preview, isNull);
    });
  });

  test('the controllers ignore a preview after dispose', () async {
    final repository = FakeReconciliationRepository();
    final controller = AccountReconciliationController(
      timeService: ledger.store.timeService,
      accountId: 1,
      reconcile: ReconcileAccountUseCase(
        repository: repository,
        timeService: ledger.store.timeService,
      ),
    );
    final gate = Completer<void>();
    repository.firstPreviewGate = gate;
    final initialize = controller.initialize();
    while (repository.previewCalls == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    controller.dispose();
    gate.complete();
    await initialize;
    expect(repository.previewCalls, 1);
  });
}
