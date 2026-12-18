import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/data/local/app_database.dart' show AppDatabase;
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/transaction_query.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_editor_controller.dart';
import 'package:where_my_money/presentation/features/transactions/transaction_providers.dart';

import '../support/accounting_harness.dart';
import '../support/ledger_harness.dart';

EditorRequest request({
  String? id,
  String? draft,
  String? account,
  TransactionKind? kind,
}) => (id: id, draftId: draft, accountId: account, kind: kind);
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  late AccountingHarness h;
  late ProviderContainer scope;
  setUp(() async {
    h = AccountingHarness();
    await h.initialize();
    success(await h.ledger.settings.set('ledger.timezone', 'Etc/UTC'));
    scope = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(h.ledger.db),
        clockProvider.overrideWithValue(h.ledger.clock),
      ],
    );
  });
  tearDown(() async {
    scope.dispose();
    await h.ledger.close();
  });
  Future<TransactionEditorController> open(EditorRequest req) async {
    final sub = scope.listen(transactionEditorProvider(req), (_, _) {});
    addTearDown(sub.close);
    return scope.read(transactionEditorProvider(req).future);
  }

  Future<List<Account>> accounts() => h.ledger.accountReads.list();
  Future<void> fill(
    TransactionEditorController e, {
    String amount = '12.34',
    String note = '',
  }) async {
    e.change(() {
      e.kind = TransactionKind.income;
      e.accountId = h.accounts[0];
      e.categoryId = h.categories[TransactionKind.income];
      e.amount = amount;
      e.note = note;
    }, await accounts());
    await e.flush();
  }

  test('serialized autosave and double submit use fixed ID, atomic draft tombstone and preference update', () async {
    final e = await open(request());
    final id = e.id;
    await fill(e);
    e.change(() => e.note = 'newest', await accounts());
    await e.flush();
    expect(
      (await h.ledger.settings.get(e.draftKey))!.value,
      containsPair('note', 'newest'),
    );
    final results = await Future.wait([
      e.submit(await accounts()),
      e.submit(await accounts()),
    ]);
    expect(results.whereType<Object>(), hasLength(1));
    expect((await h.read(id)).details.amountMinor, 1234);
    expect((await h.balances())[0], 101234);
    expect(await h.ledger.count('transactions'), 5);
    expect(await h.ledger.settings.get(e.draftKey), isNull);
    final draft = (await h.ledger.uow.run(
      (tx) => tx.settings(includeDeleted: true),
    )).singleWhere((s) => s.key == e.draftKey);
    expect(draft.metadata.deletedAt, (await h.read(id)).metadata.updatedAt);
    expect(
      (await h.ledger.settings.get('entry.preferences'))!.value,
      containsPair('accountId', h.accounts[0]),
    );
    expect(await e.submit(await accounts()), isNull);
  });

  test('third decimal stays a string draft and never writes a fact', () async {
    final e = await open(request());
    await fill(e, amount: '1.234');
    expect(await e.submit(await accounts()), isNull);
    expect(e.error, isA<ValidationFailure>());
    expect(
      (await h.ledger.settings.get(e.draftKey))!.value,
      containsPair('amount', '1.234'),
    );
    expect(await h.ledger.count('transactions'), 4);
  });

  test('container reconstruction restores full draft and discard makes only a tombstone', () async {
    final e = await open(request());
    await fill(e, amount: '-3.00', note: '草稿');
    final id = e.id;
    expect(await e.leave(keep: true), isTrue);
    scope.dispose();
    scope = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(h.ledger.db)],
    );
    final restored = await open(request(draft: id));
    expect(restored.id, id);
    expect(restored.amount, '-3.00');
    expect(restored.note, '草稿');
    expect(await restored.leave(keep: false), isTrue);
    expect(await h.ledger.settings.get(restored.draftKey), isNull);
    expect(await h.ledger.count('transactions'), 4);
  });

  test('invalid hidden recent references safely fall back and require a new selection', () async {
    final a = (await h.ledger.accountReads.get(h.accounts[0]))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: a.id,
          expectedRevision: Revision(1),
          details: AccountDetails(
            name: a.details.name,
            currencyCode: 'CNY',
            isHidden: true,
          ),
        ),
      ),
    );
    success(
      await h.ledger.settings.set('entry.preferences', {
        'recentKind': 'income',
        'accountId': a.id,
        'categoryId': h.ledger.ids.generate().value,
      }),
    );
    final e = await open(request());
    expect(e.accountId, isNull);
    expect(e.categoryId, isNull);
    expect(e.notice, isNotNull);
    expect(
      e.selectableAccounts(await accounts()).any((a) => a.details.isHidden),
      isFalse,
    );
  });

  test('editor retains old revision and opening editor changes only amount through AccountService', () async {
    final command = h.command(h.details());
    success(await h.service.create(command));
    final e = await open(request(id: command.id));
    success(
      await h.service.update(command.id, Revision(1), h.details(amount: 200)),
    );
    e.change(() => e.amount = '3', await accounts());
    expect(await e.submit(await accounts()), isNull);
    expect(e.error, isA<RevisionConflict>());
    final o = (await h.ledger.uow.run((tx) => tx.opening(h.accounts[0])))!;
    final opening = await open(request(id: o.metadata.id));
    opening.change(() => opening.amount = '500', await accounts());
    expect(await opening.submit(await accounts()), isNotNull);
    final changed = await h.read(o.metadata.id);
    expect(changed.details.occurredAt, o.occurredAt);
    expect(changed.creationHash, o.creationHash);
    expect((await h.read(command.id)).details.amountMinor, 200);
  });

  test('feed uses compound cursors and monthly original currency totals exclude opening and transfers', () async {
    for (var i = 0; i < 25; i++) {
      success(
        await h.service.create(h.command(h.details(amount: 100, time: 20000))),
      );
    }
    success(
      await h.service.create(h.command(h.details(source: 1, amount: -50))),
    );
    success(
      await h.service.create(
        h.command(h.details(kind: TransactionKind.transfer)),
      ),
    );
    final sub = scope.listen(transactionFeedProvider(null), (_, _) {});
    addTearDown(sub.close);
    final first = await scope.read(transactionFeedProvider(null).future);
    expect(first.rows, hasLength(20));
    expect(first.hasMore, isTrue);
    expect(first.totals['1970-01 CNY']!.income, BigInt.from(2500));
    expect(first.totals['1970-01 USD']!.income, BigInt.from(-50));
    scope.read(feedOptionsProvider(null).notifier).more();
    final all = await scope.read(transactionFeedProvider(null).future);
    expect(all.rows, hasLength(31));
    expect(all.rows.map((r) => r.id).toSet(), hasLength(31));
  });

  test('feed filters transfer once for two accounts, literal keyword and currency amount side', () async {
    final note = '%/_${String.fromCharCode(92)}中文${String.fromCharCode(10)}换行';
    final command = h.command(
      h.details(kind: TransactionKind.transfer, note: note),
    );
    success(await h.service.create(command));
    scope
        .read(feedOptionsProvider(null).notifier)
        .filter(
          TransactionQuery(
            accountIds: h.accounts.take(2).toSet(),
            amount: OriginalAmountRange(
              currencyCode: 'USD',
              minMinor: 14,
              maxMinor: 14,
              transferSide: TransferAmountSide.target,
            ),
            noteKeyword: note,
          ),
        );
    final sub = scope.listen(transactionFeedProvider(null), (_, _) {});
    addTearDown(sub.close);
    final feed = await scope.read(transactionFeedProvider(null).future);
    expect(feed.rows.map((r) => r.id), [command.id]);
    expect(feed.totals, isEmpty);
  });

  test('preference write failure never converts a committed transaction into a retry', () async {
    await h.ledger.db.customStatement(
      "CREATE TEMP TRIGGER fail_pref BEFORE INSERT ON app_settings WHEN NEW.setting_key = 'entry.preferences' BEGIN SELECT RAISE(ABORT, 'preference failure'); END",
    );
    final e = await open(request());
    await fill(e);
    expect(await e.submit(await accounts()), isNotNull);
    expect(e.done, isTrue);
    expect(e.notice, contains('交易已提交'));
    expect(await e.submit(await accounts()), isNull);
    expect(await h.ledger.count('transactions'), 5);
  });

  test(
    'storage fault locks ambiguous form and retry reuses the fixed command ID',
    () async {
      await h.ledger.db.customStatement(
        "CREATE TEMP TRIGGER fail_tx AFTER INSERT ON transactions WHEN NEW.kind <> 'opening' BEGIN SELECT RAISE(ABORT, 'commit failure'); END",
      );
      final e = await open(request());
      await fill(e);
      expect(await e.submit(await accounts()), isNull);
      expect(e.uncertain, isTrue);
      e.change(() => e.amount = '999', await accounts());
      expect(e.amount, '12.34');
      await h.ledger.db.customStatement('DROP TRIGGER fail_tx');
      final receipt = await e.submit(await accounts());
      expect(receipt!.id, e.id);
      expect((await h.read(e.id)).details.amountMinor, 1234);
      expect(await h.ledger.count('transactions'), 5);
    },
  );

  test(
    'real background file draft survives close reopen and is submitted once',
    () async {
      await h.ledger.close();
      final directory = await Directory.systemTemp.createTemp('m2b_draft_');
      final file = File('${directory.path}/ledger.sqlite');
      String? id;
      try {
        for (var pass = 0; pass < 2; pass++) {
          final ledger = LedgerHarness(AppDatabase.file(file));
          final container = ProviderContainer(
            overrides: [
              appDatabaseProvider.overrideWithValue(ledger.db),
              clockProvider.overrideWithValue(ledger.clock),
            ],
          );
          try {
            if (pass == 0) {
              success(
                await ledger.bootstrap.createNewLedger(
                  const CreateLedger(
                    timezone: 'Etc/UTC',
                    firstAccount: CreateAccountWithOpening(
                      details: AccountDetails(
                        name: 'wallet',
                        currencyCode: 'CNY',
                      ),
                      occurredAt: 1,
                    ),
                  ),
                ),
              );
            }
            final req = request(draft: id);
            final sub = container.listen(
              transactionEditorProvider(req),
              (_, _) {},
            );
            final e = await container.read(
              transactionEditorProvider(req).future,
            );
            final rows = await ledger.accountReads.list();
            if (pass == 0) {
              id = e.id;
              final category = (await ledger.categoryReads.list()).singleWhere(
                (c) => c.details.kind.name == 'expense' && c.details.level == 2,
              );
              e.change(() {
                e.kind = TransactionKind.expense;
                e.accountId = rows.single.id;
                e.categoryId = category.id;
                e.amount = '6.78';
                e.note = '持久草稿';
              }, rows);
              await e.flush();
            } else {
              expect(e.amount, '6.78');
              expect(await e.submit(rows), isNotNull);
              expect(await ledger.settings.get(e.draftKey), isNull);
            }
            sub.close();
          } finally {
            container.dispose();
            await ledger.close();
          }
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
}
