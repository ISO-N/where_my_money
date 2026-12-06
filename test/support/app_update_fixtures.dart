import 'dart:async';

import 'package:where_my_money/domain/models/app_update.dart';
import 'package:where_my_money/domain/repositories/app_update_repository.dart';
import 'package:where_my_money/domain/services/app_version.dart';

/// Update repository double for widget and use case tests.
///
/// It never touches the network or the file system: [release] is served as the
/// latest release, [saved] is the APK that already exists, and every operation
/// is recorded so a test can assert on what the page asked for.
class FakeAppUpdateRepository implements AppUpdateRepository {
  FakeAppUpdateRepository({
    String versionName = '1.0.0',
    this.release,
    this.releaseFailure,
    this.saved,
  }) : installed = AppInstallInfo(
         packageName: 'top.kariscode.wmm',
         versionName: versionName,
         versionCode: 1,
       );

  /// Identity and version the fake reports as installed.
  AppInstallInfo installed;

  /// Latest release returned by [latestRelease]; null behaves like "no release
  /// information" and fails with [releaseFailure].
  AppRelease? release;

  /// Thrown by [latestRelease] when it is set.
  AppUpdateFailure? releaseFailure;

  /// APK already on the "device", returned by [savedUpdate].
  DownloadedAppUpdate? saved;

  /// Outcome [install] answers with.
  AppInstallResult installResult = const AppInstallResult(
    AppInstallOutcome.started,
  );

  /// When set, [download] reports half the bytes and then waits for it, which
  /// lets a widget test observe the progress state.
  Completer<void>? downloadGate;

  /// Number of times [download] was called.
  int downloadAttempts = 0;

  /// Progress values passed to the page during [download].
  final List<AppDownloadProgress> progress = <AppDownloadProgress>[];

  /// APKs [install] was asked to install.
  final List<DownloadedAppUpdate> installRequests = <DownloadedAppUpdate>[];

  /// Whether [openInstallPermissionSettings] was called.
  bool permissionSettingsOpened = false;

  /// Whether the running download was cancelled.
  bool cancelRequested = false;

  @override
  Future<AppInstallInfo> installInfo() async => installed;

  @override
  Future<AppRelease> latestRelease() async {
    final failure = releaseFailure;
    if (failure != null) {
      throw failure;
    }
    final latest = release;
    if (latest == null) {
      throw const AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '网络不可用，无法获取发布信息',
      );
    }
    return latest;
  }

  @override
  Future<AppUpdateAsset?> deviceAsset(AppRelease release) async {
    return release.assetFor('arm64-v8a');
  }

  @override
  Future<DownloadedAppUpdate?> savedUpdate(AppRelease release) async {
    final existing = saved;
    if (existing == null || existing.version < release.version) {
      return null;
    }
    return existing;
  }

  @override
  Future<DownloadedAppUpdate> download(
    AppRelease release,
    AppUpdateAsset asset, {
    void Function(AppDownloadProgress progress)? onProgress,
  }) async {
    downloadAttempts++;
    cancelRequested = false;
    void report(int received) {
      final value = AppDownloadProgress(
        receivedBytes: received,
        totalBytes: asset.byteSize,
      );
      progress.add(value);
      onProgress?.call(value);
    }

    report(asset.byteSize ~/ 2);
    final gate = downloadGate;
    if (gate != null) {
      await gate.future;
    }
    if (cancelRequested) {
      throw const AppUpdateFailure(AppUpdateFailureKind.download, '下载已取消');
    }
    report(asset.byteSize);
    final downloaded = DownloadedAppUpdate(
      version: release.version,
      abi: asset.abi,
      byteSize: asset.byteSize,
    );
    saved = downloaded;
    return downloaded;
  }

  @override
  Future<AppInstallResult> install(DownloadedAppUpdate update) async {
    installRequests.add(update);
    return installResult;
  }

  @override
  void cancelDownload() {
    cancelRequested = true;
    final gate = downloadGate;
    if (gate != null && !gate.isCompleted) {
      gate.complete();
    }
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    permissionSettingsOpened = true;
    return true;
  }

  @override
  Future<void> discardSaved(bool Function(AppVersion version) keep) async {
    final existing = saved;
    if (existing != null && !keep(existing.version)) {
      saved = null;
    }
  }

  @override
  void close() {}
}

/// A release with one APK per published ABI, used by the update page tests.
AppRelease fakeAppRelease({
  String version = '1.2.0',
  int byteSize = 24,
  String notes = '修复若干问题',
}) {
  return AppRelease(
    version: AppVersion.tryParse(version)!,
    publishedAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
    notes: notes,
    assets: <AppUpdateAsset>[
      AppUpdateAsset(
        name: 'where-my-money-$version-arm64-v8a.apk',
        abi: 'arm64-v8a',
        byteSize: byteSize,
        downloadUrl:
            'https://github.com/ISO-N/where_my_money/releases/download/'
            'v$version/where-my-money-$version-arm64-v8a.apk',
      ),
    ],
  );
}
