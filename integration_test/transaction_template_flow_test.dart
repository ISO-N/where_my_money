import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:where_my_money/app/ledger_store.dart';
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/currency_review.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/models/transaction_attachment.dart';
import 'package:where_my_money/domain/models/transaction_draft.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/models/transaction_filter.dart';
import 'package:where_my_money/domain/models/transaction_template.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/domain/repositories/tag_repository.dart';
import 'package:where_my_money/domain/services/media_rules.dart';
import 'package:where_my_money/ui/features/ledger/view_models/template_application_controller.dart';

import '../test/support/controller_wiring.dart';

/// Real private root on the device, so native SQLite and files are exercised.
class _DevicePlatform implements LedgerPlatform {
  _DevicePlatform(this.root);

  final String root;

  @override
  Future<String> privateRootPath() async => root;

  @override
  Future<String> systemTimeZoneId() async => 'Asia/Shanghai';
}

class _NoPicker implements MediaPicker {
  @override
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages}) async =>
      const MediaPickResult(files: <PickedMediaFile>[]);

  @override
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  }) async => const MediaPickResult(files: <PickedMediaFile>[]);

  @override
  Future<List<PickedMediaFile>> recoverLostImages() async =>
      const <PickedMediaFile>[];
}

Uint8List _png({int padding = 32}) => Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  ...List<int>.filled(padding, 0x00),
]);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  late Directory root;
  late LedgerStore store;
  late int cnyAccount;
  late int usdAccount;
  late int groupId;
  late int groupChild;
  late int expenseCategory;
  late int incomeCategory;
  late int transferCategory;
  late int tagGroupId;
  late int tagId;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wmm_template_flow');
    store = await LedgerStore.open(
      platform: _DevicePlatform(root.path),
      picker: _NoPicker(),
    );
    cnyAccount = await store.accounts.createAccount(
      const AccountDraft(
        name: '集成现金',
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
    usdAccount = await store.accounts.createAccount(
      const AccountDraft(
        name: '集成美元',
        type: AccountType.checking,
        currencyCode: 'USD',
        groupId: null,
        builtinIconKey: 'bank',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    groupId = await store.accounts.createGroup(
      const AccountGroupDraft(name: '集成组', builtinIconKey: 'folder'),
    );
    groupChild = await store.accounts.createAccount(
      AccountDraft(
        name: '组内账户',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: groupId,
        builtinIconKey: 'wallet',
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    expenseCategory = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '餐饮',
        colorRgb: 0xFF6B22,
        builtinIconKey: 'food',
      ),
    );
    incomeCategory = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.income,
        parentId: null,
        name: '工资',
        colorRgb: 0x4CD964,
        builtinIconKey: 'wallet',
      ),
    );
    transferCategory = await store.categories.createCategory(
      const CategoryDraft(
        kind: TransactionKind.transfer,
        parentId: null,
        name: '转账',
        colorRgb: 0x2196F3,
        builtinIconKey: 'wallet',
      ),
    );
    tagGroupId = await store.tags.createGroup(
      const TagGroupDraft(name: '集成场景'),
    );
    tagId = await store.tags.createTag(
      TagDraft(groupId: tagGroupId, name: '集成标签'),
    );
  });

  tearDown(() async {
    await store.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  Future<int> expenseTemplate({
    String name = '早餐',
    int source = 0,
    Set<int> tagIds = const <int>{},
  }) {
    return store.templates.createTemplate(
      TransactionTemplateDraft(
        name: name,
        kind: TransactionKind.expense,
        sourceAccountId: source == 0 ? cnyAccount : source,
        sourceCurrency: CurrencyReview.of(store.currencies.require('CNY')),
        amountMinor: 1500,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: expenseCategory,
        note: '集成备注',
        tagIds: tagIds,
      ),
    );
  }

  Future<int> transferTemplate({String name = '跨境'}) {
    return store.templates.createTemplate(
      TransactionTemplateDraft(
        name: name,
        kind: TransactionKind.transfer,
        sourceAccountId: cnyAccount,
        sourceCurrency: CurrencyReview.of(store.currencies.require('CNY')),
        amountMinor: 7000,
        destinationAccountId: usdAccount,
        destinationCurrency: CurrencyReview.of(store.currencies.require('USD')),
        destinationAmountMinor: 1000,
        categoryId: transferCategory,
        note: '',
        tagIds: const <int>{},
      ),
    );
  }

  Future<int> templateCount() async {
    final row = await store.database
        .customSelect('SELECT COUNT(*) AS c FROM transaction_templates')
        .getSingle();
    return row.read<int>('c');
  }

  testWidgets('offline three kinds, ordering and hidden restore persist', (
    WidgetTester tester,
  ) async {
    final expense = await expenseTemplate(tagIds: <int>{tagId});
    final income = await store.templates.createTemplate(
      TransactionTemplateDraft(
        name: '工资模板',
        kind: TransactionKind.income,
        sourceAccountId: cnyAccount,
        sourceCurrency: CurrencyReview.of(store.currencies.require('CNY')),
        amountMinor: 500000,
        destinationAccountId: null,
        destinationCurrency: null,
        destinationAmountMinor: null,
        categoryId: incomeCategory,
        note: '',
        tagIds: const <int>{},
      ),
    );
    final transfer = await transferTemplate();

    final all = await store.templates.loadTemplates();
    expect(all.map((view) => view.template.id), <int>[
      expense,
      income,
      transfer,
    ]);
    expect(all.first.tags.single.id, tagId);
    expect(all.last.template.destinationAmountMinor, 1000);

    // Hide, see the visible subset, restore the same identity.
    await store.templates.setTemplateHidden(transfer, true);
    expect(
      (await store.templates.loadTemplates(includeHidden: false))
          .map((view) => view.template.id),
      <int>[expense, income],
    );
    expect(
      (await store.templates.findTemplate(transfer))!.template.hidden,
      isTrue,
    );
    await store.templates.setTemplateHidden(transfer, false);

    // Reorder the complete set, including a hidden entry, and reopen.
    await store.templates.setTemplateHidden(income, true);
    await store.templates.reorderTemplates(<int>[transfer, income, expense]);
    await store.close();
    store = await LedgerStore.open(
      platform: _DevicePlatform(root.path),
      picker: _NoPicker(),
    );
    final reopened = await store.templates.loadTemplates();
    expect(reopened.map((view) => view.template.id), <int>[
      transfer,
      income,
      expense,
    ]);
    expect(reopened[1].template.hidden, isTrue);
    expect(await templateCount(), 3);
  });

  testWidgets('cross currency prefill posts only after an explicit save', (
    WidgetTester tester,
  ) async {
    final templateId = await transferTemplate();
    final application = TemplateApplicationController(
      templates: store.templates,
      templateApplication: store.templateApplication,
      drafts: store.drafts,
      timeService: store.timeService,
    );
    final start = await application.start(templateId);
    expect(start.requiresDraftChoice, isFalse);
    expect(
      start.seed.destinationCurrency,
      CurrencyReview.of(store.currencies.require('USD')),
    );

    final form = newTransactionFormController(store);
    addTearDown(form.dispose);
    await form.load();
    await form.applyTemplateSeed(start.seed, occurredAt: application.now());
    expect(form.amountController.text, '70.00');
    expect(form.destinationAmountController.text, '10.00');
    // Applying alone never writes a transaction or changes a balance.
    expect(
      (await store.database
              .customSelect('SELECT COUNT(*) AS c FROM transactions')
              .getSingle())
          .read<int>('c'),
      0,
    );

    final saved = await form.save();
    expect(saved.succeeded, isTrue);
    final row = (await store.transactions.loadPage(
      filter: const TransactionFilter(),
    )).items.single;
    expect(row.record.kind, TransactionKind.transfer);
    expect(row.record.amountMinor, 7000);
    expect(row.record.destinationAmountMinor, 1000);
    expect(row.record.note, '');
    expect(
      await store.transactions.accountBalance(cnyAccount),
      BigInt.from(-7000),
    );
    expect(
      await store.transactions.accountBalance(usdAccount),
      BigInt.from(1000),
    );
    // The template keeps its own values.
    final template = await store.templates.findTemplate(templateId);
    expect(template!.template.amountMinor, 7000);
  });

  testWidgets('a pure template dependency blocks deletes and is navigable', (
    WidgetTester tester,
  ) async {
    await expenseTemplate(tagIds: <int>{tagId});
    // Account on the source side.
    final accountDependency = await store.accounts.accountTemplateDependencies(
      cnyAccount,
    );
    expect(accountDependency.totalCount, 1);
    expect(
      accountDependency.items.single.roles,
      contains(TemplateReferenceRole.sourceAccount),
    );
    // Transfer target side.
    final transferTemplateId = await transferTemplate();
    final destinationDependency = await store.accounts
        .accountTemplateDependencies(usdAccount);
    expect(destinationDependency.items.single.templateId, transferTemplateId);
    await expectLater(
      store.accounts.deleteAccount(usdAccount),
      throwsA(isA<LedgerFailure>()),
    );
    // Category and tag.
    expect(
      (await store.categories.categoryTemplateDependencies(expenseCategory))
          .totalCount,
      1,
    );
    expect((await store.tags.tagDependencies(tagId)).templates.totalCount, 1);
    await expectLater(
      store.categories.deleteCategory(expenseCategory),
      throwsA(isA<LedgerFailure>()),
    );
    await expectLater(
      store.tags.deleteTag(tagId),
      throwsA(isA<LedgerFailure>()),
    );
    // Group with one template only child keeps every member.
    await expenseTemplate(name: '组内模板', source: groupChild);
    expect(
      (await store.accounts.groupTemplateDependencies(groupId)).totalCount,
      1,
    );
    await expectLater(
      store.accounts.deleteGroup(groupId),
      throwsA(isA<LedgerFailure>()),
    );
    expect(await store.accounts.findGroup(groupId), isNotNull);
    expect(await store.accounts.findAccount(groupChild), isNotNull);
    // Only an explicit template change frees the references.
    for (final view in await store.templates.loadTemplates()) {
      await store.templates.deleteTemplate(view.template.id);
    }
    expect(await store.accounts.isCurrencyLocked(cnyAccount), isFalse);
    expect((await store.tags.tagDependencies(tagId)).isEmpty, isTrue);
  });

  testWidgets('the shared new draft answers continue, discard and cancel', (
    WidgetTester tester,
  ) async {
    final templateId = await expenseTemplate();
    final published = await _publishImage(root, store);
    await store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(
        DraftFormPayload(
          kind: TransactionKind.expense,
          amountText: '12.50',
          sourceAccountId: cnyAccount,
          categoryId: expenseCategory,
        ),
      ),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.published(published),
          ],
        ),
      ],
    );

    // Cancel keeps the draft and its image.
    var application = TemplateApplicationController(
      templates: store.templates,
      templateApplication: store.templateApplication,
      drafts: store.drafts,
      timeService: store.timeService,
    );
    var start = await application.start(templateId);
    expect(start.requiresDraftChoice, isTrue);
    var result = await application.choose(start, TemplateDraftChoice.cancel);
    expect(result.isCancelled, isTrue);
    final kept = await store.drafts.find(DraftSlot.newTransaction);
    expect(kept!.payload.form!.amountText, '12.50');
    expect(kept.imagesFor('').single.relativePath, published.relativePath);

    // Continue restores the old snapshot and mixes no template field.
    application = TemplateApplicationController(
      templates: store.templates,
      templateApplication: store.templateApplication,
      drafts: store.drafts,
      timeService: store.timeService,
    );
    start = await application.start(templateId);
    result = await application.choose(
      start,
      TemplateDraftChoice.continueOldDraft,
    );
    final form = newTransactionFormController(store);
    addTearDown(form.dispose);
    await form.load();
    await form.restoreDraft(result.draft!);
    expect(form.amountController.text, '12.50');
    expect(form.noteController.text, isNot('集成备注'));
    expect(form.attachmentCount, 1);

    // Discard removes only that slot, then prefill uses the current time.
    application = TemplateApplicationController(
      templates: store.templates,
      templateApplication: store.templateApplication,
      drafts: store.drafts,
      timeService: store.timeService,
    );
    start = await application.start(templateId);
    result = await application.choose(
      start,
      TemplateDraftChoice.discardAndApply,
    );
    expect(result.isReady, isTrue);
    expect(result.seed!.destinationAmountMinor, isNull);
    final afterDiscard = await store.drafts.find(DraftSlot.newTransaction);
    // With auto save on the prefilled copy may already be the next snapshot,
    // but the old amount must be gone either way.
    expect(
      afterDiscard == null || afterDiscard.payload.form?.amountText != '12.50',
      isTrue,
    );
    final second = newTransactionFormController(store);
    addTearDown(second.dispose);
    await second.load();
    await second.applyTemplateSeed(
      result.seed!,
      occurredAt: result.occurredAt!,
    );
    expect(second.amountController.text, '15.00');
    expect(second.noteController.text, '集成备注');
  });

  testWidgets('a prefilled entry keeps a restored image and saves it', (
    WidgetTester tester,
  ) async {
    final templateId = await expenseTemplate();
    final published = await _publishImage(root, store);
    final application = TemplateApplicationController(
      templates: store.templates,
      templateApplication: store.templateApplication,
      drafts: store.drafts,
      timeService: store.timeService,
    );
    final start = await application.start(templateId);

    // The stored draft carries one real image; restoring it keeps the file.
    await store.drafts.save(
      DraftSlot.newTransaction,
      TransactionDraftPayload.single(
        DraftFormPayload(
          kind: TransactionKind.expense,
          amountText: '12.50',
          sourceAccountId: cnyAccount,
          categoryId: expenseCategory,
        ),
      ),
      images: <DraftImages>[
        DraftImages(
          selections: <AttachmentSelection>[
            AttachmentSelection.published(published),
          ],
        ),
      ],
    );
    final draft = (await store.drafts.find(DraftSlot.newTransaction))!;
    final form = newTransactionFormController(store);
    addTearDown(form.dispose);
    await form.load();
    final report = await form.restoreDraft(draft);
    expect(report.hasProblems, isFalse);
    expect(form.attachmentCount, 1);

    // Prefilling keeps the current image: templates never store one.
    await form.applyTemplateSeed(start.seed, occurredAt: application.now());
    expect(form.attachmentCount, 1);
    expect(form.amountController.text, '15.00');

    final saved = await form.save();
    expect(saved.succeeded, isTrue);
    final item = (await store.transactions.loadPage(
      filter: const TransactionFilter(),
    )).items.single;
    expect(item.attachments.single.relativePath, published.relativePath);
    expect(await store.mediaFiles.exists(published.relativePath), isTrue);
    expect(item.referencesHiddenObject, isFalse);
    // Applying and saving the prefilled copy changed no reconciliation state.
    expect(
      (await store.database
          .customSelect(
            'SELECT review_from_ms FROM account_reconciliations '
            'WHERE account_id = ?',
            variables: <Variable<int>>[Variable<int>(cnyAccount)],
          )
          .getSingleOrNull()),
      isNull,
    );
  });

  testWidgets('a template applied to a backdated entry marks a review', (
    WidgetTester tester,
  ) async {
    final templateId = await expenseTemplate();
    await store.database.customStatement(
      'INSERT INTO account_reconciliations (account_id, confirmed_local_date, '
      'timezone_id, cutoff_at_ms, confirmed_at_ms, review_from_ms, '
      'state_revision) VALUES (?, ?, ?, ?, ?, NULL, ?)',
      <Object?>[
        cnyAccount,
        '2026-06-02',
        'Asia/Shanghai',
        1780500000000,
        1780500001000,
        1,
      ],
    );
    final application = TemplateApplicationController(
      templates: store.templates,
      templateApplication: store.templateApplication,
      drafts: store.drafts,
      timeService: store.timeService,
    );
    final start = await application.start(templateId);
    final form = newTransactionFormController(store);
    addTearDown(form.dispose);
    await form.load();
    final occurred = store.timeService.resolveLocal(
      wall: DateTime.utc(2026, 6, 1, 9),
      timezoneId: 'Asia/Shanghai',
    );
    await form.applyTemplateSeed(start.seed, occurredAt: occurred);
    // Application alone has not touched the reconciliation state.
    expect(
      (await store.database
              .customSelect(
                'SELECT review_from_ms FROM account_reconciliations '
                'WHERE account_id = ?',
                variables: <Variable<int>>[Variable<int>(cnyAccount)],
              )
              .getSingle())
          .readNullable<int>('review_from_ms'),
      isNull,
    );
    final saved = await form.save();
    expect(saved.succeeded, isTrue);
    final review = await store.database
        .customSelect(
          'SELECT review_from_ms FROM account_reconciliations '
          'WHERE account_id = ?',
          variables: <Variable<int>>[Variable<int>(cnyAccount)],
        )
        .getSingle();
    expect(review.readNullable<int>('review_from_ms'), occurred.occurredAtMs);
  });
}

/// Publishes one real PNG through the device media protocol.
Future<PublishedMediaFile> _publishImage(
  Directory root,
  LedgerStore store,
) async {
  final source = File(p.join(root.path, 'picked-receipt.png'));
  await source.writeAsBytes(_png());
  final staged = await store.mediaFiles.stage(
    PickedMediaFile(
      name: 'picked-receipt.png',
      path: source.path,
      byteSize: await source.length(),
    ),
    kind: MediaKind.receipt,
  );
  final batch = await store.media.publish(<PreparedMediaFile>[staged]);
  return batch.files.single;
}
