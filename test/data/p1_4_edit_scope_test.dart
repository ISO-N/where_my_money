import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/time/ledger_calendar.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/account_operation_commands.dart';
import 'package:where_my_money/domain/value_objects/reconciliation_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_batch_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_edit_scope.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

typedef _Times = ({
  bool restricted,
  int cutoff,
  int lockedOpening,
  int lockedTime,
  int allowedOpening,
  int allowedTime,
});

_Times _times(TransactionEditScope scope) {
  final now = DateTime.utc(2026, 12, 18, 4).millisecondsSinceEpoch;
  final calendar = LedgerCalendar('Asia/Shanghai');
  final todayStart = calendar.startOfDate(LocalDate(2026, 12, 18));
  final monthStart = calendar.startOfDate(LocalDate(2026, 12, 1));
  final cutoff = switch (scope) {
    TransactionEditScope.all => 0,
    TransactionEditScope.todayOrLater => todayStart,
    TransactionEditScope.last7DaysOrLater => now - 7 * 24 * 60 * 60 * 1000,
    TransactionEditScope.thisMonthOrLater => monthStart,
    TransactionEditScope.lastReconciledOrLater => now - 1000000,
  };
  if (scope == TransactionEditScope.all) {
    return (
      restricted: false,
      cutoff: cutoff,
      lockedOpening: 1000,
      lockedTime: 2000,
      allowedOpening: 1000,
      allowedTime: 2000,
    );
  }
  return (
    restricted: true,
    cutoff: cutoff,
    lockedOpening: cutoff - 1000,
    lockedTime: cutoff,
    allowedOpening: cutoff + 1,
    allowedTime: cutoff + 2,
  );
}

Future<void> _setScope(AccountingHarness h, TransactionEditScope scope) async {
  success(await h.ledger.settings.set('edit_scope', scope.wireName));
}

Future<void> _setWatermark(
  AccountingHarness h,
  String accountId,
  int watermark,
) async {
  success(
    await h.ledger.reconciliation.advance(
      AdvanceAccountReconciliation(
        accountId: accountId,
        expectedRevision: Revision(1),
        reconciledUntilAt: watermark,
      ),
    ),
  );
}

Map<String, Revision> _revisions(Iterable<LogicalTransaction> rows) => {
  for (final row in rows) row.id: Revision(row.metadata.revision),
};

TransactionDetails _income(
  AccountingHarness h,
  String accountId,
  int time,
  String categoryId,
) => TransactionDetails(
  kind: TransactionKind.income,
  accountId: accountId,
  currencyCode: 'CNY',
  amountMinor: 50,
  categoryId: categoryId,
  occurredAt: time,
  utcOffsetMinutes: 480,
);

void main() {
  for (final scope in TransactionEditScope.values) {
    test(
      '${scope.wireName} scope guards single create update and delete',
      () async {
        final h = AccountingHarness();
        h.ledger.clock.nowMs = DateTime.utc(
          2026,
          12,
          18,
          4,
        ).millisecondsSinceEpoch;
        await h.initialize();
        success(
          await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'),
        );
        addTearDown(h.ledger.close);
        final times = _times(scope);
        final category = h.categories[TransactionKind.income]!;
        final lockedAccount = await h.ledger.createAccount(
          name: '锁定账户',
          openingTime: times.lockedOpening,
        );
        final allowedAccount = await h.ledger.createAccount(
          name: '放开账户',
          openingTime: times.allowedOpening,
        );
        if (scope == TransactionEditScope.lastReconciledOrLater) {
          await _setWatermark(h, lockedAccount, times.cutoff);
          await _setWatermark(h, allowedAccount, times.cutoff);
        }
        String? lockedId;
        if (times.restricted) {
          lockedId = h
              .command(_income(h, lockedAccount, times.lockedTime, category))
              .id;
          success(
            await h.service.create(
              CreateTransaction(
                id: lockedId,
                details: _income(h, lockedAccount, times.lockedTime, category),
              ),
            ),
          );
        }
        await _setScope(h, scope);

        if (times.restricted) {
          final blockedCreate = failure(
            await h.service.create(
              h.command(_income(h, lockedAccount, times.lockedTime, category)),
            ),
          );
          expect(blockedCreate, isA<TransactionEditScopeRestricted>());
          expect(blockedCreate.code, 'transaction_edit_scope_restricted');
          expect(blockedCreate.message, contains('可编辑范围'));

          final blockedUpdate = failure(
            await h.service.update(
              lockedId!,
              Revision(1),
              _income(
                h,
                lockedAccount,
                times.lockedTime,
                category,
              ).copyWith(note: 'blocked'),
            ),
          );
          expect(blockedUpdate, isA<TransactionEditScopeRestricted>());
          expect((await h.read(lockedId)).metadata.revision, 1);

          final blockedDelete = failure(
            await h.service.delete(lockedId, Revision(1)),
          );
          expect(blockedDelete, isA<TransactionEditScopeRestricted>());
          expect((await h.read(lockedId)).metadata.isDeleted, isFalse);
        }

        final allowed = h.command(
          _income(h, allowedAccount, times.allowedTime, category),
        );
        success(await h.service.create(allowed));
        success(
          await h.service.update(
            allowed.id,
            Revision(1),
            allowed.details.copyWith(note: 'allowed'),
          ),
        );
        success(await h.service.delete(allowed.id, Revision(2)));
        expect((await h.read(allowed.id)).metadata.isDeleted, isTrue);
        await h.expectReferenceBalances();
      },
    );

    test(
      '${scope.wireName} scope guards batch category tags and delete atomically',
      () async {
        final h = AccountingHarness();
        h.ledger.clock.nowMs = DateTime.utc(
          2026,
          12,
          18,
          4,
        ).millisecondsSinceEpoch;
        await h.initialize();
        success(
          await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'),
        );
        addTearDown(h.ledger.close);
        final times = _times(scope);
        final category = h.categories[TransactionKind.income]!;
        final newRoot = await h.ledger.createCategory(
          '批量范围根',
          kind: CategoryKind.income,
        );
        final newCategory = await h.ledger.createCategory(
          '批量范围子',
          kind: CategoryKind.income,
          parent: newRoot,
        );
        final tagId = await h.ledger.createTag('范围标签');
        final lockedAccount = await h.ledger.createAccount(
          name: '批量锁定',
          openingTime: times.lockedOpening,
        );
        if (scope == TransactionEditScope.lastReconciledOrLater) {
          await _setWatermark(h, lockedAccount, times.cutoff);
        }
        final locked = <LogicalTransaction>[];
        if (times.restricted) {
          for (var i = 0; i < 2; i++) {
            final id = h.ledger.ids.generate().value;
            success(
              await h.service.create(
                CreateTransaction(
                  id: id,
                  details: _income(
                    h,
                    lockedAccount,
                    times.lockedTime,
                    category,
                  ),
                ),
              ),
            );
            locked.add(await h.read(id));
          }
        }
        await _setScope(h, scope);

        if (times.restricted) {
          final revisions = _revisions(locked);
          final blockedCategory = failure(
            await h.service.batchUpdateCategory(
              BatchUpdateTransactionsCategory(
                expectedRevisions: revisions,
                categoryId: newCategory,
              ),
            ),
          );
          expect(blockedCategory, isA<TransactionEditScopeRestricted>());
          final blockedAdd = failure(
            await h.service.batchAddTags(
              BatchAddTransactionsTags(
                expectedRevisions: revisions,
                tagIds: {tagId},
              ),
            ),
          );
          expect(blockedAdd, isA<TransactionEditScopeRestricted>());
          final blockedDelete = failure(
            await h.service.batchDelete(
              BatchDeleteTransactions(expectedRevisions: revisions),
            ),
          );
          expect(blockedDelete, isA<TransactionEditScopeRestricted>());
          for (final row in locked) {
            final current = await h.read(row.id);
            expect(current.metadata.revision, 1);
            expect(current.details.categoryId, category);
            expect(current.metadata.isDeleted, isFalse);
          }
        }

        final allowedAccount = await h.ledger.createAccount(
          name: '批量放开',
          openingTime: times.allowedOpening,
        );
        if (scope == TransactionEditScope.lastReconciledOrLater) {
          await _setWatermark(h, allowedAccount, times.cutoff);
        }
        final allowed = <LogicalTransaction>[];
        for (var i = 0; i < 2; i++) {
          final id = h.ledger.ids.generate().value;
          success(
            await h.service.create(
              CreateTransaction(
                id: id,
                details: _income(
                  h,
                  allowedAccount,
                  times.allowedTime,
                  category,
                ),
              ),
            ),
          );
          allowed.add(await h.read(id));
        }
        success(
          await h.service.batchUpdateCategory(
            BatchUpdateTransactionsCategory(
              expectedRevisions: _revisions(allowed),
              categoryId: newCategory,
            ),
          ),
        );
        final afterCategory = [
          await h.read(allowed[0].id),
          await h.read(allowed[1].id),
        ];
        success(
          await h.service.batchAddTags(
            BatchAddTransactionsTags(
              expectedRevisions: _revisions(afterCategory),
              tagIds: {tagId},
            ),
          ),
        );
        final afterAdd = [
          await h.read(allowed[0].id),
          await h.read(allowed[1].id),
        ];
        success(
          await h.service.batchRemoveTags(
            BatchRemoveTransactionsTags(
              expectedRevisions: _revisions(afterAdd),
              tagIds: {tagId},
            ),
          ),
        );
        final afterRemove = [
          await h.read(allowed[0].id),
          await h.read(allowed[1].id),
        ];
        success(
          await h.service.batchDelete(
            BatchDeleteTransactions(expectedRevisions: _revisions(afterRemove)),
          ),
        );
        await h.expectReferenceBalances();
      },
    );

    test(
      '${scope.wireName} scope guards migration and cleanup previews and execution',
      () async {
        final h = AccountingHarness();
        h.ledger.clock.nowMs = DateTime.utc(
          2026,
          12,
          18,
          4,
        ).millisecondsSinceEpoch;
        await h.initialize();
        success(
          await h.ledger.settings.set('ledger.timezone', 'Asia/Shanghai'),
        );
        addTearDown(h.ledger.close);
        final times = _times(scope);
        final category = h.categories[TransactionKind.income]!;

        if (times.restricted) {
          final source = await h.ledger.createAccount(
            name: '迁移锁定源',
            openingTime: times.lockedOpening,
          );
          final target = await h.ledger.createAccount(
            name: '迁移锁定目标',
            openingTime: times.lockedOpening,
          );
          final clearAccount = await h.ledger.createAccount(
            name: '清理锁定',
            openingTime: times.lockedOpening,
          );
          if (scope == TransactionEditScope.lastReconciledOrLater) {
            await _setWatermark(h, source, times.cutoff);
            await _setWatermark(h, clearAccount, times.cutoff);
          }
          final migrationTx = h.command(
            _income(h, source, times.lockedTime, category),
          );
          final clearTx = h.command(
            _income(h, clearAccount, times.lockedTime, category),
          );
          success(await h.service.create(migrationTx));
          success(await h.service.create(clearTx));
          await _setScope(h, scope);
          final preview = await h.ledger.accounts.inspectMigration(
            source,
            target,
          );
          final migrationFailure = failure(
            await h.ledger.accounts.migrateTransactions(
              MigrateAccountTransactions(
                sourceAccountId: source,
                targetAccountId: target,
                expectedSourceRevision: Revision(
                  preview.source.metadata.revision,
                ),
                expectedTargetRevision: Revision(
                  preview.target.metadata.revision,
                ),
                expectedTransactionRevisions:
                    preview.expectedTransactionRevisions,
              ),
            ),
          );
          expect(migrationFailure, isA<TransactionEditScopeRestricted>());
          expect((await h.read(migrationTx.id)).details.accountId, source);

          final clearPreview = await h.ledger.accounts.inspectClear(
            clearAccount,
          );
          final clearFailure = failure(
            await h.ledger.accounts.clearTransactions(
              ClearAccountTransactions(
                accountId: clearAccount,
                expectedAccountRevision: Revision(
                  clearPreview.account.metadata.revision,
                ),
                expectedTransactionRevisions:
                    clearPreview.expectedTransactionRevisions,
              ),
            ),
          );
          expect(clearFailure, isA<TransactionEditScopeRestricted>());
          expect((await h.read(clearTx.id)).metadata.isDeleted, isFalse);
        }

        final source = await h.ledger.createAccount(
          name: '迁移放开源',
          openingTime: times.allowedOpening,
        );
        final target = await h.ledger.createAccount(
          name: '迁移放开目标',
          openingTime: times.allowedOpening + 1,
        );
        final clearAccount = await h.ledger.createAccount(
          name: '清理放开',
          amount: 100,
          openingTime: times.allowedOpening,
        );
        if (scope == TransactionEditScope.lastReconciledOrLater) {
          await _setWatermark(h, source, times.cutoff);
          await _setWatermark(h, target, times.cutoff);
          await _setWatermark(h, clearAccount, times.cutoff);
        }
        final migrationTx = h.command(
          _income(h, source, times.allowedOpening + 2, category),
        );
        final clearTx = h.command(
          _income(h, clearAccount, times.allowedOpening + 1, category),
        );
        success(await h.service.create(migrationTx));
        success(await h.service.create(clearTx));

        final preview = await h.ledger.accounts.inspectMigration(
          source,
          target,
        );
        success(
          await h.ledger.accounts.migrateTransactions(
            MigrateAccountTransactions(
              sourceAccountId: source,
              targetAccountId: target,
              expectedSourceRevision: Revision(
                preview.source.metadata.revision,
              ),
              expectedTargetRevision: Revision(
                preview.target.metadata.revision,
              ),
              expectedTransactionRevisions:
                  preview.expectedTransactionRevisions,
            ),
          ),
        );
        expect((await h.read(migrationTx.id)).details.accountId, target);

        final clearPreview = await h.ledger.accounts.inspectClear(clearAccount);
        success(
          await h.ledger.accounts.clearTransactions(
            ClearAccountTransactions(
              accountId: clearAccount,
              expectedAccountRevision: Revision(
                clearPreview.account.metadata.revision,
              ),
              expectedTransactionRevisions:
                  clearPreview.expectedTransactionRevisions,
            ),
          ),
        );
        expect((await h.read(clearTx.id)).metadata.isDeleted, isTrue);
        expect(
          (await h.ledger.uow.run((tx) => tx.projection(clearAccount)))!
              .balanceMinor,
          100,
        );
        await h.expectReferenceBalances();
      },
    );
  }
}
