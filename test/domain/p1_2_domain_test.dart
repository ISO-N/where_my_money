import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/entities/reconciliation.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/settings_policy.dart';
import 'package:where_my_money/domain/value_objects/transaction_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';

const _accountId = '0190f5a0-0000-7000-8000-000000000001';
const _counterId = '0190f5a0-0000-7000-8000-000000000002';
const _tagA = '0190f5a0-0000-7000-8000-00000000000a';
const _tagB = '0190f5a0-0000-7000-8000-00000000000b';

Account _account({
  String id = _accountId,
  AccountNature nature = AccountNature.asset,
}) => Account(
  metadata: RowMetadata(id: id, createdAt: 1, updatedAt: 1, revision: 1),
  nameKey: 'account',
  details: AccountDetails(name: 'Account', currencyCode: 'CNY', nature: nature),
);

AccountPosting _posting({
  required String accountId,
  required TransactionKind kind,
  required PostingDirection direction,
  required int delta,
  required int occurredAt,
  String suffix = '01',
  int amount = 0,
  int? counterAmount,
}) {
  final id = '0190f5a0-0000-7000-8000-0000000000$suffix';
  return AccountPosting(
    transaction: LogicalTransaction(
      metadata: RowMetadata(id: id, createdAt: 1, updatedAt: 1, revision: 1),
      creationHash: 'a' * 64,
      details: TransactionDetails(
        kind: kind,
        accountId:
            kind == TransactionKind.transfer &&
                direction == PostingDirection.transferIn
            ? _accountId
            : accountId,
        currencyCode: 'CNY',
        amountMinor: amount,
        counterAccountId: kind == TransactionKind.transfer
            ? (accountId == _accountId ? _counterId : _accountId)
            : null,
        counterCurrencyCode: kind == TransactionKind.transfer ? 'USD' : null,
        counterAmountMinor: kind == TransactionKind.transfer
            ? counterAmount ?? 0
            : null,
        categoryId: kind == TransactionKind.opening ? null : _tagA,
        occurredAt: occurredAt,
        utcOffsetMinutes: 480,
      ),
    ),
    accountId: accountId,
    currencyCode: direction == PostingDirection.transferIn ? 'USD' : 'CNY',
    deltaMinor: delta,
    direction: direction,
  );
}

void main() {
  test('statement forward accumulation handles opening negative flows and date bounds', () {
    final account = _account();
    final postings = [
      _posting(
        accountId: _accountId,
        kind: TransactionKind.opening,
        direction: PostingDirection.opening,
        delta: 10000,
        amount: 10000,
        occurredAt: 100,
        suffix: '01',
      ),
      _posting(
        accountId: _accountId,
        kind: TransactionKind.income,
        direction: PostingDirection.income,
        delta: -500,
        amount: -500,
        occurredAt: 150,
        suffix: '02',
      ),
      _posting(
        accountId: _accountId,
        kind: TransactionKind.expense,
        direction: PostingDirection.expense,
        delta: 300,
        amount: -300,
        occurredAt: 200,
        suffix: '03',
      ),
      _posting(
        accountId: _accountId,
        kind: TransactionKind.expense,
        direction: PostingDirection.expense,
        delta: -2000,
        amount: 2000,
        occurredAt: 300,
        suffix: '04',
      ),
    ];
    final statement = computeAccountStatement(
      account: account,
      postings: postings.reversed,
      startInclusive: 200,
      endExclusive: 300,
    );
    expect(statement.openingBalance, BigInt.from(9500));
    expect(statement.entries, hasLength(1));
    expect(statement.entries.single.openingBalance, BigInt.from(9500));
    expect(statement.entries.single.closingBalance, BigInt.from(9800));
    expect(statement.entries.single.outflow, BigInt.from(-300));
    expect(statement.closingBalance, BigInt.from(9800));
    expect(statement.totalInflows, BigInt.zero);
    expect(statement.totalOutflows, BigInt.from(-300));
    expect(
      statement.netChange,
      statement.closingBalance - statement.openingBalance,
    );
  });

  test('statement treats credit card opening as outflow and mirrors transfers on both legs', () {
    final card = _account(nature: AccountNature.liability);
    final cardStatement = computeAccountStatement(
      account: card,
      postings: [
        _posting(
          accountId: _accountId,
          kind: TransactionKind.opening,
          direction: PostingDirection.opening,
          delta: -50000,
          amount: -50000,
          occurredAt: 100,
          suffix: '01',
        ),
        _posting(
          accountId: _accountId,
          kind: TransactionKind.expense,
          direction: PostingDirection.expense,
          delta: -1000,
          amount: 1000,
          occurredAt: 200,
          suffix: '02',
        ),
      ],
    );
    expect(cardStatement.openingBalance, BigInt.zero);
    expect(cardStatement.totalOutflows, BigInt.from(51000));
    expect(cardStatement.entries.first.openingBalance, BigInt.zero);
    expect(cardStatement.closingBalance, BigInt.from(-51000));

    final source = computeAccountStatement(
      account: _account(),
      postings: [
        _posting(
          accountId: _accountId,
          kind: TransactionKind.transfer,
          direction: PostingDirection.transferOut,
          delta: -3000,
          amount: 3000,
          counterAmount: 400,
          occurredAt: 200,
          suffix: '03',
        ),
      ],
    );
    final target = computeAccountStatement(
      account: _account(id: _counterId),
      postings: [
        _posting(
          accountId: _counterId,
          kind: TransactionKind.transfer,
          direction: PostingDirection.transferIn,
          delta: 400,
          amount: 3000,
          counterAmount: 400,
          occurredAt: 200,
          suffix: '03',
        ),
      ],
    );
    expect(source.closingBalance, BigInt.from(-3000));
    expect(source.totalOutflows, BigInt.from(3000));
    expect(target.closingBalance, BigInt.from(400));
    expect(target.totalInflows, BigInt.from(400));
    expect(
      source.closingBalance + target.closingBalance,
      BigInt.from(-2600),
      reason: 'cross-currency legs retain their own original-currency values',
    );
  });

  test(
    'creation hash preserves legacy no-tag commands and incorporates tag sets',
    () {
      final details = TransactionDetails(
        kind: TransactionKind.expense,
        accountId: _accountId,
        currencyCode: 'CNY',
        amountMinor: 100,
        categoryId: _tagA,
        occurredAt: 200,
        utcOffsetMinutes: 480,
      );
      expect(
        transactionCreationHash(_accountId, details),
        'df4eab5aa17976151fe0a74984207ba96a513073fe123c8eb5b82bf05302a8fc',
      );
      final left = transactionCreationHash(
        _accountId,
        details,
        tagIds: {_tagB, _tagA},
      );
      final right = transactionCreationHash(
        _accountId,
        details,
        tagIds: {_tagA, _tagB},
      );
      final changed = transactionCreationHash(
        _accountId,
        details,
        tagIds: {_tagA},
      );
      expect(left, right);
      expect(changed, isNot(left));
    },
  );

  test('tag filter and draft policy reject ambiguous or malformed values', () {
    expect(
      () => TransactionTagFilter(
        tagIds: const {},
        mode: TransactionTagMatch.hasAny,
      ),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => TransactionQuery(
        noTags: true,
        tagFilters: [
          TransactionTagFilter(
            tagIds: {_tagA},
            mode: TransactionTagMatch.hasAny,
          ),
        ],
      ),
      throwsA(isA<ValidationFailure>()),
    );
    final policy = const SettingsPolicy();
    final encoded = policy.encode('draft.transaction.$_accountId', {
      'tagIds': [_tagA, _tagB],
    });
    expect(encoded, contains(_tagA));
    expect(
      () => policy.encode('draft.transaction.$_accountId', {
        'tagIds': ['not-a-uuid'],
      }),
      throwsA(isA<ValidationFailure>()),
    );
  });
}
