import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/icon_keys.dart';
import '../../domain/models/account_type.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/template_dependency.dart';
import '../../domain/models/transaction_change.dart';
import '../../domain/models/transaction_kind.dart';
import '../../domain/money/money.dart';
import '../../domain/repositories/account_repository.dart';
import '../../domain/services/account_rules.dart';
import '../../domain/services/icon_selection.dart';
import '../../domain/services/balance_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';
import 'row_mappers.dart';
import 'template_reference_store.dart';
import 'transaction_write_store.dart';

/// SQLite backed account repository.
class DriftAccountRepository implements AccountRepository {
  DriftAccountRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
    required this.currencies,
  }) : _writeStore = TransactionWriteStore(
         database: database,
         currencies: currencies,
       ),
       _templateReferences = TemplateReferenceStore(database);

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;
  final CurrencyLookup currencies;
  final TransactionWriteStore _writeStore;
  final TemplateReferenceStore _templateReferences;

  @override
  Future<List<AccountType>> loadTypeOrder() async {
    final rows =
        await (database.select(database.accountTypes)..orderBy([
              (table) => OrderingTerm(expression: table.sortOrder),
              (table) => OrderingTerm(expression: table.code),
            ]))
            .get();
    final result = <AccountType>[];
    for (final row in rows) {
      final type = AccountType.fromCode(row.code);
      if (type != null) {
        result.add(type);
      }
    }
    return result;
  }

  @override
  Future<List<AccountGroup>> loadGroups() async {
    final rows =
        await (database.select(database.accountGroups)..orderBy([
              (table) => OrderingTerm(expression: table.sortOrder),
              (table) => OrderingTerm(expression: table.id),
            ]))
            .get();
    return rows.map(accountGroupFromRow).toList();
  }

  @override
  Future<List<Account>> loadAccounts() async {
    final balances = await _balancesByAccount();
    final query = database.select(database.accounts).join([
      leftOuterJoin(
        database.accountGroups,
        database.accountGroups.id.equalsExp(database.accounts.groupId),
      ),
      innerJoin(
        database.currencies,
        database.currencies.code.equalsExp(database.accounts.currencyCode),
      ),
    ]);
    query.orderBy([
      OrderingTerm(expression: database.accounts.sortOrder),
      OrderingTerm(expression: database.accounts.id),
    ]);
    final rows = await query.get();
    return rows.map((row) {
      final account = row.readTable(database.accounts);
      final group = row.readTableOrNull(database.accountGroups);
      final currencyRow = row.readTable(database.currencies);
      return accountFromRow(
        row: account,
        group: group,
        currency: _currencyFor(account.currencyCode, currencyRow.minorDigits),
        balance: balances[account.id] ?? BigInt.zero,
      );
    }).toList();
  }

  @override
  Future<AccountsOverview> loadOverview() async {
    final groups = await loadGroups();
    final accounts = await loadAccounts();
    final byGroup = <int, List<Account>>{};
    final standalone = <Account>[];
    for (final account in accounts) {
      final groupId = account.groupId;
      if (groupId == null) {
        standalone.add(account);
      } else {
        byGroup.putIfAbsent(groupId, () => <Account>[]).add(account);
      }
    }
    final sections = <AccountGroupSummary>[];
    for (final group in groups) {
      final children = byGroup[group.id] ?? <Account>[];
      final totals = <String, BigInt>{};
      for (final account in children) {
        totals.update(
          account.currency.code,
          (value) => value + account.balanceMinor,
          ifAbsent: () => account.balanceMinor,
        );
      }
      sections.add(
        AccountGroupSummary(
          group: group,
          accounts: children,
          balancesByCurrency: totals,
        ),
      );
    }
    return AccountsOverview(sections: sections, standaloneAccounts: standalone);
  }

  @override
  Future<Account?> findAccount(int id) async {
    final row = await _accountRow(id);
    if (row == null) {
      return null;
    }
    final group = row.groupId == null ? null : await _groupRow(row.groupId!);
    final balance = await accountBalance(id);
    return accountFromRow(
      row: row,
      group: group,
      currency: currencies.require(row.currencyCode),
      balance: balance,
    );
  }

  @override
  Future<AccountGroup?> findGroup(int id) async {
    final row = await _groupRow(id);
    return row == null ? null : accountGroupFromRow(row);
  }

  @override
  Future<List<Account>> selectableAccounts() async {
    final accounts = await loadAccounts();
    return accounts.where((account) => !account.effectivelyHidden).toList();
  }

  @override
  Future<int> createGroup(AccountGroupDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final name = draft.name.trim();
        if (name.isEmpty) {
          throw LedgerFailure.validation(
            '请填写账户组名称',
            fieldErrors: <String, String>{'name': '名称不能为空'},
          );
        }
        final icon = await _resolveIcon(
          builtinIconKey: draft.builtinIconKey,
          customIconId: draft.customIconId,
          fallbackBuiltinIconKey: kFallbackAccountGroupIconKey,
        );
        final sortOrder = await _nextGroupSortOrder();
        return database
            .into(database.accountGroups)
            .insert(
              AccountGroupsCompanion.insert(
                name: name,
                sortOrder: sortOrder,
                builtinIconKey: Value<String?>(icon.builtinIconKey),
                customIconId: Value<int?>(icon.customIconId),
              ),
            );
      });
    });
  }

  @override
  Future<int> createAccount(AccountDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final name = draft.name.trim();
        if (name.isEmpty) {
          throw LedgerFailure.validation(
            '请填写账户名称',
            fieldErrors: <String, String>{'name': '名称不能为空'},
          );
        }
        final creditErrors = AccountRules.validateCreditCard(
          type: draft.type,
          creditLimitMinor: draft.creditLimitMinor,
          statementDay: draft.statementDay,
        );
        if (creditErrors.isNotEmpty) {
          throw LedgerFailure.validation('请检查账户资料', fieldErrors: creditErrors);
        }
        if (draft.initialBalanceMinor != 0 &&
            draft.initialBalanceMinor.abs() > kMaxMinorAmount) {
          throw LedgerFailure.validation(
            '初始余额超出可保存范围',
            fieldErrors: <String, String>{'initialBalance': '金额超出可保存范围'},
          );
        }
        if (draft.initialBalanceMinor != 0 &&
            draft.openingBalanceTime == null) {
          throw LedgerFailure.validation(
            '请选择起始日期',
            fieldErrors: <String, String>{'openingDate': '请选择起始日期'},
          );
        }
        await _requireCurrency(draft.currencyCode);
        if (draft.groupId != null && await _groupRow(draft.groupId!) == null) {
          throw LedgerFailure.notFound('账户组不存在');
        }

        final icon = await _resolveIcon(
          builtinIconKey: draft.builtinIconKey,
          customIconId: draft.customIconId,
          fallbackBuiltinIconKey: draft.type.iconKey,
        );
        final sortOrder = await _nextAccountSortOrder(draft.groupId);
        final id = await database
            .into(database.accounts)
            .insert(
              AccountsCompanion.insert(
                groupId: Value<int?>(draft.groupId),
                typeCode: draft.type.code,
                currencyCode: draft.currencyCode,
                name: name,
                sortOrder: sortOrder,
                builtinIconKey: Value<String?>(icon.builtinIconKey),
                customIconId: Value<int?>(icon.customIconId),
                creditLimitMinor: Value<int?>(draft.creditLimitMinor),
                statementDay: Value<int?>(draft.statementDay),
              ),
            );

        if (draft.initialBalanceMinor != 0) {
          final opening = draft.openingBalanceTime!;
          final now = timeSource.nowUtc().millisecondsSinceEpoch;
          final openingId = await database
              .into(database.transactions)
              .insert(
                TransactionsCompanion.insert(
                  kind: TransactionKind.adjustment.code,
                  sourceAccountId: id,
                  currencyCode: draft.currencyCode,
                  amountMinor: draft.initialBalanceMinor,
                  occurredAtMs: opening.occurredAtMs,
                  localDate: opening.localDate,
                  timezoneId: opening.timezoneId,
                  utcOffsetMinutes: opening.utcOffsetMinutes,
                  isOpeningBalance: const Value<bool>(true),
                  createdAtMs: now,
                  updatedAtMs: now,
                ),
              );
          // The account is new, so it has no reconciliation row yet: the shared
          // helper only bumps the revision. Going through the same boundary
          // keeps the opening write from silently skipping later effects.
          await _writeStore.applyWriteEffects(
            changes: <TransactionWriteChange>[
              TransactionWriteChange(
                before: null,
                after: await _writeStore.requireRecord(openingId),
                tagIdsBefore: const <int>{},
                tagIdsAfter: const <int>{},
              ),
            ],
            revisionAccountIds: <int>[id],
          );
        }
        return id;
      });
    });
  }

  @override
  Future<void> updateGroup(int id, AccountGroupDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final row = await _groupRow(id);
        if (row == null) {
          throw LedgerFailure.notFound('账户组不存在');
        }
        final name = draft.name.trim();
        if (name.isEmpty) {
          throw LedgerFailure.validation(
            '请填写账户组名称',
            fieldErrors: <String, String>{'name': '名称不能为空'},
          );
        }
        final icon = await _resolveIcon(
          builtinIconKey: draft.builtinIconKey,
          customIconId: draft.customIconId,
          fallbackBuiltinIconKey: kFallbackAccountGroupIconKey,
        );
        await (database.update(
          database.accountGroups,
        )..where((table) => table.id.equals(id))).write(
          AccountGroupsCompanion(
            name: Value<String>(name),
            builtinIconKey: Value<String?>(icon.builtinIconKey),
            customIconId: Value<int?>(icon.customIconId),
          ),
        );
      });
    });
  }

  @override
  Future<void> updateAccount(int id, AccountDraft draft) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final row = await _accountRow(id);
        if (row == null) {
          throw LedgerFailure.notFound('账户不存在');
        }
        final name = draft.name.trim();
        if (name.isEmpty) {
          throw LedgerFailure.validation(
            '请填写账户名称',
            fieldErrors: <String, String>{'name': '名称不能为空'},
          );
        }
        final creditErrors = AccountRules.validateCreditCard(
          type: draft.type,
          creditLimitMinor: draft.creditLimitMinor,
          statementDay: draft.statementDay,
        );
        if (creditErrors.isNotEmpty) {
          throw LedgerFailure.validation('请检查账户资料', fieldErrors: creditErrors);
        }
        await _requireCurrency(draft.currencyCode);
        if (draft.groupId != null && await _groupRow(draft.groupId!) == null) {
          throw LedgerFailure.notFound('账户组不存在');
        }
        if (draft.currencyCode != row.currencyCode &&
            await isCurrencyLocked(id)) {
          throw LedgerFailure.validation(
            '账户已有流水或模板，币种已锁定',
            fieldErrors: <String, String>{'currency': '该账户已被流水或模板引用，无法变更币种'},
          );
        }
        final icon = await _resolveIcon(
          builtinIconKey: draft.builtinIconKey,
          customIconId: draft.customIconId,
          fallbackBuiltinIconKey: draft.type.iconKey,
        );
        await (database.update(
          database.accounts,
        )..where((table) => table.id.equals(id))).write(
          AccountsCompanion(
            groupId: Value<int?>(draft.groupId),
            typeCode: Value<String>(draft.type.code),
            currencyCode: Value<String>(draft.currencyCode),
            name: Value<String>(name),
            builtinIconKey: Value<String?>(icon.builtinIconKey),
            customIconId: Value<int?>(icon.customIconId),
            creditLimitMinor: Value<int?>(draft.creditLimitMinor),
            statementDay: Value<int?>(draft.statementDay),
          ),
        );
      });
    });
  }

  @override
  Future<void> setGroupHidden(int id, bool hidden) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(database.accountGroups)
                  ..where((table) => table.id.equals(id)))
                .write(AccountGroupsCompanion(hidden: Value<bool>(hidden)));
        if (affected == 0) {
          throw LedgerFailure.notFound('账户组不存在');
        }
      });
    });
  }

  @override
  Future<void> setAccountHidden(int id, bool hidden) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(database.accounts)
                  ..where((table) => table.id.equals(id)))
                .write(AccountsCompanion(hidden: Value<bool>(hidden)));
        if (affected == 0) {
          throw LedgerFailure.notFound('账户不存在');
        }
      });
    });
  }

  @override
  Future<List<String>> accountDeleteBlockers(int id) async {
    return _referenceLines(<int>[id]);
  }

  @override
  Future<TemplateDependency> accountTemplateDependencies(int id) {
    return database.transaction(
      () => _templateReferences.forAccounts(<int>[id]),
    );
  }

  @override
  Future<TemplateDependency> groupTemplateDependencies(int id) async {
    final children = await _accountRowsInGroup(id);
    return database.transaction(
      () => _templateReferences.forAccounts(
        <int>[for (final child in children) child.id],
      ),
    );
  }

  @override
  Future<List<String>> groupDeleteBlockers(int id) async {
    final children = await _accountRowsInGroup(id);
    final blockers = <String>[];
    for (final child in children) {
      final lines = await _referenceLines(<int>[child.id]);
      if (lines.isNotEmpty) {
        blockers.add('${child.name}：${lines.first}');
      }
    }
    return blockers;
  }

  @override
  Future<void> deleteAccount(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final blockers = await _referenceLines(<int>[id]);
        if (blockers.isNotEmpty) {
          throw LedgerFailure.referenceInUse(
            '账户仍被流水或模板引用，无法删除',
            blockingItems: blockers,
          );
        }
        final affected = await (database.delete(
          database.accounts,
        )..where((table) => table.id.equals(id))).go();
        if (affected == 0) {
          throw LedgerFailure.notFound('账户不存在');
        }
      });
    });
  }

  @override
  Future<void> deleteGroup(int id) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final group = await _groupRow(id);
        if (group == null) {
          throw LedgerFailure.notFound('账户组不存在');
        }
        final children = await _accountRowsInGroup(id);
        final blockers = <String>[];
        for (final child in children) {
          final lines = await _referenceLines(<int>[child.id]);
          if (lines.isNotEmpty) {
            blockers.add('${child.name}：${lines.first}');
          }
        }
        if (blockers.isNotEmpty) {
          throw LedgerFailure.referenceInUse(
            '账户组内仍有被流水或模板引用的账户，无法删除',
            blockingItems: blockers,
          );
        }
        if (children.isNotEmpty) {
          await (database.delete(
            database.accounts,
          )..where((table) => table.groupId.equals(id))).go();
        }
        await (database.delete(
          database.accountGroups,
        )..where((table) => table.id.equals(id))).go();
      });
    });
  }

  @override
  Future<void> reorderGroups(List<int> orderedIds) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final rows = await database.select(database.accountGroups).get();
        final existing = rows.map((row) => row.id).toSet();
        if (existing.length != orderedIds.length ||
            !existing.containsAll(orderedIds)) {
          throw LedgerFailure.validation('账户组顺序数据不完整');
        }
        for (var index = 0; index < orderedIds.length; index++) {
          await (database.update(database.accountGroups)
                ..where((table) => table.id.equals(orderedIds[index])))
              .write(AccountGroupsCompanion(sortOrder: Value<int>(index)));
        }
      });
    });
  }

  @override
  Future<void> reorderAccounts(List<int> orderedIds, {int? groupId}) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final rows = await _siblingAccounts(groupId);
        final existing = rows.map((row) => row.id).toSet();
        if (existing.length != orderedIds.length ||
            !existing.containsAll(orderedIds)) {
          throw LedgerFailure.validation('账户顺序数据不完整');
        }
        for (var index = 0; index < orderedIds.length; index++) {
          await (database.update(database.accounts)
                ..where((table) => table.id.equals(orderedIds[index])))
              .write(AccountsCompanion(sortOrder: Value<int>(index)));
        }
      });
    });
  }

  @override
  Future<void> reorderAccountTypes(List<String> codes) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final rows = await database.select(database.accountTypes).get();
        final existing = rows.map((row) => row.code).toSet();
        if (existing.length != codes.length || !existing.containsAll(codes)) {
          throw LedgerFailure.validation('账户类型顺序数据不完整');
        }
        for (var index = 0; index < codes.length; index++) {
          await (database.update(database.accountTypes)
                ..where((table) => table.code.equals(codes[index])))
              .write(AccountTypesCompanion(sortOrder: Value<int>(index)));
        }
      });
    });
  }

  @override
  Future<BigInt> accountBalance(int id) async {
    final rows = await database
        .customSelect(
          'SELECT kind, amount_minor, source_account_id, '
          'destination_account_id, destination_amount_minor '
          'FROM transactions '
          'WHERE source_account_id = ? OR destination_account_id = ?',
          variables: <Variable<int>>[Variable<int>(id), Variable<int>(id)],
        )
        .get();
    var total = BigInt.zero;
    for (final row in rows) {
      final sourceId = row.read<int>('source_account_id');
      final kindCode = row.read<String>('kind');
      final kind = TransactionKind.fromCode(kindCode);
      if (kind == null) {
        continue;
      }
      if (sourceId == id) {
        total += BalanceRules.sourceDelta(kind, row.read<int>('amount_minor'));
      }
      if (row.readNullable<int>('destination_account_id') == id) {
        total += BalanceRules.destinationDelta(
          row.read<int>('destination_amount_minor'),
        );
      }
    }
    return total;
  }

  @override
  Future<bool> isCurrencyLocked(int id) async {
    // A template reference locks the currency exactly like a transaction one,
    // on either side and including hidden templates.
    final row = await database
        .customSelect(
          'SELECT 1 AS used FROM ('
          'SELECT source_account_id AS account_id FROM transactions '
          'UNION ALL '
          'SELECT destination_account_id FROM transactions '
          'WHERE destination_account_id IS NOT NULL '
          'UNION ALL '
          'SELECT source_account_id FROM transaction_templates '
          'UNION ALL '
          'SELECT destination_account_id FROM transaction_templates '
          'WHERE destination_account_id IS NOT NULL'
          ') WHERE account_id = ? LIMIT 1',
          variables: <Variable<int>>[Variable<int>(id)],
        )
        .getSingleOrNull();
    return row != null;
  }

  Future<Map<int, BigInt>> _balancesByAccount() async {
    final rows = await database.customSelect('''
SELECT account_id, delta FROM (
  SELECT source_account_id AS account_id,
    CASE kind
      WHEN 'income' THEN amount_minor
      WHEN 'expense' THEN -amount_minor
      WHEN 'transfer' THEN -amount_minor
      ELSE amount_minor
    END AS delta
  FROM transactions
  UNION ALL
  SELECT destination_account_id AS account_id,
         destination_amount_minor AS delta
  FROM transactions
  WHERE destination_account_id IS NOT NULL
)
''').get();
    final totals = <int, BigInt>{};
    for (final row in rows) {
      final accountId = row.read<int>('account_id');
      final delta = BigInt.from(row.read<int>('delta'));
      totals.update(accountId, (value) => value + delta, ifAbsent: () => delta);
    }
    return totals;
  }

  Future<List<String>> _referenceLines(List<int> accountIds) async {
    final placeholders = List<String>.filled(accountIds.length, '?').join(', ');
    final rows = await database
        .customSelect(
          'SELECT id, kind, amount_minor, currency_code, local_date '
          'FROM transactions '
          'WHERE source_account_id IN ($placeholders) '
          'OR destination_account_id IN ($placeholders) '
          'ORDER BY occurred_at_ms DESC, id DESC LIMIT 20',
          variables: <Variable<int>>[
            for (final id in accountIds) Variable<int>(id),
            for (final id in accountIds) Variable<int>(id),
          ],
        )
        .get();
    final lines = <String>[];
    for (final row in rows) {
      final kind = TransactionKind.fromCode(row.read<String>('kind'));
      final currency = currencies.find(row.read<String>('currency_code'));
      final amount = row.read<int>('amount_minor');
      final amountText = currency == null
          ? '$amount'
          : Money.formatWithCode(BigInt.from(amount), currency);
      lines.add(
        '#${row.read<int>('id')} '
        '${kind?.label ?? '流水'} $amountText '
        '${row.read<String>('local_date')}',
      );
    }
    // Templates reference accounts on either side and keep blocking deletion
    // even when hidden; a migration never removes these references.
    lines.addAll((await _templateReferences.forAccounts(accountIds)).blockers);
    return lines;
  }

  Future<Currency> _requireCurrency(String code) async {
    final row = await (database.select(
      database.currencies,
    )..where((table) => table.code.equals(code))).getSingleOrNull();
    if (row == null) {
      throw LedgerFailure.validation(
        '币种不存在',
        fieldErrors: <String, String>{'currency': '请选择币种'},
      );
    }
    return _currencyFor(code, row.minorDigits);
  }

  Currency _currencyFor(String code, int minorDigits) {
    final known = currencies.find(code);
    if (known != null) {
      return known;
    }
    return Currency(
      code: code,
      minorDigits: minorDigits,
      name: code,
      symbol: '',
    );
  }

  Future<int> _nextGroupSortOrder() async {
    final row = await database
        .customSelect(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM account_groups',
        )
        .getSingle();
    return row.read<int>('next');
  }

  Future<int> _nextAccountSortOrder(int? groupId) async {
    final row = await database
        .customSelect(
          groupId == null
              ? 'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next '
                    'FROM accounts WHERE group_id IS NULL'
              : 'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next '
                    'FROM accounts WHERE group_id = ?',
          variables: groupId == null
              ? const <Variable<int>>[]
              : <Variable<int>>[Variable<int>(groupId)],
        )
        .getSingle();
    return row.read<int>('next');
  }

  /// Normalises a submitted icon and rejects an unknown custom icon.
  Future<IconSelection> _resolveIcon({
    required String? builtinIconKey,
    required int? customIconId,
    required String fallbackBuiltinIconKey,
  }) async {
    final icon = resolveIconSelection(
      builtinIconKey: builtinIconKey,
      customIconId: customIconId,
      fallbackBuiltinIconKey: fallbackBuiltinIconKey,
    );
    if (icon.isCustom) {
      final exists = await (database.select(
        database.customIcons,
      )..where((table) => table.id.equals(icon.customIconId!))).getSingleOrNull();
      if (exists == null) {
        throw LedgerFailure.notFound('自定义图标不存在');
      }
    }
    return icon;
  }

  Future<AccountRow?> _accountRow(int id) async {
    return (database.select(
      database.accounts,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<AccountGroupRow?> _groupRow(int id) async {
    return (database.select(
      database.accountGroups,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
  }

  Future<List<AccountRow>> _accountRowsInGroup(int groupId) async {
    return (database.select(database.accounts)
          ..where((table) => table.groupId.equals(groupId))
          ..orderBy([
            (table) => OrderingTerm(expression: table.sortOrder),
            (table) => OrderingTerm(expression: table.id),
          ]))
        .get();
  }

  Future<List<AccountRow>> _siblingAccounts(int? groupId) async {
    final query = database.select(database.accounts);
    if (groupId == null) {
      query.where((table) => table.groupId.isNull());
    } else {
      query.where((table) => table.groupId.equals(groupId));
    }
    query.orderBy([
      (table) => OrderingTerm(expression: table.sortOrder),
      (table) => OrderingTerm(expression: table.id),
    ]);
    return query.get();
  }
}
