import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/account.dart';
import '../entities/balance_audit.dart';
import '../entities/category.dart';
import '../entities/logical_transaction.dart';
import '../entities/tag.dart';
import '../ports/ledger_audit_reader.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import '../value_objects/tag_validation.dart';
import '../value_objects/transaction_validation.dart';
import 'ledger_result.dart';
import 'transaction_references.dart';

/// C(t, a). Entries are retained even for a zero leg so its projection is checked.
Map<String, BigInt> contributions(LogicalTransaction? t) {
  if (t == null || t.metadata.isDeleted) return {};
  final d = t.details;
  final primary = BigInt.from(d.amountMinor);
  final values = <String, BigInt>{
    d.accountId: switch (d.kind) {
      TransactionKind.opening || TransactionKind.income => primary,
      TransactionKind.expense || TransactionKind.transfer => -primary,
    },
  };
  if (d.kind == TransactionKind.transfer) {
    final id = d.counterAccountId!;
    values[id] =
        (values[id] ?? BigInt.zero) + BigInt.from(d.counterAmountMinor!);
  }
  return values;
}

Map<String, BigInt> contributionDelta(
  LogicalTransaction? old,
  LogicalTransaction? next,
) {
  final before = contributions(old);
  final after = contributions(next);
  return {
    for (final id in {...before.keys, ...after.keys})
      id: (after[id] ?? BigInt.zero) - (before[id] ?? BigInt.zero),
  };
}

/// Recompute from facts, never from the projection or from incremental deltas.
///
/// The synchronous entry accepts a complete snapshot for callers that already
/// own one. Production audits use [auditLedger], which folds the exact same
/// checks page by page through a bounded [LedgerAuditPageReader].
BalanceAudit auditSnapshot(LedgerSnapshot snapshot) {
  final accumulator = _LedgerAuditAccumulator();
  accumulator.addIntegrityIssues(snapshot.issues);
  accumulator.addAccounts(snapshot.accounts);
  accumulator.validateAccounts();
  accumulator.addTagsAndValidate(snapshot.tags);
  accumulator.addCategories(snapshot.categories);
  accumulator.validateCategories();
  accumulator.addTransactionMetadata(snapshot.transactions);
  accumulator.addLiveTransactions(snapshot.transactions);
  accumulator.addProjections(snapshot.projections);
  return accumulator.finish();
}

/// Streaming full-ledger audit over bounded keyset pages.
///
/// Accounts, categories, tags, transactions and projections are read in
/// separate cursor passes. Transactions are folded twice from the database
/// (metadata/opening identity, then live references/contributions) so the
/// opening set is complete without retaining the transaction table in memory.
Future<BalanceAudit> auditLedger(
  LedgerAuditPageReader reader, {
  int pageSize = ledgerAuditPageSize,
}) async {
  if (pageSize <= 0 || pageSize > 1024) {
    throw ArgumentError.value(pageSize, 'pageSize', '审计页大小必须在 1～1024 之间。');
  }
  final accumulator = _LedgerAuditAccumulator();
  accumulator.addIntegrityIssues(await reader.auditIntegrityIssues());

  const referencesOnly = LedgerAuditCursor(
    tagsDone: true,
    transactionsDone: true,
    projectionsDone: true,
  );
  await _drainAuditPages(reader, referencesOnly, pageSize, (page) {
    accumulator.addPageIssues(page.issues);
    accumulator.addAccounts(page.accounts);
    accumulator.addCategories(page.categories);
  });
  accumulator.validateAccounts();

  const tagsOnly = LedgerAuditCursor(
    accountsDone: true,
    categoriesDone: true,
    transactionsDone: true,
    projectionsDone: true,
  );
  await _drainAuditPages(reader, tagsOnly, pageSize, (page) {
    accumulator.addPageIssues(page.issues);
    accumulator.addTagsAndValidate(page.tags);
  });
  accumulator.validateCategories();

  const transactionsOnly = LedgerAuditCursor(
    accountsDone: true,
    categoriesDone: true,
    tagsDone: true,
    projectionsDone: true,
  );
  await _drainAuditPages(reader, transactionsOnly, pageSize, (page) {
    accumulator.addPageIssues(page.issues);
    accumulator.addTransactionMetadata(page.transactions);
  });
  await _drainAuditPages(reader, transactionsOnly, pageSize, (page) {
    accumulator.addLiveTransactions(page.transactions);
  });

  const projectionsOnly = LedgerAuditCursor(
    accountsDone: true,
    categoriesDone: true,
    tagsDone: true,
    transactionsDone: true,
  );
  await _drainAuditPages(reader, projectionsOnly, pageSize, (page) {
    accumulator.addPageIssues(page.issues);
    accumulator.addProjections(page.projections);
  });
  return accumulator.finish();
}

Future<void> _drainAuditPages(
  LedgerAuditPageReader reader,
  LedgerAuditCursor start,
  int pageSize,
  void Function(LedgerAuditPage page) consume,
) async {
  var cursor = start;
  var pages = 0;
  while (true) {
    final page = await reader.auditPage(cursor, limit: pageSize);
    pages++;
    if (pages > _maxAuditPages) {
      throw const IntegrityFailure(
        'Ledger audit page stream exceeded its safety bound.',
      );
    }
    consume(page);
    final next = page.next;
    if (next == null) return;
    if (next == cursor) {
      throw const IntegrityFailure('Ledger audit cursor did not advance.');
    }
    cursor = next;
  }
}

const _maxAuditPages = 100000;

final class _LedgerAuditAccumulator {
  final _integrityIssues = <AuditIssue>[];
  final _pageIssues = <AuditIssue>[];
  final _duplicateProjectionIssues = <AuditIssue>[];
  final _accountIssues = <AuditIssue>[];
  final _tagIssues = <AuditIssue>[];
  final _categoryIssues = <AuditIssue>[];
  final _transactionFactIssues = <AuditIssue>[];
  final _liveFactIssues = <AuditIssue>[];
  final _accountRowIssues = <AuditIssue>[];
  final _extraProjectionIssues = <AuditIssue>[];

  final _accountList = <Account>[];
  final _accounts = <String, Account>{};
  final _categoryList = <Category>[];
  final _categories = <String, Category>{};
  final _projectionList = <BalanceProjection>[];
  final _projections = <String, BalanceProjection>{};
  final _openings = <String, LogicalTransaction>{};
  final _openingCounts = <String, int>{};
  final _expected = <String, BigInt>{};
  final _liveTagNames = <String>{};
  var _projectionCount = 0;
  var _projectionDuplicate = false;

  void addIntegrityIssues(Iterable<AuditIssue> issues) {
    _integrityIssues.addAll(issues);
  }

  void addPageIssues(Iterable<AuditIssue> issues) {
    _pageIssues.addAll(issues);
  }

  void addAccounts(Iterable<Account> accounts) {
    for (final account in accounts) {
      _accountList.add(account);
      _accounts[account.id] = account;
    }
  }

  void addCategories(Iterable<Category> categories) {
    for (final category in categories) {
      _categoryList.add(category);
      _categories[category.id] = category;
    }
  }

  void addTagsAndValidate(Iterable<Tag> tags) {
    for (final tag in tags) {
      _check(_tagIssues, () {
        _metadata(tag.metadata);
        validateTagDetails(tag.details);
        if (tag.nameKey != nameKey(tag.details.name)) {
          throw const IntegrityFailure(
            'Tag name key differs from its normalized name.',
          );
        }
        if (!tag.metadata.isDeleted && !_liveTagNames.add(tag.nameKey)) {
          throw const IntegrityFailure('Live tag name key is duplicated.');
        }
      });
    }
  }

  void validateAccounts() {
    for (final account in _accountList) {
      _check(_accountIssues, () {
        _metadata(account.metadata);
        validateAccountDetails(account.details, kind: account.kind);
        if (account.nameKey != nameKey(account.details.name)) {
          throw const IntegrityFailure(
            'Account name key differs from its normalized name.',
          );
        }
        if (account.reconciledUntilAt != null &&
            account.reconciledUntilAt! < 0) {
          throw const IntegrityFailure(
            'Account reconciliation time is negative.',
          );
        }
        if (account.isGroup && account.reconciledUntilAt != null) {
          throw const IntegrityFailure(
            'Group accounts cannot carry reconciliation progress.',
          );
        }
        if (account.parentId != null) {
          final parent = _accounts[account.parentId];
          if (account.kind != 'leaf' ||
              parent == null ||
              parent.kind != 'group' ||
              parent.parentId != null ||
              (!account.metadata.isDeleted && parent.metadata.isDeleted) ||
              parent.details.accountType != account.details.accountType ||
              parent.details.nature != account.details.nature) {
            throw const IntegrityFailure('Account hierarchy is invalid.');
          }
        }
      }, accountId: account.id);
    }
  }

  void validateCategories() {
    for (final category in _categoryList) {
      _check(_categoryIssues, () {
        _metadata(category.metadata);
        validateCategoryDetails(category.details);
        if (category.nameKey != nameKey(category.details.name)) {
          throw const IntegrityFailure(
            'Category name key differs from its normalized name.',
          );
        }
        if (category.details.parentId != null) {
          final parent = _categories[category.details.parentId];
          if (parent == null ||
              parent.id == category.id ||
              parent.details.level != 1 ||
              parent.details.kind != category.details.kind ||
              (!category.metadata.isDeleted && parent.metadata.isDeleted)) {
            throw const InvalidCategory('Invalid category hierarchy.');
          }
        }
      });
    }
  }

  void addTransactionMetadata(Iterable<LogicalTransaction> transactions) {
    for (final transaction in transactions) {
      _check(_transactionFactIssues, () {
        _metadata(transaction.metadata);
        validateTransactionDetails(transaction.details);
        for (final id in transaction.details.accountIds) {
          final account = _accounts[id];
          final code = id == transaction.details.accountId
              ? transaction.details.currencyCode
              : transaction.details.counterCurrencyCode;
          if (account == null ||
              account.kind != 'leaf' ||
              account.details.currencyCode != code) {
            throw const IntegrityFailure(
              'Historical account reference or currency is invalid.',
            );
          }
        }
        if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(transaction.creationHash)) {
          throw const IntegrityFailure('Invalid immutable creation hash.');
        }
      }, transactionId: transaction.id);
      if (transaction.details.kind == TransactionKind.opening) {
        final id = transaction.details.accountId;
        _openingCounts[id] = (_openingCounts[id] ?? 0) + 1;
        _openings[id] = transaction;
        if (_accounts[id]?.kind != 'leaf') {
          _transactionFactIssues.add(
            AuditIssue(
              'invalid_opening_owner',
              'Opening must belong to a leaf account.',
              accountId: id,
              transactionId: transaction.id,
            ),
          );
        }
      }
    }
  }

  void addLiveTransactions(Iterable<LogicalTransaction> transactions) {
    for (final transaction in transactions) {
      if (transaction.metadata.isDeleted) continue;
      _check(
        _liveFactIssues,
        () => validateTransactionReferences(
          transaction.details,
          _accounts,
          _categories,
          _openings,
          checkVisibility: false,
        ),
        transactionId: transaction.id,
      );
      _check(_liveFactIssues, () {
        for (final entry in contributions(transaction).entries) {
          _expected[entry.key] =
              (_expected[entry.key] ?? BigInt.zero) + entry.value;
        }
      }, transactionId: transaction.id);
    }
  }

  void addProjections(Iterable<BalanceProjection> projections) {
    for (final projection in projections) {
      _projectionCount++;
      if (_projections.containsKey(projection.accountId)) {
        _projectionDuplicate = true;
      }
      _projectionList.add(projection);
      _projections[projection.accountId] = projection;
    }
  }

  BalanceAudit finish() {
    if (_projectionCount != _projections.length || _projectionDuplicate) {
      _duplicateProjectionIssues.add(
        const AuditIssue(
          'duplicate_projection',
          'A leaf has more than one projection.',
          repairable: true,
        ),
      );
    }
    final rows = <AccountBalanceAudit>[];
    for (final account in _accountList) {
      final count = _openingCounts[account.id] ?? 0;
      if ((account.kind == 'leaf' && count != 1) ||
          (account.kind == 'group' && count != 0)) {
        _accountRowIssues.add(
          AuditIssue(
            'opening_identity',
            'Leaf requires exactly one lifetime opening; group requires none (found $count).',
            accountId: account.id,
          ),
        );
      }
      if (account.kind != 'leaf') continue;
      final sum = _expected[account.id] ?? BigInt.zero;
      _check(_accountRowIssues, () {
        checkedBalance(sum);
      }, accountId: account.id);
      if (account.metadata.isDeleted && sum != BigInt.zero) {
        _accountRowIssues.add(
          AuditIssue(
            'deleted_account_contribution',
            'Deleted account retains live contributions.',
            accountId: account.id,
          ),
        );
      }
      final projection = _projections[account.id];
      if (projection == null) {
        _accountRowIssues.add(
          AuditIssue(
            'missing_projection',
            'Leaf projection is missing.',
            accountId: account.id,
            repairable: true,
          ),
        );
      } else if (BigInt.from(projection.balanceMinor) != sum) {
        _accountRowIssues.add(
          AuditIssue(
            'balance_mismatch',
            'Actual balance differs from facts.',
            accountId: account.id,
            repairable: true,
          ),
        );
      }
      rows.add(
        AccountBalanceAudit(
          accountId: account.id,
          currencyCode: account.details.currencyCode,
          expected: sum,
          actual: projection?.balanceMinor,
        ),
      );
    }
    for (final projection in _projectionList) {
      if (_accounts[projection.accountId]?.kind != 'leaf') {
        _extraProjectionIssues.add(
          AuditIssue(
            'extra_projection',
            'Projection does not belong to a leaf.',
            accountId: projection.accountId,
            repairable: true,
          ),
        );
      }
    }
    return BalanceAudit(rows, [
      ..._integrityIssues,
      ..._pageIssues,
      ..._duplicateProjectionIssues,
      ..._accountIssues,
      ..._tagIssues,
      ..._categoryIssues,
      ..._transactionFactIssues,
      ..._liveFactIssues,
      ..._accountRowIssues,
      ..._extraProjectionIssues,
    ]);
  }

  void _check(
    List<AuditIssue> target,
    void Function() action, {
    String? accountId,
    String? transactionId,
  }) {
    try {
      action();
    } catch (error) {
      target.add(
        AuditIssue(
          'invalid_fact',
          '$error',
          accountId: accountId,
          transactionId: transactionId,
        ),
      );
    }
  }

  void _metadata(RowMetadata row) {
    UuidV7.parse(row.id);
    if (row.createdAt < 0 ||
        row.updatedAt < row.createdAt ||
        row.revision < 1 ||
        (row.deletedAt != null &&
            (row.deletedAt! < row.createdAt ||
                row.deletedAt! > row.updatedAt))) {
      throw const IntegrityFailure('Invalid business metadata.');
    }
  }
}

final class BalanceProjectionService {
  const BalanceProjectionService(this.unitOfWork);
  final LedgerUnitOfWork unitOfWork;

  Future<BalanceAudit> auditAll() => unitOfWork.run((tx) => auditLedger(tx));

  Future<Result<BalanceAudit, LedgerFailure>> rebuildAll() => ledgerResult(
    () => unitOfWork.run((tx) async {
      final before = await auditLedger(tx);
      if (!before.factsValid) {
        throw IntegrityFailure(
          'Rebuild blocked by invalid facts: ${before.issues.where((i) => !i.repairable).map((i) => i.message).join('; ')}',
        );
      }
      await tx.replaceProjections({
        for (final a in before.accounts)
          a.accountId: checkedBalance(a.expected),
      }, tx.prepareMutation([]));
      final after = await auditLedger(tx);
      if (!after.isClean) {
        throw const IntegrityFailure(
          'Projection readback did not match facts.',
        );
      }
      return after;
    }),
  );
}
