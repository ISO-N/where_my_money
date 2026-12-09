import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/platform/media_picker.dart';
import 'package:where_my_money/domain/models/account_type.dart';
import 'package:where_my_money/domain/models/transaction_kind.dart';
import 'package:where_my_money/domain/repositories/account_repository.dart';
import 'package:where_my_money/domain/repositories/category_repository.dart';
import 'package:where_my_money/ui/core/custom_icons.dart';
import 'package:where_my_money/ui/features/accounts/views/account_form_page.dart';
import 'package:where_my_money/ui/features/categories/views/category_form_page.dart';

import '../support/media_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/viewport.dart';

void main() {
  useCompactFileViewport();
  late TestLedger ledger;

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
  }

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    // A fresh tree per call: otherwise the same page type at the same position
    // would keep its old state instead of loading the next fixture.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pumpAndSettle();
  }

  /// Lets pending database work finish and rebuilds.
  Future<void> settleDatabase(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  /// Imports one icon in the real async zone (file IO).
  Future<int> importIcon(
    WidgetTester tester, {
    String name = '星形',
    int padding = 24,
  }) async {
    final icon = await tester.runAsync(
      () => ledger.store.icons.importIcon(
        name: name,
        file: pickedMedia(
          ledger.platform,
          'icon-$padding.png',
          pngBytes(padding: padding),
        ),
      ),
    );
    return icon!.id;
  }

  testWidgets('an imported icon can be chosen for an account and is kept', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final iconId = await importIcon(tester);
    await pumpPage(
      tester,
      AccountFormPage(
        accounts: ledger.store.accounts,
        currencies: ledger.store.currencies,
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
        timeService: ledger.store.timeService,
        timeSource: ledger.store.timeSource,
      ),
    );

    await tester.tap(find.byKey(const Key('accountFormIcon')));
    await tester.pumpAndSettle();
    // The library lists bundled icons first; the custom section is below it.
    await tester.scrollUntilVisible(
      find.byKey(Key('iconLibraryCustom_$iconId')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('选择图标'), findsOneWidget);
    expect(find.byKey(Key('iconLibraryCustom_$iconId')), findsOneWidget);

    await tester.tap(find.byKey(Key('iconLibraryCustom_$iconId')));
    await tester.pumpAndSettle();
    expect(find.text('自定义图标'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('accountFormName')), '咖啡账户');
    await tester.tap(find.byKey(const Key('accountFormSave')));
    await tester.pumpAndSettle();

    final accounts = await ledger.store.accounts.loadAccounts();
    final account = accounts.single;
    expect(account.name, '咖啡账户');
    expect(account.customIconId, iconId);
    expect(account.builtinIconKey, isNull);

    // Reopening the form shows the stored custom icon.
    await pumpPage(
      tester,
      AccountFormPage(
        accounts: ledger.store.accounts,
        currencies: ledger.store.currencies,
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
        timeService: ledger.store.timeService,
        timeSource: ledger.store.timeSource,
        accountId: account.id,
      ),
    );
    expect(find.text('自定义图标'), findsOneWidget);
  });

  testWidgets('importing from the library adds a reusable icon', (
    WidgetTester tester,
  ) async {
    await openLedger();
    await pumpPage(
      tester,
      AccountFormPage(
        accounts: ledger.store.accounts,
        currencies: ledger.store.currencies,
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
        timeService: ledger.store.timeService,
        timeSource: ledger.store.timeSource,
      ),
    );
    await tester.tap(find.byKey(const Key('accountFormIcon')));
    await tester.pumpAndSettle();

    ledger.picker.selection = <PickedMediaFile>[
      pickedMedia(ledger.platform, 'imported.png', pngBytes(padding: 40)),
    ];
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('iconLibraryImport')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    // The file is chosen first, so the naming dialog can preview it.
    expect(find.text('imported.png'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('iconImportName')), '新图标');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('iconImportConfirm')));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await tester.pumpAndSettle();

    final icons = await ledger.store.icons.loadIcons();
    expect(icons, hasLength(1));
    expect(icons.single.name, '新图标');
    expect(icons.single.relativePath, startsWith('icon/'));
    // The imported icon comes back selected on the form.
    expect(find.text('自定义图标'), findsOneWidget);
  });

  testWidgets('choosing a builtin icon clears the custom selection', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final iconId = await importIcon(tester);
    final accountId = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '账户',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        customIconId: iconId,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final before = (await ledger.store.accounts.loadAccounts()).single;
    expect(before.customIconId, iconId);

    await pumpPage(
      tester,
      AccountFormPage(
        accounts: ledger.store.accounts,
        currencies: ledger.store.currencies,
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
        timeService: ledger.store.timeService,
        timeSource: ledger.store.timeSource,
        accountId: accountId,
      ),
    );
    await tester.tap(find.byKey(const Key('accountFormIcon')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('iconLibraryBuiltin_food')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('accountFormSave')));
    await tester.pumpAndSettle();

    final after = (await ledger.store.accounts.loadAccounts()).single;
    expect(after.customIconId, isNull);
    expect(after.builtinIconKey, 'food');
    // The icon itself and its file survive for other objects.
    expect(await ledger.store.icons.find(iconId), isNotNull);
  });

  testWidgets('one icon serves a group, an account and a category', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final iconId = await importIcon(tester);
    final groupId = await ledger.store.accounts.createGroup(
      AccountGroupDraft(
        name: '共用组',
        builtinIconKey: null,
        customIconId: iconId,
      ),
    );
    final accountId = await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '共用账户',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: groupId,
        builtinIconKey: null,
        customIconId: iconId,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );
    final categoryId = await ledger.store.categories.createCategory(
      CategoryDraft(
        kind: TransactionKind.expense,
        parentId: null,
        name: '共用分类',
        colorRgb: 0xFF6B22,
        builtinIconKey: null,
        customIconId: iconId,
      ),
    );

    // All three management screens render the shared library item.
    await pumpPage(
      tester,
      CategoryFormPage(
        categories: ledger.store.categories,
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
        kind: TransactionKind.expense,
        categoryId: categoryId,
      ),
    );
    expect(find.text('自定义图标'), findsOneWidget);

    await pumpPage(
      tester,
      AccountFormPage(
        accounts: ledger.store.accounts,
        currencies: ledger.store.currencies,
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
        timeService: ledger.store.timeService,
        timeSource: ledger.store.timeSource,
        accountId: accountId,
      ),
    );
    expect(find.text('自定义图标'), findsOneWidget);

    // Saving one object keeps the other two selections.
    await tester.tap(find.byKey(const Key('accountFormSave')));
    await tester.pumpAndSettle();
    expect(
      (await ledger.store.accounts.loadGroups()).single.customIconId,
      iconId,
    );
    expect(
      (await ledger.store.categories.findCategory(categoryId))!.customIconId,
      iconId,
    );
    expect(
      (await ledger.store.accounts.loadAccounts()).single.customIconId,
      iconId,
    );
  });

  testWidgets('a referenced icon cannot be deleted from the library', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final iconId = await importIcon(tester);
    await ledger.store.accounts.createAccount(
      AccountDraft(
        name: '占用中',
        type: AccountType.cash,
        currencyCode: 'CNY',
        groupId: null,
        builtinIconKey: null,
        customIconId: iconId,
        creditLimitMinor: null,
        statementDay: null,
        initialBalanceMinor: 0,
        openingBalanceTime: null,
      ),
    );

    await pumpPage(
      tester,
      IconLibraryPage(
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
      ),
    );
    // Deleting lives in the custom icon management mode.
    await tester.tap(find.byKey(const Key('iconLibraryManage')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(Key('iconLibraryDelete_$iconId')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(Key('iconLibraryDelete_$iconId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await settleDatabase(tester);
    // The error banner sits above the grid; scrolling back shows it.
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('iconLibraryError')), findsOneWidget);
    expect(find.textContaining('无法删除'), findsOneWidget);
    expect(await ledger.store.icons.find(iconId), isNotNull);
  });

  testWidgets('an unused icon can be deleted and its file removed', (
    WidgetTester tester,
  ) async {
    await openLedger();
    final iconId = await importIcon(tester);
    final icon = (await ledger.store.icons.find(iconId))!;

    await pumpPage(
      tester,
      IconLibraryPage(
        icons: ledger.store.icons,
        mediaFiles: ledger.store.mediaFiles,
        picker: ledger.store.picker,
      ),
    );
    await tester.tap(find.byKey(const Key('iconLibraryManage')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(Key('iconLibraryDelete_$iconId')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(Key('iconLibraryDelete_$iconId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await settleDatabase(tester);

    expect(await ledger.store.icons.find(iconId), isNull);
    await tester.tap(find.byKey(const Key('iconLibraryManage')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('iconLibraryCustom_$iconId')), findsNothing);
    // The private copy is purged; a leftover would be collected here as an
    // unregistered file.
    final exists = await tester.runAsync(() async {
      await ledger.store.media.cleanup();
      return ledger.store.mediaFiles.exists(icon.relativePath);
    });
    expect(exists, isFalse);
  });
}
