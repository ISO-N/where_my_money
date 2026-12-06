import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/platform/ledger_platform.dart';
import 'package:where_my_money/data/updates/github_app_update_repository.dart';
import 'package:where_my_money/domain/models/app_update.dart';
import 'package:where_my_money/domain/repositories/app_update_repository.dart';
import 'package:where_my_money/domain/services/app_version.dart';

import '../support/media_fixtures.dart';

const String _releaseEndpoint =
    'https://api.github.com/repos/ISO-N/where_my_money/releases/latest';
const String _arm64Url =
    'https://github.com/ISO-N/where_my_money/releases/download/'
    'v1.2.0/where-my-money-1.2.0-arm64-v8a.apk';
const String _arm32Url =
    'https://github.com/ISO-N/where_my_money/releases/download/'
    'v1.2.0/where-my-money-1.2.0-armeabi-v7a.apk';

/// Twelve bytes standing in for an APK; the PK header makes accidents obvious.
final List<int> _apkBytes = <int>[
  0x50,
  0x4B,
  0x03,
  0x04,
  1,
  2,
  3,
  4,
  5,
  6,
  7,
  8,
];

String _releaseJson({
  String tag = 'v1.2.0',
  int arm64Size = 12,
  bool draft = false,
  bool prerelease = false,
}) {
  return jsonEncode(<String, Object?>{
    'tag_name': tag,
    'draft': draft,
    'prerelease': prerelease,
    'published_at': '2026-02-03T04:05:06Z',
    'body': '修复若干问题',
    'assets': <Object?>[
      <String, Object?>{
        'name': 'where-my-money-1.2.0-arm64-v8a.apk',
        'size': arm64Size,
        'browser_download_url': _arm64Url,
      },
      <String, Object?>{
        'name': 'where-my-money-1.2.0-armeabi-v7a.apk',
        'size': 12,
        'browser_download_url': _arm32Url,
      },
      <String, Object?>{
        'name': 'SHA256SUMS.txt',
        'size': 64,
        'browser_download_url': '$_arm64Url.sha256',
      },
    ],
  });
}

/// Client that always fails the way a device without network does.
http.Client _offlineClient() {
  return MockClient((http.Request request) async {
    throw http.ClientException('no network', request.url);
  });
}

/// Client serving [releaseBody] for the API and [assetBytes] for any asset.
http.Client _servingClient({
  String? releaseBody,
  int releaseStatus = 200,
  List<int>? assetBytes,
  int assetStatus = 200,
  int assetContentLength = 12,
  List<http.BaseRequest>? log,
}) {
  return MockClient.streaming((
    http.BaseRequest request,
    http.ByteStream body,
  ) async {
    log?.add(request);
    if (request.url.toString() == _releaseEndpoint) {
      final payload = utf8.encode(releaseBody ?? _releaseJson());
      return http.StreamedResponse(
        Stream<List<int>>.value(payload),
        releaseStatus,
        contentLength: payload.length,
        headers: const <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    }
    final bytes = assetBytes ?? _apkBytes;
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable(<List<int>>[
        bytes.sublist(0, bytes.length ~/ 2),
        bytes.sublist(bytes.length ~/ 2),
      ]),
      assetStatus,
      contentLength: assetContentLength,
    );
  });
}

AppRelease _release({int arm64Size = 12}) {
  return AppRelease(
    version: AppVersion.tryParse('1.2.0')!,
    publishedAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
    notes: '修复若干问题',
    assets: <AppUpdateAsset>[
      AppUpdateAsset(
        name: 'where-my-money-1.2.0-arm64-v8a.apk',
        abi: 'arm64-v8a',
        byteSize: arm64Size,
        downloadUrl: _arm64Url,
      ),
      const AppUpdateAsset(
        name: 'where-my-money-1.2.0-armeabi-v7a.apk',
        abi: 'armeabi-v7a',
        byteSize: 12,
        downloadUrl: _arm32Url,
      ),
    ],
  );
}

void main() {
  late TempLedgerPlatform platform;
  late Directory updatesDirectory;

  setUp(() {
    platform = TempLedgerPlatform();
    updatesDirectory = Directory(
      p.join(platform.root.path, 'files', 'updates'),
    );
  });

  tearDown(() {
    platform.dispose();
  });

  GithubAppUpdateRepository repository(http.Client client) {
    final repo = GithubAppUpdateRepository(platform: platform, client: client);
    addTearDown(repo.close);
    return repo;
  }

  List<String> storedFiles() {
    if (!updatesDirectory.existsSync()) {
      return const <String>[];
    }
    return updatesDirectory
        .listSync()
        .whereType<File>()
        .map((File file) => p.basename(file.path))
        .toList()
      ..sort();
  }

  group('checking the latest release', () {
    test('reports the stable release with its APK assets', () async {
      final release = await repository(_servingClient()).latestRelease();

      expect(release.version, AppVersion.tryParse('v1.2.0'));
      expect(release.publishedAt, DateTime.utc(2026, 2, 3, 4, 5, 6));
      expect(release.notes, '修复若干问题');
      // SHA256SUMS.txt is not an APK and never becomes a download candidate.
      expect(
        release.assets.map((AppUpdateAsset asset) => asset.abi).toList(),
        <String>['arm64-v8a', 'armeabi-v7a'],
      );
      expect(release.assetFor('arm64-v8a')!.byteSize, 12);
      expect(release.assetFor('arm64-v8a')!.downloadUrl, _arm64Url);
      expect(release.assetFor('x86_64'), isNull);
    });

    test('identifies itself and never sends credentials', () async {
      final log = <http.BaseRequest>[];
      await repository(_servingClient(log: log)).latestRelease();

      expect(log, hasLength(1));
      final headers = log.single.headers;
      expect(headers['User-Agent'], isNotEmpty);
      expect(headers['Accept'], 'application/vnd.github+json');
      expect(headers.containsKey('Authorization'), isFalse);
    });

    test('classifies rate limiting as a service failure', () async {
      await expectLater(
        repository(_servingClient(releaseStatus: 403)).latestRelease(),
        throwsA(
          isA<AppUpdateFailure>()
              .having(
                (AppUpdateFailure failure) => failure.kind,
                'kind',
                AppUpdateFailureKind.service,
              )
              .having(
                (AppUpdateFailure failure) => failure.message,
                'message',
                contains('频率限制'),
              ),
        ),
      );
    });

    test('classifies a server error as a service failure', () async {
      await expectLater(
        repository(_servingClient(releaseStatus: 503)).latestRelease(),
        throwsA(
          isA<AppUpdateFailure>().having(
            (AppUpdateFailure failure) => failure.kind,
            'kind',
            AppUpdateFailureKind.service,
          ),
        ),
      );
    });

    test('classifies a connection problem as offline', () async {
      await expectLater(
        repository(_offlineClient()).latestRelease(),
        throwsA(
          isA<AppUpdateFailure>()
              .having(
                (AppUpdateFailure failure) => failure.kind,
                'kind',
                AppUpdateFailureKind.offline,
              )
              .having(
                (AppUpdateFailure failure) => failure.message,
                'message',
                contains('网络不可用'),
              ),
        ),
      );
    });

    test('rejects a payload that is not a release version', () async {
      for (final body in <String>[
        _releaseJson(tag: 'nightly'),
        _releaseJson(tag: 'v1.2'),
        'not json',
        '[]',
      ]) {
        await expectLater(
          repository(_servingClient(releaseBody: body)).latestRelease(),
          throwsA(
            isA<AppUpdateFailure>().having(
              (AppUpdateFailure failure) => failure.kind,
              'kind',
              AppUpdateFailureKind.service,
            ),
          ),
          reason: body,
        );
      }
    });

    test('never offers a draft or prerelease', () async {
      for (final body in <String>[
        _releaseJson(prerelease: true),
        _releaseJson(draft: true),
      ]) {
        await expectLater(
          repository(_servingClient(releaseBody: body)).latestRelease(),
          throwsA(
            isA<AppUpdateFailure>().having(
              (AppUpdateFailure failure) => failure.kind,
              'kind',
              AppUpdateFailureKind.service,
            ),
          ),
        );
      }
    });
  });

  group('choosing the asset', () {
    test('uses the preferred ABI only', () async {
      final release = _release();

      expect(
        (await repository(_offlineClient()).deviceAsset(release))!.abi,
        'arm64-v8a',
      );

      platform.abis = const <String>['armeabi-v7a', 'arm64-v8a'];
      expect(
        (await repository(_offlineClient()).deviceAsset(release))!.abi,
        'armeabi-v7a',
      );

      platform.abis = const <String>['x86_64', 'arm64-v8a'];
      expect(await repository(_offlineClient()).deviceAsset(release), isNull);
    });

    test('reports an environment without an installer', () async {
      final unsupported = GithubAppUpdateRepository(
        platform: const UnavailableLedgerPlatform(),
        client: _offlineClient(),
      );
      addTearDown(unsupported.close);

      await expectLater(
        unsupported.installInfo(),
        throwsA(
          isA<AppUpdateFailure>()
              .having(
                (AppUpdateFailure failure) => failure.kind,
                'kind',
                AppUpdateFailureKind.unsupportedEnvironment,
              )
              .having(
                (AppUpdateFailure failure) => failure.message,
                'message',
                kUpdateUnsupportedMessage,
              ),
        ),
      );
    });
  });

  group('downloading', () {
    test(
      'stores the APK under its version and ABI and reports progress',
      () async {
        final progress = <AppDownloadProgress>[];
        final saved = await repository(_servingClient()).download(
          _release(),
          _release().assetFor('arm64-v8a')!,
          onProgress: progress.add,
        );

        expect(saved.version, AppVersion.tryParse('1.2.0'));
        expect(saved.abi, 'arm64-v8a');
        expect(saved.byteSize, 12);
        expect(storedFiles(), <String>['wmm-1.2.0-arm64-v8a.apk']);
        expect(
          File(p.join(updatesDirectory.path, 'wmm-1.2.0-arm64-v8a.apk'))
              .readAsBytesSync(),
          _apkBytes,
        );

        expect(progress, isNotEmpty);
        expect(progress.last.receivedBytes, 12);
        expect(progress.last.fraction, 1.0);
        for (var index = 1; index < progress.length; index++) {
          expect(
            progress[index].receivedBytes,
            greaterThanOrEqualTo(progress[index - 1].receivedBytes),
          );
        }
      },
    );

    test('deletes an incomplete download and reports it', () async {
      await expectLater(
        repository(
          _servingClient(
            assetBytes: _apkBytes.sublist(0, 8),
            assetContentLength: 8,
          ),
        ).download(_release(), _release().assetFor('arm64-v8a')!),
        throwsA(
          isA<AppUpdateFailure>()
              .having(
                (AppUpdateFailure failure) => failure.kind,
                'kind',
                AppUpdateFailureKind.download,
              )
              .having(
                (AppUpdateFailure failure) => failure.message,
                'message',
                contains('不完整'),
              ),
        ),
      );
      // Neither the partial file nor the final name survives.
      expect(storedFiles(), isEmpty);
    });

    test(
      'deletes an APK of an earlier version after a successful download',
      () async {
        updatesDirectory.createSync(recursive: true);
        File(p.join(updatesDirectory.path, 'wmm-1.1.0-arm64-v8a.apk'))
            .writeAsBytesSync(const <int>[1, 2, 3]);

        await repository(_servingClient())
            .download(_release(), _release().assetFor('arm64-v8a')!);

        expect(storedFiles(), <String>['wmm-1.2.0-arm64-v8a.apk']);
      },
    );

    test('reports a transfer that the server refuses', () async {
      await expectLater(
        repository(_servingClient(assetStatus: 500))
            .download(_release(), _release().assetFor('arm64-v8a')!),
        throwsA(
          isA<AppUpdateFailure>()
              .having(
                (AppUpdateFailure failure) => failure.kind,
                'kind',
                AppUpdateFailureKind.download,
              )
              .having(
                (AppUpdateFailure failure) => failure.message,
                'message',
                contains('HTTP 500'),
              ),
        ),
      );
      expect(storedFiles(), isEmpty);
    });
  });

  group('state across restarts', () {
    test('finds the saved APK without touching the network', () async {
      final release = _release();
      await repository(_servingClient())
          .download(release, release.assetFor('arm64-v8a')!);

      // A new instance stands in for the next process; its client would fail.
      final reopened = repository(_offlineClient());
      final saved = await reopened.savedUpdate(release);

      expect(saved, isNotNull);
      expect(saved!.version, AppVersion.tryParse('1.2.0'));
      expect(saved.abi, 'arm64-v8a');
      expect(saved.byteSize, 12);
    });

    test('ignores an APK that is older than the latest release', () async {
      updatesDirectory.createSync(recursive: true);
      File(p.join(updatesDirectory.path, 'wmm-1.1.0-arm64-v8a.apk'))
          .writeAsBytesSync(const <int>[1, 2, 3]);

      expect(
        await repository(_offlineClient()).savedUpdate(_release()),
        isNull,
      );
    });

    test('ignores an APK of another ABI', () async {
      updatesDirectory.createSync(recursive: true);
      File(p.join(updatesDirectory.path, 'wmm-1.2.0-armeabi-v7a.apk'))
          .writeAsBytesSync(const <int>[1, 2, 3]);

      expect(
        await repository(_offlineClient()).savedUpdate(_release()),
        isNull,
      );
    });
  });

  group('installing', () {
    test('hands the saved APK to the platform installer', () async {
      final release = _release();
      final repo = repository(_servingClient());
      final saved = await repo.download(
        release,
        release.assetFor('arm64-v8a')!,
      );

      final result = await repo.install(saved);

      expect(result.outcome, AppInstallOutcome.started);
      expect(platform.installRequests, hasLength(1));
      expect(
        platform.installRequests.single,
        p.join(updatesDirectory.path, 'wmm-1.2.0-arm64-v8a.apk'),
      );
    });

    test('keeps the APK when the install permission is missing', () async {
      final release = _release();
      final repo = repository(_servingClient());
      final saved = await repo.download(
        release,
        release.assetFor('arm64-v8a')!,
      );
      platform.installResult = const AppInstallResult(
        AppInstallOutcome.needsPermission,
      );

      final result = await repo.install(saved);

      expect(result.outcome, AppInstallOutcome.needsPermission);
      expect(storedFiles(), <String>['wmm-1.2.0-arm64-v8a.apk']);
      expect(await repo.openInstallPermissionSettings(), isTrue);
      expect(platform.permissionSettingsOpened, isTrue);
    });

    test('reports a missing APK without calling the installer', () async {
      await expectLater(
        repository(_offlineClient()).install(
          DownloadedAppUpdate(
            version: AppVersion.tryParse('1.2.0')!,
            abi: 'arm64-v8a',
            byteSize: 12,
          ),
        ),
        throwsA(
          isA<AppUpdateFailure>()
              .having(
                (AppUpdateFailure failure) => failure.kind,
                'kind',
                AppUpdateFailureKind.install,
              )
              .having(
                (AppUpdateFailure failure) => failure.message,
                'message',
                contains('重新下载'),
              ),
        ),
      );
      expect(platform.installRequests, isEmpty);
    });
  });

  group('discarding saved APKs', () {
    test('removes everything when the install is already up to date', () async {
      updatesDirectory.createSync(recursive: true);
      for (final name in <String>[
        'wmm-1.2.0-arm64-v8a.apk',
        'wmm-1.1.0-arm64-v8a.apk',
        'wmm-1.2.0-arm64-v8a.apk.part',
      ]) {
        File(p.join(updatesDirectory.path, name))
            .writeAsBytesSync(const <int>[1]);
      }

      await repository(_offlineClient())
          .discardSaved((AppVersion version) => false);

      expect(storedFiles(), isEmpty);
    });
  });
}
