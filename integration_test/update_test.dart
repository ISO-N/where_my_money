import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/app_update_repository.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/app_update_platform.dart';
import 'package:where_my_money/data/services/github_release_service.dart';
import 'package:where_my_money/domain/app_update.dart';
import 'package:where_my_money/main.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/settings/settings_view.dart';

import '../test/fixtures/app_updates.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var screenshotsReady = false;
  setUp(() => screenshotsReady = false);

  Future<void> screenshot(WidgetTester tester, String name) async {
    if (!screenshotsReady) {
      await binding.convertFlutterSurfaceToImage();
      screenshotsReady = true;
    }
    await tester.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  testWidgets(
    'native version metadata, settings entry and debug installation guard',
    (tester) async {
      final directory = await Directory.systemTemp.createTemp(
        'wmm-update-integration-',
      );
      final store = await MoneyRepository.open(
        path: '${directory.path}/journal.db',
      );
      try {
        final platform = AppUpdatePlatform();
        final installed = await platform.installed();
        expect(installed.android, isTrue);
        expect(installed.debug, isTrue);
        expect(installed.canInstall, isFalse);
        expect(installed.abis, contains('arm64-v8a'));
        expect(installed.version.build, greaterThan(0));
        await tester.pumpWidget(MyApp(store: store));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('更多'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('设置'));
        await tester.pumpAndSettle();
        for (
          var attempt = 0;
          attempt < 50 && find.text(installed.version.label).evaluate().isEmpty;
          attempt++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text(installed.version.label), findsOneWidget);
        await screenshot(tester, 'updates-01-settings');
        await tester.tap(find.text('软件更新'));
        await tester.pumpAndSettle();
        expect(find.text('检查应用新版本'), findsOneWidget);
        expect(find.textContaining('调试版无法覆盖正式版'), findsOneWidget);
        await screenshot(tester, 'updates-02-manual-check');
        final release = AppRelease.fromJson(releaseJson());
        await expectLater(
          platform.download(
            release,
            release.assetFor(installed.abis)!,
            installed.abis.first,
          ),
          throwsA(isA<PlatformException>()),
        );
        expect(await platform.task(), isNull);
        expect(store.data.entries, isEmpty);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await store.close();
        await directory.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'offline cached update and recovered download are usable on device',
    (tester) async {
      final platform = FakeUpdatePlatform();
      final updates = AppUpdateRepository(
        platform: platform,
        releases: GitHubReleaseService(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode(releaseJson()),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        ),
      );
      try {
        await updates.check();
        platform.currentTask = fixtureDownload(
          UpdateDownloadStatus.waiting,
          reason: '等待网络恢复后继续下载',
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: moneyTheme(brightness: Brightness.light),
            home: SettingsView(repository: updates),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('软件更新'));
        await tester.pumpAndSettle();
        expect(find.text('发现新版本'), findsOneWidget);
        await screenshot(tester, 'updates-03-release');
        await tester.scrollUntilVisible(
          find.text('取消下载'),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('等待网络恢复后继续下载'), findsOneWidget);
        await screenshot(tester, 'updates-04-waiting');
        platform.currentTask = fixtureDownload(UpdateDownloadStatus.complete);
        await updates.refreshDownload();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('立即安装'));
        await tester.tap(find.text('立即安装'));
        await tester.pumpAndSettle();
        expect(find.text('允许安装更新'), findsOneWidget);
        await screenshot(tester, 'updates-05-permission');
        await tester.tap(find.text('稍后'));
        await tester.pumpAndSettle();
        expect(updates.download!.status, UpdateDownloadStatus.ready);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        updates.dispose();
      }
    },
  );

  if (const bool.fromEnvironment('WMM_LIVE_UPDATES')) {
    testWidgets('public GitHub release can be parsed on the device', (
      tester,
    ) async {
      final release = await GitHubReleaseService().latest();
      expect(release, isNotNull);
      expect(release!.assetFor(['arm64-v8a']), isNotNull);
      binding.reportData ??= {};
      binding.reportData!['githubRelease'] = release.version.tag;
    });
  }
}
