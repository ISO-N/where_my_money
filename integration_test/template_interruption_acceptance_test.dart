import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show Database, SqliteArguments;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/database/app_database.dart';
import 'package:where_my_money/data/database/ledger_database_opener.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_record.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';

/// The stage the host will interrupt. Set with
/// `--dart-define=TEMPLATE_INTERRUPT_STAGE=<stage>`.
const String _stage = String.fromEnvironment(
  'TEMPLATE_INTERRUPT_STAGE',
  defaultValue: 'template-links',
);

/// Registers a SQLite function that publishes a barrier and waits for the host
/// to kill the application.
///
/// The function runs inside the blocked write transaction, so the kill happens
/// exactly while the template, order or transaction commit is in flight.
void _registerBarrier(
  Database raw, {
  required String markerPath,
  required String gatePath,
}) {
  raw.createFunction(
    functionName: 'wmm_barrier',
    // Triggers may only call functions that are not direct-only.
    directOnly: false,
    function: (SqliteArguments arguments) {
    final marker = File(markerPath);
    marker.parent.createSync(recursive: true);
    marker.writeAsStringSync('ready');
    final gate = File(gatePath);
    final watch = Stopwatch()..start();
    // The host kills the process; the timeout only avoids hanging forever when
    // run manually without a host.
    while (!gate.existsSync() && watch.elapsed < const Duration(minutes: 3)) {
      sleep(const Duration(milliseconds: 50));
    }
      return null;
    },
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  testWidgets('template interruption barrier: $_stage', (
    WidgetTester tester,
  ) async {
    final platform = MethodChannelLedgerPlatform();
    final root = await platform.privateRootPath();
    final acceptanceDir = Directory(p.join(root, 'template_acceptance'))
      ..createSync(recursive: true);
    final markerPath = p.join(acceptanceDir.path, '$_stage.barrier');
    final gatePath = p.join(acceptanceDir.path, '$_stage.gate');
    final ledgerFile = File(p.join(root, LedgerDatabaseOpener.fileName));

    final database = AppDatabase(
      NativeDatabase.createInBackground(
        ledgerFile,
        setup: (Database raw) {
          raw.execute('PRAGMA foreign_keys = ON');
          raw.execute('PRAGMA busy_timeout = 5000');
          raw.execute('PRAGMA journal_mode = WAL');
          raw.execute('PRAGMA synchronous = FULL');
          _registerBarrier(
            raw,
            markerPath: markerPath,
            gatePath: gatePath,
          );
        },
      ),
    );
    final timeSource = PlatformTimeSource(
      platform: platform,
      initialTimeZoneId: await platform.systemTimeZoneId(),
    );
    final store = await LedgerStore.fromDatabase(
      database,
      timeSource: timeSource,
      platform: platform,
    );
    addTearDown(() async {
      if (gatePath.isNotEmpty && !File(gatePath).existsSync()) {
        File(gatePath).writeAsStringSync('release');
      }
      await store.close();
    });

    final cny = store.currencies.require('CNY');
    final accountId = await store.accounts.createAccount(
      const AccountDraft(
        name: '中断账户',
        type: AccountType.checking,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final categoryId = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '中断分类',
        colorRgb: 0x112233,
        builtinIconKey: 'food',
      ),
    );
    final groupId = await store.tags.createGroup(
      const TagGroupDraft(name: '中断组'),
    );
    final preTag = await store.tags.createTag(
      TagDraft(groupId: groupId, name: '中断前标签'),
    );
    final postTag = await store.tags.createTag(
      TagDraft(groupId: groupId, name: '中断后标签'),
    );
    // A resumable draft that every stage must keep untouched.
    await store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(
        const DraftFormPayload(amountText: '99.00'),
      ),
    );

    Future<int> createTemplate({
      String name = '中断模板',
      Set<int> tagIds = const <int>{},
    }) {
      return store.templates.createTemplate(
        TransactionTemplateDraft(
          name: name,
          kind: TransactionKind.expense,
          sourceAccountId: accountId,
          sourceCurrency: CurrencyReview.of(cny),
          amountMinor: 1500,
          destinationAccountId: null,
          destinationCurrency: null,
          destinationAmountMinor: null,
          categoryId: categoryId,
          note: '',
          tagIds: tagIds,
        ),
      );
    }

    switch (_stage) {
      case 'template-links':
        final templateId = await createTemplate(tagIds: <int>{preTag});
        await database.customStatement(
          'CREATE TRIGGER wmm_barrier_template_links '
          'BEFORE INSERT ON template_tags '
          "BEGIN SELECT wmm_barrier('template-links'); END",
        );
        await store.templates.updateTemplate(
          templateId,
          TransactionTemplateDraft(
            name: '中断后名称',
            kind: TransactionKind.expense,
            sourceAccountId: accountId,
            sourceCurrency: CurrencyReview.of(cny),
            amountMinor: 9999,
            destinationAccountId: null,
            destinationCurrency: null,
            destinationAmountMinor: null,
            categoryId: categoryId,
            note: '中断后备注',
            tagIds: <int>{postTag},
          ),
        );
      case 'template-order':
        await createTemplate(name: '第一个');
        await createTemplate(name: '第二个');
        await database.customStatement(
          'CREATE TRIGGER wmm_barrier_template_order '
          'BEFORE UPDATE ON transaction_templates '
          "WHEN NEW.sort_order = 0 "
          "BEGIN SELECT wmm_barrier('template-order'); END",
        );
        await store.templates.reorderTemplates(<int>[2, 1]);
      case 'transaction-commit':
        final templateId = await createTemplate();
        await database.customStatement(
          'CREATE TRIGGER wmm_barrier_transaction_commit '
          'BEFORE INSERT ON transaction_tags '
          "BEGIN SELECT wmm_barrier('transaction-commit'); END",
        );
        await store.transactions.createTransaction(
          TransactionInput(
            kind: TransactionKind.expense,
            sourceAccountId: accountId,
            destinationAccountId: null,
            amountMinor: 1500,
            destinationAmountMinor: null,
            categoryId: categoryId,
            occurredAt: store.timeService.deviceNow(),
            note: '中断流水',
            isOpeningBalance: false,
            tagIds: <int>{preTag},
          ),
        );
        expect(templateId, greaterThan(0));
      case 'before-feedback':
        await createTemplate();
        await store.transactions.createTransaction(
          TransactionInput(
            kind: TransactionKind.expense,
            sourceAccountId: accountId,
            destinationAccountId: null,
            amountMinor: 2500,
            destinationAmountMinor: null,
            categoryId: categoryId,
            occurredAt: store.timeService.deviceNow(),
            note: '已提交未反馈',
            isOpeningBalance: false,
            tagIds: const <int>{},
          ),
        );
        // Commit is complete; block here so the host kills before feedback.
        File(markerPath).writeAsStringSync('ready');
        final gate = File(gatePath);
        final watch = Stopwatch()..start();
        while (!gate.existsSync() &&
            watch.elapsed < const Duration(minutes: 3)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      default:
        fail('Unknown TEMPLATE_INTERRUPT_STAGE: $_stage');
    }
  });
}
