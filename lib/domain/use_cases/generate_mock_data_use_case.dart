import 'dart:math';

import '../models/account.dart';
import '../models/batch_transaction.dart';
import '../models/currency.dart';
import '../models/ledger_failure.dart';
import '../models/ledger_time.dart';
import '../models/mock_data_config.dart';
import '../models/transaction_kind.dart';
import '../repositories/account_repository.dart';
import '../repositories/category_repository.dart';
import '../services/ledger_name.dart';
import '../services/mock_data_batch_items.dart';
import '../services/mock_data_rules.dart';
import '../time/ledger_time_service.dart';
import 'batch_transaction_use_case.dart';

/// Accounts resolved by the prepare stage.
class MockAccountPreparation {
  MockAccountPreparation({
    required Map<MockAccountChoice, MockPreparedAccount> accounts,
    required this.createdCount,
  }) : accounts = Map<MockAccountChoice, MockPreparedAccount>.unmodifiable(
         accounts,
       );

  final Map<MockAccountChoice, MockPreparedAccount> accounts;

  /// Combinations that had no matching account and were created.
  final int createdCount;
}

/// Categories resolved by the prepare stage.
class MockCategoryPreparation {
  MockCategoryPreparation({
    required Map<TransactionKind, List<int>> ids,
    required this.importedCount,
  }) : ids = Map<TransactionKind, List<int>>.unmodifiable(
         <TransactionKind, List<int>>{
           for (final entry in ids.entries)
             entry.key: List<int>.unmodifiable(entry.value),
         },
       );

  /// Usable category ids per kind that needs one.
  final Map<TransactionKind, List<int>> ids;

  /// Preset categories imported because the kind had none.
  final int importedCount;
}

/// Outcome of one mock data generation.
class MockDataResult {
  const MockDataResult({
    required this.writtenCount,
    required this.createdAccountCount,
    required this.importedCategoryCount,
  });

  /// Number of transactions that reached the ledger.
  final int writtenCount;

  /// Accounts this run had to create because no usable one matched.
  final int createdAccountCount;

  /// Preset categories imported because the kind had none.
  final int importedCategoryCount;
}

/// Generates debug only ledger data from the mock data parameters.
///
/// The run happens in two stages. Preparation reuses or creates the accounts
/// and, only when a kind has no usable category at all, imports the bundled
/// presets; each of these is its own write. The transactions then go through
/// the ordinary batch insert, so balances, account revisions and reconciliation
/// markers are maintained by the one path that already knows how.
class GenerateMockDataUseCase {
  GenerateMockDataUseCase({
    required this.accounts,
    required this.categories,
    required this.batch,
    required this.currencies,
    required this.timeService,
    Random? random,
  }) : _random = random ?? Random();

  final AccountRepository accounts;
  final CategoryRepository categories;
  final BatchTransactionUseCase batch;
  final CurrencyLookup currencies;
  final LedgerTimeService timeService;
  final Random _random;

  /// Resolves the account of every selected combination.
  ///
  /// An existing visible account of the same type and currency is reused
  /// unchanged; only a missing combination creates one. With
  /// [MockDataConfig.createAccountGroup] the created accounts join the one
  /// group named [MockDataLimits.accountGroupName], while reused accounts keep
  /// their own group.
  Future<MockAccountPreparation> prepareAccounts(MockDataConfig config) async {
    final choices = _selectedChoices(config);
    final existing = await accounts.loadAccounts();
    final prepared = <MockAccountChoice, MockPreparedAccount>{};
    final missing = <MockAccountChoice>[];
    for (final choice in choices) {
      final match = _firstMatching(existing, choice);
      if (match == null) {
        missing.add(choice);
        continue;
      }
      prepared[choice] = MockPreparedAccount(
        choice: choice,
        accountId: match.id,
        currency: match.currency,
      );
    }
    if (missing.isEmpty) {
      return MockAccountPreparation(accounts: prepared, createdCount: 0);
    }
    final groupId = config.createAccountGroup ? await _mockGroupId() : null;
    for (final choice in missing) {
      final accountId = await accounts.createAccount(
        AccountDraft(
          name: choice.accountName,
          type: choice.type,
          currencyCode: choice.currencyCode,
          groupId: groupId,
          builtinIconKey: null,
          creditLimitMinor: choice.creditLimitMinor,
          statementDay: choice.statementDay,
          initialBalanceMinor: 0,
          openingBalanceTime: null,
        ),
      );
      prepared[choice] = MockPreparedAccount(
        choice: choice,
        accountId: accountId,
        currency: currencies.require(choice.currencyCode),
      );
    }
    return MockAccountPreparation(
      accounts: prepared,
      createdCount: missing.length,
    );
  }

  /// Usable category ids per selected kind.
  ///
  /// Bundled presets are imported only when the ledger has no usable category of
  /// that kind. An existing dictionary is read and left untouched: it belongs to
  /// the user.
  Future<MockCategoryPreparation> prepareCategories(
    Set<TransactionKind> kinds,
  ) async {
    final ids = <TransactionKind, List<int>>{};
    var imported = 0;
    for (final kind in TransactionKind.values) {
      if (!kinds.contains(kind) || !kind.requiresCategory) {
        continue;
      }
      var usable = await categories.selectableCategories(kind);
      if (usable.isEmpty) {
        imported += (await categories.importPresets(kind)).added;
        usable = await categories.selectableCategories(kind);
      }
      if (usable.isEmpty) {
        throw LedgerFailure.validation('没有可用的${kind.label}分类，请先在分类管理中创建');
      }
      ids[kind] = <int>[for (final category in usable) category.id];
    }
    return MockCategoryPreparation(ids: ids, importedCount: imported);
  }

  /// Prepares the references and commits the whole generated batch.
  ///
  /// A batch containing adjustments asks for confirmation once; the generator
  /// confirms its own preview immediately, because nothing else can change the
  /// ledger between the two calls. Nothing of the batch is stored when any item
  /// fails, so a failure leaves the ledger without partial transactions,
  /// balance changes or reconciliation markers.
  Future<MockDataResult> generate(MockDataConfig config) async {
    config.requireValid();
    final accountsPreparation = await prepareAccounts(config);
    final categoryPreparation = await prepareCategories(config.kinds);
    final drafts = MockDataRules().generate(
      config: config,
      accounts: accountsPreparation.accounts,
      categoryIds: categoryPreparation.ids,
      today: _today(),
      timezoneId: timeService.deviceNow().timezoneId,
      timeService: timeService,
      random: _random,
    );
    final request = BatchInsertRequest(
      inputVersion: 1,
      items: buildMockBatchItems(drafts),
    );
    var result = await batch.commitInsert(request);
    if (result.needsConfirmation) {
      result = await batch.commitInsert(
        request,
        confirmation: BatchInsertConfirmation.of(result.preview),
      );
    }
    if (!result.committed) {
      final reason = result.issues.isEmpty ? null : result.issues.first.message;
      throw LedgerFailure.batch(
        reason == null ? '本次模拟流水未写入' : '本次模拟流水未写入：$reason',
        issues: result.issues,
      );
    }
    return MockDataResult(
      writtenCount: result.transactionIdsByItemKey.length,
      createdAccountCount: accountsPreparation.createdCount,
      importedCategoryCount: categoryPreparation.importedCount,
    );
  }

  /// Local date the generated range ends on.
  DateTime _today() => parseLocalDate(timeService.deviceNow().localDate);

  List<MockAccountChoice> _selectedChoices(MockDataConfig config) {
    final choices = <MockAccountChoice>[
      for (final choice in MockAccountChoice.values)
        if (config.accounts.contains(choice)) choice,
    ];
    if (choices.isEmpty) {
      throw LedgerFailure.validation('请至少勾选一个账户');
    }
    return choices;
  }

  /// First usable account of [choice]: same type and currency, not hidden, and
  /// not hidden by its group.
  Account? _firstMatching(List<Account> existing, MockAccountChoice choice) {
    for (final account in existing) {
      if (account.effectivelyHidden ||
          account.type != choice.type ||
          account.currency.code != choice.currencyCode) {
        continue;
      }
      return account;
    }
    return null;
  }

  /// Id of the mock account group, created the first time it is needed.
  Future<int?> _mockGroupId() async {
    final nameKey = normalizeLedgerName(MockDataLimits.accountGroupName);
    for (final group in await accounts.loadGroups()) {
      if (normalizeLedgerName(group.name) == nameKey) {
        return group.id;
      }
    }
    return accounts.createGroup(
      const AccountGroupDraft(
        name: MockDataLimits.accountGroupName,
        builtinIconKey: null,
      ),
    );
  }
}
