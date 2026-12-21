import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/backup/backup_codec.dart';
import 'package:where_my_money/data/backup/backup_dataset_validator.dart';
import 'package:where_my_money/data/backup/backup_manifest.dart';
import 'package:where_my_money/data/backup/backup_service.dart';
import 'package:where_my_money/data/backup/backup_table_specs.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/local/dao/ledger_dao.dart';
import 'package:where_my_money/data/repositories/drift_exchange_rate_repository.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/valuation.dart';
import 'package:where_my_money/domain/services/account_hierarchy_service.dart';
import 'package:where_my_money/domain/services/balance_projection_service.dart';
import 'package:where_my_money/domain/services/valuation_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';

import '../support/backup_harness.dart';
import '../support/ledger_harness.dart';

final class _SeededCreditCardFacts {
  const _SeededCreditCardFacts({
    required this.groupId,
    required this.groupCnyChild,
    required this.groupUsdChild,
    required this.standaloneCard,
  });
  final String groupId;
  final String groupCnyChild;
  final String groupUsdChild;
  final String standaloneCard;
}

CreateAccountWithOpening _cardOpening({
  required String name,
  required String currency,
  int? statementDay,
  int? creditLimitMinor,
  int openingAmountMinor = 0,
}) => CreateAccountWithOpening(
  details: AccountDetails(
    name: name,
    currencyCode: currency,
    accountType: AccountType.creditCard,
    nature: AccountNature.liability,
    iconKey: 'credit_card',
    statementDay: statementDay,
    creditLimitMinor: creditLimitMinor,
  ),
  occurredAt: 4000,
  openingAmountMinor: openingAmountMinor,
  utcOffsetMinutes: 480,
);

Future<_SeededCreditCardFacts> _seedCreditCardFacts(BackupHarness h) async {
  final groupId = success(
    await h.ledger.accounts.createGroup(
      CreateAccountGroup(
        details: const AccountDetails(
          name: '信用卡组合',
          currencyCode: '',
          accountType: AccountType.creditCard,
          nature: AccountNature.liability,
          iconKey: 'folder',
        ),
        subAccounts: [
          _cardOpening(
            name: '组合信用卡人民币',
            currency: 'CNY',
            statementDay: 28,
            creditLimitMinor: 500000,
            openingAmountMinor: -25000,
          ),
          _cardOpening(
            name: '组合信用卡美元',
            currency: 'USD',
            statementDay: 31,
            creditLimitMinor: 200000,
            openingAmountMinor: 5000,
          ),
        ],
      ),
    ),
  );
  final hierarchy = await h.ledger.accountReads.loadHierarchy();
  final children = hierarchy.childrenOf(groupId);
  final standaloneCard = success(
    await h.ledger.accounts.create(
      _cardOpening(
        name: '主信用卡',
        currency: 'CNY',
        statementDay: 5,
        creditLimitMinor: 1000000,
        openingAmountMinor: -120000,
      ),
    ),
  );
  return _SeededCreditCardFacts(
    groupId: groupId,
    groupCnyChild: children
        .singleWhere((row) => row.details.currencyCode == 'CNY')
        .id,
    groupUsdChild: children
        .singleWhere((row) => row.details.currencyCode == 'USD')
        .id,
    standaloneCard: standaloneCard,
  );
}

Future<Map<String, List<Map<String, Object?>>>> _readTables(
  AppDatabase database,
) async {
  final tables = <String, List<Map<String, Object?>>>{};
  for (final spec in backupTableSpecs) {
    final rows = await database
        .customSelect('SELECT * FROM "${spec.name}" ORDER BY id ASC')
        .get();
    tables[spec.name] = [
      for (final row in rows)
        {for (final column in spec.columns) column.name: row.data[column.name]},
    ];
  }
  return tables;
}

Map<String, List<Map<String, Object?>>> _copyTables(
  Map<String, List<Map<String, Object?>>> tables,
) => {
  for (final entry in tables.entries)
    entry.key: [for (final row in entry.value) Map<String, Object?>.from(row)],
};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BackupHarness h;
  setUp(() async {
    h = BackupHarness();
    await h.initialize();
    addTearDown(h.dispose);
  });

  test('account service validates only credit card fields and rejects invalid configuration', () async {
    final before = await h.ledger.count('accounts');
    final nonCard = failure(
      await h.ledger.accounts.create(
        const CreateAccountWithOpening(
          details: AccountDetails(
            name: '非法现金字段',
            currencyCode: 'CNY',
            statementDay: 1,
          ),
          occurredAt: 5000,
          utcOffsetMinutes: 480,
        ),
      ),
    );
    expect(nonCard, isA<ValidationFailure>());
    final nonCardLimit = failure(
      await h.ledger.accounts.create(
        const CreateAccountWithOpening(
          details: AccountDetails(
            name: '非法现金额度',
            currencyCode: 'CNY',
            creditLimitMinor: 0,
          ),
          occurredAt: 5000,
          utcOffsetMinutes: 480,
        ),
      ),
    );
    expect(nonCardLimit, isA<ValidationFailure>());
    for (final day in [0, 32]) {
      expect(
        failure(
          await h.ledger.accounts.create(
            _cardOpening(name: '非法账单日$day', currency: 'CNY', statementDay: day),
          ),
        ),
        isA<ValidationFailure>(),
      );
    }
    for (final limit in [-1, 1000000000000000]) {
      expect(
        failure(
          await h.ledger.accounts.create(
            _cardOpening(
              name: '非法额度$limit',
              currency: 'CNY',
              creditLimitMinor: limit,
            ),
          ),
        ),
        isA<ValidationFailure>(),
      );
    }
    final invalidGroup = failure(
      await h.ledger.accounts.createGroup(
        CreateAccountGroup(
          details: const AccountDetails(
            name: '非法信用卡组',
            currencyCode: '',
            accountType: AccountType.creditCard,
            statementDay: 10,
          ),
          subAccounts: [_cardOpening(name: '组子卡', currency: 'CNY')],
        ),
      ),
    );
    expect(invalidGroup, isA<ValidationFailure>());
    expect(await h.ledger.count('accounts'), before);
  });

  test('wmmbackup v2 round-trips groups and credit card fields row-for-row with a clean audit', () async {
    final facts = await _seedCreditCardFacts(h);
    final beforeAudit = await auditLedger(LedgerDao(h.ledger.db), pageSize: 1);
    expect(beforeAudit.isClean, isTrue);
    final package = File('${h.workspace.path}/p1_7_roundtrip.wmmbackup');
    final exported = await h.backup.createFullBackup(target: package);
    expect(exported.backupFormatVersion, backupFormatVersion);
    expect(exported.databaseSchemaVersion, databaseSchemaVersion);

    final target = LedgerHarness();
    addTearDown(target.close);
    final restore = BackupService(
      target.uow,
      blobStore: h.blobStore,
      createTempDirectory: () => h.workspace.createTemp('p17-restore-'),
    );
    final preview = await restore.restoreIntoEmpty(package);
    expect(preview.backupFormatVersion, backupFormatVersion);
    expect(preview.databaseSchemaVersion, databaseSchemaVersion);
    expect(preview.balancesVerified, isTrue);
    expect(preview.reportsVerified, isTrue);
    for (final spec in backupTableSpecs) {
      final sourceRows = await h.ledger.db
          .customSelect('SELECT * FROM "${spec.name}" ORDER BY id')
          .get();
      final restoredRows = await target.db
          .customSelect('SELECT * FROM "${spec.name}" ORDER BY id')
          .get();
      expect(
        restoredRows.map((row) => row.data).toList(),
        sourceRows.map((row) => row.data).toList(),
        reason: spec.name,
      );
    }

    final group = await target.uow.run((tx) => tx.account(facts.groupId));
    expect(group!.kind, 'group');
    expect(group.parentId, isNull);
    expect(group.details.currencyCode, isEmpty);
    expect(group.details.accountType, AccountType.creditCard);
    expect(group.details.nature, AccountNature.liability);
    expect(group.details.statementDay, isNull);
    expect(group.details.creditLimitMinor, isNull);
    expect(await target.uow.run((tx) => tx.opening(facts.groupId)), isNull);
    expect(await target.uow.run((tx) => tx.projection(facts.groupId)), isNull);

    final cnyChild = await target.uow.run(
      (tx) => tx.account(facts.groupCnyChild),
    );
    final usdChild = await target.uow.run(
      (tx) => tx.account(facts.groupUsdChild),
    );
    expect(cnyChild!.parentId, facts.groupId);
    expect(cnyChild.details.currencyCode, 'CNY');
    expect(cnyChild.details.statementDay, 28);
    expect(cnyChild.details.creditLimitMinor, 500000);
    expect(usdChild!.parentId, facts.groupId);
    expect(usdChild.details.currencyCode, 'USD');
    expect(usdChild.details.statementDay, 31);
    expect(usdChild.details.creditLimitMinor, 200000);
    final standalone = await target.uow.run(
      (tx) => tx.account(facts.standaloneCard),
    );
    expect(standalone!.isLeaf, isTrue);
    expect(standalone.details.statementDay, 5);
    expect(standalone.details.creditLimitMinor, 1000000);

    final hierarchy = await target.accountReads.loadHierarchy();
    final groupAccount = hierarchy.byId(facts.groupId)!;
    final valuation = await _valuation(h);
    final summary = summarizeAccountGroupBalance(
      hierarchy: hierarchy,
      group: groupAccount,
      valuation: valuation.service,
      quotes: valuation.quotes,
    );
    expect(summary.liveChildCount, 2);
    expect(summary.byOriginalCurrency['CNY'], BigInt.from(-25000));
    expect(summary.byOriginalCurrency['USD'], BigInt.from(5000));
    expect(
      (await auditLedger(LedgerDao(target.db), pageSize: 1)).isClean,
      isTrue,
    );
    expect(
      (await BalanceProjectionService(target.uow).auditAll()).isClean,
      isTrue,
    );
  });

  test(
    'backup dataset validation enforces group hierarchy and credit card fields',
    () async {
      final facts = await _seedCreditCardFacts(h);
      final base = await _readTables(h.ledger.db);
      final valid = validateBackupDataset(BackupDataset(base));
      expect(valid.ledgerId, h.ledgerId);
      expect(valid.ledgerTimezone, 'Asia/Shanghai');

      void expectInvalid(
        String label,
        void Function(List<Map<String, Object?>> accounts) mutate,
      ) {
        final tables = _copyTables(base);
        mutate(tables['accounts']!);
        expect(
          () => validateBackupDataset(BackupDataset(tables)),
          throwsA(isA<BackupIncompatible>()),
          reason: label,
        );
      }

      Map<String, Object?> row(
        List<Map<String, Object?>> accounts,
        String id,
      ) => accounts.singleWhere((item) => item['id'] == id);

      expectInvalid('non-card statement day', (accounts) {
        row(accounts, h.cnyAccount)['statement_day'] = 5;
      });
      expectInvalid('non-card credit limit', (accounts) {
        row(accounts, h.cnyAccount)['credit_limit_minor'] = 0;
      });
      for (final day in [0, 32]) {
        expectInvalid('card statement day $day', (accounts) {
          row(accounts, facts.standaloneCard)['statement_day'] = day;
        });
      }
      expectInvalid('negative credit limit', (accounts) {
        row(accounts, facts.standaloneCard)['credit_limit_minor'] = -1;
      });
      expectInvalid('oversized credit limit', (accounts) {
        row(accounts, facts.standaloneCard)['credit_limit_minor'] =
            1000000000000000;
      });
      expectInvalid('group statement day', (accounts) {
        row(accounts, facts.groupId)['statement_day'] = 1;
      });
      expectInvalid('group credit limit', (accounts) {
        row(accounts, facts.groupId)['credit_limit_minor'] = 100;
      });
      expectInvalid('group currency', (accounts) {
        row(accounts, facts.groupId)['currency_code'] = 'CNY';
      });
      expectInvalid('group reconciliation watermark', (accounts) {
        row(accounts, facts.groupId)['reconciled_until_at'] = 1;
      });
      expectInvalid('orphan group parent', (accounts) {
        row(accounts, facts.groupCnyChild)['parent_id'] = h.ledger.ids
            .generate()
            .value;
      });
      expectInvalid('child parent is not a group', (accounts) {
        row(accounts, facts.groupCnyChild)['parent_id'] = facts.standaloneCard;
      });
      expectInvalid('three-level group child', (accounts) {
        row(accounts, facts.groupUsdChild)['parent_id'] = facts.groupCnyChild;
      });
      expectInvalid('child type differs from parent', (accounts) {
        row(accounts, facts.groupCnyChild)['account_type'] = 'cash';
      });
      expectInvalid('child nature differs from parent', (accounts) {
        row(accounts, facts.groupCnyChild)['nature'] = 'asset';
      });
    },
  );

  test('streaming audit detects invalid card fields, group reconciliation and child mismatches', () async {
    final facts = await _seedCreditCardFacts(h);
    Future<bool> cleanAudit() async =>
        (await auditLedger(LedgerDao(h.ledger.db), pageSize: 1)).isClean;
    expect(await cleanAudit(), isTrue);

    await h.ledger.db.customStatement(
      'UPDATE accounts SET statement_day = 5 WHERE id = ?',
      [h.cnyAccount],
    );
    expect(await cleanAudit(), isFalse);
    await h.ledger.db.customStatement(
      'UPDATE accounts SET statement_day = NULL WHERE id = ?',
      [h.cnyAccount],
    );
    expect(await cleanAudit(), isTrue);

    await h.ledger.db.customStatement(
      'UPDATE accounts SET credit_limit_minor = 100 WHERE id = ?',
      [h.cnyAccount],
    );
    expect(await cleanAudit(), isFalse);
    await h.ledger.db.customStatement(
      'UPDATE accounts SET credit_limit_minor = NULL WHERE id = ?',
      [h.cnyAccount],
    );
    expect(await cleanAudit(), isTrue);

    await h.ledger.db.customStatement(
      'UPDATE accounts SET statement_day = 5 WHERE id = ?',
      [facts.groupId],
    );
    expect(await cleanAudit(), isFalse);
    await h.ledger.db.customStatement(
      'UPDATE accounts SET statement_day = NULL WHERE id = ?',
      [facts.groupId],
    );
    expect(await cleanAudit(), isTrue);

    await h.ledger.db.customStatement(
      'UPDATE accounts SET reconciled_until_at = 500 WHERE id = ?',
      [facts.groupId],
    );
    expect(await cleanAudit(), isFalse);
    await h.ledger.db.customStatement(
      'UPDATE accounts SET reconciled_until_at = NULL WHERE id = ?',
      [facts.groupId],
    );
    expect(await cleanAudit(), isTrue);

    await h.ledger.db.customStatement(
      "UPDATE accounts SET nature = 'asset' WHERE id = ?",
      [facts.groupCnyChild],
    );
    expect(await cleanAudit(), isFalse);
    await h.ledger.db.customStatement(
      "UPDATE accounts SET nature = 'liability' WHERE id = ?",
      [facts.groupCnyChild],
    );
    expect(await cleanAudit(), isTrue);
    expect(
      (await h.ledger.uow.run((tx) => tx.account(facts.groupId)))!
          .metadata
          .revision,
      greaterThan(0),
    );
  });
}

Future<({ValuationService service, ValuationSnapshot quotes})> _valuation(
  BackupHarness h,
) async {
  final repository = DriftExchangeRateRepository(h.ledger.db);
  final service = ValuationService(repository);
  final snapshot = await service.loadSnapshot('CNY', h.ledger.clock.nowMs);
  return (service: service, quotes: snapshot);
}
