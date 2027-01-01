import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/data/repositories/app_update_repository.dart';
import 'package:where_my_money/data/services/github_release_service.dart';
import 'package:where_my_money/domain/app_update.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/settings/settings_view.dart';
import 'package:where_my_money/ui/features/settings/update_view.dart';

import 'fixtures/app_updates.dart';

void main() {
  late FakeUpdatePlatform platform;
  late AppUpdateRepository repository;
  late int requests;
  late bool offline;
  setUp(() {
    platform = FakeUpdatePlatform();
    requests = 0;
    offline = false;
    repository = AppUpdateRepository(
      platform: platform,
      releases: GitHubReleaseService(
        client: MockClient((_) async {
          requests++;
          if (offline) throw http.ClientException('offline');
          return http.Response(
            jsonEncode(releaseJson()),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );
  });
  tearDown(() => repository.dispose());

  Future<void> launch(
    WidgetTester tester, {
    bool compact = false,
    bool settings = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact
        ? const Size(320, 640)
        : const Size(430, 980);
    addTearDown(tester.view.reset);
    await repository.initialize();
    await tester.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light, reducedMotion: compact),
        builder: compact
            ? (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(1.8),
                  disableAnimations: true,
                ),
                child: child!,
              )
            : null,
        home: settings
            ? SettingsView(repository: repository)
            : UpdateView(repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        target,
        180,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final done = Completer<void>();
      var checking = false;
      void changed() {
        checking = checking || repository.checking;
        if (checking && !repository.checking && !done.isCompleted) {
          done.complete();
        }
      }

      repository.addListener(changed);
      try {
        await tester.tap(target);
        await tester.pump();
        if (checking) await done.future.timeout(const Duration(seconds: 5));
      } finally {
        repository.removeListener(changed);
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
    'settings and update navigation stay local until checking explicitly',
    (tester) async {
      await launch(tester, settings: true);
      expect(find.text('当前版本'), findsOneWidget);
      expect(requests, 0);
      await tap(tester, find.text('软件更新'));
      expect(requests, 0);
      await tap(tester, find.byKey(const ValueKey('check-app-update')));
      expect(requests, 1);
      expect(find.text('发现新版本'), findsOneWidget);
      expect(find.textContaining('20.0 MB'), findsOneWidget);
    },
  );

  testWidgets(
    'failed checks keep cached release notes and available downloads',
    (tester) async {
      await repository.check();
      offline = true;
      await launch(tester);
      await tap(tester, find.byKey(const ValueKey('check-app-update')));
      expect(find.text('当前展示上次成功获取的信息。'), findsOneWidget);
      expect(find.textContaining('修复记账体验'), findsOneWidget);
      expect(repository.canDownload, isTrue);
      expect(repository.checkError, isNotNull);
    },
  );

  testWidgets(
    'download, cancellation, narrow layout and reduced motion work together',
    (tester) async {
      await repository.check();
      await launch(tester, compact: true);
      await tap(tester, find.byKey(const ValueKey('download-app-update')));
      expect(platform.starts, 1);
      await tester.scrollUntilVisible(
        find.text('取消下载'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('取消下载'));
      expect(platform.cancels, 1);
      expect(repository.download, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'install permission is explicit and launching installer never claims success',
    (tester) async {
      platform.currentTask = fixtureDownload(UpdateDownloadStatus.ready);
      await launch(tester);
      await tap(tester, find.text('立即安装'));
      expect(find.text('允许安装更新'), findsOneWidget);
      await tap(tester, find.text('稍后'));
      expect(repository.download!.status, UpdateDownloadStatus.ready);
      await tap(tester, find.text('立即安装'));
      await tap(tester, find.text('去授权'));
      expect(platform.settings, 1);
      platform.permission = true;
      await tap(tester, find.text('立即安装'));
      expect(platform.installs, 3);
      expect(repository.download!.status, UpdateDownloadStatus.ready);
      expect(find.text('升级成功'), findsNothing);
    },
  );

  testWidgets(
    'debug channel and unavailable architecture show actionable states',
    (tester) async {
      platform.app = const InstalledApp(
        version: AppVersion(1, 0, 0, 1),
        canInstall: false,
        android: true,
        debug: true,
        abis: ['arm64-v8a'],
      );
      await repository.check();
      await launch(tester);
      expect(find.textContaining('调试版无法覆盖正式版'), findsOneWidget);
      expect(find.byKey(const ValueKey('download-app-update')), findsNothing);
      expect(find.text('查看 Release 页面'), findsOneWidget);
    },
  );
}
