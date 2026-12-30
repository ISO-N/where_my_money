import 'package:where_my_money/data/services/app_update_platform.dart';
import 'package:where_my_money/domain/app_update.dart';

Map<String, dynamic> releaseJson({
  String tag = 'v1.0.1+2',
  List<String> abis = const ['arm64-v8a', 'armeabi-v7a', 'x86_64'],
}) => {
  'tag_name': tag,
  'draft': false,
  'prerelease': false,
  'body': '修复记账体验\n保留本机账本与附件。',
  'published_at': '2026-12-29T06:00:00Z',
  'html_url': 'https://github.com/$updateRepository/releases/tag/$tag',
  'assets': [
    for (var i = 0; i < abis.length; i++)
      {
        'id': i + 10,
        'name': 'app-${abis[i]}-release.apk',
        'size': 20 * 1024 * 1024,
        'browser_download_url':
            'https://github.com/$updateRepository/releases/download/$tag/app-${abis[i]}-release.apk',
        'digest': 'sha256:${'a' * 64}',
      },
  ],
};

UpdateDownload fixtureDownload(
  UpdateDownloadStatus status, {
  String tag = 'v1.0.1+2',
  String? reason,
}) => UpdateDownload(
  id: 42,
  version: AppVersion.parse(tag),
  status: status,
  received: status == UpdateDownloadStatus.running ? 1024 : 20 * 1024 * 1024,
  total: 20 * 1024 * 1024,
  reason: reason,
);

class FakeUpdatePlatform extends AppUpdatePlatform {
  InstalledApp app = const InstalledApp(
    version: AppVersion(1, 0, 0, 1),
    canInstall: true,
    android: true,
    abis: ['arm64-v8a', 'armeabi-v7a'],
  );
  String? cache;
  UpdateDownload? currentTask;
  int starts = 0, cancels = 0, verifies = 0, installs = 0, settings = 0;
  bool permission = false, badFile = false, failInfo = false;
  bool shouldResolveVerification = true;
  bool deferVerification = false;

  @override
  Future<InstalledApp> installed() async {
    if (failInfo) throw const AppUpdateException('无法读取应用信息');
    return app;
  }

  @override
  Future<String?> readCache() async => cache;
  @override
  Future<void> writeCache(String value) async {
    cache = value;
  }

  @override
  Future<UpdateDownload?> task() async {
    if (currentTask?.status == UpdateDownloadStatus.complete) {
      currentTask = fixtureDownload(UpdateDownloadStatus.verifying);
    }
    final current = currentTask;
    if (current?.status == UpdateDownloadStatus.verifying &&
        !deferVerification &&
        shouldResolveVerification) {
      verifies++;
      currentTask = badFile
          ? fixtureDownload(
              UpdateDownloadStatus.failed,
              reason: '安装包校验失败，请重新下载',
            )
          : fixtureDownload(UpdateDownloadStatus.ready);
      return currentTask;
    }
    return current;
  }

  @override
  Future<void> download(
    AppRelease release,
    UpdateAsset asset,
    String abi,
  ) async {
    starts++;
    currentTask = fixtureDownload(
      UpdateDownloadStatus.queued,
      tag: release.version.tag,
    );
  }

  @override
  Future<void> cancel() async {
    cancels++;
    currentTask = null;
  }

  @override
  Future<bool> install() async {
    installs++;
    return permission;
  }

  @override
  Future<void> openInstallSettings() async {
    settings++;
  }
}
