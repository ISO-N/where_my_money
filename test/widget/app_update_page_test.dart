import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/app/app.dart';
import 'package:where_my_money/domain/models/app_update.dart';
import 'package:where_my_money/domain/services/app_version.dart';

import '../support/app_update_fixtures.dart';
import '../support/test_ledger.dart';
import '../support/viewport.dart';

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

/// Opens the settings screen and enters the update page from it.
Future<void> _openUpdatePage(
  WidgetTester tester,
  FakeAppUpdateRepository updates,
) async {
  final ledger = await openTestLedger(updates: updates);
  addTearDown(() => _disposeApp(tester));

  await tester.pumpWidget(
    WhereMyMoneyApp(openLedger: () async => ledger.store),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('navSettings')));
  await tester.pumpAndSettle();

  final entry = find.byKey(const Key('settingsAppUpdate'));
  expect(entry, findsOneWidget);
  expect(
    find.descendant(of: entry, matching: find.text('当前版本 1.0.0')),
    findsOneWidget,
  );
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

DownloadedAppUpdate _downloaded({String version = '1.2.0'}) {
  return DownloadedAppUpdate(
    version: AppVersion.tryParse(version)!,
    abi: 'arm64-v8a',
    byteSize: 24,
  );
}

void main() {
  useCompactFileViewport();
  testWidgets('offers the download when a newer release exists', (
    WidgetTester tester,
  ) async {
    await _openUpdatePage(
      tester,
      FakeAppUpdateRepository(release: fakeAppRelease()),
    );

    expect(find.text('版本与更新'), findsOneWidget);
    expect(find.text('1.0.0'), findsOneWidget);
    expect(find.text('1.2.0'), findsOneWidget);
    expect(find.text('2026-02-03'), findsOneWidget);
    expect(find.text('有新版本可用'), findsOneWidget);
    expect(find.text('修复若干问题'), findsOneWidget);
    expect(find.byKey(const Key('appUpdateDownload')), findsOneWidget);
    expect(find.byKey(const Key('appUpdateInstall')), findsNothing);
  });

  testWidgets('reports that the install is already current', (
    WidgetTester tester,
  ) async {
    await _openUpdatePage(
      tester,
      FakeAppUpdateRepository(release: fakeAppRelease(version: '1.0.0')),
    );

    expect(find.text('已是最新版本'), findsOneWidget);
    expect(find.byKey(const Key('appUpdateDownload')), findsNothing);
    expect(find.byKey(const Key('appUpdateInstall')), findsNothing);
  });

  testWidgets(
    'shows progress while downloading and cancels back to the offer',
    (WidgetTester tester) async {
      final updates = FakeAppUpdateRepository(release: fakeAppRelease())
        ..downloadGate = Completer<void>();
      await _openUpdatePage(tester, updates);

      await tester.tap(find.byKey(const Key('appUpdateDownload')));
      await tester.pump();
      // The pinned action card swaps stage with a 200ms switch, so the
      // download button leaves the tree only once that switch finished.
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('正在下载安装包'), findsOneWidget);
      expect(find.text('已完成 50%'), findsOneWidget);
      expect(find.byKey(const Key('appUpdateCancel')), findsOneWidget);
      // The primary action disappears while bytes are arriving.
      expect(find.byKey(const Key('appUpdateDownload')), findsNothing);
      expect(find.byKey(const Key('appUpdateInstall')), findsNothing);

      await tester.tap(find.byKey(const Key('appUpdateCancel')));
      await tester.pumpAndSettle();

      expect(updates.cancelRequested, isTrue);
      expect(find.byKey(const Key('appUpdateDownload')), findsOneWidget);
      expect(find.byKey(const Key('appUpdateCancel')), findsNothing);
      expect(find.byKey(const Key('appUpdateInstall')), findsNothing);
    },
  );

  testWidgets('shows the failure reason and retries the check', (
    WidgetTester tester,
  ) async {
    final updates = FakeAppUpdateRepository()
      ..releaseFailure = const AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '网络不可用，无法获取发布信息',
      );
    await _openUpdatePage(tester, updates);

    expect(find.text('网络不可用，无法获取发布信息'), findsOneWidget);
    expect(find.byKey(const Key('appUpdateRetry')), findsOneWidget);
    expect(find.byKey(const Key('appUpdateDownload')), findsNothing);

    updates
      ..releaseFailure = null
      ..release = fakeAppRelease();
    await tester.tap(find.byKey(const Key('appUpdateRetry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('appUpdateDownload')), findsOneWidget);
    expect(find.byKey(const Key('appUpdateRetry')), findsNothing);
  });

  testWidgets('offers the install right away when the APK is already saved', (
    WidgetTester tester,
  ) async {
    final updates = FakeAppUpdateRepository(
      release: fakeAppRelease(),
      saved: _downloaded(),
    );
    await _openUpdatePage(tester, updates);

    expect(find.text('安装包已下载'), findsOneWidget);
    expect(find.byKey(const Key('appUpdateInstall')), findsOneWidget);
    expect(find.byKey(const Key('appUpdateDownload')), findsNothing);

    await tester.tap(find.byKey(const Key('appUpdateInstall')));
    await tester.pumpAndSettle();

    expect(updates.installRequests, hasLength(1));
    expect(
      updates.installRequests.single.version,
      AppVersion.tryParse('1.2.0'),
    );
    expect(find.text('已打开系统安装器，请在系统界面确认安装。'), findsOneWidget);
  });

  testWidgets('guides the user to the install permission when it is missing', (
    WidgetTester tester,
  ) async {
    final updates =
        FakeAppUpdateRepository(release: fakeAppRelease(), saved: _downloaded())
          ..installResult = const AppInstallResult(
            AppInstallOutcome.needsPermission,
          );
    await _openUpdatePage(tester, updates);

    await tester.tap(find.byKey(const Key('appUpdateInstall')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('appUpdatePermission')), findsOneWidget);
    await tester.tap(find.byKey(const Key('appUpdatePermission')));
    await tester.pumpAndSettle();

    expect(updates.permissionSettingsOpened, isTrue);
    expect(find.textContaining('系统授权页'), findsOneWidget);
    // The installer can be tried again without downloading again.
    expect(find.byKey(const Key('appUpdateInstall')), findsOneWidget);
  });

  testWidgets('warns that a debug build is a separate app', (
    WidgetTester tester,
  ) async {
    final updates = FakeAppUpdateRepository(release: fakeAppRelease())
      ..installed = const AppInstallInfo(
        packageName: 'top.kariscode.wmm.debug',
        versionName: '1.0.0',
        versionCode: 1,
      );
    await _openUpdatePage(tester, updates);

    expect(find.textContaining('两个独立应用'), findsOneWidget);
  });

  testWidgets('explains when the release has no APK for this ABI', (
    WidgetTester tester,
  ) async {
    final updates = _NoAssetRepository(fakeAppRelease());
    await _openUpdatePage(tester, updates);

    expect(find.textContaining('本机架构没有可用安装包'), findsOneWidget);
    expect(find.byKey(const Key('appUpdateDownload')), findsNothing);
  });

  testWidgets('an expanded window puts the notes next to the status column', (
    WidgetTester tester,
  ) async {
    useExpandedViewport(tester);
    await _openUpdatePage(
      tester,
      FakeAppUpdateRepository(release: fakeAppRelease()),
    );

    // The status card and the only action stay in the left column while the
    // release notes get a full height reading pane on the right.
    expect(find.text('版本状态'), findsOneWidget);
    expect(find.text('发布说明'), findsOneWidget);
    expect(find.byKey(const Key('appUpdateDownload')), findsOneWidget);
    expect(find.text('修复若干问题'), findsOneWidget);
    final statusRight = tester.getTopRight(find.text('版本状态')).dx;
    final notesLeft = tester.getTopLeft(find.text('发布说明')).dx;
    expect(notesLeft, greaterThan(statusRight));
  });
}

/// Fake that pretends the release has no asset for the device ABI.
class _NoAssetRepository extends FakeAppUpdateRepository {
  _NoAssetRepository(AppRelease release) : super(release: release);

  @override
  Future<AppUpdateAsset?> deviceAsset(AppRelease release) async => null;
}
