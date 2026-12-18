import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/data/local/app_database.dart' show AppDatabase;
import 'package:where_my_money/data/repositories/drift_exchange_rate_repository.dart';
import 'package:where_my_money/data/repositories/drift_report_repository.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/services/statistics_service.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/services/valuation_service.dart';
import 'package:where_my_money/domain/value_objects/manual_rate.dart';
import 'package:where_my_money/domain/value_objects/report_request.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';

import '../support/ledger_harness.dart';

/// Pauses after the first real SELECT has established the WAL read snapshot.
final class SnapshotGate extends QueryInterceptor {
  bool enabled = false;
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    if (enabled && statement == 'SELECT * FROM accounts') {
      enabled = false;
      entered.complete();
      await release.future;
    }
    return rows;
  }
}

void main() {
  test('report snapshot excludes an overlapping writer and cannot mix metadata settings facts projections and quotes', () async {
    final dir = await Directory.systemTemp.createTemp('m3a_snapshot_');
    final file = File('${dir.path}/ledger.sqlite');
    final writer = LedgerHarness(AppDatabase.file(file));
    final gate = SnapshotGate();
    final previousWarning = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    AppDatabase? reader;
    try {
      final local = await writer.createAccount(name: 'CNY', amount: 100000);
      final foreign = await writer.createAccount(
        name: 'USD',
        currency: 'USD',
        amount: 20000,
      );
      final root = await writer.createCategory('收入', kind: CategoryKind.income);
      final category = await writer.createCategory(
        '工资',
        kind: CategoryKind.income,
        parent: root,
      );
      success(await writer.settings.set('ledger.timezone', 'Etc/UTC'));
      success(await writer.settings.set('display.currency', 'CNY'));
      final rateService = ExchangeRateService(
        writer.uow,
        ids: writer.ids,
        reads: DriftExchangeRateRepository(writer.db),
      );
      final rate = success(
        await rateService.saveManual(
          const ManualRate(
            baseCurrency: 'USD',
            quoteCurrency: 'CNY',
            decimalRate: '7',
            quotedAt: 1000,
          ),
        ),
      );
      final command = CreateTransaction(
        id: writer.ids.generate().value,
        details: TransactionDetails(
          kind: TransactionKind.income,
          accountId: foreign,
          currencyCode: 'USD',
          amountMinor: 100,
          categoryId: category,
          occurredAt: writer.clock.nowMs,
        ),
      );
      success(await TransactionService(writer.uow).create(command));
      reader = AppDatabase(NativeDatabase(file).interceptWith(gate));
      await reader.customSelect('SELECT 1').get();
      final stats = StatisticsService(
        DriftReportRepository(reader),
        ValuationService(DriftExchangeRateRepository(reader)),
        clock: writer.clock,
      );
      gate.enabled = true;
      final pending = stats.watchOverview(ReportRequest()).first;
      await gate.entered.future.timeout(const Duration(seconds: 2));
      var committed = false;
      final writing = writer.db
          .transaction(() async {
            await writer.db.customStatement(
              "UPDATE accounts SET nature='liability', name='changed', revision=revision+1,updated_at=updated_at+1 WHERE id=?",
              [local],
            );
            await writer.db.customStatement(
              "UPDATE transaction_categories SET name='changed',revision=revision+1,updated_at=updated_at+1 WHERE id=?",
              [category],
            );
            await writer.db.customStatement(
              "UPDATE app_settings SET value_json='\"USD\"',revision=revision+1,updated_at=updated_at+1 WHERE setting_key='display.currency'",
            );
            await writer.db.customStatement(
              'UPDATE exchange_rates SET numerator=8,revision=revision+1,updated_at=updated_at+1 WHERE id=?',
              [rate],
            );
            await writer.db.customStatement(
              'UPDATE transactions SET amount_minor=200,revision=revision+1,updated_at=updated_at+1 WHERE id=?',
              [command.id],
            );
            await writer.db.customStatement(
              'UPDATE account_balance_projections SET balance_minor=20200 WHERE account_id=?',
              [foreign],
            );
          })
          .then((_) => committed = true);
      // Drift NativeDatabase uses BEGIN IMMEDIATE. Its report transaction
      // deliberately keeps an independent writer out until this snapshot ends.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(committed, isFalse);
      gate.release.complete();
      final old = await pending.timeout(const Duration(seconds: 2));
      expect(old.scope.targetCurrency, 'CNY');
      expect(old.month.income.knownSubtotalMinor, BigInt.from(700));
      expect(old.assets.assets.knownSubtotalMinor, BigInt.from(240700));
      expect(old.assets.liabilities.knownSubtotalMinor, BigInt.zero);
      expect(old.quotesUsed.single.revision, 1);
      expect(old.assets.accounts.first.account.details.name, 'CNY');
      await writing.timeout(const Duration(seconds: 2));
      final next = await stats.watchOverview(ReportRequest()).first;
      expect(next.scope.targetCurrency, 'USD');
      expect(next.month.income.knownSubtotalMinor, BigInt.from(200));
      expect(next.assets.netAssets.knownSubtotalMinor, BigInt.from(32700));
      expect(next.quotesUsed.single.revision, 2);
      expect(next.assets.accounts.first.account.details.name, 'changed');
    } finally {
      if (!gate.release.isCompleted) gate.release.complete();
      await reader?.close();
      await writer.close();
      await dir.delete(recursive: true);
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousWarning;
    }
  });
}
