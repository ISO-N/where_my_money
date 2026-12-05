import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/domain/models/account_migration.dart';
import 'package:where_my_money/domain/models/account_reconciliation.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/ledger_time.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/data/media/media_coordinator.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';

import '../support/batch_fixtures.dart' show accountRevision;
import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';

const String kZone = 'Asia/Shanghai';

void main() {
  setUpAll(ensureTimeZonesInitialized);

  late Directory tempDir;
  late File file;
  late TestLedger ledger;
  late int accountA;
  late int accountB;
  late int accountC;
  late int usdAccount;
  late int groupId;
  late int groupChildOne;
  late int groupChildTwo;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;
  late int tagOne;
  late int tagTwo;
  final List<MediaPublishBatch> mediaBatches = <MediaPublishBatch>[];

  Future<void> openLedger() async {
    ledger = await openTestLedger(executor: fileExecutor(file));
  }

  LedgerTime wall(int month, int day, {int hour = 10}) =>
      ledger.store.timeService.resolveLocal(
        wall: DateTime.utc(2026, month, day, hour),
        timezoneId: kZone,
      );

  int ms(int month, int day, {int hour = 10}) =>
      wall(month, day, hour: hour).occurredAtMs;

  Future<int> newAccount({
    String currency = 'CNY',
    String name = '账户',
    int? group,
    int initial = 0,
  }) {
    return ledger.store.accounts.createAccount(
      AccountDraft(
        name: name,
        type: AccountType.checking,
        currencyCode: currency,
        groupId: group,
        builtinIconKey: null,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: initial,
        openingBalanceTime: initial == 0
            ? null
            : ledger.store.timeService.startOfDay(
                date: DateTime.utc(2026, 5, 1),
                timezoneId: kZone,
              ),
      ),
    );
  }

  Future<int> addTransaction({
    required TransactionKind kind,
    int? accountId,
    int? destinationAccountId,
    int amount = 1000,
    int? destinationAmount,
    LedgerTime? at,
    int? categoryId,
    Set<int> tagIds = const <int>{},
    String note = '',
    List<AttachmentSelection> attachments = const <AttachmentSelection>[],
  }) {
    return ledger.store.transactions.createTransaction(
      TransactionInput(
        kind: kind,
        sourceAccountId: accountId ?? accountA,
        destinationAccountId: kind == TransactionKind.transfer
            ? (destinationAccountId ?? accountC)
            : null,
        amountMinor: amount,
        destinationAmountMinor: kind == TransactionKind.transfer
            ? (destinationAmount ?? amount)
            : null,
        categoryId: categoryId ?? switch (kind) {
          TransactionKind.income => incomeCategory,
          TransactionKind.expense => expenseCategory,
          TransactionKind.transfer => transferCategory,
          TransactionKind.adjustment => null,
        },
        occurredAt: at ?? wall(6, 10),
        note: note,
        isOpeningBalance: false,
        tagIds: tagIds,
        attachments: attachments,
      ),
    );
  }

  /// Publishes one receipt image and returns the committed file.
  Future<PublishedMediaFile> publishReceipt({int padding = 16}) async {
    final prepared = await ledger.store.mediaFiles.stage(
      pickedMedia(ledger.platform, 'r-$padding.png', pngBytes(padding: padding)),
      kind: MediaKind.receipt,
    );
    final batch = await ledger.store.media.publish(<PreparedMediaFile>[
      prepared,
    ]);
    mediaBatches.add(batch);
    return batch.files.single;
  }

  /// Transaction id, ordered image paths and registry ids of one row.
  Future<(int, List<String>, List<int>)> attachmentState(int id) async {
    final item = await ledger.store.transactions.findTransaction(id);
    if (item == null) {
      return (-1, const <String>[], const <int>[]);
    }
    return (
      item.record.id,
      <String>[for (final a in item.attachments) a.relativePath],
      <int>[for (final a in item.attachments) a.mediaId],
    );
  }

  /// Raw adjustment row with an exact signed difference.
  Future<int> addAdjustment({
    required int accountId,
    required int difference,
    required LedgerTime at,
    bool isOpeningBalance = false,
    String note = '',
  }) {
    return ledger.store.writeQueue.run(
      () => ledger.database.transaction(() async {
        final id = await ledger.database
            .into(ledger.database.transactions)
            .insert(
              TransactionsCompanion.insert(
                kind: 'adjustment',
                sourceAccountId: accountId,
                currencyCode: 'CNY',
                amountMinor: difference,
                occurredAtMs: at.occurredAtMs,
                localDate: at.localDate,
                timezoneId: at.timezoneId,
                utcOffsetMinutes: at.utcOffsetMinutes,
                note: Value<String>(note),
                isOpeningBalance: Value<bool>(isOpeningBalance),
                createdAtMs: at.occurredAtMs,
                updatedAtMs: at.occurredAtMs,
              ),
            );
        await ledger.database.customStatement(
          'UPDATE accounts SET ledger_revision = ledger_revision + 1 '
          'WHERE id = ?',
          <Object?>[accountId],
        );
        return id;
      }),
    );
  }

  Future<void> confirmUpTo(int accountId, String end) async {
    final preview = await ledger.store.reconcile.preview(
      accountId: accountId,
      startDate: '2026-01-01',
      endDate: end,
      timezoneId: kZone,
    );
    await ledger.store.reconcile.confirm(preview.token);
  }

  Future<AccountReconciliationState?> stateOf(int accountId) async {
    return (await ledger.store.reconcile.loadSummary(accountId)).state;
  }

  Future<AccountMigrationPreview> previewOf(int source, int target) =>
      ledger.store.migration.preview(
        sourceAccountId: source,
        targetAccountId: target,
      );

  Future<AccountMigrationResult> commit(AccountMigrationPreview preview) =>
      ledger.store.migration.commit(preview.confirmation);

  Future<BigInt> balanceOf(int accountId) =>
      ledger.store.transactions.accountBalance(accountId);

  Future<int> rowCount([int? accountId]) async {
    final row = await ledger.database
        .customSelect(
          accountId == null
              ? 'SELECT COUNT(*) AS c FROM transactions'
              : 'SELECT COUNT(*) AS c FROM transactions '
                    'WHERE source_account_id = ? OR destination_account_id = ?',
          variables: <Variable<Object>>[
            if (accountId != null) Variable<int>(accountId),
            if (accountId != null) Variable<int>(accountId),
          ],
        )
        .getSingle();
    return row.read<int>('c');
  }

  Future<List<Map<String, Object?>>> transactionSnapshot() async {
    final rows = await ledger.database
        .customSelect(
          'SELECT id, kind, source_account_id, currency_code, amount_minor, '
          'destination_account_id, destination_currency_code, '
          'destination_amount_minor, category_id, occurred_at_ms, local_date, '
          'timezone_id, utc_offset_minutes, note, is_opening_balance, '
          'created_at_ms, updated_at_ms FROM transactions ORDER BY id',
        )
        .get();
    return <Map<String, Object?>>[
      for (final row in rows) Map<String, Object?>.of(row.data),
    ];
  }

  Future<List<Map<String, Object?>>> accountSnapshot() async {
    final rows = await ledger.database
        .customSelect(
          'SELECT id, group_id, currency_code, name, sort_order, hidden, '
          'ledger_revision FROM accounts ORDER BY id',
        )
        .get();
    return <Map<String, Object?>>[
      for (final row in rows) Map<String, Object?>.of(row.data),
    ];
  }

  Future<List<Map<String, Object?>>> reconciliationSnapshot() async {
    final rows = await ledger.database
        .customSelect(
          'SELECT account_id, confirmed_local_date, timezone_id, cutoff_at_ms, '
          'confirmed_at_ms, review_from_ms, state_revision '
          'FROM account_reconciliations ORDER BY account_id',
        )
        .get();
    return <Map<String, Object?>>[
      for (final row in rows) Map<String, Object?>.of(row.data),
    ];
  }

  Future<void> seedRows(int accountId, int count) async {
    await ledger.store.writeQueue.run(
      () => ledger.database.transaction(() async {
        await ledger.database.batch((batch) {
          for (var index = 0; index < count; index++) {
            final occurredAt = ms(6, 1) + index;
            batch.insert(
              ledger.database.transactions,
              TransactionsCompanion.insert(
                kind: 'income',
                sourceAccountId: accountId,
                currencyCode: 'CNY',
                amountMinor: 100,
                categoryId: Value<int?>(incomeCategory),
                occurredAtMs: occurredAt,
                localDate: wall(6, 1).localDate,
                timezoneId: kZone,
                utcOffsetMinutes: 480,
                createdAtMs: occurredAt,
                updatedAtMs: occurredAt,
              ),
            );
          }
        });
        await ledger.database.customStatement(
          'UPDATE accounts SET ledger_revision = ledger_revision + 1 '
          'WHERE id = ?',
          <Object?>[accountId],
        );
      }),
    );
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wmm_migration');
    file = File(p.join(tempDir.path, 'ledger.sqlite'));
    await openLedger();
    accountA = await newAccount(name: '现金A');
    accountB = await newAccount(name: '现金B');
    accountC = await newAccount(name: '现金C');
    usdAccount = await newAccount(currency: 'USD', name: '美元');
    groupId = await ledger.store.accounts.createGroup(
      const AccountGroupDraft(name: '共用组', builtinIconKey: null),
    );
    groupChildOne = await newAccount(name: '组内一', group: groupId);
    groupChildTwo = await newAccount(name: '组内二', group: groupId);
    expenseCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    incomeCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: 'salary',
      ),
    );
    transferCategory = await ledger.store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: 'transfer',
      ),
    );
    final group = await ledger.store.tags.createGroup(
      const TagGroupDraft(name: '工作'),
    );
    tagOne = await ledger.store.tags.createTag(
      TagDraft(groupId: group, name: '报销'),
    );
    tagTwo = await ledger.store.tags.createTag(
      TagDraft(groupId: group, name: '出差'),
    );
  });

  tearDown(() async {
    for (final batch in mediaBatches) {
      batch.release();
    }
    mediaBatches.clear();
    await ledger.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('migration preview', () {
    test('covers every row on both sides and both balances', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await addTransaction(kind: TransactionKind.expense, amount: 300);
      await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: accountC,
        amount: 700,
      );
      await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountC,
        destinationAccountId: accountA,
        amount: 500,
      );
      await addAdjustment(
        accountId: accountA,
        difference: -200,
        at: wall(6, 12),
      );
      await addAdjustment(
        accountId: accountA,
        difference: 5000,
        at: wall(5, 1),
        isOpeningBalance: true,
      );

      final preview = await previewOf(accountA, accountB);
      expect(preview.transactionIds, hasLength(6));
      expect(preview.transactionIdSet, hasLength(6));
      expect(preview.source.name, '现金A');
      expect(preview.target.name, '现金B');
      expect(preview.source.currencyCode, 'CNY');
      expect(preview.source.balanceMinor, BigInt.from(5300));
      expect(preview.target.balanceMinor, BigInt.zero);
      expect(preview.currencyMatches, isTrue);
      expect(preview.hasConflicts, isFalse);
      expect(preview.canCommit, isTrue);
      // The rows are the same ids the ledger stores.
      expect(
        await rowCount(accountA),
        preview.transactionIds.length,
      );
    });

    test('includes every source row beyond the read page size', () async {
      await seedRows(accountA, 405);
      final preview = await previewOf(accountA, accountB);
      expect(preview.transactionIds, hasLength(405));
      expect(preview.transactionIds.toSet(), hasLength(405));
      expect(preview.source.balanceMinor, BigInt.from(405 * 100));
      expect(preview.canCommit, isTrue);
    });

    test('a hidden source can migrate into a usable target', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await ledger.store.accounts.setAccountHidden(accountA, true);
      final preview = await previewOf(accountA, accountB);
      expect(preview.source.effectivelyHidden, isTrue);
      expect(preview.canCommit, isTrue);
      final result = await commit(preview);
      expect(result.committed, isTrue);
      expect(await rowCount(accountA), 0);
      final source = await ledger.store.accounts.findAccount(accountA);
      expect(source!.hidden, isTrue);
      expect(source.balanceMinor, BigInt.zero);
    });

    test('invalid targets are reported and block the commit', () async {
      await ledger.store.accounts.setAccountHidden(groupChildOne, true);

      final same = await previewOf(accountA, accountA);
      expect(same.blockingReason, '不能迁移到同一个账户');

      // A group id must not resolve to an account row for the check to fire;
      // the account and group sequences are independent.
      final maxAccount = await ledger.database
          .customSelect('SELECT COALESCE(MAX(id), 0) AS m FROM accounts')
          .getSingle()
          .then((row) => row.read<int>('m'));
      var groupOnlyId = 0;
      while (groupOnlyId <= maxAccount) {
        groupOnlyId = await ledger.store.accounts.createGroup(
          const AccountGroupDraft(name: '备用组', builtinIconKey: null),
        );
      }
      final group = await previewOf(accountA, groupOnlyId);
      expect(group.blockingReason, '账户组不能作为迁移目标');

      final foreign = await previewOf(accountA, usdAccount);
      expect(foreign.blockingReason, '目标账户币种与来源账户不同');

      final hidden = await previewOf(accountA, groupChildOne);
      expect(hidden.blockingReason, '目标账户已隐藏，不能接收迁移');

      final missing = await previewOf(accountA, 999999);
      expect(missing.blockingReason, '目标账户不存在');

      await expectLater(
        previewOf(999999, accountB),
        throwsA(isA<LedgerFailure>()),
      );
    });

    test('A to B and B to A transfers are both conflicts', () async {
      final forward = await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: accountB,
        amount: 700,
        at: wall(6, 3),
      );
      final backward = await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountB,
        destinationAccountId: accountA,
        amount: 400,
        at: wall(6, 5),
      );
      final preview = await previewOf(accountA, accountB);
      expect(preview.hasConflicts, isTrue);
      expect(
        preview.conflicts.map((conflict) => conflict.transactionId),
        <int>[forward, backward],
      );
      expect(
        preview.conflicts.every(
          (conflict) => conflict.kind == MigrationConflictKind.selfTransfer,
        ),
        isTrue,
      );
      expect(preview.canCommit, isFalse);
      expect(preview.blockingReason, '存在 2 笔冲突流水，需先处理');

      final rowsBefore = await transactionSnapshot();
      final result = await commit(preview);
      expect(result.committed, isFalse);
      expect(result.status, AccountMigrationStatus.rejected);
      expect(result.migratedCount, 0);
      expect(await transactionSnapshot(), rowsBefore);
    });

    test('an empty source has nothing to migrate', () async {
      final preview = await previewOf(accountA, accountB);
      expect(preview.hasTransactions, isFalse);
      expect(preview.canCommit, isFalse);
      expect(preview.blockingReason, '来源账户没有可迁移的流水');
      final revisionA = await accountRevision(ledger.database, accountA);
      final revisionB = await accountRevision(ledger.database, accountB);
      final result = await commit(preview);
      expect(result.committed, isFalse);
      expect(await accountRevision(ledger.database, accountA), revisionA);
      expect(await accountRevision(ledger.database, accountB), revisionB);
    });

    test('the account list filters are irrelevant to the scope', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await addTransaction(
        kind: TransactionKind.expense,
        amount: 300,
        at: wall(6, 20),
      );
      // A page sized read or a date filter never narrows the migration.
      final filtered = await ledger.store.transactions.loadPage(
        filter: const TransactionFilter(startLocalDate: '2026-06-01'),
        limit: 1,
      );
      expect(filtered.items, hasLength(1));
      final preview = await previewOf(accountA, accountB);
      expect(preview.transactionIds, hasLength(2));
    });
  });

  group('migration confirmation', () {
    test('a changed source range makes the old confirmation stale', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      final preview = await previewOf(accountA, accountB);
      final added = await addTransaction(
        kind: TransactionKind.expense,
        amount: 100,
        at: wall(6, 20),
      );

      final result = await commit(preview);
      expect(result.committed, isFalse);
      expect(result.status, AccountMigrationStatus.stale);
      expect(result.preview!.transactionIds, hasLength(2));
      expect(result.preview!.transactionIds, contains(added));
      expect(await rowCount(accountA), 2);

      // Confirming the refreshed preview migrates the same rows.
      final retry = await commit(result.preview!);
      expect(retry.committed, isTrue);
      expect(retry.migratedCount, 2);
      expect(await rowCount(accountA), 0);
    });

    test('editing or deleting a source row makes the preview stale', () async {
      final id = await addTransaction(
        kind: TransactionKind.income,
        amount: 1000,
      );
      final preview = await previewOf(accountA, accountB);
      final record = (await ledger.store.transactions.findTransaction(id))!;
      await ledger.store.transactions.updateTransaction(
        id,
        TransactionInput(
          kind: TransactionKind.income,
          sourceAccountId: accountA,
          destinationAccountId: null,
          amountMinor: record.record.amountMinor,
          destinationAmountMinor: null,
          categoryId: incomeCategory,
          occurredAt: record.record.occurredAt,
          note: '改了备注',
          isOpeningBalance: false,
          tagIds: const <int>{},
        ),
      );
      final edited = await commit(preview);
      expect(edited.status, AccountMigrationStatus.stale);
      expect(await rowCount(accountA), 1);

      final second = await previewOf(accountA, accountB);
      await ledger.store.transactions.deleteTransaction(id);
      final deleted = await commit(second);
      expect(deleted.status, AccountMigrationStatus.stale);
      expect(deleted.preview!.hasTransactions, isFalse);
    });

    test('a target row change makes the preview stale', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      final preview = await previewOf(accountA, accountB);
      await addTransaction(
        kind: TransactionKind.expense,
        accountId: accountB,
        amount: 50,
      );
      final result = await commit(preview);
      expect(result.status, AccountMigrationStatus.stale);
      expect(await rowCount(accountA), 1);
    });

    test('a target that becomes hidden or changes currency is rejected',
        () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      final hiddenPreview = await previewOf(accountA, accountB);
      await ledger.store.accounts.setAccountHidden(accountB, true);
      final hidden = await commit(hiddenPreview);
      expect(hidden.committed, isFalse);
      expect(hidden.status, AccountMigrationStatus.rejected);
      expect(hidden.message, contains('目标账户已隐藏'));
      expect(await rowCount(accountA), 1);

      await ledger.store.accounts.setAccountHidden(accountB, false);
      final emptyTarget = await newAccount(name: '空目标');
      final currencyPreview = await previewOf(accountA, emptyTarget);
      await ledger.store.accounts.updateAccount(
        emptyTarget,
        const AccountDraft(
          name: '空目标',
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
      final currency = await commit(currencyPreview);
      expect(currency.committed, isFalse);
      expect(currency.message, contains('币种'));
      expect(await rowCount(accountA), 1);
    });

    test('a reconciliation only change still commits with the latest state',
        () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await addTransaction(
        kind: TransactionKind.expense,
        amount: 200,
        at: wall(7, 5),
      );
      final preview = await previewOf(accountA, accountB);
      // A confirm only changes reconciliation state, which a migration must not
      // bind to; the freshest state is used when writing the review markers.
      await confirmUpTo(accountA, '2026-06-30');
      final result = await commit(preview);
      expect(result.committed, isTrue);
      expect(await rowCount(accountA), 0);

      final sourceState = await stateOf(accountA);
      expect(sourceState!.confirmedLocalDate, '2026-06-30');
      expect(sourceState.reviewFromMs, ms(6, 10));
      // The target was never reconciled, so it stays that way.
      expect(await stateOf(accountB), isNull);
    });

    test('migrating changes the source revision so later confirmations refresh',
        () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      final reconcilePreview = await ledger.store.reconcile.preview(
        accountId: accountA,
        startDate: '2026-06-01',
        endDate: '2026-06-30',
        timezoneId: kZone,
      );
      final migration = await previewOf(accountA, accountB);
      await commit(migration);
      final result = await ledger.store.reconcile.confirm(
        reconcilePreview.token,
      );
      expect(result, isA<ReconciliationStale>());
    });
  });

  group('in place replacement', () {
    test('the source empties and the target receives the net balance',
        () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await addTransaction(kind: TransactionKind.expense, amount: 300);
      await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: accountC,
        amount: 700,
      );
      await addAdjustment(
        accountId: accountA,
        difference: -200,
        at: wall(6, 12),
      );
      final sourceBalance = await balanceOf(accountA);
      final targetBalance = await balanceOf(accountB);
      final counterpartBalance = await balanceOf(accountC);

      final preview = await previewOf(accountA, accountB);
      final result = await commit(preview);
      expect(result.committed, isTrue);
      expect(result.migratedCount, 4);

      expect(await rowCount(accountA), 0);
      expect(await balanceOf(accountA), BigInt.zero);
      expect(await balanceOf(accountB), targetBalance + sourceBalance);
      expect(await balanceOf(accountC), counterpartBalance);
    });

    test('identity and every content column are preserved', () async {
      final income = await addTransaction(
        kind: TransactionKind.income,
        amount: 1000,
        tagIds: <int>{tagOne, tagTwo},
        note: '五月工资',
      );
      // A cross currency transfer keeps both sides distinct while only the
      // source side is migrated.
      final transfer = await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: usdAccount,
        amount: 700,
        destinationAmount: 100,
        at: wall(6, 11),
      );
      final adjustment = await addAdjustment(
        accountId: accountA,
        difference: -200,
        at: wall(6, 12),
        note: '手动调整',
      );
      final before = await transactionSnapshot();
      final tagsBefore = await ledger.database
          .customSelect(
            'SELECT transaction_id, tag_id FROM transaction_tags ORDER BY '
            'transaction_id, tag_id',
          )
          .get();

      final preview = await previewOf(accountA, accountB);
      await commit(preview);

      final after = await transactionSnapshot();
      expect(after, hasLength(before.length));
      for (var index = 0; index < before.length; index++) {
        final old = before[index];
        final updated = after[index];
        expect(updated['id'], old['id']);
        expect(updated['kind'], old['kind']);
        expect(updated['amount_minor'], old['amount_minor']);
        expect(updated['currency_code'], old['currency_code']);
        expect(updated['destination_currency_code'], old['destination_currency_code']);
        expect(updated['destination_amount_minor'], old['destination_amount_minor']);
        expect(updated['category_id'], old['category_id']);
        expect(updated['occurred_at_ms'], old['occurred_at_ms']);
        expect(updated['local_date'], old['local_date']);
        expect(updated['timezone_id'], old['timezone_id']);
        expect(updated['utc_offset_minutes'], old['utc_offset_minutes']);
        expect(updated['note'], old['note']);
        expect(updated['is_opening_balance'], old['is_opening_balance']);
        expect(updated['created_at_ms'], old['created_at_ms']);
        // Only the account side and the modification time change.
        expect(updated['updated_at_ms'] as int, greaterThanOrEqualTo(old['updated_at_ms'] as int));
        if (old['source_account_id'] == accountA) {
          expect(updated['source_account_id'], accountB);
        } else {
          expect(updated['source_account_id'], old['source_account_id']);
        }
        if (old['destination_account_id'] == accountA) {
          expect(updated['destination_account_id'], accountB);
        } else {
          expect(updated['destination_account_id'], old['destination_account_id']);
        }
      }
      final tagsAfter = await ledger.database
          .customSelect(
            'SELECT transaction_id, tag_id FROM transaction_tags ORDER BY '
            'transaction_id, tag_id',
          )
          .get();
      expect(
        tagsAfter.map((row) => Map<String, Object?>.of(row.data)),
        tagsBefore.map((row) => Map<String, Object?>.of(row.data)),
      );
      expect(
        await ledger.store.transactions.findTransaction(income).then(
          (item) => item!.tags.length,
        ),
        2,
      );
      expect(
        await ledger.store.transactions.findTransaction(transfer).then(
          (item) => item!.record.destinationAccountId,
        ),
        usdAccount,
      );
      expect(
        await ledger.store.transactions.findTransaction(adjustment).then(
          (item) => item!.record.amountMinor,
        ),
        -200,
      );
    });

    test('every attachment keeps its transaction, order and file', () async {
      final first = await publishReceipt(padding: 16);
      final second = await publishReceipt(padding: 32);
      final onlyTarget = await publishReceipt(padding: 48);
      final withImages = await addTransaction(
        kind: TransactionKind.expense,
        amount: 900,
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(second),
          AttachmentSelection.published(first),
        ],
      );
      final otherRow = await addTransaction(
        kind: TransactionKind.expense,
        amount: 400,
        at: wall(6, 11),
        attachments: <AttachmentSelection>[
          AttachmentSelection.published(onlyTarget),
        ],
      );
      final before = <(int, List<String>, List<int>)>[
        await attachmentState(withImages),
        await attachmentState(otherRow),
      ];
      final mediaRowsBefore = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM media_files')
          .getSingle();

      final preview = await previewOf(accountA, accountB);
      final result = await commit(preview);
      expect(result.committed, isTrue);

      // Identity, order and registry ids survive in place: no copy, no relink.
      final after = <(int, List<String>, List<int>)>[
        await attachmentState(withImages),
        await attachmentState(otherRow),
      ];
      expect(after, hasLength(before.length));
      for (var index = 0; index < before.length; index++) {
        expect(after[index].$1, before[index].$1);
        expect(after[index].$2, before[index].$2);
        expect(after[index].$3, before[index].$3);
      }
      expect(after.first.$2, <String>[second.relativePath, first.relativePath]);
      final mediaRowsAfter = await ledger.database
          .customSelect('SELECT COUNT(*) AS c FROM media_files')
          .getSingle();
      expect(mediaRowsAfter.read<int>('c'), mediaRowsBefore.read<int>('c'));
      expect(await ledger.store.mediaFiles.exists(first.relativePath), isTrue);
      expect(await ledger.store.mediaFiles.exists(second.relativePath), isTrue);
      expect(
        await ledger.store.mediaFiles.exists(onlyTarget.relativePath),
        isTrue,
      );

      // The migrated rows now belong to the target account, and a later
      // cleanup still keeps every referenced file.
      final migrated = await ledger.store.transactions.findTransaction(
        withImages,
      );
      expect(migrated!.record.sourceAccountId, accountB);
      for (final batch in mediaBatches) {
        batch.release();
      }
      mediaBatches.clear();
      final report = await ledger.store.media.cleanup();
      expect(report.mediaRowsRemoved, 0);
      expect(report.orphanFilesRemoved, 0);
    });

    test('a transfer counterpart keeps its amount and gets a review', () async {
      await confirmUpTo(accountC, '2026-06-30');
      await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: accountC,
        amount: 700,
        at: wall(6, 10),
      );
      final counterpartBefore = await balanceOf(accountC);
      final result = await commit(await previewOf(accountA, accountB));
      expect(result.committed, isTrue);
      expect(await balanceOf(accountC), counterpartBefore);
      final state = await stateOf(accountC);
      expect(state!.reviewFromMs, ms(6, 10));
    });

    test('opening adjustments of both accounts coexist', () async {
      final openingA = await addAdjustment(
        accountId: accountA,
        difference: 5000,
        at: wall(5, 1),
        isOpeningBalance: true,
      );
      final openingB = await addAdjustment(
        accountId: accountB,
        difference: 3000,
        at: wall(5, 2),
        isOpeningBalance: true,
      );
      final result = await commit(await previewOf(accountA, accountB));
      expect(result.committed, isTrue);
      final rows = await ledger.database
          .customSelect(
            'SELECT id, source_account_id, amount_minor, is_opening_balance '
            'FROM transactions WHERE is_opening_balance = 1 ORDER BY id',
          )
          .get();
      expect(rows, hasLength(2));
      expect(
        rows.map((row) => row.read<int>('id')),
        <int>[openingA, openingB],
      );
      expect(
        rows.every((row) => row.read<int>('source_account_id') == accountB),
        isTrue,
      );
      expect(
        rows.map((row) => row.read<int>('amount_minor')),
        <int>[5000, 3000],
      );
    });

    test('hidden references stay valid after the migration', () async {
      final id = await addTransaction(
        kind: TransactionKind.expense,
        amount: 300,
        tagIds: <int>{tagOne},
      );
      await ledger.store.categories.setCategoryHidden(expenseCategory, true);
      await ledger.store.tags.setTagHidden(tagOne, true);
      final result = await commit(await previewOf(accountA, accountB));
      expect(result.committed, isTrue);
      final item = (await ledger.store.transactions.findTransaction(id))!;
      expect(item.record.categoryId, expenseCategory);
      expect(item.tags.map((tag) => tag.id), <int>[tagOne]);
      expect(item.categoryHidden, isTrue);
      expect(item.tags.single.hidden, isTrue);
    });

    test('templates keep their endpoints, amounts and links after a migration',
        () async {
      final expenseTemplateId = await ledger.store.templates.createTemplate(
        TransactionTemplateDraft(
          name: '来源侧模板',
          kind: TransactionKind.expense,
          sourceAccountId: accountA,
          sourceCurrency: CurrencyReview.of(ledger.store.currencies.require('CNY')),
          amountMinor: 1500,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: expenseCategory,
          note: '保持不变',
          tagIds: <int>{tagOne},
        ),
      );
      final transferTemplateId = await ledger.store.templates.createTemplate(
        TransactionTemplateDraft(
          name: '目标侧模板',
          kind: TransactionKind.transfer,
          sourceAccountId: accountB,
          sourceCurrency: CurrencyReview.of(ledger.store.currencies.require('CNY')),
          amountMinor: 700,
          destinationAccountId: accountA,
          destinationCurrency: CurrencyReview.of(ledger.store.currencies.require('CNY')),
          destinationAmountMinor: 700,
          categoryId: transferCategory,
          note: '',
          tagIds: <int>{tagTwo},
        ),
      );
      Future<String> templateSnapshot() async {
        final templates = await ledger.database
            .customSelect('SELECT * FROM transaction_templates ORDER BY id')
            .get();
        final links = await ledger.database
            .customSelect(
              'SELECT template_id, tag_id FROM template_tags '
              'ORDER BY template_id, tag_id',
            )
            .get();
        return <String>[
          for (final row in templates)
            Map<String, Object?>.from(row.data).toString(),
          for (final row in links)
            '${row.read<int>('template_id')}:${row.read<int>('tag_id')}',
        ].join('|');
      }

      final before = await templateSnapshot();
      await addTransaction(kind: TransactionKind.expense, amount: 300);
      final result = await commit(await previewOf(accountA, accountB));
      expect(result.committed, isTrue);
      // Migrating transactions never rewrites template fields or tag links.
      expect(await templateSnapshot(), before);

      final dependency = await ledger.store.accounts.accountTemplateDependencies(
        accountA,
      );
      expect(dependency.totalCount, 2);
      expect(
        dependency.items
            .where((item) => item.templateId == transferTemplateId)
            .single
            .roles,
        contains(TemplateReferenceRole.destinationAccount),
      );
      expect(await ledger.store.accounts.isCurrencyLocked(accountA), isTrue);
      await expectLater(
        ledger.store.accounts.deleteAccount(accountA),
        throwsA(isA<LedgerFailure>()),
      );

      // Only an explicit template change frees the account again.
      await ledger.store.templates.deleteTemplate(expenseTemplateId);
      await ledger.store.templates.deleteTemplate(transferTemplateId);
      expect(await ledger.store.accounts.isCurrencyLocked(accountA), isFalse);
      await ledger.store.accounts.deleteAccount(accountA);
      expect(await ledger.store.accounts.findAccount(accountA), isNull);
    });

    test('every related account revision increments exactly once', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountA,
        destinationAccountId: accountC,
        amount: 700,
      );
      await addTransaction(
        kind: TransactionKind.transfer,
        accountId: accountC,
        destinationAccountId: accountA,
        amount: 500,
      );
      final revisionA = await accountRevision(ledger.database, accountA);
      final revisionB = await accountRevision(ledger.database, accountB);
      final revisionC = await accountRevision(ledger.database, accountC);
      final result = await commit(await previewOf(accountA, accountB));
      expect(result.committed, isTrue);
      expect(await accountRevision(ledger.database, accountA), revisionA + 1);
      expect(await accountRevision(ledger.database, accountB), revisionB + 1);
      expect(await accountRevision(ledger.database, accountC), revisionC + 1);
    });
  });

  group('migration failure rollback', () {
    test('a middle row failure rolls everything back and reopening agrees',
        () async {
      final ids = <int>[];
      for (var day = 1; day <= 5; day++) {
        ids.add(
          await addTransaction(
            kind: TransactionKind.income,
            amount: 100 * day,
            at: wall(6, day),
          ),
        );
      }
      final preview = await previewOf(accountA, accountB);
      final rowsBefore = await transactionSnapshot();
      final accountsBefore = await accountSnapshot();
      final statesBefore = await reconciliationSnapshot();

      await ledger.database.customStatement(
        'CREATE TRIGGER fail_middle BEFORE UPDATE ON transactions '
        'WHEN OLD.id = ${ids[2]} '
        "BEGIN SELECT RAISE(ABORT, 'simulated row failure'); END",
      );
      await expectLater(commit(preview), throwsA(anything));
      expect(await transactionSnapshot(), rowsBefore);
      expect(await accountSnapshot(), accountsBefore);
      expect(await reconciliationSnapshot(), statesBefore);

      await ledger.database.customStatement('DROP TRIGGER fail_middle');
      await ledger.close();
      await openLedger();
      expect(await transactionSnapshot(), rowsBefore);
      expect(await accountSnapshot(), accountsBefore);

      // Clearing the fault lets a fresh preview commit.
      final retry = await commit(await previewOf(accountA, accountB));
      expect(retry.committed, isTrue);
      expect(await rowCount(accountA), 0);
      expect(await balanceOf(accountB), BigInt.from(100 + 200 + 300 + 400 + 500));
    });

    test('a revision failure rolls the whole migration back', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      final preview = await previewOf(accountA, accountB);
      final rowsBefore = await transactionSnapshot();
      final accountsBefore = await accountSnapshot();
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_revision BEFORE UPDATE ON accounts '
        "BEGIN SELECT RAISE(ABORT, 'simulated revision failure'); END",
      );
      await expectLater(commit(preview), throwsA(anything));
      expect(await transactionSnapshot(), rowsBefore);
      expect(await accountSnapshot(), accountsBefore);
    });

    test('a reconciliation failure rolls the whole migration back', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await confirmUpTo(accountA, '2026-06-30');
      await confirmUpTo(accountB, '2026-06-30');
      final preview = await previewOf(accountA, accountB);
      final rowsBefore = await transactionSnapshot();
      final statesBefore = await reconciliationSnapshot();
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_review BEFORE UPDATE ON account_reconciliations '
        "BEGIN SELECT RAISE(ABORT, 'simulated review failure'); END",
      );
      await expectLater(commit(preview), throwsA(anything));
      expect(await transactionSnapshot(), rowsBefore);
      expect(await reconciliationSnapshot(), statesBefore);
    });

    test('a migration larger than the read chunk commits exactly once',
        () async {
      await seedRows(accountA, 405);
      final revisionA = await accountRevision(ledger.database, accountA);
      final revisionB = await accountRevision(ledger.database, accountB);
      final preview = await previewOf(accountA, accountB);
      expect(preview.transactionIds, hasLength(405));
      final result = await commit(preview);
      expect(result.committed, isTrue);
      expect(result.migratedCount, 405);
      expect(await rowCount(accountA), 0);
      expect(await rowCount(accountB), 405);
      // One revision per account, not one per row.
      expect(await accountRevision(ledger.database, accountA), revisionA + 1);
      expect(await accountRevision(ledger.database, accountB), revisionB + 1);
    });
  });

  group('deletion after migration', () {
    test('the emptied source deletes together with its reconciliation row',
        () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await confirmUpTo(accountA, '2026-06-30');
      await commit(await previewOf(accountA, accountB));
      expect(await rowCount(accountA), 0);
      expect(await stateOf(accountA), isNotNull);

      await ledger.store.accounts.deleteAccount(accountA);
      final state = await ledger.database
          .customSelect(
            'SELECT COUNT(*) AS c FROM account_reconciliations '
            'WHERE account_id = ?',
            variables: <Variable<Object>>[Variable<int>(accountA)],
          )
          .getSingle();
      expect(state.read<int>('c'), 0);
      expect(await ledger.store.accounts.findAccount(accountA), isNull);
    });

    test('a new reference added after the migration blocks deletion', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await commit(await previewOf(accountA, accountB));
      await addTransaction(
        kind: TransactionKind.expense,
        amount: 100,
        at: wall(7, 1),
      );
      await expectLater(
        ledger.store.accounts.deleteAccount(accountA),
        throwsA(anything),
      );
      expect(await ledger.store.accounts.findAccount(accountA), isNotNull);
      expect(await rowCount(accountA), 1);
    });

    test('an account with only a review marker can be deleted', () async {
      await addTransaction(kind: TransactionKind.income, amount: 1000);
      await confirmUpTo(accountA, '2026-06-30');
      await confirmUpTo(accountB, '2026-06-30');
      await commit(await previewOf(accountA, accountB));
      final state = await stateOf(accountA);
      expect(state!.needsReview, isTrue);
      expect(await rowCount(accountA), 0);

      await ledger.store.accounts.deleteAccount(accountA);
      expect(await ledger.store.accounts.findAccount(accountA), isNull);
    });

    test('a group with one referenced child keeps every member and state',
        () async {
      await confirmUpTo(groupChildOne, '2026-06-30');
      await addTransaction(
        kind: TransactionKind.income,
        accountId: groupChildOne,
        amount: 1000,
      );
      final statesBefore = await reconciliationSnapshot();
      await expectLater(
        ledger.store.accounts.deleteGroup(groupId),
        throwsA(anything),
      );
      expect(await ledger.store.accounts.findGroup(groupId), isNotNull);
      expect(
        await ledger.store.accounts.findAccount(groupChildOne),
        isNotNull,
      );
      expect(
        await ledger.store.accounts.findAccount(groupChildTwo),
        isNotNull,
      );
      expect(await reconciliationSnapshot(), statesBefore);
    });

    test('a group delete failure rolls back every member and state', () async {
      await confirmUpTo(groupChildOne, '2026-06-30');
      final statesBefore = await reconciliationSnapshot();
      final accountsBefore = await accountSnapshot();
      await ledger.database.customStatement(
        'CREATE TRIGGER fail_group_delete BEFORE DELETE ON accounts '
        "BEGIN SELECT RAISE(ABORT, 'simulated delete failure'); END",
      );
      await expectLater(
        ledger.store.accounts.deleteGroup(groupId),
        throwsA(anything),
      );
      expect(await accountSnapshot(), accountsBefore);
      expect(await reconciliationSnapshot(), statesBefore);
      expect(await ledger.store.accounts.findGroup(groupId), isNotNull);
    });
  });
}
