import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:where_my_money/data/repositories/app_update_repository.dart';
import 'package:where_my_money/data/services/github_release_service.dart';
import 'package:where_my_money/domain/app_update.dart';

import '../tool/verify_release.dart' as release_tool;
import 'fixtures/app_updates.dart';

void main() {
  group('release versions', () {
    test('numeric display versions and build-only updates are ordered', () {
      expect(
        AppVersion.parse('v1.10.0+20').compareTo(AppVersion.parse('1.9.9+19')),
        greaterThan(0),
      );
      expect(
        AppVersion.parse('1.0.0+2').compareTo(AppVersion.parse('v1.0.0+1')),
        greaterThan(0),
      );
      expect(
        AppVersion.parse('v1.0.0+1').compareTo(const AppVersion(1, 0, 0, 1)),
        0,
      );
      expect(AppVersion.parse('v1.0.0+1').label, '1.0.0（构建 1）');
    });
    test('ambiguous, prerelease and overflowing versions are rejected', () {
      for (final value in [
        '1.0.0',
        '1.0+1',
        '1.0.0+0',
        '01.0.0+1',
        '1.0.0-rc.1+2',
        '1x0x0+1',
        'v1.0.01',
        'v1.0.0++1',
        '1.0.0+2147479648',
        '1.0.0+999999999999999999999',
      ]) {
        expect(
          () => AppVersion.parse(value),
          throwsFormatException,
          reason: value,
        );
      }
    });
    test('ABI selection requires the preferred supported architecture', () {
      final release = AppRelease.fromJson(releaseJson());
      for (final abi in ['arm64-v8a', 'armeabi-v7a', 'x86_64']) {
        expect(release.assetFor([abi])!.name, 'app-$abi-release.apk');
      }
      expect(release.assetFor([]), isNull);
      expect(release.assetFor(['unknown', 'arm64-v8a']), isNull);
      expect(
        AppRelease.fromJson(releaseJson(abis: ['armeabi-v7a']))
            .assetFor(['arm64-v8a', 'armeabi-v7a']),
        isNull,
      );
      expect(() => updateAssetName('x86'), throwsFormatException);
      for (final build in [0, -1, updateMaxBuild + 1]) {
        expect(
          () => updateVersionCode(
            AppVersion(1, 0, 0, build),
            updateAbiOffsets.keys.first,
          ),
          throwsFormatException,
        );
      }
      expect(
        updateVersionCode(const AppVersion(1, 0, 1, 2), 'arm64-v8a'),
        2002,
      );
      expect(
        updateVersionCode(const AppVersion(1, 0, 1, 2), 'armeabi-v7a'),
        1002,
      );
      expect(updateVersionCode(const AppVersion(1, 0, 1, 2), 'x86_64'), 4002);
    });
    test('drafts, prereleases, untrusted URLs and invalid digests fail', () {
      for (final key in ['draft', 'prerelease']) {
        expect(
          () => AppRelease.fromJson({...releaseJson(), key: true}),
          throwsFormatException,
        );
      }
      final bad = releaseJson();
      (bad['assets'] as List).first['browser_download_url'] =
          'https://example.com/update.apk';
      expect(() => AppRelease.fromJson(bad), throwsFormatException);
      final digest = releaseJson();
      (digest['assets'] as List).first['digest'] = 'sha256:bad';
      expect(() => AppRelease.fromJson(digest), throwsFormatException);
      final foreignAsset = releaseJson();
      (foreignAsset['assets'] as List).first['name'] = 'other.apk';
      expect(AppRelease.fromJson(foreignAsset).assets.length, 2);
    });
    test('cache serialization retains release and asset identities', () {
      final release = AppRelease.fromJson(releaseJson());
      expect(
        AppRelease.fromJson(jsonDecode(jsonEncode(release.toJson()))).toJson(),
        release.toJson(),
      );
    });
  });

  group('GitHub API', () {
    test('only the public latest-release endpoint is requested without credentials', () async {
      final service = GitHubReleaseService(
        client: MockClient((request) async {
          expect(
            request.url.toString(),
            'https://api.github.com/repos/$updateRepository/releases/latest',
          );
          expect(request.headers.containsKey('authorization'), isFalse);
          return http.Response(
            jsonEncode(releaseJson()),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      expect((await service.latest())!.version.tag, 'v1.0.1+2');
    });
    test(
      'no release, rate limiting, server errors and malformed data differ',
      () async {
        for (final status in [404, 429, 403, 500, 200]) {
          final service = GitHubReleaseService(
            client: MockClient(
              (_) async => http.Response(
                'bad JSON',
                status,
                headers: {'x-ratelimit-remaining': '0'},
              ),
            ),
          );
          if (status == 404) {
            expect(await service.latest(), isNull);
          } else {
            await expectLater(
              service.latest(),
              throwsA(isA<AppUpdateException>()),
            );
          }
        }
      },
    );
    test(
      'network failure and bounded timeout produce user-facing errors',
      () async {
        await expectLater(
          GitHubReleaseService(
            client: MockClient(
              (_) async => throw http.ClientException('offline'),
            ),
          ).latest(),
          throwsA(isA<AppUpdateException>()),
        );
        final response = Completer<http.Response>();
        final service = GitHubReleaseService(
          client: MockClient((_) => response.future),
          timeout: const Duration(milliseconds: 5),
        );
        await expectLater(service.latest(), throwsA(isA<AppUpdateException>()));
        response.complete(http.Response('{}', 200));
      },
    );
  });

  group('offline update repository', () {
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
        now: () => DateTime.utc(2026, 12, 29, 8),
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

    test(
      'initialization is local and an unsuccessful check retains cached data',
      () async {
        await repository.initialize();
        expect(requests, 0);
        await repository.check();
        expect(repository.hasUpdate, isTrue);
        final cached = repository.release;
        final checked = repository.checkedAt;
        offline = true;
        await repository.check();
        expect(repository.release, same(cached));
        expect(repository.checkedAt, checked);
        expect(repository.checkError, contains('GitHub'));
        expect(platform.cache, isNotNull);
        final reopened = AppUpdateRepository(platform: platform);
        await reopened.initialize();
        expect(reopened.release!.version.tag, 'v1.0.1+2');
        reopened.dispose();
      },
    );
    test(
      'repeated checks and download presses create only one operation',
      () async {
        await repository.initialize();
        await Future.wait([repository.check(), repository.check()]);
        expect(requests, 1);
        await Future.wait([
          repository.startDownload(),
          repository.startDownload(),
        ]);
        expect(platform.starts, 1);
        expect(repository.download!.status, UpdateDownloadStatus.queued);
        expect(repository.canDownload, isFalse);
      },
    );
    test(
      'restores a completed system download without a network check',
      () async {
        platform.currentTask = fixtureDownload(UpdateDownloadStatus.complete);
        await repository.initialize();
        expect(repository.download!.status, UpdateDownloadStatus.ready);
        expect(platform.verifies, 1);
        expect(requests, 0);
        expect(await repository.install(), isFalse);
        expect(repository.download!.status, UpdateDownloadStatus.ready);
        await repository.openInstallSettings();
        expect(platform.settings, 1);
        platform.permission = true;
        expect(await repository.install(), isTrue);
        expect(repository.download!.status, UpdateDownloadStatus.ready);
      },
    );
    test(
      'bad packages remain blocked until the user downloads again',
      () async {
        platform.currentTask = fixtureDownload(UpdateDownloadStatus.complete);
        platform.badFile = true;
        await repository.initialize();
        expect(repository.download!.status, UpdateDownloadStatus.failed);
        expect(await repository.install(), isNull);
        expect(platform.installs, 0);
        expect(repository.download!.reason, contains('校验失败'));
        await repository.check();
        await repository.startDownload();
        expect(platform.cancels, 1);
        expect(platform.starts, 1);
      },
    );
    test('verification stays in the platform adapter and is deduplicated by task id', () async {
      platform.currentTask = fixtureDownload(UpdateDownloadStatus.complete);
      final seen = <UpdateDownloadStatus>[];
      platform.deferVerification = true;
      repository.addListener(() {
        final status = repository.download?.status;
        if (status != null && (seen.isEmpty || seen.last != status)) {
          seen.add(status);
        }
      });
      await repository.initialize();
      expect(platform.verifies, 0);
      expect(repository.download!.status, UpdateDownloadStatus.verifying);
      platform.deferVerification = false;
      await repository.refreshDownload();
      expect(platform.verifies, 1);
      expect(repository.download!.status, UpdateDownloadStatus.ready);
      expect(seen, [
        UpdateDownloadStatus.verifying,
        UpdateDownloadStatus.ready,
      ]);
    });
    test(
      'a verifying task exposes progress and clears prior task errors',
      () async {
        platform.currentTask = fixtureDownload(UpdateDownloadStatus.verifying);
        platform.deferVerification = true;
        await repository.initialize();
        expect(repository.download!.status, UpdateDownloadStatus.verifying);
        expect(repository.taskError, isNull);
        expect(await repository.install(), isNull);
        expect(platform.installs, 0);
      },
    );
    test(
      'old tasks are cleaned up after an external or successful upgrade',
      () async {
        platform.currentTask = fixtureDownload(
          UpdateDownloadStatus.ready,
          tag: 'v1.0.0+1',
        );
        await repository.initialize();
        expect(repository.download, isNull);
        expect(platform.cancels, 1);
      },
    );
    test('debug packages can check but cannot create download tasks', () async {
      platform.app = const InstalledApp(
        version: AppVersion(1, 0, 0, 1),
        canInstall: false,
        android: true,
        debug: true,
        abis: ['arm64-v8a'],
      );
      await repository.check();
      await repository.startDownload();
      expect(repository.hasUpdate, isTrue);
      expect(platform.starts, 0);
    });
    test('cancel deletes task and corrupt metadata can be replaced by a fresh check', () async {
      platform.cache = '{broken';
      await repository.initialize();
      expect(repository.loadError, isNotNull);
      await repository.check();
      expect(repository.loadError, isNull);
      await repository.startDownload();
      await repository.cancelDownload();
      expect(repository.download, isNull);
      expect(platform.cancels, 1);
    });
    test(
      'installed-version errors can be retried without network access',
      () async {
        platform.failInfo = true;
        await repository.initialize();
        expect(repository.installed, isNull);
        expect(repository.loadError, isNotNull);
        platform.failInfo = false;
        await repository.retryInitialization();
        expect(repository.installed, isNotNull);
        expect(requests, 0);
      },
    );
  });

  group('release publishing validation', () {
    test('tag and pubspec must match, build numbers increase across display versions', () {
      final older = [
        {'tag_name': 'v1.0.0+10', 'draft': false, 'prerelease': false},
      ];
      expect(
        release_tool.validateReleaseVersion(
          'v1.0.1+11',
          'version: 1.0.1+11\n',
          [older],
        ).build,
        11,
      );
      expect(
        () => release_tool.validateReleaseVersion(
          'v1.0.1',
          'version: 1.0.1+11',
          [],
        ),
        throwsFormatException,
      );
      expect(
        () => release_tool.validateReleaseVersion(
          'v1.0.1+2',
          'version: 1.0.1+2',
          older,
        ),
        throwsFormatException,
      );
      expect(
        release_tool
            .validateReleaseVersion('v1.0.0+10', 'version: 1.0.0+10', older)
            .build,
        10,
      );
    });
    test('APK validation handles all Flutter ABI offsets and rejects mismatches', () {
      for (final abi in release_tool.releaseAbis.keys) {
        final badging =
            "package: name='wmm.kariscode.top' versionCode='${release_tool.releaseAbis[abi]! + 2}' versionName='1.0.1'\nnative-code: '$abi'\n";
        release_tool.validateApkBadging(
          badging,
          const AppVersion(1, 0, 1, 2),
          abi,
        );
        expect(
          () => release_tool.validateApkBadging(
            badging.replaceAll('wmm.kariscode.top', 'different.package'),
            const AppVersion(1, 0, 1, 2),
            abi,
          ),
          throwsFormatException,
        );
        expect(
          () => release_tool.validateApkBadging(
            badging,
            const AppVersion(1, 0, 1, 3),
            abi,
          ),
          throwsFormatException,
        );
      }
    });
    test(
      'shared contract values match generated Dart and Kotlin sources',
      () async {
        expect(release_tool.releaseAbis, updateAbiOffsets);
        expect(updatePackageName, 'wmm.kariscode.top');
        final contract = jsonDecode(
          await File('tool/update_contract.json').readAsString(),
        ) as Map<String, dynamic>;
        expect(contract['repository'], updateRepository);
        expect(contract['packageName'], updatePackageName);
        expect(contract['abiOffsets'], updateAbiOffsets);
      },
    );
    test('signing verification requires one pinned certificate', () {
      const fingerprint =
          'A0:C3:ED:BD:BF:B4:AC:98:84:2C:D9:6C:13:37:DA:00:39:69:8A:17:97:C0:02:51:97:B5:66:8D:F4:29:E9:FF';
      const normalized =
          'a0c3edbdbfb4ac98842cd96c1337da0039698a1797c0025197b5668df429e9ff';
      const output =
          '''Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
Number of signers: 1
Signer #1 certificate SHA-256 digest: $fingerprint
''';
      expect(release_tool.validateApkSigning(output, fingerprint), normalized);
      expect(
        () => release_tool.validateApkSigning(
          output.replaceAll('Number of signers: 1', 'Number of signers: 2'),
          fingerprint,
        ),
        throwsFormatException,
      );
      expect(
        () => release_tool.validateApkSigning(output, '0' * 64),
        throwsFormatException,
      );
      expect(
        () => release_tool.validateApkSigning('Verifies', fingerprint),
        throwsFormatException,
      );
    });
  });
}
