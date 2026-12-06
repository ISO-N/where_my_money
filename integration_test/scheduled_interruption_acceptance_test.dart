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
import 'package:where_my_money/domain/models/scheduled_transaction.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/time/ledger_time_service.dart';

/// `inject` blocks the write transaction and waits to be killed; `verify`
/// reopens the same device ledger and checks the recovered state.
const String _mode = String.fromEnvironment(
  'SCHEDULED_INTERRUPT_MODE',
  defaultValue: 'inject',
);

/// Stage of the scheduled pipeline the host interrupts.
const String _stage = String.fromEnvironment(
  'SCHEDULED_INTERRUPT_STAGE',
  defaultValue: 'scan-commit',
);

class _MutableTimeSource implements TimeSource {
  _MutableTimeSource(this.currentUtc);

  DateTime currentUtc;

  @override
  DateTime nowUtc() => currentUtc;

  @override
  String deviceTimeZoneId() => 'Asia/Shanghai';
}

int shanghaiMs(int year, int month, int day, int hour, int minute) {
  return DateTime.utc(year, month, day, hour - 8, minute).millisecondsSinceEpoch;
}

/// Blocks inside the write transaction until the host kills the process.
void _registerBarrier(
  Database raw, {
  required String markerPath,
  required String gatePath,
}) {
  raw.createFunction(
    functionName: 'wmm_scheduled_barrier',
    directOnly: false,
    // ignore: avoid_annotating_with_dynamic
    function: (SqliteArguments arguments) {
      File(markerPath).parent.createSync(recursive: true);
      File(markerPath).writeAsStringSync('ready');
      final gate = File(gatePath);
      final watch = Stopwatch()..start();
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

  testWidgets('scheduled interruption $_mode: $_stage', (
    WidgetTester tester,
  ) async {
    final platform = MethodChannelLedgerPlatform();
    final root = await platform.privateRootPath();
    final acceptanceDir = Directory(p.join(root, 'scheduled_acceptance'))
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
    final timeSource = _MutableTimeSource(DateTime.utc(2026, 1, 1, 1));
    final store = await LedgerStore.fromDatabase(
      database,
      timeSource: timeSource,
      platform: platform,
    );
    addTearDown(() async {
      if (!File(gatePath).existsSync()) {
        File(gatePath).writeAsStringSync('release');
      }
      await store.close();
    });

    final now = shanghaiMs(2026, 1, 3, 12, 0);

    Future<Map<String, int>> counts() async {
      final occurrences = await database
          .customSelect('SELECT COUNT(*) AS c FROM scheduled_occurrences')
          .getSingle();
      final posted = await database
          .customSelect(
            "SELECT COUNT(*) AS c FROM scheduled_occurrences WHERE status = 'posted'",
          )
          .getSingle();
      final pending = await database
          .customSelect(
            "SELECT COUNT(*) AS c FROM scheduled_occurrences WHERE status = 'pending'",
          )
          .getSingle();
      final transactions = await database
          .customSelect('SELECT COUNT(*) AS c FROM transactions')
          .getSingle();
      return <String, int>{
        'occurrences': occurrences.read<int>('c'),
        'posted': posted.read<int>('c'),
        'pending': pending.read<int>('c'),
        'transactions': transactions.read<int>('c'),
      };
    }

    Future<void> seed() async {
      final cny = store.currencies.require('CNY');
      final accountId = await store.accounts.createAccount(
        const AccountDraft(
          name: '中断计划账户',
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
          name: '中断计划分类',
          colorRgb: 0x112233,
          builtinIconKey: 'food',
        ),
      );
      await store.scheduledPlans.createPlan(
        ScheduledPlanInput(
          template: TransactionTemplateDraft(
            name: '中断计划',
            kind: TransactionKind.expense,
            sourceAccountId: accountId,
            sourceCurrency: CurrencyReview.of(cny),
            amountMinor: 1500,
            destinationAccountId: null,
            destinationCurrency: null,
            destinationAmountMinor: null,
            categoryId: categoryId,
            note: '',
            tagIds: const <int>{},
          ),
          timezoneId: 'Asia/Shanghai',
          startDate: DateTime.utc(2026, 1, 1),
          endDate: null,
          minuteOfDay: 9 * 60,
          frequency: ScheduledFrequency.daily,
        ),
      );
    }

    if (_mode == 'verify') {
      // Nothing is seeded again: the verify run only reads what the killed run
      // left behind, then completes the interrupted pipeline where allowed.
      final before = await counts();
      switch (_stage) {
        case 'scan-commit':
          // The blocked batch rolled back completely: no occurrence and an
          // unchanged cursor, so a fresh scan fills every day exactly once.
          expect(before['occurrences'], 0);
          expect(before['transactions'], 0);
          final rescanned = await store.scheduledOccurrences.scan(nowMs: now);
          expect(rescanned.createdCount, 3);
          final after = await counts();
          expect(after['occurrences'], 3);
          final unique = await database.customSelect(
            'SELECT COUNT(DISTINCT scheduled_local_date) AS c '
            'FROM scheduled_occurrences',
          ).getSingle();
          expect(unique.read<int>('c'), 3);
        case 'posting-transaction':
          // The posting transaction rolled back: no transaction row, the
          // occurrence is still pending and can be retried exactly once.
          expect(before['occurrences'], greaterThanOrEqualTo(1));
          expect(before['transactions'], 0);
          expect(before['pending'], greaterThanOrEqualTo(1));
          final posted = await store.scheduledOccurrences.postDue(nowMs: now);
          expect(posted.postedCount, before['pending']);
          final after = await counts();
          expect(after['transactions'], before['pending']);
          expect(after['pending'], 0);
        case 'before-feedback':
          // The commit already happened before the kill: the posted state and
          // its transaction exist and nothing is replayed on reopen.
          expect(before['occurrences'], greaterThanOrEqualTo(1));
          expect(before['transactions'], greaterThanOrEqualTo(1));
          expect(before['posted'], greaterThanOrEqualTo(1));
          final before2 = await counts();
          await store.scheduler.runOnce();
          final after = await counts();
          expect(after['transactions'], before2['transactions']);
          expect(after['occurrences'], before2['occurrences']);
        default:
          fail('Unknown SCHEDULED_INTERRUPT_STAGE: $_stage');
      }
      return;
    }

    await seed();
    switch (_stage) {
      case 'scan-commit':
        await database.customStatement(
          'CREATE TRIGGER wmm_barrier_scan BEFORE INSERT ON scheduled_occurrences '
          "WHEN NEW.scheduled_local_date = '2026-01-02' "
          "BEGIN SELECT wmm_scheduled_barrier('scan-commit'); END",
        );
        await store.scheduledOccurrences.scan(nowMs: now);
      case 'posting-transaction':
        await store.scheduledOccurrences.scan(nowMs: now);
        // Block at the last step of the posting transaction, after the
        // transaction row, its links and the account effects were written.
        await database.customStatement(
          'CREATE TRIGGER wmm_barrier_post BEFORE UPDATE ON scheduled_occurrences '
          "WHEN NEW.status = 'posted' "
          "BEGIN SELECT wmm_scheduled_barrier('posting-transaction'); END",
        );
        await store.scheduledOccurrences.postDue(nowMs: now);
      case 'before-feedback':
        await store.scheduledOccurrences.scan(nowMs: now);
        await store.scheduledOccurrences.postDue(nowMs: now);
        // Commit is complete; block here so the host kills before feedback.
        File(markerPath).writeAsStringSync('ready');
        final gate = File(gatePath);
        final watch = Stopwatch()..start();
        while (!gate.existsSync() &&
            watch.elapsed < const Duration(minutes: 3)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      default:
        fail('Unknown SCHEDULED_INTERRUPT_STAGE: $_stage');
    }
  });
}
