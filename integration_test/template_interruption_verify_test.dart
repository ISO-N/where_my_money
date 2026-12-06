import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';

/// Stage whose interrupted write is verified. Set with
/// `--dart-define=TEMPLATE_INTERRUPT_STAGE=<stage>`.
const String _stage = String.fromEnvironment(
  'TEMPLATE_INTERRUPT_STAGE',
  defaultValue: 'template-links',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  testWidgets('reopening the ledger after $_stage shows only complete state', (
    WidgetTester tester,
  ) async {
    final platform = MethodChannelLedgerPlatform();
    final root = await platform.privateRootPath();
    // The barrier file is written by the process that was really killed inside
    // the blocked write transaction, so it proves the interruption happened.
    final killEvidence = File(
      p.join(root, 'template_acceptance', '$_stage.barrier'),
    );
    expect(killEvidence.existsSync(), isTrue,
        reason: '强制终止前应存在可观测屏障文件');

    final store = await LedgerStore.open(platform: platform);
    addTearDown(store.close);
    final database = store.database;

    final version = await database
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.read<int>('user_version'), 6);
    final violations = await database
        .customSelect('PRAGMA foreign_key_check')
        .get();
    expect(violations, isEmpty);

    Future<int> count(String table) async {
      final row = await database
          .customSelect('SELECT COUNT(*) AS c FROM $table')
          .getSingle();
      return row.read<int>('c');
    }

    final draft = await store.drafts.find(DraftSlot.newTransaction);
    expect(draft, isNotNull, reason: '中断不得丢失既有草稿');
    expect(draft!.payload.form!.amountText, '99.00');

    final templates = await store.templates.loadTemplates();
    expect(templates, hasLength(greaterThanOrEqualTo(1)));
    for (final template in templates) {
      // Every committed template is complete: a positive amount, a category and
      // its own tag links; there is no half written row.
      expect(template.template.amountMinor, greaterThan(0));
      expect(template.template.categoryId, isNotNull);
    }

    switch (_stage) {
      case 'template-links':
        // Blocked while replacing links: the previous tag set and fields stay.
        final view = templates.single;
        expect(view.template.name, '中断模板');
        expect(view.template.amountMinor, 1500);
        expect(view.tags.map((tag) => tag.name), <String>['中断前标签']);
        expect(await count('template_tags'), 1);
      case 'template-order':
        expect(
          templates.map((view) => view.template.name),
          <String>['第一个', '第二个'],
        );
        expect(
          templates.map((view) => view.template.sortOrder),
          <int>[0, 1],
        );
      case 'transaction-commit':
        expect(await count('transactions'), 0);
        expect(await count('transaction_tags'), 0);
        final account = await store.accounts.findAccount(1);
        expect(account!.ledgerRevision, 0);
        expect(templates, hasLength(1));
      case 'before-feedback':
        // The commit finished before the feedback: exactly one full row, no
        // duplicate replay.
        expect(await count('transactions'), 1);
        final item = (await store.transactions.loadPage(
          filter: const TransactionFilter(),
        ))
            .items
            .single;
        expect(item.record.note, '已提交未反馈');
        expect(item.record.amountMinor, 2500);
        final account = await store.accounts.findAccount(1);
        expect(account!.balanceMinor, BigInt.from(-2500));
        expect(account.ledgerRevision, 1);
      default:
        fail('Unknown TEMPLATE_INTERRUPT_STAGE: $_stage');
    }
  });
}
