import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../entities/balance_audit.dart';
import '../entities/logical_transaction.dart';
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
BalanceAudit auditSnapshot(LedgerSnapshot snapshot) {
  final issues = [...snapshot.issues];
  final accounts = {for (final a in snapshot.accounts) a.id: a};
  final categories = {for (final c in snapshot.categories) c.id: c};
  final openings = <String, LogicalTransaction>{};
  final counts = <String, int>{};
  final expected = <String, BigInt>{};
  final projections = {for (final p in snapshot.projections) p.accountId: p};
  if (projections.length != snapshot.projections.length) {
    issues.add(
      const AuditIssue(
        'duplicate_projection',
        'A leaf has more than one projection.',
        repairable: true,
      ),
    );
  }
  void check(
    void Function() action, {
    String? accountId,
    String? transactionId,
  }) {
    try {
      action();
    } catch (error) {
      issues.add(
        AuditIssue(
          'invalid_fact',
          '$error',
          accountId: accountId,
          transactionId: transactionId,
        ),
      );
    }
  }

  void metadata(RowMetadata row) {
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

  for (final a in snapshot.accounts) {
    check(() {
      metadata(a.metadata);
      if (a.kind == 'leaf') {
        validateAccountDetails(a.details);
      } else if (a.kind != 'group') {
        throw const IntegrityFailure('Unknown account kind.');
      }
      if (a.nameKey != nameKey(a.details.name)) {
        throw const IntegrityFailure(
          'Account name key differs from its normalized name.',
        );
      }
      if (a.reconciledUntilAt != null && a.reconciledUntilAt! < 0) {
        throw const IntegrityFailure(
          'Account reconciliation time is negative.',
        );
      }
      if (a.parentId != null) {
        final parent = accounts[a.parentId];
        if (a.kind != 'leaf' ||
            parent == null ||
            parent.kind != 'group' ||
            parent.parentId != null ||
            (!a.metadata.isDeleted && parent.metadata.isDeleted)) {
          throw const IntegrityFailure('Account hierarchy is invalid.');
        }
      }
    }, accountId: a.id);
  }
  final liveTagNames = <String>{};
  for (final tag in snapshot.tags) {
    check(() {
      metadata(tag.metadata);
      validateTagDetails(tag.details);
      if (tag.nameKey != nameKey(tag.details.name)) {
        throw const IntegrityFailure(
          'Tag name key differs from its normalized name.',
        );
      }
      if (!tag.metadata.isDeleted && !liveTagNames.add(tag.nameKey)) {
        throw const IntegrityFailure('Live tag name key is duplicated.');
      }
    });
  }
  for (final c in snapshot.categories) {
    check(() {
      metadata(c.metadata);
      validateCategoryDetails(c.details);
      if (c.nameKey != nameKey(c.details.name)) {
        throw const IntegrityFailure(
          'Category name key differs from its normalized name.',
        );
      }
      if (c.details.parentId != null) {
        final parent = categories[c.details.parentId];
        if (parent == null ||
            parent.id == c.id ||
            parent.details.level != 1 ||
            parent.details.kind != c.details.kind ||
            (!c.metadata.isDeleted && parent.metadata.isDeleted)) {
          throw const InvalidCategory('Invalid category hierarchy.');
        }
      }
    });
  }
  for (final t in snapshot.transactions) {
    check(() {
      metadata(t.metadata);
      validateTransactionDetails(t.details);
      for (final id in t.details.accountIds) {
        final account = accounts[id];
        final code = id == t.details.accountId
            ? t.details.currencyCode
            : t.details.counterCurrencyCode;
        if (account == null ||
            account.kind != 'leaf' ||
            account.details.currencyCode != code) {
          throw const IntegrityFailure(
            'Historical account reference or currency is invalid.',
          );
        }
      }
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(t.creationHash)) {
        throw const IntegrityFailure('Invalid immutable creation hash.');
      }
    }, transactionId: t.id);
    if (t.details.kind == TransactionKind.opening) {
      final id = t.details.accountId;
      counts[id] = (counts[id] ?? 0) + 1;
      openings[id] = t;
      if (accounts[id]?.kind != 'leaf') {
        issues.add(
          AuditIssue(
            'invalid_opening_owner',
            'Opening must belong to a leaf account.',
            accountId: id,
            transactionId: t.id,
          ),
        );
      }
    }
  }
  for (final t in snapshot.transactions.where((t) => !t.metadata.isDeleted)) {
    check(
      () => validateTransactionReferences(
        t.details,
        accounts,
        categories,
        openings,
        checkVisibility: false,
      ),
      transactionId: t.id,
    );
    check(() {
      for (final entry in contributions(t).entries) {
        expected[entry.key] =
            (expected[entry.key] ?? BigInt.zero) + entry.value;
      }
    }, transactionId: t.id);
  }
  final rows = <AccountBalanceAudit>[];
  for (final a in snapshot.accounts) {
    final count = counts[a.id] ?? 0;
    if ((a.kind == 'leaf' && count != 1) || (a.kind == 'group' && count != 0)) {
      issues.add(
        AuditIssue(
          'opening_identity',
          'Leaf requires exactly one lifetime opening; group requires none (found $count).',
          accountId: a.id,
        ),
      );
    }
    if (a.kind != 'leaf') continue;
    final sum = expected[a.id] ?? BigInt.zero;
    check(() {
      checkedBalance(sum);
    }, accountId: a.id);
    if (a.metadata.isDeleted && sum != BigInt.zero) {
      issues.add(
        AuditIssue(
          'deleted_account_contribution',
          'Deleted account retains live contributions.',
          accountId: a.id,
        ),
      );
    }
    final p = projections[a.id];
    if (p == null) {
      issues.add(
        AuditIssue(
          'missing_projection',
          'Leaf projection is missing.',
          accountId: a.id,
          repairable: true,
        ),
      );
    } else if (BigInt.from(p.balanceMinor) != sum) {
      issues.add(
        AuditIssue(
          'balance_mismatch',
          'Actual balance differs from facts.',
          accountId: a.id,
          repairable: true,
        ),
      );
    }
    rows.add(
      AccountBalanceAudit(
        accountId: a.id,
        currencyCode: a.details.currencyCode,
        expected: sum,
        actual: p?.balanceMinor,
      ),
    );
  }
  for (final p in snapshot.projections) {
    if (accounts[p.accountId]?.kind != 'leaf') {
      issues.add(
        AuditIssue(
          'extra_projection',
          'Projection does not belong to a leaf.',
          accountId: p.accountId,
          repairable: true,
        ),
      );
    }
  }
  return BalanceAudit(rows, issues);
}

final class BalanceProjectionService {
  const BalanceProjectionService(this.unitOfWork);
  final LedgerUnitOfWork unitOfWork;

  Future<BalanceAudit> auditAll() =>
      unitOfWork.run((tx) async => auditSnapshot(await tx.auditSnapshot()));

  Future<Result<BalanceAudit, LedgerFailure>> rebuildAll() => ledgerResult(
    () => unitOfWork.run((tx) async {
      final before = auditSnapshot(await tx.auditSnapshot());
      if (!before.factsValid) {
        throw IntegrityFailure(
          'Rebuild blocked by invalid facts: ${before.issues.where((i) => !i.repairable).map((i) => i.message).join('; ')}',
        );
      }
      await tx.replaceProjections({
        for (final a in before.accounts)
          a.accountId: checkedBalance(a.expected),
      }, tx.prepareMutation([]));
      final after = auditSnapshot(await tx.auditSnapshot());
      if (!after.isClean) {
        throw const IntegrityFailure(
          'Projection readback did not match facts.',
        );
      }
      return after;
    }),
  );
}
