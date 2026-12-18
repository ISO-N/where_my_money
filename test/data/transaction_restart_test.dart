import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/local/app_database.dart' show AppDatabase;
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';

import '../support/ledger_harness.dart';

void main() {
  test('background file reopen replays fixed command once after updates and deletion', () async {
    final directory = await Directory.systemTemp.createTemp('m2a_restart_');
    final file = File('${directory.path}/ledger.sqlite');
    late CreateTransaction command;
    late String accountId;
    try {
      for (var pass = 0; pass < 3; pass++) {
        final h = LedgerHarness(AppDatabase.file(file));
        try {
          final service = TransactionService(h.uow);
          if (pass == 0) {
            accountId = await h.createAccount(amount: 0);
            final root = await h.createCategory(
              'income',
              kind: CategoryKind.income,
            );
            final child = await h.createCategory(
              'salary',
              kind: CategoryKind.income,
              parent: root,
            );
            command = CreateTransaction(
              id: h.ids.generate().value,
              details: TransactionDetails(
                kind: TransactionKind.income,
                accountId: accountId,
                currencyCode: 'CNY',
                amountMinor: 100,
                categoryId: child,
                occurredAt: 20000,
              ),
            );
            success(await service.create(command));
            success(
              await service.update(
                command.id,
                Revision(1),
                TransactionDetails(
                  kind: TransactionKind.income,
                  accountId: accountId,
                  currencyCode: 'CNY',
                  amountMinor: 200,
                  categoryId: child,
                  occurredAt: 20000,
                ),
              ),
            );
          } else {
            final replay = success(await service.create(command));
            expect(replay.status, MutationStatus.alreadyApplied);
            expect(replay.revision, pass == 1 ? 2 : 3);
            expect(replay.isDeleted, pass == 2);
            expect(
              (await h.uow.run((tx) => tx.projection(accountId)))!.balanceMinor,
              pass == 1 ? 200 : 0,
            );
            if (pass == 1) {
              success(await service.delete(command.id, Revision(2)));
            }
          }
          expect(await h.count('transactions'), 2);
          expect(
            (await BalanceProjectionService(h.uow).auditAll()).isClean,
            isTrue,
          );
        } finally {
          await h.close();
        }
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
