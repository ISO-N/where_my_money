import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/text/name_normalizer.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/entities/import_config.dart';
import 'package:where_my_money/domain/entities/import_models.dart';
import 'package:where_my_money/domain/entities/logical_transaction.dart';
import 'package:where_my_money/domain/services/import_format_parser.dart';
import 'package:where_my_money/domain/services/transaction_service.dart';
import 'package:where_my_money/domain/value_objects/account_operation_commands.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';
import 'package:where_my_money/domain/value_objects/revision.dart';
import 'package:where_my_money/domain/value_objects/tag_commands.dart';
import 'package:where_my_money/domain/value_objects/transaction_batch_commands.dart';

import '../support/import_harness.dart';
import '../support/ledger_harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late ImportHarness h;

  setUp(() async {
    h = ImportHarness();
    await h.initialize();
  });

  tearDown(() => h.dispose());

  test('opening equality and source-id conflicts block until rows are explicitly excluded', () async {
    final openingAt = DateTime.utc(2026, 6, 1, 4).millisecondsSinceEpoch;
    await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 10000,
      openingTime: openingAt,
    );
    await h.createCategoryPath('日常', '餐饮');
    final csv = _wmmCsv([
      _wmmExpense(
        id: '01900000-0000-7000-8000-000000000010',
        occurredAt: DateTime.utc(2026, 6, 1, 3, 59, 59),
        note: '早于期初',
      ),
      _wmmExpense(
        id: '01900000-0000-7000-8000-000000000011',
        occurredAt: DateTime.utc(2026, 6, 1, 4),
        note: '等于期初',
      ),
      _wmmExpense(
        id: '01900000-0000-7000-8000-000000000012',
        occurredAt: DateTime.utc(2026, 6, 1, 4, 0, 1),
        note: '重复来源一',
      ),
      _wmmExpense(
        id: '01900000-0000-7000-8000-000000000012',
        occurredAt: DateTime.utc(2026, 6, 1, 4, 0, 2),
        note: '重复来源二',
      ),
    ]);
    final document = await h.parseText('conflict.csv', csv);
    final suggestion = success(await h.importer.suggestMapping(document));
    final initial = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    expect(initial.summary.blocked, 4);
    expect(
      initial.rows[0].issues.map((issue) => issue.code),
      contains('opening_boundary'),
    );
    expect(
      initial.rows[1].issues.map((issue) => issue.code),
      contains('opening_boundary'),
    );
    expect(
      initial.rows[2].issues.map((issue) => issue.code),
      contains('source_identity_conflict'),
    );

    final resolved = suggestion.mapping.copyWith(
      excludedRowKeys: {
        initial.rows[0].rowKey,
        initial.rows[1].rowKey,
        initial.rows[3].rowKey,
      },
    );
    final ready = success(await h.importer.preflight(document, resolved));
    expect(ready.summary.excluded, 3);
    expect(ready.summary.readyCreate, 1);
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: resolved,
          expectedPlanToken: ready.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(1));
    expect(await h.ledger.count('transactions'), 2);
  });

  test('all five edit scopes use shared boundaries and transfers use the later reconciliation watermark', () async {
    final cny = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 10000,
      openingTime: 1000,
    );
    final usd = await h.ledger.createAccount(
      name: '美元账户',
      currency: 'USD',
      amount: 10000,
      openingTime: 1000,
    );
    await h.createCategoryPath('日常', '餐饮');
    await h.createCategoryPath('转账', '换汇', kind: CategoryKind.transfer);
    final csv = _ezCsv([
      _ezRow(
        time: '2026-06-01 12:00:00',
        type: 'Expense',
        parent: '日常',
        child: '餐饮',
        account: '现金',
        currency: 'CNY',
        amount: '10.00',
        note: '旧交易',
      ),
      _ezRow(
        time: '2026-12-18 12:01:00',
        type: 'Expense',
        parent: '日常',
        child: '餐饮',
        account: '现金',
        currency: 'CNY',
        amount: '11.00',
        note: '今日交易',
      ),
      _ezRow(
        time: '2026-12-18 12:25:00',
        type: 'Transfer',
        parent: '转账',
        child: '换汇',
        account: '现金',
        currency: 'CNY',
        amount: '500.00',
        account2: '美元账户',
        currency2: 'USD',
        amount2: '70.00',
        note: '较晚水位前',
      ),
      _ezRow(
        time: '2026-12-18 12:35:00',
        type: 'Transfer',
        parent: '转账',
        child: '换汇',
        account: '现金',
        currency: 'CNY',
        amount: '600.00',
        account2: '美元账户',
        currency2: 'USD',
        amount2: '84.00',
        note: '较晚水位后',
      ),
    ]);
    final document = await h.parseText('scope.csv', csv);
    final suggestion = success(await h.importer.suggestMapping(document));
    await _setSetting(h, 'edit_scope', 'all');
    final all = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    expect(all.summary.readyCreate, 4);

    for (final scope in [
      'today_or_later',
      'last_7_days_or_later',
      'this_month_or_later',
    ]) {
      await _updateSetting(h, 'edit_scope', scope);
      final report = success(
        await h.importer.preflight(document, suggestion.mapping),
      );
      expect(report.rows[0].action, ImportRowAction.blocked, reason: scope);
      expect(
        report.rows[0].issues.map((issue) => issue.code),
        contains('edit_scope'),
        reason: scope,
      );
      expect(report.rows[1].action, ImportRowAction.readyCreate, reason: scope);
    }

    final cnyWatermark = DateTime.utc(
      2026,
      12,
      18,
      4,
      20,
    ).millisecondsSinceEpoch;
    final usdWatermark = DateTime.utc(
      2026,
      12,
      18,
      4,
      30,
    ).millisecondsSinceEpoch;
    await h.ledger.uow.run((tx) async {
      for (final (id, watermark) in [
        (cny, cnyWatermark),
        (usd, usdWatermark),
      ]) {
        final account = (await tx.account(id))!;
        await tx.updateAccountReconciledUntil(
          account,
          watermark,
          Revision(account.metadata.revision),
          tx.prepareMutation([account.metadata]),
        );
      }
    });
    await _updateSetting(h, 'edit_scope', 'last_reconciled_time_or_later');
    final reconciled = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    expect(reconciled.rows[0].action, ImportRowAction.blocked);
    expect(reconciled.rows[1].action, ImportRowAction.blocked);
    expect(reconciled.rows[2].action, ImportRowAction.blocked);
    expect(
      reconciled.rows[2].issues.map((issue) => issue.code),
      contains('edit_scope'),
    );
    expect(reconciled.rows[3].action, ImportRowAction.readyCreate);
  });

  test(
    'hidden, deleted and cross-currency targets are blocked precisely',
    () async {
      await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 1000);
      final usd = await h.ledger.createAccount(
        name: '美元账户',
        currency: 'USD',
        amount: 1000,
      );
      final hidden = await h.ledger.createAccount(
        name: '隐藏账户',
        currency: 'CNY',
        amount: 1000,
      );
      final deleted = await h.ledger.createAccount(
        name: '已删账户',
        currency: 'CNY',
        amount: 1000,
      );
      final deletedAccount = (await h.ledger.uow.run(
        (tx) => tx.account(deleted),
      ))!;
      success(
        await h.ledger.accounts.delete(
          deleted,
          Revision(deletedAccount.metadata.revision),
        ),
      );
      final hiddenAccount = (await h.ledger.uow.run(
        (tx) => tx.account(hidden),
      ))!;
      success(
        await h.ledger.accounts.update(
          UpdateAccount(
            id: hidden,
            expectedRevision: Revision(hiddenAccount.metadata.revision),
            details: const AccountDetails(
              name: '隐藏账户',
              currencyCode: 'CNY',
              isHidden: true,
            ),
          ),
        ),
      );
      final root = await h.ledger.createCategory('日常');
      final category = await h.ledger.createCategory('餐饮', parent: root);
      final hiddenCategory = await h.ledger.createCategory(
        '隐藏分类',
        parent: root,
      );
      final hiddenCategoryRow = (await h.ledger.uow.run(
        (tx) => tx.category(hiddenCategory),
      ))!;
      success(
        await h.ledger.categories.update(
          UpdateCategory(
            id: hiddenCategory,
            expectedRevision: Revision(hiddenCategoryRow.metadata.revision),
            details: CategoryDetails(
              name: '隐藏分类',
              kind: CategoryKind.expense,
              parentId: root,
              isHidden: true,
            ),
          ),
        ),
      );
      final deletedCategory = await h.ledger.createCategory(
        '已删分类',
        parent: root,
      );
      final deletedCategoryRow = (await h.ledger.uow.run(
        (tx) => tx.category(deletedCategory),
      ))!;
      success(
        await h.ledger.categories.delete(
          deletedCategory,
          Revision(deletedCategoryRow.metadata.revision),
        ),
      );
      final hiddenTag = await h.ledger.createTag('隐藏标签');
      final hiddenTagRow = (await h.ledger.uow.run((tx) => tx.tag(hiddenTag)))!;
      success(
        await h.ledger.tags.setHidden(
          SetTagHidden(
            id: hiddenTag,
            expectedRevision: Revision(hiddenTagRow.metadata.revision),
            hidden: true,
          ),
        ),
      );
      final deletedTag = await h.ledger.createTag('已删标签');
      final deletedTagRow = (await h.ledger.uow.run(
        (tx) => tx.tag(deletedTag),
      ))!;
      success(
        await h.ledger.tags.delete(
          deletedTag,
          Revision(deletedTagRow.metadata.revision),
        ),
      );
      final document = await h.parseText(
        'targets.csv',
        _ezCsv([
          _ezRow(
            time: '2026-06-01 12:00:00',
            type: 'Expense',
            parent: '日常',
            child: '餐饮',
            account: '现金',
            currency: 'CNY',
            amount: '10.00',
            tags: '隐藏标签',
            note: '目标校验',
          ),
        ]),
      );
      final suggestion = success(await h.importer.suggestMapping(document));
      final accountKey = ImportScenarioKey.account('现金', 'CNY');
      final categoryKey = ImportScenarioKey.category(
        ImportRowKind.expense,
        '日常',
        '餐饮',
      );
      final tagKey = ImportScenarioKey.tag('隐藏标签');

      Future<List<String>> issueCodes(ImportMapping mapping) async {
        final report = success(await h.importer.preflight(document, mapping));
        return report.rows.single.issues.map((issue) => issue.code).toList();
      }

      expect(
        await issueCodes(
          suggestion.mapping.copyWith(accountMappings: {accountKey: hidden}),
        ),
        contains('account_hidden'),
      );
      expect(
        await issueCodes(
          suggestion.mapping.copyWith(accountMappings: {accountKey: deleted}),
        ),
        contains('account_deleted'),
      );
      expect(
        await issueCodes(
          suggestion.mapping.copyWith(accountMappings: {accountKey: usd}),
        ),
        contains('currency_mismatch'),
      );
      expect(
        await issueCodes(
          suggestion.mapping.copyWith(
            categoryMappings: {categoryKey: hiddenCategory},
          ),
        ),
        contains('invalid_category_target'),
      );
      expect(
        await issueCodes(
          suggestion.mapping.copyWith(
            categoryMappings: {categoryKey: deletedCategory},
          ),
        ),
        contains('invalid_category_target'),
      );
      expect(
        await issueCodes(
          suggestion.mapping.copyWith(tagMappings: {tagKey: hiddenTag}),
        ),
        contains('tag_hidden'),
      );
      expect(
        await issueCodes(
          suggestion.mapping.copyWith(
            tagMappings: {...suggestion.mapping.tagMappings}..remove(tagKey),
            newTags: {tagKey: '隐藏标签'},
          ),
        ),
        contains('new_tag_name_conflict'),
      );
      expect(
        await issueCodes(
          suggestion.mapping.copyWith(tagMappings: {tagKey: deletedTag}),
        ),
        contains('tag_missing'),
      );
      expect(category, isNotEmpty);
    },
  );

  test('custom CSV approvals create new account/category/tag atomically and presets survive target invalidation', () async {
    await h.ledger.createAccount(name: '现有现金', currency: 'CNY', amount: 1000);
    final root = await h.ledger.createCategory('日常');
    final config = ImportCustomCsvConfig(
      delimiter: ';',
      columns: const ImportCustomColumns(
        date: '日期',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
        category: '一级',
        subCategory: '二级',
        tags: '标签',
        note: '备注',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
      timezone: 'Asia/Shanghai',
    )..validate();
    final document = await h.parseText(
      'custom.csv',
      [
        '日期;类型;账户;币种;金额;一级;二级;标签;备注',
        '2026-06-01 12:00:00;支出;新账户;CNY;12.34;日常;新分类;新标签;自定义导入',
      ].join('\n'),
      customConfig: config,
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final accountKey = ImportScenarioKey.account('新账户', 'CNY');
    final categoryKey = ImportScenarioKey.category(
      ImportRowKind.expense,
      '日常',
      '新分类',
    );
    final tagKey = ImportScenarioKey.tag('新标签');
    var mapping = suggestion.mapping.copyWith(
      timezoneConfirmed: true,
      accountMappings: {...suggestion.mapping.accountMappings}
        ..remove(accountKey),
      newAccounts: {
        accountKey: ImportNewAccountSpec(
          key: accountKey,
          name: '新账户',
          currencyCode: 'CNY',
          accountType: ImportAccountType.cash,
          nature: ImportAccountNature.asset,
          openingOccurredAt: 1000,
          openingAmountMinor: 500,
          openingUtcOffsetMinutes: 480,
        ),
      },
      categoryMappings: {...suggestion.mapping.categoryMappings}
        ..remove(categoryKey),
      newCategories: {
        categoryKey: ImportNewCategorySpec(
          key: categoryKey,
          name: '新分类',
          kind: CategoryKind.expense,
          parentId: root,
        ),
      },
      tagMappings: {...suggestion.mapping.tagMappings}..remove(tagKey),
      newTags: {tagKey: '新标签'},
    );
    final ready = success(await h.importer.preflight(document, mapping));
    expect(ready.rows.single.action, ImportRowAction.readyCreate);
    final preset = success(
      await h.presets.create(
        name: '我的自定义账单',
        sourceFormat: ImportSourceFormat.customCsv,
        config: ImportPresetPayload(
          sourceFormat: ImportSourceFormat.customCsv,
          customConfig: config,
          mapping: mapping,
          timezone: 'Asia/Shanghai',
          dstPolicy: ImportDstPolicy.ask,
        ).toJson(),
      ),
    );
    final duplicate = await h.presets.create(
      name: '我的自定义账单',
      sourceFormat: ImportSourceFormat.customCsv,
      config: ImportPresetPayload(
        sourceFormat: ImportSourceFormat.customCsv,
        customConfig: config,
        mapping: mapping,
        timezone: 'Asia/Shanghai',
        dstPolicy: ImportDstPolicy.ask,
      ).toJson(),
    );
    expect(failure(duplicate), isA<ValidationFailure>());
    final invalidConfig = await h.presets.create(
      name: '坏配置',
      sourceFormat: ImportSourceFormat.customCsv,
      config: {'schemaVersion': 1},
    );
    expect(failure(invalidConfig), isA<ValidationFailure>());
    final formatMismatch = await h.presets.create(
      name: '错格式',
      sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
      config: ImportPresetPayload(
        sourceFormat: ImportSourceFormat.customCsv,
        customConfig: config,
        mapping: mapping,
        timezone: 'Asia/Shanghai',
        dstPolicy: ImportDstPolicy.ask,
      ).toJson(),
    );
    expect(failure(formatMismatch), isA<ValidationFailure>());
    final loadedPreset = success(await h.presets.get(preset.id));
    final payload = ImportPresetPayload.fromJson(loadedPreset!.config);
    expect(payload.customConfig!.delimiter, ';');
    expect(payload.mapping.newAccounts, contains(accountKey));

    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: mapping,
          expectedPlanToken: ready.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(1));
    final account = (await h.ledger.accountReads.list()).singleWhere(
      (row) => row.details.name == '新账户',
    );
    final categories = await h.ledger.categoryReads.list();
    final createdCategory = categories.singleWhere(
      (row) => row.details.name == '新分类',
    );
    final createdTag = (await h.ledger.tagReads.list()).singleWhere(
      (row) => row.details.name == '新标签',
    );
    final reuseMapping = mapping.copyWith(
      accountMappings: {accountKey: account.id},
      newAccounts: const {},
      categoryMappings: {categoryKey: createdCategory.id},
      newCategories: const {},
      tagMappings: {tagKey: createdTag.id},
      newTags: const {},
    );
    final reusePayload = ImportPresetPayload(
      sourceFormat: ImportSourceFormat.customCsv,
      customConfig: config,
      mapping: reuseMapping,
      timezone: 'Asia/Shanghai',
      dstPolicy: ImportDstPolicy.ask,
    );
    final reusePreset = success(
      await h.presets.update(
        id: preset.id,
        expectedRevision: preset.metadata.revision,
        name: '我的自定义账单',
        sourceFormat: ImportSourceFormat.customCsv,
        config: reusePayload.toJson(),
      ),
    );

    final accountRow = (await h.ledger.uow.run(
      (tx) => tx.account(account.id),
    ))!;
    success(
      await h.ledger.accounts.update(
        UpdateAccount(
          id: account.id,
          expectedRevision: Revision(accountRow.metadata.revision),
          details: AccountDetails(
            name: account.details.name,
            currencyCode: account.details.currencyCode,
            isHidden: true,
          ),
        ),
      ),
    );
    mapping = ImportPresetPayload.fromJson(reusePreset.config).mapping;
    final nextDocument = await h.parseText(
      'custom-next.csv',
      [
        '日期;类型;账户;币种;金额;一级;二级;标签;备注',
        '2026-06-03 12:00:00;支出;新账户;CNY;23.45;日常;新分类;新标签;预设复用',
      ].join('\n'),
      customConfig: config,
    );
    final degraded = success(
      await h.importer.suggestMapping(nextDocument, baseMapping: mapping),
    );
    final accountNeed = degraded.needs.singleWhere(
      (need) => need.kind == 'account' && need.sourceKey == accountKey,
    );
    expect(accountNeed.detail, contains('隐藏'));
    final blocked = success(
      await h.importer.preflight(nextDocument, degraded.mapping),
    );
    expect(
      blocked.rows.single.issues.map((issue) => issue.code),
      contains('account_hidden'),
    );
    final updated = success(
      await h.presets.update(
        id: preset.id,
        expectedRevision: reusePreset.metadata.revision,
        name: '我的自定义账单 2',
        sourceFormat: ImportSourceFormat.customCsv,
        config: reusePayload.toJson(),
      ),
    );
    expect(updated.name, '我的自定义账单 2');
    success(
      await h.presets.delete(
        id: preset.id,
        expectedRevision: updated.metadata.revision,
      ),
    );
    expect(success(await h.presets.list()), isEmpty);
    final recreatedPreset = success(
      await h.presets.create(
        name: '我的自定义账单 2',
        sourceFormat: ImportSourceFormat.customCsv,
        config: reusePayload.toJson(),
      ),
    );
    final revertPreview = success(
      await h.importer.previewRevert(committed.batch.id),
    );
    expect(revertPreview.canRevert, isTrue);
    success(
      await h.importer.revert(
        ImportRevertCommand(
          batchId: committed.batch.id,
          expectedBatchRevision: committed.batch.metadata.revision,
          expectedTransactionRevisions:
              revertPreview.expectedTransactionRevisions,
        ),
      ),
    );
    expect(
      (await h.ledger.uow.run(
        (tx) => tx.transaction(committed.createdTransactionIds.single),
      ))!.metadata.isDeleted,
      isTrue,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.account(account.id)))!
          .metadata
          .isDeleted,
      isFalse,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.category(createdCategory.id)))!
          .metadata
          .isDeleted,
      isFalse,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.tag(createdTag.id)))!
          .metadata
          .isDeleted,
      isFalse,
    );
    expect(
      success(await h.presets.get(recreatedPreset.id))!.metadata.isDeleted,
      isFalse,
    );
    expect(
      (await h.ledger.uow.run((tx) => tx.projection(account.id)))!.balanceMinor,
      500,
    );
  });

  test(
    'ezBookkeeping Balance Modification is blocked until explicitly excluded',
    () async {
      await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 1000);
      await h.createCategoryPath('日常', '餐饮');
      final document = await h.parseText(
        'balance-mod.csv',
        _ezCsv([
          _ezRow(
            time: '2026-06-01 12:00:00',
            type: 'Balance Modification',
            parent: '',
            child: '',
            account: '现金',
            currency: 'CNY',
            amount: '100.00',
            note: '余额调整',
          ),
          _ezRow(
            time: '2026-06-02 12:00:00',
            type: 'Expense',
            parent: '日常',
            child: '餐饮',
            account: '现金',
            currency: 'CNY',
            amount: '10.00',
            note: '正常消费',
          ),
        ]),
      );
      final suggestion = success(await h.importer.suggestMapping(document));
      final blocked = success(
        await h.importer.preflight(document, suggestion.mapping),
      );
      expect(blocked.rows[0].action, ImportRowAction.blocked);
      expect(
        blocked.rows[0].issues.map((issue) => issue.code),
        contains('unsupported_balance_modification'),
      );
      final excluded = suggestion.mapping.copyWith(
        excludedRowKeys: {blocked.rows[0].rowKey},
      );
      final ready = success(await h.importer.preflight(document, excluded));
      expect(ready.summary.excluded, 1);
      expect(ready.summary.readyCreate, 1);
      success(
        await h.importer.commit(
          ImportCommitCommand(
            document: document,
            mapping: excluded,
            expectedPlanToken: ready.planToken,
            batchId: h.ledger.ids.generate().value,
          ),
        ),
      );
      expect(await h.ledger.count('transactions'), 2);
    },
  );

  test('signed refunds update balances in the correct direction and negative transfers block in preflight', () async {
    final cny = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
      openingTime: 4000,
    );
    await h.ledger.createAccount(
      name: '美元账户',
      currency: 'USD',
      amount: 10000,
      openingTime: 4000,
    );
    await h.createCategoryPath('日常', '餐饮');
    await h.createCategoryPath('收入', '冲销', kind: CategoryKind.income);
    await h.createCategoryPath('转账', '换汇', kind: CategoryKind.transfer);
    final document = await h.parseText(
      'refunds.csv',
      _ezCsv([
        _ezRow(
          time: '2026-06-01 12:00:00',
          type: 'Expense',
          parent: '日常',
          child: '餐饮',
          account: '现金',
          currency: 'CNY',
          amount: '20.00',
          note: '正常支出',
        ),
        _ezRow(
          time: '2026-06-01 12:01:00',
          type: 'Expense',
          parent: '日常',
          child: '餐饮',
          account: '现金',
          currency: 'CNY',
          amount: '-5.00',
          note: '退款',
        ),
        _ezRow(
          time: '2026-06-01 12:02:00',
          type: 'Income',
          parent: '收入',
          child: '冲销',
          account: '现金',
          currency: 'CNY',
          amount: '10.00',
          note: '正常收入',
        ),
        _ezRow(
          time: '2026-06-01 12:03:00',
          type: 'Income',
          parent: '收入',
          child: '冲销',
          account: '现金',
          currency: 'CNY',
          amount: '-3.00',
          note: '收入冲销',
        ),
        _ezRow(
          time: '2026-06-01 12:04:00',
          type: 'Transfer',
          parent: '转账',
          child: '换汇',
          account: '现金',
          currency: 'CNY',
          amount: '-50.00',
          note: '负转账',
          account2: '美元账户',
          currency2: 'USD',
          amount2: '7.00',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final initial = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    expect(
      initial.rows
          .take(4)
          .every((row) => row.action == ImportRowAction.readyCreate),
      isTrue,
    );
    expect(initial.rows[4].action, ImportRowAction.blocked);
    expect(
      initial.rows[4].issues.map((issue) => issue.code),
      contains('negative_transfer_amount'),
    );
    final mapping = suggestion.mapping.copyWith(
      excludedRowKeys: {initial.rows[4].rowKey},
    );
    final ready = success(await h.importer.preflight(document, mapping));
    expect(ready.summary.readyCreate, 4);
    success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: mapping,
          expectedPlanToken: ready.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    final snapshot = await h.ledger.uow.run((tx) => tx.auditSnapshot());
    final imported = snapshot.transactions
        .where((row) => row.details.kind != TransactionKind.opening)
        .toList();
    expect(imported.map((row) => row.details.amountMinor).toSet(), {
      2000,
      -500,
      1000,
      -300,
    });
    expect(
      (await h.ledger.uow.run((tx) => tx.projection(cny)))!.balanceMinor,
      99200,
    );
  });

  test('duplicate strong source IDs in one file stay blocked even when already linked', () async {
    await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 100000);
    await h.createCategoryPath('日常', '餐饮');
    final sourceId = '01900000-0000-7000-8000-0000000000a1';
    final seed = await h.parseText(
      'seed-source-id.csv',
      _wmmCsv([
        _wmmExpense(
          id: sourceId,
          occurredAt: DateTime.utc(2026, 6, 1, 4),
          note: '首次导入',
        ),
      ]),
    );
    final seedSuggestion = success(await h.importer.suggestMapping(seed));
    final seedReady = success(
      await h.importer.preflight(seed, seedSuggestion.mapping),
    );
    success(
      await h.importer.commit(
        ImportCommitCommand(
          document: seed,
          mapping: seedSuggestion.mapping,
          expectedPlanToken: seedReady.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );

    final duplicate = await h.parseText(
      'duplicate-linked-id.csv',
      _wmmCsv([
        _wmmExpense(
          id: sourceId,
          occurredAt: DateTime.utc(2026, 6, 2, 4),
          note: '冲突一',
        ),
        _wmmExpense(
          id: sourceId,
          occurredAt: DateTime.utc(2026, 6, 2, 5),
          note: '冲突二',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(duplicate));
    final blocked = success(
      await h.importer.preflight(duplicate, suggestion.mapping),
    );
    expect(blocked.summary.definiteDuplicates, 0);
    expect(blocked.summary.blocked, 2);
    for (final row in blocked.rows) {
      expect(
        row.issues.map((issue) => issue.code),
        contains('source_identity_conflict'),
      );
    }
    final resolved = suggestion.mapping.copyWith(
      excludedRowKeys: {blocked.rows[1].rowKey},
    );
    final ready = success(await h.importer.preflight(duplicate, resolved));
    expect(ready.summary.definiteDuplicates, 1);
    expect(ready.summary.blocked, 0);
  });

  test(
    'simultaneously approved root and child categories commit atomically',
    () async {
      await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 100000);
      final document = await h.parseText(
        'new-category-tree.csv',
        _ezCsv([
          _ezRow(
            time: '2026-06-01 12:00:00',
            type: 'Expense',
            parent: '新父类',
            child: '新子类',
            account: '现金',
            currency: 'CNY',
            amount: '15.00',
            note: '父子分类',
          ),
        ]),
      );
      final suggestion = success(await h.importer.suggestMapping(document));
      final childKey = ImportScenarioKey.category(
        ImportRowKind.expense,
        '新父类',
        '新子类',
      );
      final parentKey = 'new-parent:expense:${nameKey('新父类')}';
      final mapping = suggestion.mapping.copyWith(
        categoryMappings: {...suggestion.mapping.categoryMappings}
          ..remove(childKey),
        newCategories: {
          parentKey: ImportNewCategorySpec(
            key: parentKey,
            name: '新父类',
            kind: CategoryKind.expense,
          ),
          childKey: ImportNewCategorySpec(
            key: childKey,
            name: '新子类',
            kind: CategoryKind.expense,
            newParentKey: parentKey,
          ),
        },
      );
      final ready = success(await h.importer.preflight(document, mapping));
      expect(ready.rows.single.action, ImportRowAction.readyCreate);
      final result = success(
        await h.importer.commit(
          ImportCommitCommand(
            document: document,
            mapping: mapping,
            expectedPlanToken: ready.planToken,
            batchId: h.ledger.ids.generate().value,
          ),
        ),
      );
      expect(result.createdTransactionIds, hasLength(1));
      final categories = await h.ledger.categoryReads.list();
      final parent = categories.singleWhere((row) => row.details.name == '新父类');
      final child = categories.singleWhere((row) => row.details.name == '新子类');
      expect(parent.details.level, 1);
      expect(child.details.level, 2);
      expect(child.details.parentId, parent.id);
      final transaction = (await h.ledger.uow.run(
        (tx) => tx.transaction(result.createdTransactionIds.single),
      ))!;
      expect(transaction.details.categoryId, child.id);
    },
  );

  test(
    'new account, category and tag name conflicts are blocked in preflight',
    () async {
      await h.ledger.createAccount(
        name: '现有现金',
        currency: 'CNY',
        amount: 10000,
      );
      final root = await h.ledger.createCategory('日常');
      final document = await h.parseText(
        'new-conflicts.csv',
        _ezCsv([
          _ezRow(
            time: '2026-06-01 12:00:00',
            type: 'Expense',
            parent: '日常',
            child: '来源甲',
            account: '同名钱包',
            currency: 'CNY',
            amount: '10.00',
            tags: '来源标签A',
            note: '冲突行一',
          ),
          _ezRow(
            time: '2026-06-01 12:01:00',
            type: 'Expense',
            parent: '日常',
            child: '来源乙',
            account: '同名钱包',
            currency: 'USD',
            amount: '2.00',
            tags: '来源标签B',
            note: '冲突行二',
          ),
        ]),
      );
      final suggestion = success(await h.importer.suggestMapping(document));
      final cnyKey = ImportScenarioKey.account('同名钱包', 'CNY');
      final usdKey = ImportScenarioKey.account('同名钱包', 'USD');
      final categoryA = ImportScenarioKey.category(
        ImportRowKind.expense,
        '日常',
        '来源甲',
      );
      final categoryB = ImportScenarioKey.category(
        ImportRowKind.expense,
        '日常',
        '来源乙',
      );
      final tagA = ImportScenarioKey.tag('来源标签A');
      final tagB = ImportScenarioKey.tag('来源标签B');
      final mapping = suggestion.mapping.copyWith(
        accountMappings: {...suggestion.mapping.accountMappings}
          ..remove(cnyKey)
          ..remove(usdKey),
        newAccounts: {
          cnyKey: ImportNewAccountSpec(
            key: cnyKey,
            name: '同名钱包',
            currencyCode: 'CNY',
            accountType: ImportAccountType.cash,
            nature: ImportAccountNature.asset,
            openingOccurredAt: 1000,
            openingAmountMinor: 0,
            openingUtcOffsetMinutes: 480,
          ),
          usdKey: ImportNewAccountSpec(
            key: usdKey,
            name: '同名钱包',
            currencyCode: 'USD',
            accountType: ImportAccountType.cash,
            nature: ImportAccountNature.asset,
            openingOccurredAt: 1000,
            openingAmountMinor: 0,
            openingUtcOffsetMinutes: 480,
          ),
        },
        categoryMappings: {...suggestion.mapping.categoryMappings}
          ..remove(categoryA)
          ..remove(categoryB),
        newCategories: {
          categoryA: ImportNewCategorySpec(
            key: categoryA,
            name: '合并分类',
            kind: CategoryKind.expense,
            parentId: root,
          ),
          categoryB: ImportNewCategorySpec(
            key: categoryB,
            name: '合并分类',
            kind: CategoryKind.expense,
            parentId: root,
          ),
        },
        tagMappings: {...suggestion.mapping.tagMappings}
          ..remove(tagA)
          ..remove(tagB),
        newTags: {tagA: '合并标签', tagB: '合并标签'},
      );
      final blocked = success(await h.importer.preflight(document, mapping));
      expect(blocked.summary.blocked, 2);
      for (final row in blocked.rows) {
        final codes = row.issues.map((issue) => issue.code);
        expect(codes, contains('new_account_name_conflict'));
        expect(codes, contains('new_category_name_conflict'));
        expect(codes, contains('new_tag_name_conflict'));
      }
      expect(await h.ledger.count('accounts'), 1);
      expect(await h.ledger.count('transaction_categories'), 1);
      expect(await h.ledger.count('tags'), 0);
      expect(await h.ledger.count('transactions'), 1);
    },
  );

  test('custom CSV timezone override resolves DST and is stored in compact batch metadata', () async {
    final accountId = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
    );
    await h.createCategoryPath('日常', '餐饮');
    final config = ImportCustomCsvConfig(
      delimiter: ';',
      columns: const ImportCustomColumns(
        date: '日期',
        type: '类型',
        account: '账户',
        currency: '币种',
        amount: '金额',
        category: '一级分类',
        subCategory: '二级分类',
      ),
      dateTimeFormat: ImportDateTimePattern.ymdHms,
    )..validate();
    final document = await h.parseText(
      'timezone-override.csv',
      [
        '日期;类型;账户;币种;金额;一级分类;二级分类',
        '2026-11-01 01:30:00;支出;现金;CNY;10.00;日常;餐饮',
      ].join('\n'),
      customConfig: config,
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final missingTimezone = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    expect(
      missingTimezone.rows.single.issues.map((issue) => issue.code),
      contains('timezone_required'),
    );
    final mapping = suggestion.mapping.copyWith(
      timezoneOverride: 'America/New_York',
      timezoneConfirmed: true,
      dstPolicy: ImportDstPolicy.later,
    );
    final ready = success(await h.importer.preflight(document, mapping));
    expect(ready.rows.single.action, ImportRowAction.readyCreate);
    final result = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: mapping,
          expectedPlanToken: ready.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(result.batch.sourceTimezone, 'America/New_York');
    expect(result.batch.configurationJson.runes.length, lessThan(4096));
    expect(result.batch.configurationJson, contains('preflightToken'));
    expect(result.batch.configurationJson, isNot(contains('现金')));
    final transaction = (await h.ledger.uow.run(
      (tx) => tx.transaction(result.createdTransactionIds.single),
    ))!;
    expect(
      transaction.details.occurredAt,
      DateTime.utc(2026, 11, 1, 6, 30).millisecondsSinceEpoch,
    );
    expect(transaction.details.utcOffsetMinutes, -300);
    expect(
      (await h.ledger.uow.run((tx) => tx.projection(accountId)))!.balanceMinor,
      99000,
    );
  });

  test('a transfer whose two sides resolve to the same new account is blocked in preflight', () async {
    await h.createCategoryPath('转账', '内部', kind: CategoryKind.transfer);
    final document = await h.parseText(
      'same-new-account.csv',
      _ezCsv([
        _ezRow(
          time: '2026-06-01 12:00:00',
          type: 'Transfer',
          parent: '转账',
          child: '内部',
          account: '新钱包',
          currency: 'CNY',
          amount: '10.00',
          note: '同账户转账',
          account2: '新钱包',
          currency2: 'CNY',
          amount2: '10.00',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final accountKey = ImportScenarioKey.account('新钱包', 'CNY');
    final mapping = suggestion.mapping.copyWith(
      accountMappings: {...suggestion.mapping.accountMappings}
        ..remove(accountKey),
      newAccounts: {
        accountKey: ImportNewAccountSpec(
          key: accountKey,
          name: '新钱包',
          currencyCode: 'CNY',
          accountType: ImportAccountType.cash,
          nature: ImportAccountNature.asset,
          openingOccurredAt: 1000,
          openingAmountMinor: 0,
          openingUtcOffsetMinutes: 480,
        ),
      },
    );
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.rows.single.action, ImportRowAction.blocked);
    expect(
      report.rows.single.issues.map((issue) => issue.code),
      contains('same_account_transfer'),
    );
    expect(await h.ledger.count('accounts'), 0);
    expect(await h.ledger.count('transactions'), 0);
  });

  test(
    'preflight rejects aggregate balances beyond signed int64 before commit',
    () async {
      final accountId = await h.ledger.createAccount(
        name: '现金',
        currency: 'CNY',
        amount: 100,
      );
      await h.createCategoryPath('收入', '其他', kind: CategoryKind.income);
      await h.ledger.db.customStatement(
        'UPDATE account_balance_projections SET balance_minor = ? WHERE account_id = ?',
        [9223372036854775707, accountId],
      );
      final document = await h.parseText(
        'balance-overflow.csv',
        _ezCsv([
          _ezRow(
            time: '2026-06-01 12:00:00',
            type: 'Income',
            parent: '收入',
            child: '其他',
            account: '现金',
            currency: 'CNY',
            amount: '20.00',
            note: '触发溢出',
          ),
        ]),
      );
      final suggestion = success(await h.importer.suggestMapping(document));
      final report = success(
        await h.importer.preflight(document, suggestion.mapping),
      );
      expect(report.canCommit, isFalse);
      expect(
        report.globalIssues.map((issue) => issue.code),
        contains('balance_overflow'),
      );
      expect(await h.ledger.count('import_batches'), 0);
      expect(await h.ledger.count('transactions'), 1);
    },
  );

  test('malformed reused strong source row is blocked instead of classified as a definite duplicate', () async {
    await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 100000);
    await h.createCategoryPath('日常', '餐饮');
    final sourceId = '01900000-0000-7000-8000-0000000000b1';
    final seed = await h.parseText(
      'seed-malformed-check.csv',
      _wmmCsv([
        _wmmExpense(
          id: sourceId,
          occurredAt: DateTime.utc(2026, 6, 1, 4),
          note: '首次有效导入',
        ),
      ]),
    );
    final seedSuggestion = success(await h.importer.suggestMapping(seed));
    final seedReady = success(
      await h.importer.preflight(seed, seedSuggestion.mapping),
    );
    success(
      await h.importer.commit(
        ImportCommitCommand(
          document: seed,
          mapping: seedSuggestion.mapping,
          expectedPlanToken: seedReady.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );

    final malformed = await h.parseText(
      'reused-malformed.csv',
      _wmmCsv([
        _wmmExpense(
          id: sourceId,
          occurredAt: DateTime.utc(2026, 6, 2, 4),
          note: '金额自相矛盾',
          amountMinor: '1000',
          amount: '20.00',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(malformed));
    final report = success(
      await h.importer.preflight(malformed, suggestion.mapping),
    );
    expect(report.summary.definiteDuplicates, 0);
    expect(report.summary.blocked, 1);
    expect(
      report.rows.single.issues.map((issue) => issue.code),
      contains('amount_mismatch'),
    );
  });

  test('ambiguous new category parent declarations block preflight and invalid preset configs', () async {
    await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 100000);
    final root = await h.ledger.createCategory('日常');
    final child = await h.ledger.createCategory('餐饮', parent: root);
    final document = await h.parseText(
      'ambiguous-parent.csv',
      _ezCsv([
        _ezRow(
          time: '2026-06-01 12:00:00',
          type: 'Expense',
          parent: '日常',
          child: '餐饮',
          account: '现金',
          currency: 'CNY',
          amount: '10.00',
          note: '父配置冲突',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final categoryKey = ImportScenarioKey.category(
      ImportRowKind.expense,
      '日常',
      '餐饮',
    );
    final mapping = suggestion.mapping.copyWith(
      categoryMappings: {...suggestion.mapping.categoryMappings}
        ..remove(categoryKey),
      newCategories: {
        categoryKey: ImportNewCategorySpec(
          key: categoryKey,
          name: '新分类',
          kind: CategoryKind.expense,
          parentId: root,
          newParentKey: 'new-parent:expense:日常',
        ),
      },
    );
    final report = success(await h.importer.preflight(document, mapping));
    expect(report.rows.single.action, ImportRowAction.blocked);
    expect(
      report.rows.single.issues.map((issue) => issue.code),
      contains('invalid_new_category'),
    );
    final presetResult = await h.presets.create(
      name: '冲突父类预设',
      sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
      config: ImportPresetPayload(
        sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
        customConfig: null,
        mapping: mapping,
        timezone: 'Asia/Shanghai',
        dstPolicy: ImportDstPolicy.ask,
      ).toJson(),
    );
    expect(failure(presetResult), isA<ValidationFailure>());
    expect(child, isNotEmpty);
  });

  test('manual delete, batch delete, and account clear soft-delete imported source links', () async {
    final accountId = await h.ledger.createAccount(
      name: '现金',
      currency: 'CNY',
      amount: 100000,
    );
    await h.createCategoryPath('日常', '餐饮');
    final document = await h.parseText(
      'link-cleanup.csv',
      _ezCsv([
        _ezRow(
          time: '2026-06-01 12:00:00',
          type: 'Expense',
          parent: '日常',
          child: '餐饮',
          account: '现金',
          currency: 'CNY',
          amount: '10.00',
          note: '手动删除',
        ),
        _ezRow(
          time: '2026-06-01 12:01:00',
          type: 'Expense',
          parent: '日常',
          child: '餐饮',
          account: '现金',
          currency: 'CNY',
          amount: '11.00',
          note: '批量删除',
        ),
        _ezRow(
          time: '2026-06-01 12:02:00',
          type: 'Expense',
          parent: '日常',
          child: '餐饮',
          account: '现金',
          currency: 'CNY',
          amount: '12.00',
          note: '账户清理',
        ),
      ]),
    );
    final suggestion = success(await h.importer.suggestMapping(document));
    final ready = success(
      await h.importer.preflight(document, suggestion.mapping),
    );
    final committed = success(
      await h.importer.commit(
        ImportCommitCommand(
          document: document,
          mapping: suggestion.mapping,
          expectedPlanToken: ready.planToken,
          batchId: h.ledger.ids.generate().value,
        ),
      ),
    );
    expect(committed.createdTransactionIds, hasLength(3));
    final service = TransactionService(h.ledger.uow, ids: h.ledger.ids);
    final first = committed.createdTransactionIds[0];
    final second = committed.createdTransactionIds[1];
    final third = committed.createdTransactionIds[2];
    success(await service.delete(first, Revision(1)));
    success(
      await service.batchDelete(
        BatchDeleteTransactions(expectedRevisions: {second: Revision(1)}),
      ),
    );
    final preview = await h.ledger.accounts.inspectClear(accountId);
    expect(preview.expectedTransactionRevisions.keys, [third]);
    success(
      await h.ledger.accounts.clearTransactions(
        ClearAccountTransactions(
          accountId: accountId,
          expectedAccountRevision: Revision(preview.account.metadata.revision),
          expectedTransactionRevisions: preview.expectedTransactionRevisions,
        ),
      ),
    );
    final liveLinks = await h.ledger.uow.run(
      (tx) => tx.importLinksForBatch(committed.batch.id),
    );
    expect(liveLinks, isEmpty);
    final stored = await h.ledger.db
        .customSelect(
          'SELECT deleted_at FROM transaction_import_links ORDER BY deleted_at',
        )
        .get();
    expect(stored, hasLength(3));
    expect(
      stored.every((row) => row.readNullable<int>('deleted_at') != null),
      isTrue,
    );
    final audit = await h.ledger.uow.run((tx) => tx.auditSnapshot());
    expect(audit.issues.where((issue) => !issue.repairable), isEmpty);
  });

  test(
    'preset with a deleted new-category parent is highlighted during mapping',
    () async {
      await h.ledger.createAccount(name: '现金', currency: 'CNY', amount: 100000);
      final root = await h.ledger.createCategory('旧父类');
      final document = await h.parseText(
        'stale-parent.csv',
        _ezCsv([
          _ezRow(
            time: '2026-06-01 12:00:00',
            type: 'Expense',
            parent: '旧父类',
            child: '新子类',
            account: '现金',
            currency: 'CNY',
            amount: '10.00',
            tags: '旧标签',
            note: '父类失效',
          ),
        ]),
      );
      final accountKey = ImportScenarioKey.account('现金', 'CNY');
      final key = ImportScenarioKey.category(
        ImportRowKind.expense,
        '旧父类',
        '新子类',
      );
      final tagKey = ImportScenarioKey.tag('旧标签');
      final suggestion = success(await h.importer.suggestMapping(document));
      final mapping = suggestion.mapping.copyWith(
        timezoneOverride: 'Asia/Shanghai',
        timezoneConfirmed: true,
        accountMappings: {...suggestion.mapping.accountMappings}
          ..remove(accountKey),
        newAccounts: {
          accountKey: ImportNewAccountSpec(
            key: accountKey,
            name: '现金',
            currencyCode: 'CNY',
            accountType: ImportAccountType.cash,
            nature: ImportAccountNature.asset,
            openingOccurredAt: 0,
            openingAmountMinor: 0,
            openingUtcOffsetMinutes: 480,
          ),
        },
        categoryMappings: {...suggestion.mapping.categoryMappings}..remove(key),
        newCategories: {
          key: ImportNewCategorySpec(
            key: key,
            name: '新子类',
            kind: CategoryKind.expense,
            parentId: root,
          ),
        },
        tagMappings: {...suggestion.mapping.tagMappings}..remove(tagKey),
        newTags: {tagKey: '旧标签'},
      );
      final preset = success(
        await h.presets.create(
          name: '父类失效预设',
          sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
          config: ImportPresetPayload(
            sourceFormat: ImportSourceFormat.ezBookkeepingCsv,
            customConfig: null,
            mapping: mapping,
            timezone: 'Asia/Shanghai',
            dstPolicy: ImportDstPolicy.ask,
          ).toJson(),
        ),
      );
      final rootRow = (await h.ledger.uow.run((tx) => tx.category(root)))!;
      success(
        await h.ledger.categories.delete(
          root,
          Revision(rootRow.metadata.revision),
        ),
      );
      await h.ledger.createTag('旧标签');
      final loaded = ImportPresetPayload.fromJson(preset.config).mapping;
      final degraded = success(
        await h.importer.suggestMapping(document, baseMapping: loaded),
      );
      final need = degraded.needs.singleWhere(
        (item) => item.kind == 'category' && item.sourceKey == key,
      );
      expect(need.detail, contains('已删除'));
      final accountNeed = degraded.needs.singleWhere(
        (item) => item.kind == 'account' && item.sourceKey == accountKey,
      );
      expect(accountNeed.detail, contains('重名'));
      final tagNeed = degraded.needs.singleWhere(
        (item) => item.kind == 'tag' && item.sourceKey == tagKey,
      );
      expect(tagNeed.detail, contains('已存在'));
    },
  );
}

Future<void> _setSetting(ImportHarness h, String key, Object? value) async {
  success(await h.ledger.settings.set(key, value));
}

Future<void> _updateSetting(ImportHarness h, String key, Object? value) async {
  final current = (await h.ledger.settings.get(key))!;
  success(
    await h.ledger.settings.set(
      key,
      value,
      expectedRevision: Revision(current.metadata.revision),
    ),
  );
}

String _ezCsv(List<List<String>> rows) => [
  ezBookkeepingCsvHeader.join(','),
  ...rows.map((row) => row.map(_csvField).join(',')),
].join('\n');

List<String> _ezRow({
  required String time,
  required String type,
  required String parent,
  required String child,
  required String account,
  required String currency,
  required String amount,
  required String note,
  String account2 = '',
  String currency2 = '',
  String amount2 = '',
  String tags = '',
}) => [
  time,
  '+08:00',
  type,
  parent,
  child,
  account,
  currency,
  amount,
  account2,
  currency2,
  amount2,
  '',
  tags,
  note,
];

String _csvField(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _wmmCsv(List<List<String>> rows) => [
  'schema_version,transaction_id,kind,occurred_at_utc,ledger_timezone,'
      'account_id,account_name,currency,amount_minor,amount,'
      'counter_account_id,counter_account_name,counter_currency,'
      'counter_amount_minor,counter_amount,category_id,category_path,'
      'note,created_at_utc,updated_at_utc,revision',
  ...rows.map((row) => row.map(_csvField).join(',')),
].join('\n');

List<String> _wmmExpense({
  required String id,
  required DateTime occurredAt,
  required String note,
  String amountMinor = '1000',
  String amount = '10.00',
}) => [
  '1',
  id,
  'expense',
  occurredAt.toUtc().toIso8601String(),
  'Asia/Shanghai',
  '01900000-0000-7000-8000-000000000099',
  '现金',
  'CNY',
  amountMinor,
  amount,
  '',
  '',
  '',
  '',
  '',
  '',
  '日常 / 餐饮',
  note,
  '2026-06-01T00:00:00.000Z',
  '2026-06-01T00:00:00.000Z',
  '99',
];
